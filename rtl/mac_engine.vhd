library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- One dynamic dot-product engine; the scheduler supplies addresses and masks.
-- Low slices correspond to lane 0. Int32 accumulation matches the old contract.
entity mac_engine is
  generic (LANES : positive := 2);
  port (
    clk, reset_n : in std_logic;
    input_valid : in std_logic;
    input_ready : out std_logic;
    input_first, input_last : in std_logic;
    input_mask : in std_logic_vector(LANES-1 downto 0);
    input_codes : in std_logic_vector(16*LANES-1 downto 0);
    input_weights : in std_logic_vector(4*LANES-1 downto 0);
    output_valid : out std_logic;
    output_ready : in std_logic;
    output_sum : out signed(31 downto 0)
  );
end entity;

architecture rtl of mac_engine is
  type accumulator_array_t is array (0 to LANES-1) of signed(31 downto 0);
  signal accumulators : accumulator_array_t := (others => (others => '0'));
  signal valid : std_logic := '0';
  signal result : signed(31 downto 0) := (others => '0');
  signal ready : std_logic;
begin
  ready <= (not valid or output_ready) and reset_n;
  input_ready <= ready;
  output_valid <= valid;
  output_sum <= result;
  process(clk)
    variable next_acc : accumulator_array_t;
    variable total : signed(31 downto 0);
    variable product : signed(19 downto 0);
  begin
    if rising_edge(clk) then
      if reset_n = '0' then
        accumulators <= (others => (others => '0'));
        valid <= '0'; result <= (others => '0');
      else
        if output_ready = '1' then valid <= '0'; end if;
        if input_valid = '1' and ready = '1' then
          next_acc := accumulators;
          if input_first = '1' then next_acc := (others => (others => '0')); end if;
          for lane in 0 to LANES-1 loop
            if input_mask(lane) = '1' then
              product := signed(input_codes(16*lane+15 downto 16*lane)) *
                         signed(input_weights(4*lane+3 downto 4*lane));
              next_acc(lane) := next_acc(lane)+resize(product, 32);
            end if;
          end loop;
          if input_last = '1' then
            total := (others => '0');
            for lane in 0 to LANES-1 loop total := total+next_acc(lane); end loop;
            result <= total; valid <= '1';
            accumulators <= (others => (others => '0'));
          else accumulators <= next_acc; end if;
        end if;
      end if;
    end if;
  end process;
end architecture;
