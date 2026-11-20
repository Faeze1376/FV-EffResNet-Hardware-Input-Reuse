library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;
entity tb_registers is end;
architecture test of tb_registers is
  signal clk : std_logic := '0';
  signal rst, av, ar, wv, wr, bv, br, rv, rr, arv, arr : std_logic := '0';
  signal busy, done, start, failed : std_logic := '0';
  signal aa, ra : std_logic_vector(5 downto 0) := (others=>'0');
  signal wd, rd : std_logic_vector(31 downto 0) := (others=>'0');
  signal ws : std_logic_vector(3 downto 0) := "1111";
  signal bresp, rresp : std_logic_vector(1 downto 0);
  signal pc : unsigned(6 downto 0) := to_unsigned(42,7);
  signal cycles : unsigned(63 downto 0) := x"12345678ABCDEF01";
  signal address : std_logic_vector(63 downto 0);
begin
  clk <= not clk after 5 ns;
  dut: entity work.control_registers port map(
    clk,rst,aa,av,ar,wd,ws,wv,wr,bresp,bv,br,ra,arv,arr,rd,rresp,rv,rr,
    busy,done,pc,cycles,failed,to_unsigned(184,10),start,address);
  process
    procedure tick is begin wait until rising_edge(clk); wait for 1 ns; end;
    procedure write_register(a:natural; d:std_logic_vector(31 downto 0);
      strobes:std_logic_vector(3 downto 0); data_first:boolean;
      response:std_logic_vector(1 downto 0):="00") is
    begin
      aa<=std_logic_vector(to_unsigned(a,6)); wd<=d; ws<=strobes;
      if data_first then
        wv<='1'; tick; assert wr='0' severity failure; wv<='0'; tick;
        av<='1'; tick; av<='0';
      else
        av<='1'; tick; assert ar='0' severity failure; av<='0'; tick;
        wv<='1'; tick; wv<='0';
      end if;
      tick;
      assert bv='1' and bresp=response report "write response" severity failure;
      for i in 0 to 2 loop
        tick;
        assert bv='1' and bresp=response and ar='0' and wr='0'
          report "B response must survive backpressure" severity failure;
      end loop;
      br<='1'; tick; br<='0'; tick;
      assert bv='0' severity failure;
    end;
    procedure read_register(a:natural; expected:std_logic_vector(31 downto 0);
      response:std_logic_vector(1 downto 0):="00") is
    begin
      ra<=std_logic_vector(to_unsigned(a,6)); arv<='1'; tick; arv<='0';
      assert rv='1' and rd=expected and rresp=response report "read data" severity failure;
      for i in 0 to 2 loop
        tick;
        assert rv='1' and rd=expected and rresp=response and arr='0'
          report "R response must survive backpressure" severity failure;
      end loop;
      rr<='1'; tick; rr<='0'; tick;
      assert rv='0' severity failure;
    end;
  begin
    tick; rst<='1'; tick;
    write_register(16,x"11223344","1111",true);
    write_register(20,x"55667788","1111",false);
    write_register(16,x"AABBCCDD","0101",false);
    assert address=x"5566778811BB33DD" severity failure;
    read_register(16,x"11BB33DD"); read_register(20,x"55667788");
    busy<='1'; tick;
    write_register(16,x"00000000","1111",true,"10");
    assert address=x"5566778811BB33DD" severity failure;
    read_register(0,x"00000000");
    busy<='0'; done<='1'; tick; done<='0'; tick;
    read_register(0,x"0000000E"); read_register(24,x"0000002A");
    read_register(32,x"ABCDEF01");
    cycles<=x"8765432100000000"; tick;
    read_register(36,x"12345678");
    write_register(60,x"00000000","1111",true,"10");
    read_register(60,x"00000000","10");
    -- Start pulse is checked at the write commit edge, not after B backpressure.
    aa<=(others=>'0'); wd<=x"00000001"; ws<="1111"; av<='1'; wv<='1';
    tick; av<='0'; wv<='0'; tick;
    assert start='1' severity failure; tick; assert start='0' severity failure;
    br<='1'; tick; br<='0'; read_register(0,x"0000000C");
    failed<='1'; tick; failed<='0'; tick; read_register(0,x"0000001C"); read_register(40,x"000000B8");
    rst<='0'; tick;
    assert address=x"0000000000000000" and bv='0' and rv='0' severity failure;
    report "PASS: AXI-Lite independent channels, strobes, backpressure, busy protection, status and atomic cycles";
    stop;
  end process;
  process begin wait for 100 us; assert false report "timeout" severity failure; end process;
end;

