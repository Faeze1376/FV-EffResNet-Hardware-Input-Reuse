library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.numeric_contract.all;

-- FUNCTIONAL TEST DOUBLE ONLY. Exact vendor arithmetic, deliberately varying
-- transaction delay. Its cycles MUST NOT be reported as hardware latency.
entity floating_alu is
  port (clk, reset_n : in std_logic;
    request_valid : in std_logic; request_ready : out std_logic;
    operation : in unsigned(1 downto 0); operand_a, operand_b : in word_t;
    result_valid : out std_logic; result_ready : in std_logic; result : out word_t);
end entity;
architecture functional_test of floating_alu is
  component vendor_fp_evaluator is
    port (clk, request : in std_logic; operation : in std_logic_vector(1 downto 0);
      operand_a, operand_b : in word_t; result : out word_t);
  end component;
  signal launch, busy, valid : std_logic := '0';
  signal delay : natural range 0 to 5 := 0;
  signal evaluated, held : word_t := (others=>'0');
begin
  request_ready<=not busy and not valid and reset_n;
  launch<=request_valid and request_ready;
  result_valid<=valid; result<=held;
  evaluator : vendor_fp_evaluator port map(clk,launch,std_logic_vector(operation),operand_a,operand_b,evaluated);
  process(clk) begin
    if rising_edge(clk) then
      if reset_n='0' then busy<='0'; valid<='0';
      else
        if valid='1' and result_ready='1' then valid<='0'; end if;
        if launch='1' then busy<='1'; delay<=to_integer(operation)+2; end if;
        if busy='1' then
          if delay=0 then held<=evaluated; valid<='1'; busy<='0';
          else delay<=delay-1; end if;
        end if;
      end if;
    end if;
  end process;
end architecture;
