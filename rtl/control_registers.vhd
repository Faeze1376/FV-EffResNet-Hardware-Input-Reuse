library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- AXI-Lite control registers. AW and W are captured independently.
-- 00: start/done/idle; 10/14: DDR address; 18: PC; 20/24: cycles.
entity control_registers is
  port (
    clk_i            : in  std_logic;
    rst_n_i          : in  std_logic;
    s_axi_awaddr     : in  std_logic_vector(5 downto 0);
    s_axi_awvalid    : in  std_logic;
    s_axi_awready    : out std_logic;
    s_axi_wdata      : in  std_logic_vector(31 downto 0);
    s_axi_wstrb      : in  std_logic_vector(3 downto 0);
    s_axi_wvalid     : in  std_logic;
    s_axi_wready     : out std_logic;
    s_axi_bresp      : out std_logic_vector(1 downto 0);
    s_axi_bvalid     : out std_logic;
    s_axi_bready     : in  std_logic;
    s_axi_araddr     : in  std_logic_vector(5 downto 0);
    s_axi_arvalid    : in  std_logic;
    s_axi_arready    : out std_logic;
    s_axi_rdata      : out std_logic_vector(31 downto 0);
    s_axi_rresp      : out std_logic_vector(1 downto 0);
    s_axi_rvalid     : out std_logic;
    s_axi_rready     : in  std_logic;
    busy_i           : in  std_logic;
    done_i           : in  std_logic;
    pc_i             : in  unsigned(6 downto 0);
    cycle_count_i    : in  unsigned(63 downto 0);
    failed_i         : in std_logic := '0';
    predicted_class_i : in unsigned(9 downto 0) := (others=>'0');
    start_o          : out std_logic;
    memory_address_o : out std_logic_vector(63 downto 0)
  );
end entity;

architecture rtl of control_registers is
  signal aw_pending, w_pending : std_logic := '0';
  signal aw_address            : std_logic_vector(5 downto 0) := (others => '0');
  signal write_data            : std_logic_vector(31 downto 0) := (others => '0');
  signal write_strobes         : std_logic_vector(3 downto 0) := (others => '0');
  signal b_valid, r_valid      : std_logic := '0';
  signal b_response, r_response: std_logic_vector(1 downto 0) := "00";
  signal read_data             : std_logic_vector(31 downto 0) := (others => '0');
  signal memory_address        : std_logic_vector(63 downto 0) := (others => '0');
  signal cycle_snapshot        : unsigned(63 downto 0) := (others => '0');
  signal done_sticky           : std_logic := '0';
  signal failed_sticky         : std_logic := '0';
  signal start_pulse           : std_logic := '0';

  function merge_bytes(
    previous : std_logic_vector(31 downto 0);
    incoming : std_logic_vector(31 downto 0);
    strobes  : std_logic_vector(3 downto 0)
  ) return std_logic_vector is
    variable result : std_logic_vector(31 downto 0) := previous;
  begin
    for byte in 0 to 3 loop
      if strobes(byte) = '1' then
        result(8 * byte + 7 downto 8 * byte) := incoming(8 * byte + 7 downto 8 * byte);
      end if;
    end loop;
    return result;
  end function;
begin
  s_axi_awready <= not aw_pending and not b_valid and rst_n_i;
  s_axi_wready  <= not w_pending and not b_valid and rst_n_i;
  s_axi_bvalid  <= b_valid;
  s_axi_bresp   <= b_response;
  s_axi_arready <= not r_valid and rst_n_i;
  s_axi_rvalid  <= r_valid;
  s_axi_rdata   <= read_data;
  s_axi_rresp   <= r_response;
  start_o          <= start_pulse;
  memory_address_o <= memory_address;

  registers : process (clk_i)
    variable control : std_logic_vector(31 downto 0);
  begin
    if rising_edge(clk_i) then
      if rst_n_i = '0' then
        aw_pending    <= '0';
        w_pending     <= '0';
        b_valid       <= '0';
        r_valid       <= '0';
        b_response    <= "00";
        r_response    <= "00";
        read_data     <= (others => '0');
        memory_address<= (others => '0');
        cycle_snapshot<= (others => '0');
        done_sticky   <= '0';
        failed_sticky <= '0';
        start_pulse   <= '0';
      else
        start_pulse <= '0';
        if done_i = '1' then
          done_sticky <= '1';
        end if;
        if failed_i='1' then failed_sticky<='1'; end if;

        if s_axi_awvalid = '1' and s_axi_awready = '1' then
          aw_address <= s_axi_awaddr;
          aw_pending <= '1';
        end if;
        if s_axi_wvalid = '1' and s_axi_wready = '1' then
          write_data    <= s_axi_wdata;
          write_strobes <= s_axi_wstrb;
          w_pending     <= '1';
        end if;
        if b_valid = '1' and s_axi_bready = '1' then
          b_valid <= '0';
        end if;

        if aw_pending = '1' and w_pending = '1' and b_valid = '0' then
          aw_pending <= '0';
          w_pending  <= '0';
          b_valid    <= '1';
          b_response <= "00";
          case aw_address is
            when "000000" =>
              if write_strobes(0) = '1' and write_data(0) = '1' and busy_i = '0' then
                start_pulse <= '1';
                done_sticky <= '0';
                failed_sticky <= '0';
              end if;
            when "010000" =>
              if busy_i = '0' then
                memory_address(31 downto 0) <= merge_bytes(memory_address(31 downto 0), write_data, write_strobes);
              else
                b_response <= "10";
              end if;
            when "010100" =>
              if busy_i = '0' then
                memory_address(63 downto 32) <= merge_bytes(memory_address(63 downto 32), write_data, write_strobes);
              else
                b_response <= "10";
              end if;
            when others =>
              b_response <= "10";
          end case;
        end if;

        if r_valid = '1' and s_axi_rready = '1' then
          r_valid <= '0';
        end if;
        if s_axi_arvalid = '1' and s_axi_arready = '1' then
          r_valid    <= '1';
          r_response <= "00";
          control    := (others => '0');
          control(1) := done_sticky;
          control(2) := not busy_i;
          control(3) := not busy_i;
          control(4) := failed_sticky;
          case s_axi_araddr is
            when "000000" => read_data <= control;
            when "010000" => read_data <= memory_address(31 downto 0);
            when "010100" => read_data <= memory_address(63 downto 32);
            when "011000" => read_data <= std_logic_vector(resize(pc_i, 32));
            when "100000" =>
              cycle_snapshot <= cycle_count_i;
              read_data <= std_logic_vector(cycle_count_i(31 downto 0));
            when "100100" => read_data <= std_logic_vector(cycle_snapshot(63 downto 32));
            when "101000" => read_data <= std_logic_vector(resize(predicted_class_i,32));
            when others =>
              read_data  <= (others => '0');
              r_response <= "10";
          end case;
        end if;
      end if;
    end if;
  end process;
end architecture;
