library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;
use work.numeric_contract.all;

entity tb_axi_word_bridge is end entity;
architecture test of tb_axi_word_bridge is
  signal clk : std_logic := '0';
  signal reset_n, request_valid, request_ready, request_write,
    response_valid, response_ready, response_error : std_logic := '0';
  signal base_address : unsigned(31 downto 0) := x"20000000";
  signal request_address : unsigned(31 downto 0) := (others=>'0');
  signal request_data, response_data, awaddr, araddr, wdata, rdata : word_t := (others=>'0');
  signal awlen, arlen : std_logic_vector(7 downto 0);
  signal awsize, arsize : std_logic_vector(2 downto 0);
  signal awburst, arburst, bresp, rresp : std_logic_vector(1 downto 0) := "00";
  signal wstrb : std_logic_vector(3 downto 0);
  signal awvalid, awready, wlast, wvalid, wready, bvalid, bready,
    arvalid, arready, rlast, rvalid, rready : std_logic := '0';
begin
  clk<=not clk after 5 ns;
  dut : entity work.axi_word_bridge port map(clk,reset_n,base_address,
    request_valid,request_ready,request_write,request_address,request_data,
    response_valid,response_ready,response_data,response_error,
    awaddr,awlen,awsize,awburst,awvalid,awready,wdata,wstrb,wlast,wvalid,wready,
    bresp,bvalid,bready,araddr,arlen,arsize,arburst,arvalid,arready,rdata,rresp,rlast,rvalid,rready);
  process
    variable expected_address, expected_data : word_t;
    variable expected_error : std_logic;
  begin
    wait until falling_edge(clk); reset_n<='1';
    for t in 0 to 127 loop
      expected_address:=std_logic_vector(base_address+to_unsigned(4*(t+1),32));
      expected_data:=std_logic_vector(to_unsigned(1000+t,32));
      expected_error:='0';
      if t=28 or t=29 or t=31 then expected_error:='1'; end if;
      request_address<=to_unsigned(t+1,32); request_data<=expected_data;
      if t mod 2=0 then request_write<='1'; else request_write<='0'; end if;
      request_valid<='1'; response_ready<='0';
      loop wait until rising_edge(clk); exit when request_ready='1'; end loop;
      wait until falling_edge(clk); request_valid<='0';
      if t mod 2=0 then
        assert awvalid='1' and wvalid='1' and awaddr=expected_address
          and awlen=x"00" and awsize="010" and awburst="01"
          and wdata=expected_data and wstrb="1111" and wlast='1' severity failure;
        -- Exercise both independent channel orders, not just simultaneous AW/W.
        if t mod 4=0 then wready<='1'; else awready<='1'; end if;
        wait until rising_edge(clk); wait until falling_edge(clk);
        awready<='0'; wready<='0';
        for i in 0 to 2 loop
          wait until rising_edge(clk);
          if t mod 4=0 then assert awvalid='1' and awaddr=expected_address severity failure;
          else assert wvalid='1' and wdata=expected_data severity failure; end if;
        end loop;
        wait until falling_edge(clk);
        if t mod 4=0 then awready<='1'; else wready<='1'; end if;
        wait until rising_edge(clk); wait until falling_edge(clk);
        awready<='0'; wready<='0'; bvalid<='1';
        if t=28 then bresp<="10"; else bresp<="00"; end if;
        loop wait until rising_edge(clk); exit when bready='1'; end loop;
        wait until falling_edge(clk); bvalid<='0';
      else
        for i in 0 to 2 loop
          wait until rising_edge(clk);
          assert arvalid='1' and araddr=expected_address and arlen=x"00"
            and arsize="010" and arburst="01" severity failure;
        end loop;
        wait until falling_edge(clk); arready<='1';
        wait until rising_edge(clk); wait until falling_edge(clk); arready<='0';
        rdata<=expected_data; rvalid<='1'; rlast<='1'; rresp<="00";
        if t=29 then rresp<="10"; end if;
        if t=31 then rlast<='0'; end if;
        loop wait until rising_edge(clk); exit when rready='1'; end loop;
        wait until falling_edge(clk); rvalid<='0';
      end if;
      for i in 0 to 2 loop
        wait until rising_edge(clk);
        assert response_valid='1' and response_error=expected_error severity failure;
        if t mod 2=1 then assert response_data=expected_data severity failure; end if;
      end loop;
      wait until falling_edge(clk); response_ready<='1';
      wait until rising_edge(clk); wait until falling_edge(clk);
    end loop;
    -- Unaligned and overflowing base addresses are rejected before AXI traffic.
    for t in 0 to 1 loop
      if t=0 then base_address<=x"20000001"; request_address<=to_unsigned(0,32);
      else base_address<=x"FFFFFFFC"; request_address<=to_unsigned(1,32); end if;
      request_valid<='1'; response_ready<='0';
      loop wait until rising_edge(clk); exit when request_ready='1'; end loop;
      wait until falling_edge(clk); request_valid<='0';
      assert response_valid='1' and response_error='1' and awvalid='0' and arvalid='0' severity failure;
      response_ready<='1'; wait until rising_edge(clk); wait until falling_edge(clk);
    end loop;
    report "MANUAL_AXI_BRIDGE_PASS transactions=128 independent_aw_w_stalls_errors_address_checks";
    stop; wait;
  end process;
  process begin wait for 1 ms; assert false report "AXI bridge watchdog" severity failure; end process;
end architecture;
