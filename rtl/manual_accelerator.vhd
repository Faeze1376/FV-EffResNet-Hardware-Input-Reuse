library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.numeric_contract.all;
use work.network_program.all;

-- Full accelerator boundary: handwritten scheduling, A16/W4 MAC, storage,
-- AXI4 DDR transactions and AXI-Lite registers. Only FP primitives are IP.
entity manual_accelerator is
  generic (LANES : positive := 2; ENABLE_REUSE : boolean := true;
    CACHE_CODES : positive := INPUT_CODES;
    WEIGHT_FILE : string := "data/mmcbnu/weights_packed.mem");
  port (ap_clk, ap_rst_n : in std_logic;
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
    m_axi_memory_RREADY : out std_logic;
    s_axi_control_AWADDR : in std_logic_vector(5 downto 0);
    s_axi_control_AWVALID : in std_logic; s_axi_control_AWREADY : out std_logic;
    s_axi_control_WDATA : in word_t; s_axi_control_WSTRB : in std_logic_vector(3 downto 0);
    s_axi_control_WVALID : in std_logic; s_axi_control_WREADY : out std_logic;
    s_axi_control_BRESP : out std_logic_vector(1 downto 0);
    s_axi_control_BVALID : out std_logic; s_axi_control_BREADY : in std_logic;
    s_axi_control_ARADDR : in std_logic_vector(5 downto 0);
    s_axi_control_ARVALID : in std_logic; s_axi_control_ARREADY : out std_logic;
    s_axi_control_RDATA : out word_t; s_axi_control_RRESP : out std_logic_vector(1 downto 0);
    s_axi_control_RVALID : out std_logic; s_axi_control_RREADY : in std_logic);
end entity;

architecture rtl of manual_accelerator is
  signal start, busy, done, failed, operator_done : std_logic;
  signal pc : unsigned(6 downto 0);
  signal cycles, fresh_codes, reused_codes : unsigned(63 downto 0);
  signal predicted_class : unsigned(9 downto 0);
  signal base_address : std_logic_vector(63 downto 0);
  signal request_valid, request_ready, request_write, response_valid,
    response_ready, response_error, effective_error : std_logic;
  signal request_address : unsigned(31 downto 0);
  signal request_data, response_data : word_t;
begin
  control : entity work.control_registers port map(
    clk_i=>ap_clk,rst_n_i=>ap_rst_n,
    s_axi_awaddr=>s_axi_control_AWADDR,s_axi_awvalid=>s_axi_control_AWVALID,s_axi_awready=>s_axi_control_AWREADY,
    s_axi_wdata=>s_axi_control_WDATA,s_axi_wstrb=>s_axi_control_WSTRB,
    s_axi_wvalid=>s_axi_control_WVALID,s_axi_wready=>s_axi_control_WREADY,
    s_axi_bresp=>s_axi_control_BRESP,s_axi_bvalid=>s_axi_control_BVALID,s_axi_bready=>s_axi_control_BREADY,
    s_axi_araddr=>s_axi_control_ARADDR,s_axi_arvalid=>s_axi_control_ARVALID,s_axi_arready=>s_axi_control_ARREADY,
    s_axi_rdata=>s_axi_control_RDATA,s_axi_rresp=>s_axi_control_RRESP,
    s_axi_rvalid=>s_axi_control_RVALID,s_axi_rready=>s_axi_control_RREADY,
    busy_i=>busy,done_i=>done,pc_i=>pc,cycle_count_i=>cycles,
    failed_i=>failed,predicted_class_i=>predicted_class,
    start_o=>start,memory_address_o=>base_address);
  engine : entity work.manual_network generic map(LANES,ENABLE_REUSE,CACHE_CODES,WEIGHT_FILE)
    port map(ap_clk,ap_rst_n,start,busy,done,failed,pc,cycles,operator_done,
      fresh_codes,reused_codes,predicted_class,request_valid,request_ready,
      request_write,request_address,request_data,response_valid,response_ready,response_data,effective_error);
  effective_error<=response_error when unsigned(base_address(63 downto 32))=0 else '1';
  memory : entity work.axi_word_bridge port map(
    clk=>ap_clk,reset_n=>ap_rst_n,base_address=>unsigned(base_address(31 downto 0)),
    request_valid=>request_valid,request_ready=>request_ready,request_write=>request_write,
    request_address=>request_address,request_data=>request_data,
    response_valid=>response_valid,response_ready=>response_ready,
    response_data=>response_data,response_error=>response_error,
    m_axi_memory_AWADDR=>m_axi_memory_AWADDR,m_axi_memory_AWLEN=>m_axi_memory_AWLEN,
    m_axi_memory_AWSIZE=>m_axi_memory_AWSIZE,m_axi_memory_AWBURST=>m_axi_memory_AWBURST,
    m_axi_memory_AWVALID=>m_axi_memory_AWVALID,m_axi_memory_AWREADY=>m_axi_memory_AWREADY,
    m_axi_memory_WDATA=>m_axi_memory_WDATA,m_axi_memory_WSTRB=>m_axi_memory_WSTRB,
    m_axi_memory_WLAST=>m_axi_memory_WLAST,m_axi_memory_WVALID=>m_axi_memory_WVALID,
    m_axi_memory_WREADY=>m_axi_memory_WREADY,m_axi_memory_BRESP=>m_axi_memory_BRESP,
    m_axi_memory_BVALID=>m_axi_memory_BVALID,m_axi_memory_BREADY=>m_axi_memory_BREADY,
    m_axi_memory_ARADDR=>m_axi_memory_ARADDR,m_axi_memory_ARLEN=>m_axi_memory_ARLEN,
    m_axi_memory_ARSIZE=>m_axi_memory_ARSIZE,m_axi_memory_ARBURST=>m_axi_memory_ARBURST,
    m_axi_memory_ARVALID=>m_axi_memory_ARVALID,m_axi_memory_ARREADY=>m_axi_memory_ARREADY,
    m_axi_memory_RDATA=>m_axi_memory_RDATA,m_axi_memory_RRESP=>m_axi_memory_RRESP,
    m_axi_memory_RLAST=>m_axi_memory_RLAST,m_axi_memory_RVALID=>m_axi_memory_RVALID,
    m_axi_memory_RREADY=>m_axi_memory_RREADY);
end architecture;
