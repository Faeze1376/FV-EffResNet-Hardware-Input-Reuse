library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;
use work.numeric_contract.all;
entity tb_retained_code_cache is end entity;
architecture test of tb_retained_code_cache is
  signal clk : std_logic := '0';
  signal reset_n, save_start, load_start, command_ready : std_logic := '0';
  signal tag : word_t := x"00000001";
  signal source : word_t := x"00000020";
  signal scale : word_t := x"3F800000";
  signal count : unsigned(15 downto 0) := to_unsigned(4, 16);
  signal save_valid, save_ready, load_valid, load_ready, load_last, done, miss : std_logic := '0';
  signal save_code, load_code : code_t;
begin
  clk <= not clk after 5 ns;
  cache : entity work.retained_code_cache generic map(CAPACITY_CODES => 8)
    port map(clk, reset_n, save_start, load_start, command_ready, tag, source, scale,
             count, save_valid, save_ready, save_code, load_valid, load_ready,
             load_code, load_last, done, miss);
  process
    procedure request_load(expect_miss : boolean) is
    begin
      load_start <= '1'; wait until rising_edge(clk); wait until falling_edge(clk);
      load_start <= '0';
      if expect_miss then assert miss = '1' and load_valid = '0' severity failure;
      else assert miss = '0' severity failure; end if;
    end procedure;
  begin
    wait until falling_edge(clk); reset_n <= '1';
    request_load(true);
    save_start <= '1'; wait until rising_edge(clk); wait until falling_edge(clk); save_start <= '0';
    for i in 0 to 3 loop
      assert save_ready = '1' severity failure;
      save_valid <= '1'; save_code <= to_signed(i*7-10, 16);
      wait until rising_edge(clk); wait until falling_edge(clk);
    end loop;
    save_valid <= '0'; assert done = '1' severity failure;
    tag <= x"00000002"; wait until falling_edge(clk); request_load(true);
    tag <= x"00000001"; source <= x"00000021"; wait until falling_edge(clk); request_load(true);
    source <= x"00000020"; scale <= x"40000000"; wait until falling_edge(clk); request_load(true);
    scale <= x"3F800000"; count <= to_unsigned(3, 16); wait until falling_edge(clk); request_load(true);
    count <= to_unsigned(4, 16); wait until falling_edge(clk); request_load(false);
    for i in 0 to 3 loop
      load_ready <= '0';
      loop wait until rising_edge(clk); exit when load_valid = '1'; end loop;
      assert load_code = to_signed(i*7-10, 16) severity failure;
      if i = 3 then assert load_last = '1' severity failure;
      else assert load_last = '0' severity failure; end if;
      wait until rising_edge(clk);
      assert load_valid = '1' and load_code = to_signed(i*7-10, 16) severity failure;
      wait until falling_edge(clk); load_ready <= '1';
      wait until rising_edge(clk); wait until falling_edge(clk); load_ready <= '0';
    end loop;
    assert done = '1' severity failure;
    -- Reset after a partial replacement: stale previous data must not hit.
    save_start <= '1'; wait until rising_edge(clk); wait until falling_edge(clk); save_start <= '0';
    save_valid <= '1'; save_code <= to_signed(99, 16);
    wait until rising_edge(clk); wait until falling_edge(clk);
    save_valid <= '0'; reset_n <= '0';
    wait until rising_edge(clk); wait until falling_edge(clk); reset_n <= '1';
    request_load(true);
    count <= to_unsigned(9, 16); save_start <= '1';
    wait until rising_edge(clk); wait until falling_edge(clk);
    assert miss = '1' and save_ready = '0' severity failure;
    report "MANUAL_CACHE_PASS metadata_capacity_stalls_partial_reset";
    stop; wait;
  end process;
  process begin wait for 10 us; assert false report "Cache test timeout" severity failure; end process;
end architecture;
