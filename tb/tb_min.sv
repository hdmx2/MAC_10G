//=============================================================================
// tb_min — minimal smoke test for mac_10g_top
//=============================================================================
`timescale 1ns / 1ps

module tb_min;
    localparam CLK_XGMII = 6400;  // ps

    logic xgmii_clk, pcs_clk, s_axi_aclk, gt_refclk_p, gt_refclk_n, rst_n;
    logic [63:0] s_axis_tx_tdata;
    logic [7:0]  s_axis_tx_tkeep;
    logic        s_axis_tx_tvalid, s_axis_tx_tready, s_axis_tx_tlast;
    logic [63:0] m_axis_rx_tdata;
    logic [7:0]  m_axis_rx_tkeep;
    logic        m_axis_rx_tvalid, m_axis_rx_tlast, m_axis_rx_tready;
    logic        m_axis_rx_tuser;   // P1-05: 通配实例 (.*) 需要同名信号
    logic [11:0] s_axi_awaddr, s_axi_araddr;
    logic        s_axi_awvalid, s_axi_awready;
    logic        s_axi_wvalid, s_axi_wready;
    logic        s_axi_bvalid, s_axi_bready;
    logic [31:0] s_axi_wdata, s_axi_rdata;
    logic [3:0]  s_axi_wstrb;
    logic [1:0]  s_axi_bresp, s_axi_rresp;
    logic        s_axi_arvalid, s_axi_arready, s_axi_rvalid, s_axi_rready;
    logic gty_txp, gty_txn, gty_rxp, gty_rxn, mdc, mac_irq_o, link_up_o, pcs_ready_o;
    wire   mdio;
    pullup(mdio);

    mac_10g_top u_dut (.*);

    initial begin
        xgmii_clk=0; pcs_clk=0; s_axi_aclk=0; gt_refclk_p=0;
        s_axis_tx_tdata=0; s_axis_tx_tkeep=0; s_axis_tx_tvalid=0; s_axis_tx_tlast=0;
        m_axis_rx_tready=0;
        s_axi_awaddr=0; s_axi_awvalid=0; s_axi_wdata=0; s_axi_wstrb=0; s_axi_wvalid=0; s_axi_bready=0;
        s_axi_araddr=0; s_axi_arvalid=0; s_axi_rready=0;
        gty_rxp=0; gty_rxn=0;
        rst_n=0;
    end
    always #(CLK_XGMII/2)   xgmii_clk   = ~xgmii_clk;
    always #1551            pcs_clk     = ~pcs_clk;
    always #5000            s_axi_aclk  = ~s_axi_aclk;
    always #(CLK_XGMII/2)   gt_refclk_p = ~gt_refclk_p;
    assign gt_refclk_n = ~gt_refclk_p;

    initial begin
        $display("T=0: reset asserted");
        repeat(20) @(posedge xgmii_clk);
        rst_n = 1;
        $display("T=%0d: reset de-asserted", $time);
        repeat(200) @(posedge xgmii_clk);
        $display("T=%0d: smoke test complete", $time);
        $display("PASS: simulation ran without hang");
        $finish;
    end

    initial begin
        #50000000; // 50us timeout
        $display("FAIL: timeout");
        $finish;
    end
endmodule
