library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;
use std.textio.all;
use std.env.all;
use work.numeric_contract.all;
use work.network_arithmetic.all;
use work.floating_test_configuration.all;

entity tb_floating_alu is end entity;
architecture test of tb_floating_alu is
  signal clk : std_logic := '0';
  signal reset_n, request_valid, request_ready, result_valid, result_ready : std_logic := '0';
  signal operation : unsigned(1 downto 0) := "00";
  signal a,b,result : word_t := (others=>'0');
begin
  clk<=not clk after 5 ns;
  dut : entity work.floating_alu port map(clk,reset_n,request_valid,request_ready,operation,a,b,result_valid,result_ready,result);
  process
    file vectors : text open read_mode is VECTOR_PATH & "floating.hex";
    file integers : text open read_mode is VECTOR_PATH & "integer_float.hex";
    variable row : line;
    variable av,bv,expected : word_t;
    variable op, count, converted : integer := 0;
  begin
    while not endfile(integers) loop
      readline(integers,row); hread(row,av); hread(row,expected);
      assert integer_binary32(signed(av))=expected report "Integer to binary32 mismatch" severity failure;
      converted:=converted+1;
    end loop;
    wait until falling_edge(clk); reset_n<='1';
    while not endfile(vectors) loop
      readline(vectors,row); read(row,op); hread(row,av); hread(row,bv); hread(row,expected);
      operation<=to_unsigned(op,2); a<=av; b<=bv; request_valid<='1'; result_ready<='0';
      loop wait until rising_edge(clk); exit when request_ready='1'; end loop;
      wait until falling_edge(clk); request_valid<='0';
      loop wait until rising_edge(clk); exit when result_valid='1'; end loop;
      assert result=expected report "FP primitive mismatch vector=" & integer'image(count) &
        " actual=" & to_hstring(result) & " expected=" & to_hstring(expected) severity failure;
      for i in 0 to 2 loop
        wait until rising_edge(clk);
        assert result_valid='1' and result=expected report "FP result changed under backpressure" severity failure;
      end loop;
      wait until falling_edge(clk); result_ready<='1';
      wait until rising_edge(clk); wait until falling_edge(clk);
      count:=count+1;
    end loop;
    -- Interrupt a request, then verify that no stale response survives reset.
    operation<="11"; a<=x"3F800000"; request_valid<='1';
    wait until rising_edge(clk); wait until falling_edge(clk);
    request_valid<='0'; reset_n<='0';
    for i in 0 to 2 loop wait until rising_edge(clk); end loop;
    wait until falling_edge(clk); reset_n<='1';
    for i in 0 to 40 loop wait until rising_edge(clk); assert result_valid='0' severity failure; end loop;
    report "MANUAL_FLOATING_PASS vectors=" & integer'image(count) & " integer_vectors=" & integer'image(converted) & " stalls_reset_restart";
    stop; wait;
  end process;
  process begin wait for 1 ms; assert false report "FP test watchdog" severity failure; end process;
end architecture;
