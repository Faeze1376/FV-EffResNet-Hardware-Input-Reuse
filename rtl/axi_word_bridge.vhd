library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.numeric_contract.all;

-- One outstanding, single-beat AXI4 transaction. AW and W are independent;
-- completion is reported only after B, or after the final R beat. This bridge
-- is deliberately conservative; measured burst optimization comes afterwards.
entity axi_word_bridge is
  port (clk, reset_n : in std_logic; base_address : in unsigned(31 downto 0);
    request_valid : in std_logic; request_ready : out std_logic;
    request_write : in std_logic; request_address : in unsigned(31 downto 0);
    request_data : in word_t;
    response_valid : out std_logic; response_ready : in std_logic;
    response_data : out word_t; response_error : out std_logic;
    m_axi_memory_AWADDR : out std_logic_vector(31 downto 0);
    m_axi_memory_AWLEN : out std_logic_vector(7 downto 0);
    m_axi_memory_AWSIZE : out std_logic_vector(2 downto 0);
    m_axi_memory_AWBURST : out std_logic_vector(1 downto 0);
    m_axi_memory_AWVALID : out std_logic; m_axi_memory_AWREADY : in std_logic;
    m_axi_memory_WDATA : out word_t; m_axi_memory_WSTRB : out std_logic_vector(3 downto 0);
    m_axi_memory_WLAST : out std_logic; m_axi_memory_WVALID : out std_logic;
    m_axi_memory_WREADY : in std_logic;
    m_axi_memory_BRESP : in std_logic_vector(1 downto 0);
    m_axi_memory_BVALID : in std_logic; m_axi_memory_BREADY : out std_logic;
    m_axi_memory_ARADDR : out std_logic_vector(31 downto 0);
    m_axi_memory_ARLEN : out std_logic_vector(7 downto 0);
    m_axi_memory_ARSIZE : out std_logic_vector(2 downto 0);
    m_axi_memory_ARBURST : out std_logic_vector(1 downto 0);
    m_axi_memory_ARVALID : out std_logic; m_axi_memory_ARREADY : in std_logic;
    m_axi_memory_RDATA : in word_t; m_axi_memory_RRESP : in std_logic_vector(1 downto 0);
    m_axi_memory_RLAST : in std_logic; m_axi_memory_RVALID : in std_logic;
    m_axi_memory_RREADY : out std_logic);
end entity;

architecture rtl of axi_word_bridge is
  type state_t is (idle, writing, write_response, read_address, read_response, completed);
  signal state : state_t := idle;
  signal address, write_data, read_data : word_t := (others=>'0');
  signal aw_pending, w_pending, error : std_logic := '0';
begin
  request_ready<='1' when state=idle and reset_n='1' else '0';
  response_valid<='1' when state=completed and reset_n='1' else '0';
  response_data<=read_data; response_error<=error;
  m_axi_memory_AWADDR<=address; m_axi_memory_ARADDR<=address;
  m_axi_memory_AWLEN<=x"00"; m_axi_memory_ARLEN<=x"00";
  m_axi_memory_AWSIZE<="010"; m_axi_memory_ARSIZE<="010";
  m_axi_memory_AWBURST<="01"; m_axi_memory_ARBURST<="01";
  m_axi_memory_WDATA<=write_data; m_axi_memory_WSTRB<="1111"; m_axi_memory_WLAST<='1';
  m_axi_memory_AWVALID<=aw_pending when state=writing and reset_n='1' else '0';
  m_axi_memory_WVALID<=w_pending when state=writing and reset_n='1' else '0';
  m_axi_memory_BREADY<='1' when state=write_response and reset_n='1' else '0';
  m_axi_memory_ARVALID<='1' when state=read_address and reset_n='1' else '0';
  m_axi_memory_RREADY<='1' when state=read_response and reset_n='1' else '0';
  process(clk)
    variable aw_complete, w_complete : boolean;
    variable byte_address : unsigned(32 downto 0);
  begin
    if rising_edge(clk) then
      if reset_n='0' then state<=idle; aw_pending<='0'; w_pending<='0'; error<='0';
      else
        case state is
          when idle =>
            if request_valid='1' then
              byte_address:=resize(base_address,33)+shift_left(resize(request_address,33),2);
              error<='0'; read_data<=(others=>'0');
              if base_address(1 downto 0)/="00" or request_address(31 downto 30)/="00" or byte_address(32)='1' then
                error<='1'; state<=completed;
              else
                address<=std_logic_vector(byte_address(31 downto 0)); write_data<=request_data;
                if request_write='1' then aw_pending<='1'; w_pending<='1'; state<=writing;
                else state<=read_address; end if;
              end if;
            end if;
          when writing =>
            aw_complete:=aw_pending='0' or m_axi_memory_AWREADY='1';
            w_complete:=w_pending='0' or m_axi_memory_WREADY='1';
            if m_axi_memory_AWREADY='1' then aw_pending<='0'; end if;
            if m_axi_memory_WREADY='1' then w_pending<='0'; end if;
            if aw_complete and w_complete then state<=write_response; end if;
          when write_response =>
            if m_axi_memory_BVALID='1' then
              if m_axi_memory_BRESP/="00" then error<='1'; end if;
              state<=completed;
            end if;
          when read_address => if m_axi_memory_ARREADY='1' then state<=read_response; end if;
          when read_response =>
            if m_axi_memory_RVALID='1' then
              if m_axi_memory_RRESP/="00" or m_axi_memory_RLAST='0' then error<='1'; end if;
              read_data<=m_axi_memory_RDATA; state<=completed;
            end if;
          when completed => if response_ready='1' then state<=idle; end if;
        end case;
      end if;
    end if;
  end process;
end architecture;
