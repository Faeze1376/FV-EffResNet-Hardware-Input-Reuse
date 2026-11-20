library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.numeric_contract.all;

package network_arithmetic is
  function negate(value : word_t) return word_t;
  function integer_binary32(value : signed(31 downto 0)) return word_t;
  function greater(a, b : word_t) return boolean;
end package;

package body network_arithmetic is
  function negate(value : word_t) return word_t is
    variable result : word_t := value;
  begin result(31) := not result(31); return result; end function;

  function integer_binary32(value : signed(31 downto 0)) return word_t is
    variable magnitude : unsigned(31 downto 0);
    variable mantissa : unsigned(32 downto 0);
    variable leading, amount : natural range 0 to 31 := 0;
    variable sticky : boolean := false;
    variable result : word_t := (others=>'0');
  begin
    if value=0 then return result; end if;
    result(31):=value(31);
    if value(31)='1' then magnitude:=unsigned(-value); else magnitude:=unsigned(value); end if;
    for i in 0 to 31 loop if magnitude(i)='1' then leading:=i; end if; end loop;
    if leading>23 then
      amount:=leading-23;
      mantissa:=shift_right(resize(magnitude,33),amount);
      for i in 0 to 31 loop
        if i<amount-1 and magnitude(i)='1' then sticky:=true; end if;
      end loop;
      if magnitude(amount-1)='1' and (sticky or mantissa(0)='1') then mantissa:=mantissa+1; end if;
      if mantissa(24)='1' then mantissa:=shift_right(mantissa,1); leading:=leading+1; end if;
    else mantissa:=shift_left(resize(magnitude,33),23-leading); end if;
    result(30 downto 23):=std_logic_vector(to_unsigned(leading+127,8));
    result(22 downto 0):=std_logic_vector(mantissa(22 downto 0));
    return result;
  end function;

  -- Finite IEEE values. Signed zero compares equal, as required by max pool.
  function greater(a,b : word_t) return boolean is
  begin
    if unsigned(a(30 downto 0))=0 and unsigned(b(30 downto 0))=0 then return false; end if;
    if a(31)/=b(31) then return a(31)='0'; end if;
    if a(31)='0' then return unsigned(a(30 downto 0))>unsigned(b(30 downto 0)); end if;
    return unsigned(a(30 downto 0))<unsigned(b(30 downto 0));
  end function;
end package body;
