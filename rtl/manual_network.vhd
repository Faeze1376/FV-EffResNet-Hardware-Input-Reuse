library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.numeric_contract.all;
use work.network_arithmetic.all;
use work.network_program.all;

-- One instruction controller and one shared datapath for the complete graph.
-- The word-memory interface permits either a simulation RAM or an AXI bridge.
-- No memory response, FP latency or receiver readiness is assumed constant.
entity manual_network is
  generic (LANES : positive := 2; ENABLE_REUSE : boolean := true;
    CACHE_CODES : positive := INPUT_CODES;
    WEIGHT_FILE : string := "data/mmcbnu/weights_packed.mem";
    FIRST_PC : natural := 0; LAST_PC : natural := OP_COUNT-1);
  port (clk, reset_n, start : in std_logic;
    busy, done, failed : out std_logic;
    pc : out unsigned(6 downto 0); cycles : out unsigned(63 downto 0);
    operator_done : out std_logic;
    fresh_codes, reused_codes : out unsigned(63 downto 0);
    predicted_class : out unsigned(9 downto 0);
    memory_valid : out std_logic; memory_ready : in std_logic;
    memory_write : out std_logic; memory_address : out unsigned(31 downto 0);
    memory_write_data : out word_t;
    response_valid : in std_logic; response_ready : out std_logic;
    response_data : in word_t; response_error : in std_logic);
end entity;

architecture rtl of manual_network is
  type state_t is (idle, fetch, dispatch, memory_issue, memory_wait,
    alu_issue, alu_wait, cache_probe, cache_receive, cache_save_begin,
    quant_read, quant_issue, quant_wait, channel_begin, channel_scale,
    channel_scaled, channel_bias, dot_address, dot_fetch, dot_issue, dot_wait,
    dot_scaled, dot_biased, dot_next, element_begin, element_read,
    silu_exponential, silu_denominator, element_result, residual_second,
    bn_scale, bn_bias, bn_mean, bn_read, bn_input, bn_subtracted, bn_multiplied, bn_result, bn_next,
    pool_begin, pool_read, pool_value, gap_begin, gap_read, gap_value,
    gap_added, gap_divided, element_next, operator_finish, finished, fault);
  signal state, continuation : state_t := idle;
  signal op : instruction_t;
  signal instruction_index : natural range 0 to OP_COUNT-1 := FIRST_PC;
  signal elapsed, quantized_count, retained_count : unsigned(63 downto 0) := (others=>'0');
  signal request_address : unsigned(31 downto 0) := (others=>'0');
  signal request_write : std_logic := '0';
  signal request_data, value : word_t := (others=>'0');
  signal alu_operation : unsigned(1 downto 0) := (others=>'0');
  signal alu_a, alu_b, alu_result : word_t := (others=>'0');
  signal alu_ready, alu_valid : std_logic;
  signal operand, coefficient, bias, mean, accumulator, best : word_t := (others=>'0');
  signal top_value : word_t := x"FF7FFFFF";
  signal top_index : natural range 0 to CLASS_COUNT-1 := 0;
  signal index, channel, row_index, column_index, term, terms, input_count : natural := 0;
  signal tap_channel, tap_row, tap_column, group_index, channel_in_group : natural := 0;
  signal element_in_channel : natural := 0;
  signal q_valid, q_invalid : std_logic;
  signal q_code : code_t;
  signal q_accept : std_logic;
  signal cache_reset, cache_ready, cache_save, cache_load, cache_saving,
    cache_save_ready, cache_valid, cache_last, cache_done, cache_miss : std_logic;
  signal cache_code : code_t;
  signal cache_tag, cache_source : word_t;
  signal cache_count : unsigned(15 downto 0);
  type codes_t is array(0 to INPUT_CODES-1) of code_t;
  signal inputs : codes_t;
  attribute ram_style : string;
  attribute ram_style of inputs : signal is "block";
  type input_addresses_t is array(0 to 1) of natural range 0 to INPUT_CODES-1;
  type weight_addresses_t is array(0 to 1) of natural range 0 to WEIGHT_CODES-1;
  signal input_addresses : input_addresses_t := (others=>0);
  signal weight_addresses : weight_addresses_t := (others=>0);
  signal code_a, code_b : code_t;
  signal weight_a, weight_b : std_logic_vector(3 downto 0);
  signal dot_mask : std_logic_vector(LANES-1 downto 0) := (others=>'0');
  signal dot_codes : std_logic_vector(16*LANES-1 downto 0);
  signal dot_weights : std_logic_vector(4*LANES-1 downto 0);
  signal dot_ready, dot_valid, dot_first, dot_last : std_logic;
  signal dot_sum : signed(31 downto 0);
  signal alu_request, cache_load_ready, dot_request : std_logic;
begin
  assert LANES<=2 report "This dual-port staging memory supports one or two MAC lanes" severity failure;
  assert FIRST_PC<=LAST_PC and LAST_PC<OP_COUNT severity failure;
  assert CACHE_CODES<=65535 severity failure;
  busy<='0' when state=idle or state=finished or state=fault else '1';
  done<='1' when state=finished else '0';
  failed<='1' when state=fault else '0';
  operator_done<='1' when state=operator_finish else '0';
  pc<=to_unsigned(instruction_index,7); cycles<=elapsed;
  fresh_codes<=quantized_count; reused_codes<=retained_count;
  predicted_class<=to_unsigned(top_index,10);
  memory_valid<='1' when state=memory_issue else '0';
  memory_write<=request_write; memory_address<=request_address;
  memory_write_data<=request_data;
  response_ready<='1' when state=memory_wait else '0';

  alu_request<='1' when state=alu_issue else '0';
  cache_load_ready<='1' when state=cache_receive else '0';
  dot_request<='1' when state=dot_issue else '0';
  floating : entity work.floating_alu port map(clk,reset_n,
    alu_request, alu_ready, alu_operation,alu_a,alu_b,
    alu_valid,'1',alu_result);
  -- Input scaling reuses the same pipelined FP multiplier as output scaling
  -- and BatchNorm. The standalone finite multiplier stays a tested alternative;
  -- its current routed delay does not justify using it on the 100 MHz path.
  q_valid<='1' when state=quant_wait else '0';
  q_code<=quantize_scaled_binary32(value);
  q_invalid<='1' when value(30 downto 23)=x"FF" and unsigned(value(22 downto 0))/=0 else '0';
  q_accept<='1' when state=quant_wait and (cache_saving='0' or cache_save_ready='1') else '0';
  cache_reset<=reset_n when state/=idle else '0';
  cache_save<='1' when state=cache_save_begin and cache_ready='1' else '0';
  cache_load<='1' when state=cache_probe and cache_ready='1' else '0';
  cache_tag<=std_logic_vector(to_signed(op.cache_tag,32));
  cache_source<=std_logic_vector(to_unsigned(op.src,32));
  cache_count<=to_unsigned(input_count,16);
  retained : entity work.retained_code_cache generic map(CACHE_CODES)
    port map(clk,cache_reset,cache_save,cache_load,cache_ready,
      cache_tag,cache_source,op.act_scale,cache_count,
      q_valid and q_accept and cache_saving,cache_save_ready,q_code,
      cache_valid,cache_load_ready,cache_code,cache_last,
      cache_done,cache_miss);
  weights : entity work.network_weights generic map(INIT_FILE=>WEIGHT_FILE)
    port map(clk,weight_addresses(0),weight_addresses(1),weight_a,weight_b);
  dot_codes(15 downto 0)<=std_logic_vector(code_a);
  dot_weights(3 downto 0)<=weight_a;
  second_lane : if LANES=2 generate
    dot_codes(31 downto 16)<=std_logic_vector(code_b);
    dot_weights(7 downto 4)<=weight_b;
  end generate;
  dot_first<='1' when term=0 else '0';
  dot_last<='1' when term+LANES>=terms else '0';
  integer_mac : entity work.mac_engine generic map(LANES)
    port map(clk,reset_n,dot_request,dot_ready,
      dot_first,dot_last,dot_mask,dot_codes,dot_weights,dot_valid,'1',dot_sum);

  -- Exactly two synchronous RAM ports; writes and dot-product reads occur in
  -- different phases, so no third port or replicated feature buffer is needed.
  staging_memory : process(clk)
  begin
    if rising_edge(clk) then
      if state=quant_wait and q_valid='1' and q_accept='1' then inputs(index)<=q_code;
      elsif state=cache_receive and cache_valid='1' then inputs(index)<=cache_code;
      else code_a<=inputs(input_addresses(0)); end if;
      code_b<=inputs(input_addresses(1));
    end if;
  end process;

  controller : process(clk)
    variable t, ic, kr, kc, rr, cc, address : integer;
    variable converted : word_t;
    procedure read_word(location : natural; return_to : state_t) is
    begin
      request_address<=to_unsigned(location,32); request_write<='0';
      continuation<=return_to; state<=memory_issue;
    end procedure;
    procedure write_word(location : natural; data : word_t; return_to : state_t) is
    begin
      request_address<=to_unsigned(location,32); request_write<='1'; request_data<=data;
      continuation<=return_to; state<=memory_issue;
    end procedure;
    procedure calculate(operation_id : natural; a,b : word_t; return_to : state_t) is
    begin
      alu_operation<=to_unsigned(operation_id,2); alu_a<=a; alu_b<=b;
      continuation<=return_to; state<=alu_issue;
    end procedure;
  begin
    if rising_edge(clk) then
      if reset_n='0' then
        state<=idle; instruction_index<=FIRST_PC; elapsed<=(others=>'0');
        quantized_count<=(others=>'0'); retained_count<=(others=>'0');
        index<=0; channel<=0; row_index<=0; column_index<=0; term<=0;
        tap_channel<=0; tap_row<=0; tap_column<=0; group_index<=0; channel_in_group<=0;
        element_in_channel<=0;
        cache_saving<='0'; input_count<=0; terms<=0;
        op<=PROGRAM(FIRST_PC); top_index<=0; top_value<=x"FF7FFFFF";
      else
        if busy='1' then elapsed<=elapsed+1; end if;
        case state is
          when idle =>
            if start='1' then
              instruction_index<=FIRST_PC; elapsed<=(others=>'0');
              quantized_count<=(others=>'0'); retained_count<=(others=>'0');
              top_index<=0; top_value<=x"FF7FFFFF"; state<=fetch;
            end if;
          when fetch => op<=PROGRAM(instruction_index); state<=dispatch;
          when dispatch =>
            index<=0; channel<=0; row_index<=0; column_index<=0; term<=0;
            tap_channel<=0; tap_row<=0; tap_column<=0; group_index<=0; channel_in_group<=0;
            element_in_channel<=0;
            cache_saving<='0';
            case op.kind is
              when 0|6 =>
                input_count<=op.cin*op.ih*op.iw;
                if op.kind=6 then terms<=op.cin; else terms<=op.cpg*op.kh*op.kw; end if;
                if ENABLE_REUSE and op.cache_load=1 then state<=cache_probe;
                elsif ENABLE_REUSE and op.cache_save=1 and op.cin*op.ih*op.iw<=CACHE_CODES then
                  state<=cache_save_begin;
                else state<=quant_read; end if;
              when 1 => state<=bn_scale;
              when 2|3 => state<=element_begin;
              when 4 => state<=pool_begin;
              when 5 => state<=gap_begin;
              when others => state<=fault;
            end case;
          when memory_issue => if memory_ready='1' then state<=memory_wait; end if;
          when memory_wait =>
            if response_valid='1' then
              if response_error='1' then state<=fault;
              else value<=response_data; state<=continuation; end if;
            end if;
          when alu_issue => if alu_ready='1' then state<=alu_wait; end if;
          when alu_wait =>
            if alu_valid='1' then
              if alu_result(30 downto 23)=x"FF" then state<=fault;
              else value<=alu_result; state<=continuation; end if;
            end if;
          when cache_probe => if cache_ready='1' then state<=cache_receive; end if;
          when cache_receive =>
            if cache_miss='1' then state<=quant_read;
            elsif cache_valid='1' then
              retained_count<=retained_count+1;
              if cache_last='1' then index<=0; state<=channel_begin;
              else index<=index+1; end if;
            end if;
          when cache_save_begin =>
            if cache_ready='1' then cache_saving<='1'; state<=quant_read; end if;
          when quant_read => read_word(op.src+index,quant_issue);
          when quant_issue => calculate(1,value,op.act_scale,quant_wait);
          when quant_wait =>
            if q_valid='1' and q_accept='1' then
              if q_invalid='1' then state<=fault;
              else
                quantized_count<=quantized_count+1;
                if index+1=input_count then index<=0; state<=channel_begin;
                else index<=index+1; state<=quant_read; end if;
              end if;
            end if;
          when channel_begin => read_word(op.scale+channel,channel_scale);
          when channel_scale => calculate(2,value,op.act_scale,channel_scaled);
          when channel_scaled => coefficient<=value; read_word(op.bias+channel,channel_bias);
          when channel_bias => bias<=value; term<=0; state<=dot_address;
          when dot_address =>
            ic:=tap_channel; kr:=tap_row; kc:=tap_column;
            for lane in 0 to LANES-1 loop
              t:=term+lane; input_addresses(lane)<=0; weight_addresses(lane)<=0;
              dot_mask(lane)<='0';
              if t<terms then
                if op.kind=6 then address:=t;
                else
                  rr:=row_index*op.sh+kr-op.ph; cc:=column_index*op.sw+kc-op.pw;
                  address:=((group_index*op.cpg+ic)*op.ih+rr)*op.iw+cc;
                end if;
                weight_addresses(lane)<=op.qbase+channel*op.qstride+t;
                if op.kind=6 or (rr>=0 and rr<op.ih and cc>=0 and cc<op.iw) then
                  input_addresses(lane)<=address; dot_mask(lane)<='1';
                end if;
                if op.kind/=6 then
                  if kc+1=op.kw then
                    kc:=0;
                    if kr+1=op.kh then kr:=0; ic:=ic+1; else kr:=kr+1; end if;
                  else kc:=kc+1; end if;
                end if;
              end if;
            end loop;
            tap_channel<=ic; tap_row<=kr; tap_column<=kc;
            state<=dot_fetch;
          when dot_fetch => state<=dot_issue;
          when dot_issue =>
            if dot_ready='1' then
              if dot_last='1' then state<=dot_wait;
              else term<=term+LANES; state<=dot_address; end if;
            end if;
          when dot_wait =>
            if dot_valid='1' then
              converted:=integer_binary32(dot_sum);
              calculate(1,converted,coefficient,dot_scaled);
            end if;
          when dot_scaled => calculate(0,value,bias,dot_biased);
          when dot_biased =>
            if op.kind=6 and (channel=0 or greater(value,top_value)) then
              top_value<=value; top_index<=channel;
            end if;
            write_word(op.dst+(channel*op.h+row_index)*op.w+column_index,value,dot_next);
          when dot_next =>
            term<=0;
            tap_channel<=0; tap_row<=0; tap_column<=0;
            if column_index+1<op.w then
              column_index<=column_index+1;
              if op.kind=4 then state<=pool_begin; else state<=dot_address; end if;
            elsif row_index+1<op.h then
              column_index<=0; row_index<=row_index+1;
              if op.kind=4 then state<=pool_begin; else state<=dot_address; end if;
            elsif channel+1<op.ch then
              column_index<=0; row_index<=0; channel<=channel+1;
              if op.kind=0 then
                if channel_in_group+1=op.out_per_group then channel_in_group<=0; group_index<=group_index+1;
                else channel_in_group<=channel_in_group+1; end if;
              end if;
              if op.kind=4 then state<=pool_begin; else state<=channel_begin; end if;
            else state<=operator_finish; end if;
          when element_begin => read_word(op.src+index,element_read);
          when element_read =>
            operand<=value;
            if op.kind=2 then calculate(3,negate(value),x"00000000",silu_exponential);
            else read_word(op.src2+index,residual_second); end if;
          when silu_exponential => calculate(0,x"3F800000",value,silu_denominator);
          when silu_denominator => calculate(2,operand,value,element_result);
          when residual_second => calculate(0,operand,value,element_result);
          when element_result =>
            if op.kind=1 then write_word(op.dst+index,value,bn_next);
            else write_word(op.dst+index,value,element_next); end if;
          when element_next =>
            if index+1=op.n then state<=operator_finish;
            else index<=index+1; state<=element_begin; end if;
          when bn_scale => read_word(op.scale+channel,bn_bias);
          when bn_bias => coefficient<=value; read_word(op.bias+channel,bn_mean);
          when bn_mean => bias<=value; read_word(op.pa+channel,bn_read);
          when bn_read => mean<=value; state<=bn_input;
          when bn_input => read_word(op.src+index,bn_subtracted);
          when bn_subtracted => calculate(0,value,negate(mean),bn_multiplied);
          when bn_multiplied => calculate(1,value,coefficient,bn_result);
          when bn_result => calculate(0,value,bias,element_result);
          when bn_next =>
            if index+1=op.n then state<=operator_finish;
            elsif element_in_channel+1=op.h*op.w then
              index<=index+1; channel<=channel+1; element_in_channel<=0; state<=bn_scale;
            else index<=index+1; element_in_channel<=element_in_channel+1; state<=bn_input; end if;
          when pool_value =>
              if greater(value,best) then best<=value; end if;
              if term+1=op.kh*op.kw then
                if greater(value,best) then converted:=value; else converted:=best; end if;
                write_word(op.dst+(channel*op.h+row_index)*op.w+column_index,converted,dot_next);
              else
                term<=term+1;
                if tap_column+1=op.kw then tap_column<=0; tap_row<=tap_row+1;
                else tap_column<=tap_column+1; end if;
                state<=pool_read;
              end if;
          when gap_value =>
            calculate(0,accumulator,value,gap_added);
          when gap_divided =>
            write_word(op.dst+channel,value,gap_read);
          when pool_begin => best<=x"FF7FFFFF"; term<=0; tap_row<=0; tap_column<=0; state<=pool_read;
          when pool_read =>
            read_word(op.src+(channel*op.ih+row_index*op.sh+tap_row)*op.iw+column_index*op.sw+tap_column,pool_value);
          when gap_begin => accumulator<=x"00000000"; index<=0; state<=gap_read;
          when gap_read =>
            if index=op.ih*op.iw then
              if channel+1=op.ch then state<=operator_finish;
              else channel<=channel+1; state<=gap_begin; end if;
            else read_word(op.src+channel*op.ih*op.iw+index,gap_value); end if;
          when gap_added =>
            accumulator<=value;
            if index+1=op.ih*op.iw then
              index<=index+1;
              calculate(2,value,op.gap_divisor,gap_divided);
            else index<=index+1; state<=gap_read; end if;
          when operator_finish =>
            if instruction_index=LAST_PC then state<=finished;
            else
              instruction_index<=instruction_index+1;
              state<=fetch;
            end if;
          when finished => state<=idle;
          when fault => if start='0' then state<=idle; end if;
        end case;
      end if;
    end if;
  end process;
end architecture;
