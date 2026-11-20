library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;
use std.textio.all;
use std.env.all;
use work.numeric_contract.all;

entity tb_manual_numeric is
  generic (VECTOR_PATH : string := "tb/data/");
end entity;
architecture test of tb_manual_numeric is
  signal clk : std_logic := '0';
  signal reset_n : std_logic := '0';
  signal q_valid, q_ready, q_out_valid, q_out_ready, q_invalid : std_logic := '0';
  signal a, b : word_t := (others => '0');
  signal code : code_t;
  signal m_valid, m_ready, m_first, m_last, m_out_valid, m_out_ready : std_logic := '0';
  signal m_codes : std_logic_vector(31 downto 0);
  signal m_weights : std_logic_vector(7 downto 0);
  signal m_mask : std_logic_vector(1 downto 0);
  signal m_sum : signed(31 downto 0);
begin
  clk <= not clk after 5 ns;
  quantizer : entity work.input_quantizer port map(clk, reset_n, q_valid, q_ready, a, b,
    q_out_valid, q_out_ready, code, q_invalid);
  mac : entity work.mac_engine port map(clk, reset_n, m_valid, m_ready, m_first, m_last,
    m_mask, m_codes, m_weights, m_out_valid, m_out_ready, m_sum);
  process
    file vectors : text open read_mode is VECTOR_PATH & "quantization.hex";
    file mac_vectors : text open read_mode is VECTOR_PATH & "mac.hex";
    variable line_buffer : line;
    variable av, bv, pv, expected_sum, packed_codes : word_t;
    variable expected_code : std_logic_vector(15 downto 0);
    variable weights : std_logic_vector(7 downto 0);
    variable mask_word : std_logic_vector(3 downto 0);
    variable first, last, count, packets : integer := 0;
  begin
    wait until falling_edge(clk); reset_n <= '1';
    while not endfile(vectors) loop
      readline(vectors, line_buffer); hread(line_buffer, av); hread(line_buffer, bv);
      hread(line_buffer, pv); hread(line_buffer, expected_code);
      assert multiply_binary32(av, bv) = pv report "FP32 product mismatch vector=" & integer'image(count) severity failure;
      a <= av; b <= bv; q_valid <= '1'; q_out_ready <= '0';
      loop wait until rising_edge(clk); exit when q_ready = '1'; end loop;
      wait until falling_edge(clk); q_valid <= '0';
      loop wait until rising_edge(clk); exit when q_out_valid = '1'; end loop;
      assert code = signed(expected_code) and q_invalid = '0'
        report "Quantizer mismatch vector=" & integer'image(count) severity failure;
      -- Hold the receiver stalled and check output stability.
      wait until rising_edge(clk);
      assert q_out_valid = '1' and code = signed(expected_code) severity failure;
      wait until falling_edge(clk); q_out_ready <= '1';
      wait until rising_edge(clk); wait until falling_edge(clk);
      count := count+1;
    end loop;
    report "MANUAL_QUANTIZER_PASS vectors=" & integer'image(count);
    while not endfile(mac_vectors) loop
      readline(mac_vectors, line_buffer); hread(line_buffer, packed_codes); hread(line_buffer, weights);
      hread(line_buffer, mask_word); read(line_buffer, first); read(line_buffer, last); hread(line_buffer, expected_sum);
      m_codes <= packed_codes; m_weights <= weights; m_mask <= mask_word(1 downto 0);
      if first = 1 then m_first <= '1'; else m_first <= '0'; end if;
      if last = 1 then m_last <= '1'; else m_last <= '0'; end if;
      m_valid <= '1'; m_out_ready <= '0';
      loop wait until rising_edge(clk); exit when m_ready = '1'; end loop;
      wait until falling_edge(clk); m_valid <= '0';
      if last = 1 then
        assert m_out_valid = '1' and m_sum = signed(expected_sum)
          report "MAC mismatch packet=" & integer'image(packets) severity failure;
        wait until rising_edge(clk);
        assert m_out_valid = '1' and m_sum = signed(expected_sum) severity failure;
        wait until falling_edge(clk); m_out_ready <= '1';
        wait until rising_edge(clk); wait until falling_edge(clk);
        packets := packets+1;
      end if;
    end loop;
    report "MANUAL_MAC_PASS packets=" & integer'image(packets);
    report "MANUAL_NUMERIC_PASS";
    stop; wait;
  end process;
  process begin wait for 5 ms; assert false report "Manual numeric test timeout" severity failure; end process;
end architecture;
