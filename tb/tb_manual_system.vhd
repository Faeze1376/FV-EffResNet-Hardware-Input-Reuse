library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;
use std.textio.all;
use std.env.all;
use work.numeric_contract.all;
use work.network_program.all;
use work.network_test_configuration.all;

entity tb_manual_system is end entity;

architecture test of tb_manual_system is
  constant BASE : unsigned(31 downto 0) := x"10000000";
  signal clk : std_logic := '0';
  signal rst_n : std_logic := '0';
  signal awaddr, araddr, wdata, rdata : word_t := (others => '0');
  signal awlen, arlen : std_logic_vector(7 downto 0);
  signal awsize, arsize : std_logic_vector(2 downto 0);
  signal awburst, arburst, bresp, rresp : std_logic_vector(1 downto 0) := "00";
  signal wstrb : std_logic_vector(3 downto 0);
  signal awvalid, awready, wlast, wvalid, wready, bvalid, bready,
    arvalid, arready, rlast, rvalid, rready : std_logic := '0';
  signal c_awaddr, c_araddr : std_logic_vector(5 downto 0) := (others => '0');
  signal c_wdata, c_rdata : word_t := (others => '0');
  signal c_wstrb : std_logic_vector(3 downto 0) := "1111";
  signal c_awvalid, c_awready, c_wvalid, c_wready, c_bvalid, c_bready,
    c_arvalid, c_arready, c_rvalid, c_rready : std_logic := '0';
  signal c_bresp, c_rresp : std_logic_vector(1 downto 0);
  signal verify_outputs, checks_done : std_logic := '0';
begin
  clk <= not clk after 12.5 ns;
  dut : entity work.manual_accelerator
    generic map(LANES=>TEST_LANES, ENABLE_REUSE=>TEST_REUSE,
      CACHE_CODES=>TEST_CACHE_CODES, WEIGHT_FILE=>DATA_PATH & "weights_packed.mem")
    port map(ap_clk=>clk,ap_rst_n=>rst_n,
      m_axi_memory_AWADDR=>awaddr,m_axi_memory_AWLEN=>awlen,
      m_axi_memory_AWSIZE=>awsize,m_axi_memory_AWBURST=>awburst,
      m_axi_memory_AWVALID=>awvalid,m_axi_memory_AWREADY=>awready,
      m_axi_memory_WDATA=>wdata,m_axi_memory_WSTRB=>wstrb,
      m_axi_memory_WLAST=>wlast,m_axi_memory_WVALID=>wvalid,
      m_axi_memory_WREADY=>wready,m_axi_memory_BRESP=>bresp,
      m_axi_memory_BVALID=>bvalid,m_axi_memory_BREADY=>bready,
      m_axi_memory_ARADDR=>araddr,m_axi_memory_ARLEN=>arlen,
      m_axi_memory_ARSIZE=>arsize,m_axi_memory_ARBURST=>arburst,
      m_axi_memory_ARVALID=>arvalid,m_axi_memory_ARREADY=>arready,
      m_axi_memory_RDATA=>rdata,m_axi_memory_RRESP=>rresp,
      m_axi_memory_RLAST=>rlast,m_axi_memory_RVALID=>rvalid,
      m_axi_memory_RREADY=>rready,
      s_axi_control_AWADDR=>c_awaddr,s_axi_control_AWVALID=>c_awvalid,
      s_axi_control_AWREADY=>c_awready,s_axi_control_WDATA=>c_wdata,
      s_axi_control_WSTRB=>c_wstrb,s_axi_control_WVALID=>c_wvalid,
      s_axi_control_WREADY=>c_wready,s_axi_control_BRESP=>c_bresp,
      s_axi_control_BVALID=>c_bvalid,s_axi_control_BREADY=>c_bready,
      s_axi_control_ARADDR=>c_araddr,s_axi_control_ARVALID=>c_arvalid,
      s_axi_control_ARREADY=>c_arready,s_axi_control_RDATA=>c_rdata,
      s_axi_control_RRESP=>c_rresp,s_axi_control_RVALID=>c_rvalid,
      s_axi_control_RREADY=>c_rready);

  -- A single-beat DDR model. The independent AW and W channels have
  -- different stalls, and responses remain valid until accepted.
  memory_model : process(clk)
    type memory_t is array(0 to MEMORY_WORDS-1) of word_t;
    variable memory : memory_t;
    variable initialized, have_aw, have_w : boolean := false;
    variable write_index, reads, writes, ticks : natural := 0;
    variable write_value, expected : word_t;
    variable line_buffer : line;
    file input : text open read_mode is DATA_PATH & "network_memory.hex";
    file golden : text open read_mode is DATA_PATH & "logits.hex";
    function index_of(address : word_t) return natural is
      variable a : unsigned(31 downto 0) := unsigned(address);
    begin
      assert a>=BASE and a<BASE+to_unsigned(4*MEMORY_WORDS,32)
        report "AXI address outside test image: " & to_hstring(address) severity failure;
      assert a(1 downto 0)="00" report "Unaligned AXI address" severity failure;
      return to_integer(shift_right(a-BASE,2));
    end;
  begin
    if rising_edge(clk) then
      if not initialized then
        for i in memory'range loop
          readline(input,line_buffer); hread(line_buffer,memory(i));
        end loop;
        initialized:=true;
      end if;
      ticks:=ticks+1;
      if rst_n='0' then
        awready<='0'; wready<='0'; arready<='0';
        bvalid<='0'; rvalid<='0'; rlast<='0';
        have_aw:=false; have_w:=false;
      else
        if awvalid='1' and awready='1' then
          assert not have_aw and awlen=x"00" and awsize="010" and awburst="01"
            report "Invalid AXI write address beat" severity failure;
          write_index:=index_of(awaddr); have_aw:=true;
        end if;
        if wvalid='1' and wready='1' then
          assert not have_w and wstrb="1111" and wlast='1'
            report "Invalid AXI write data beat" severity failure;
          write_value:=wdata; have_w:=true;
        end if;
        if have_aw and have_w and bvalid='0' then
          memory(write_index):=write_value; writes:=writes+1;
          have_aw:=false; have_w:=false; bvalid<='1'; bresp<="00";
        elsif bvalid='1' and bready='1' then bvalid<='0'; end if;
        if arvalid='1' and arready='1' then
          assert rvalid='0' and arlen=x"00" and arsize="010" and arburst="01"
            report "Invalid AXI read address beat" severity failure;
          rdata<=memory(index_of(araddr)); rresp<="00"; rlast<='1';
          rvalid<='1'; reads:=reads+1;
          if reads=1 then report "MANUAL_SYSTEM_AXI_FIRST_READ address=" & to_hstring(araddr); end if;
        elsif rvalid='1' and rready='1' then rvalid<='0'; end if;
        if bvalid='0' and not have_aw and ticks mod 7/=0 then awready<='1';
        else awready<='0'; end if;
        if bvalid='0' and not have_w and ticks mod 11/=0 then wready<='1';
        else wready<='0'; end if;
        if rvalid='0' and ticks mod 5/=0 then arready<='1';
        else arready<='0'; end if;
        if verify_outputs='1' and checks_done='0' then
          for i in 0 to PROGRAM(122).n-1 loop
            readline(golden,line_buffer); hread(line_buffer,expected);
            assert memory(PROGRAM(122).dst+i)=expected
              report "Final logit mismatch at class " & integer'image(i) &
                " actual=" & to_hstring(memory(PROGRAM(122).dst+i)) &
                " expected=" & to_hstring(expected) severity failure;
          end loop;
          checks_done<='1';
          report "MANUAL_SYSTEM_MEMORY_PASS logits=600 reads=" &
            integer'image(reads) & " writes=" & integer'image(writes);
        end if;
      end if;
    end if;
  end process;

  stimulus : process
    procedure tick is begin wait until rising_edge(clk); wait for 1 ns; end;
    procedure write_reg(address : natural; data : word_t) is
    begin
      c_awaddr<=std_logic_vector(to_unsigned(address,6));
      c_wdata<=data; c_awvalid<='1'; c_wvalid<='1';
      tick;
      assert c_awready='0' and c_wready='0' report "Control write not accepted" severity failure;
      c_awvalid<='0'; c_wvalid<='0';
      loop tick; exit when c_bvalid='1'; end loop;
      assert c_bresp="00" report "AXI-Lite write failed" severity failure;
      c_bready<='1'; tick; c_bready<='0'; tick;
    end;
    procedure read_reg(address : natural; variable data : out word_t) is
    begin
      c_araddr<=std_logic_vector(to_unsigned(address,6)); c_arvalid<='1';
      tick; c_arvalid<='0';
      loop tick; exit when c_rvalid='1'; end loop;
      assert c_rresp="00" report "AXI-Lite read failed" severity failure;
      data:=c_rdata; c_rready<='1'; tick; c_rready<='0'; tick;
    end;
    variable status, cycles_lo, cycles_hi, class_word, current_pc : word_t;
    variable polls : natural := 0;
  begin
    for i in 0 to 4 loop tick; end loop;
    rst_n<='1'; tick;
    write_reg(16,std_logic_vector(BASE));
    write_reg(20,x"00000000");
    write_reg(0,x"00000001");
    loop
      wait for 1 ms;
      read_reg(0,status);
      assert status(4)='0' report "Accelerator raised failure status" severity failure;
      polls:=polls+1;
      if polls=1 or polls mod 10=0 then
        read_reg(24,current_pc);
        report "MANUAL_SYSTEM_PROGRESS polls=" & integer'image(polls) &
          " pc=" & integer'image(to_integer(unsigned(current_pc)));
      end if;
      exit when status(1)='1';
    end loop;
    read_reg(40,class_word);
    assert unsigned(class_word)=to_unsigned(184,32)
      report "Predicted class differs from reference" severity failure;
    read_reg(32,cycles_lo); read_reg(36,cycles_hi);
    verify_outputs<='1'; tick;
    assert checks_done='1' report "Memory comparison did not complete" severity failure;
    report "MANUAL_SYSTEM_PASS class=184 cycles=" & to_hstring(cycles_hi) &
      to_hstring(cycles_lo) & " operators=123";
    stop; wait;
  end process;
  process begin wait for 5 sec; assert false report "Full system watchdog" severity failure; end process;
end architecture;
