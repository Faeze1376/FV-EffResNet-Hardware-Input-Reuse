library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.network_program.all;
library xpm;
use xpm.vcomponents.all;

-- One block-ROM read supplies a pair of four-bit weights. Channel starts are
-- byte aligned by export_network.py. The second port name is retained for the
-- MAC interface; it consumes the high nibble of the same physical ROM word.
entity network_weights is
  generic (WEIGHT_COUNT : positive := WEIGHT_CODES;
           INIT_FILE : string := "data/mmcbnu/weights_packed.mem");
  port (clk : in std_logic;
        address_a, address_b : in natural range 0 to WEIGHT_COUNT-1;
        data_a, data_b : out std_logic_vector(3 downto 0));
end entity;

architecture rtl of network_weights is
  constant WORD_COUNT : positive := (WEIGHT_COUNT + 1) / 2;
  constant ADDRESS_BITS : positive := 17;
  signal pair_data : std_logic_vector(7 downto 0);
  signal odd_address : std_logic := '0';
begin
  assert WORD_COUNT <= 2**ADDRESS_BITS severity failure;
  -- address_b is either address_a+1 for an active second lane or ignored by
  -- the MAC mask. For a one-lane build, address_a may be odd.
  process(clk)
  begin
    if rising_edge(clk) then
      if address_a mod 2 = 0 then odd_address <= '0';
      else odd_address <= '1'; end if;
    end if;
  end process;
  data_a <= pair_data(3 downto 0) when odd_address='0' else pair_data(7 downto 4);
  data_b <= pair_data(7 downto 4);
  rom : xpm_memory_sprom
    generic map (
      MEMORY_SIZE => WORD_COUNT * 8,
      MEMORY_PRIMITIVE => "block",
      MEMORY_INIT_FILE => INIT_FILE,
      USE_MEM_INIT => 1,
      READ_DATA_WIDTH_A => 8,
      ADDR_WIDTH_A => ADDRESS_BITS,
      READ_LATENCY_A => 1
    )
    port map (
      sleep => '0', clka => clk, rsta => '0', ena => '1', regcea => '1',
      addra => std_logic_vector(to_unsigned(address_a / 2, ADDRESS_BITS)),
      injectsbiterra => '0', injectdbiterra => '0',
      douta => pair_data, sbiterra => open, dbiterra => open
    );
end architecture;
