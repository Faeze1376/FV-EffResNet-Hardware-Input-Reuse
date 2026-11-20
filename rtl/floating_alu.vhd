library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.numeric_contract.all;

-- Standard Vivado arithmetic primitives, not an HLS-generated operator core.
-- A single outstanding request makes latency independent of IP configuration.
entity floating_alu is
  port (clk, reset_n : in std_logic;
    request_valid : in std_logic; request_ready : out std_logic;
    operation : in unsigned(1 downto 0); -- add, multiply, divide, exponential
    operand_a, operand_b : in word_t;
    result_valid : out std_logic; result_ready : in std_logic;
    result : out word_t);
end entity;

architecture rtl of floating_alu is
  component manual_fp_add is
    port (aclk, aclken, aresetn : in std_logic;
      s_axis_a_tvalid : in std_logic; s_axis_a_tdata : in word_t;
      s_axis_b_tvalid : in std_logic; s_axis_b_tdata : in word_t;
      m_axis_result_tvalid : out std_logic; m_axis_result_tdata : out word_t);
  end component;
  component manual_fp_mul is
    port (aclk, aclken, aresetn : in std_logic;
      s_axis_a_tvalid : in std_logic; s_axis_a_tdata : in word_t;
      s_axis_b_tvalid : in std_logic; s_axis_b_tdata : in word_t;
      m_axis_result_tvalid : out std_logic; m_axis_result_tdata : out word_t);
  end component;
  component manual_fp_div is
    port (aclk, aclken, aresetn : in std_logic;
      s_axis_a_tvalid : in std_logic; s_axis_a_tdata : in word_t;
      s_axis_b_tvalid : in std_logic; s_axis_b_tdata : in word_t;
      m_axis_result_tvalid : out std_logic; m_axis_result_tdata : out word_t);
  end component;
  component manual_fp_exp is
    port (aclk, aclken, aresetn : in std_logic;
      s_axis_a_tvalid : in std_logic; s_axis_a_tdata : in word_t;
      m_axis_result_tvalid : out std_logic; m_axis_result_tdata : out word_t);
  end component;
  type words_t is array(0 to 3) of word_t;
  signal outputs : words_t;
  signal held_a, held_b, selected_a, selected_b : words_t := (others=>(others=>'0'));
  signal launch, returned, enabled : std_logic_vector(3 downto 0);
  signal busy, valid : std_logic := '0';
  signal selected : natural range 0 to 3 := 0;
  signal held_result : word_t := (others => '0');
  signal reset_release : natural range 0 to 7 := 0;
begin
  request_ready <= not busy and not valid and reset_n when reset_release=7 else '0';
  result_valid <= valid;
  result <= held_result;
  channels : for i in 0 to 3 generate
    launch(i) <= '1' when request_valid='1' and request_ready='1'
                 and to_integer(operation)=i else '0';
    selected_a(i)<=operand_a when launch(i)='1' else held_a(i);
    selected_b(i)<=operand_b when launch(i)='1' else held_b(i);
    -- Drain the final valid pulse before stopping a pipeline. Otherwise a
    -- stale result could be mistaken for the next operation after wake-up.
    enabled(i)<='1' when reset_n='0' or reset_release<7 or launch(i)='1' or returned(i)='1'
      or (busy='1' and selected=i) else '0';
    process(clk) begin
      if rising_edge(clk) then
        if launch(i)='1' then held_a(i)<=operand_a; held_b(i)<=operand_b; end if;
      end if;
    end process;
  end generate;
  add_unit : manual_fp_add port map(clk, enabled(0), reset_n,
    launch(0), selected_a(0), launch(0), selected_b(0), returned(0), outputs(0));
  mul_unit : manual_fp_mul port map(clk, enabled(1), reset_n,
    launch(1), selected_a(1), launch(1), selected_b(1), returned(1), outputs(1));
  div_unit : manual_fp_div port map(clk, enabled(2), reset_n,
    launch(2), selected_a(2), launch(2), selected_b(2), returned(2), outputs(2));
  exp_unit : manual_fp_exp port map(clk, enabled(3), reset_n,
    launch(3), selected_a(3), returned(3), outputs(3));
  process(clk)
  begin
    if rising_edge(clk) then
      if reset_n='0' then busy<='0'; valid<='0'; selected<=0; reset_release<=0;
      else
        if reset_release<7 then reset_release<=reset_release+1; end if;
        if valid='1' and result_ready='1' then valid<='0'; end if;
        if request_valid='1' and request_ready='1' then
          selected<=to_integer(operation); busy<='1';
        end if;
        if busy='1' and returned(selected)='1' then
          held_result<=outputs(selected); valid<='1'; busy<='0';
        end if;
      end if;
    end if;
  end process;
end architecture;
