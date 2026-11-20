library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;
use std.textio.all;
use std.env.all;
use work.numeric_contract.all;
use work.network_program.all;
use work.network_test_configuration.all;

entity tb_manual_network is
end entity;

architecture test of tb_manual_network is
  signal clk : std_logic := '0';
  signal reset_n, start : std_logic := '0';
  signal busy, done, failed, operator_done : std_logic;
  signal pc : unsigned(6 downto 0);
  signal cycles, fresh_codes, reused_codes : unsigned(63 downto 0);
  signal predicted_class : unsigned(9 downto 0);
  signal memory_valid, memory_ready, memory_write, response_valid, response_ready : std_logic := '0';
  signal memory_address : unsigned(31 downto 0);
  signal memory_write_data, response_data : word_t := (others=>'0');
  signal checked : natural := TEST_FIRST_PC;
begin
  clk<=not clk after 5 ns;
  dut : entity work.manual_network
    generic map(TEST_LANES,TEST_REUSE,TEST_CACHE_CODES,DATA_PATH & "weights_packed.mem",TEST_FIRST_PC,TEST_LAST_PC)
    port map(clk,reset_n,start,busy,done,failed,pc,cycles,operator_done,
      fresh_codes,reused_codes,predicted_class,memory_valid,memory_ready,
      memory_write,memory_address,memory_write_data,response_valid,response_ready,response_data,'0');
  process
  begin
    wait for 30 ns; wait until falling_edge(clk); reset_n<='1';
    wait until falling_edge(clk); start<='1';
    wait until falling_edge(clk); start<='0';
    wait until done='1'; wait until rising_edge(clk);
    assert checked=TEST_LAST_PC+1 report "Incomplete network evidence" severity failure;
    report "MANUAL_NETWORK_PASS operators=" & integer'image(checked-TEST_FIRST_PC) &
      " cycles=" & to_hstring(cycles) & " top1=" & integer'image(to_integer(predicted_class)) &
      " fresh_codes=" & to_hstring(fresh_codes) & " reused_codes=" & to_hstring(reused_codes);
    stop; wait;
  end process;
  process(clk)
    type memory_t is array(0 to MEMORY_WORDS-1) of word_t;
    variable memory : memory_t;
    variable initialized : boolean := false;
    file input : text open read_mode is DATA_PATH & "network_memory.hex";
    file golden : text open read_mode is DATA_PATH & "operator_reference.hex";
    file trace : text open write_mode is "manual_operator_outputs.hex";
    variable line_buffer, output_line : line;
    variable expected : word_t;
    variable tick, delay, address, current_pc : natural := 0;
    variable pending, write_pending : boolean := false;
    variable write_value : word_t;
    variable previous_valid : boolean := false;
    variable held_address : unsigned(31 downto 0);
    variable held_write : std_logic;
    variable held_data : word_t;
  begin
    if rising_edge(clk) then
      if not initialized then
        for i in memory'range loop
          readline(input,line_buffer); hread(line_buffer,memory(i));
        end loop;
        initialized:=true;
      end if;
      tick:=tick+1;
      memory_ready<='0';
      if reset_n='0' then response_valid<='0'; pending:=false; previous_valid:=false;
      else
        assert failed='0' report "Manual processor reported a fault pc=" & integer'image(to_integer(pc)) severity failure;
        if previous_valid then
          assert memory_valid='1' and memory_address=held_address and
            memory_write=held_write and memory_write_data=held_data
            report "Word-memory request changed during a stall" severity failure;
        end if;
        previous_valid:=memory_valid='1' and memory_ready='0';
        held_address:=memory_address; held_write:=memory_write; held_data:=memory_write_data;
        if not pending and response_valid='0' and tick mod STALL_PERIOD/=0 then memory_ready<='1'; end if;
        if memory_valid='1' and memory_ready='1' then
          assert not pending and response_valid='0' report "More than one memory request outstanding" severity failure;
          address:=to_integer(memory_address);
          assert address<MEMORY_WORDS report "Out-of-bounds word-memory access" severity failure;
          pending:=true; delay:=tick mod 3; write_pending:=memory_write='1'; write_value:=memory_write_data;
        end if;
        if pending then
          if delay=0 then
            if write_pending then memory(address):=write_value; response_data<=(others=>'0');
            else response_data<=memory(address); end if;
            response_valid<='1'; pending:=false; memory_ready<='0';
          else delay:=delay-1; memory_ready<='0'; end if;
        elsif response_valid='1' and response_ready='1' then response_valid<='0'; end if;
        if operator_done='1' then
          current_pc:=to_integer(pc);
          assert current_pc=checked report "Operator completion order is wrong" severity failure;
          for i in 0 to PROGRAM(current_pc).n-1 loop
            readline(golden,line_buffer); hread(line_buffer,expected);
            assert memory(PROGRAM(current_pc).dst+i)=expected
              report "Operator mismatch pc=" & integer'image(current_pc) & " element=" & integer'image(i) &
                " observed=" & to_hstring(memory(PROGRAM(current_pc).dst+i)) & " expected=" & to_hstring(expected)
              severity failure;
            hwrite(output_line,memory(PROGRAM(current_pc).dst+i)); writeline(trace,output_line);
          end loop;
          checked<=checked+1;
          report "MANUAL_OPERATOR_PASS pc=" & integer'image(current_pc) & " elements=" &
            integer'image(PROGRAM(current_pc).n) & " cycles=" & to_hstring(cycles);
        end if;
        if tick mod 1000000=0 then
          report "MANUAL_PROGRESS pc=" & integer'image(to_integer(pc)) & " cycles=" & to_hstring(cycles);
        end if;
      end if;
    end if;
  end process;
  process begin wait for 2 sec; assert false report "Manual full-network watchdog" severity failure; end process;
end architecture;
