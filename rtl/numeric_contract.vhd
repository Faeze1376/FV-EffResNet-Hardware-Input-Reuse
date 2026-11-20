library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package numeric_contract is
  subtype word_t is std_logic_vector(31 downto 0);
  subtype code_t is signed(15 downto 0);
  -- Finite IEEE binary32 operands; overflow produces signed infinity.
  function multiply_binary32(a, b : word_t) return word_t;
  function quantize_scaled_binary32(value : word_t) return code_t;
end package;

package body numeric_contract is
  function rounded_shift(value : unsigned(47 downto 0); amount : integer)
    return unsigned is
    variable result : unsigned(47 downto 0);
    variable sticky : boolean := false;
  begin
    if amount <= 0 then return shift_left(value, -amount); end if;
    if amount > 48 then return to_unsigned(0, 48); end if;
    result := shift_right(value, amount);
    for bit_index in 0 to 47 loop
      if bit_index < amount-1 and value(bit_index) = '1' then sticky := true; end if;
    end loop;
    if value(amount-1) = '1' and (sticky or result(0) = '1') then
      result := result + 1;
    end if;
    return result;
  end function;

  function multiply_binary32(a, b : word_t) return word_t is
    variable ma, mb : unsigned(23 downto 0);
    variable product, rounded : unsigned(47 downto 0);
    variable ea, eb, power, leading, exponent_value : integer;
    variable result : word_t := (others => '0');
  begin
    result(31) := a(31) xor b(31);
    ma := '0' & unsigned(a(22 downto 0));
    mb := '0' & unsigned(b(22 downto 0));
    ea := to_integer(unsigned(a(30 downto 23)));
    eb := to_integer(unsigned(b(30 downto 23)));
    if ea = 0 then ea := -126; else ma(23) := '1'; ea := ea-127; end if;
    if eb = 0 then eb := -126; else mb(23) := '1'; eb := eb-127; end if;
    product := ma * mb;
    if product = 0 then return result; end if;
    power := ea+eb-46;
    leading := 0;
    for bit_index in 0 to 47 loop
      if product(bit_index) = '1' then leading := bit_index; end if;
    end loop;
    exponent_value := power+leading;
    if exponent_value < -126 then
      rounded := rounded_shift(product, -149-power);
      -- A subnormal may round to the smallest normal, bit 23 included.
      result(23 downto 0) := std_logic_vector(rounded(23 downto 0));
    else
      rounded := rounded_shift(product, leading-23);
      if rounded(24) = '1' then
        rounded := shift_right(rounded, 1);
        exponent_value := exponent_value+1;
      end if;
      if exponent_value > 127 then
        result(30 downto 23) := (others => '1');
      else
        result(30 downto 23) := std_logic_vector(to_unsigned(exponent_value+127, 8));
        result(22 downto 0) := std_logic_vector(rounded(22 downto 0));
      end if;
    end if;
    return result;
  end function;

  function quantize_scaled_binary32(value : word_t) return code_t is
    variable exponent_value, magnitude : integer;
    variable mantissa, rounded : unsigned(47 downto 0) := (others => '0');
  begin
    exponent_value := to_integer(unsigned(value(30 downto 23)))-127;
    if exponent_value >= 15 then
      if value(31) = '1' then return to_signed(-32768, 16);
      else return to_signed(32767, 16); end if;
    end if;
    if exponent_value < -1 then return to_signed(0, 16); end if;
    mantissa(23 downto 0) := '1' & unsigned(value(22 downto 0));
    rounded := rounded_shift(mantissa, 23-exponent_value);
    magnitude := to_integer(rounded(15 downto 0));
    if value(31) = '1' then return to_signed(-magnitude, 16); end if;
    if magnitude > 32767 then magnitude := 32767; end if;
    return to_signed(magnitude, 16);
  end function;
end package body;
