library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.numeric_contract.all;

-- Two elastic register stages. Both multiplication and rounding are handwritten
-- RTL; no HLS block, real arithmetic, float_pkg or floating-point IP is used.
entity input_quantizer is
  port (
    clk, reset_n : in std_logic;
    input_valid : in std_logic;
    input_ready : out std_logic;
    input_value, input_scale : in word_t;
    output_valid : out std_logic;
    output_ready : in std_logic;
    output_code : out code_t;
    output_invalid : out std_logic
  );
end entity;

architecture rtl of input_quantizer is
  signal product : word_t;
  signal product_valid, product_invalid : std_logic := '0';
  signal result_valid, result_invalid : std_logic := '0';
  signal result_code : code_t := (others => '0');
  signal product_ready, result_ready : std_logic;
begin
  result_ready <= not result_valid or output_ready;
  product_ready <= not product_valid or result_ready;
  input_ready <= product_ready and reset_n;
  output_valid <= result_valid;
  output_code <= result_code;
  output_invalid <= result_invalid;
  process(clk)
  begin
    if rising_edge(clk) then
      if reset_n = '0' then
        product_valid <= '0'; result_valid <= '0';
        product_invalid <= '0'; result_invalid <= '0';
        result_code <= (others => '0');
      else
        if result_ready = '1' then
          result_valid <= product_valid;
          if product_valid = '1' then
            result_invalid <= product_invalid;
            if product_invalid = '1' then result_code <= (others => '0');
            else result_code <= quantize_scaled_binary32(product); end if;
          end if;
        end if;
        if product_ready = '1' then
          product_valid <= input_valid;
          if input_valid = '1' then
            product <= multiply_binary32(input_value, input_scale);
            product_invalid <= '0';
            if input_value(30 downto 23) = x"FF" or input_scale(30 downto 23) = x"FF"
              or input_scale(31) = '1' or unsigned(input_scale(30 downto 0)) = 0 then
              product_invalid <= '1';
            end if;
          end if;
        end if;
      end if;
    end if;
  end process;
end architecture;
