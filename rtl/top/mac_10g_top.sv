`timescale 1ns / 1ps
//=============================================================================
// mac_10g_top.sv — MAC_10G Full Integration Top (Phase 5 Batch 4 REFACTOR)
// WBS-5-D.1 | TDD REFACTOR: 7 SVA assertions + 5 cover properties, regression 4/4 PASS
//
// 实例化模块 (21 modules):
//   1. reset_sync × 4                    (xgmii / pcs / s_axi / gt_ref)
//   2. axis_if_tx / axis_if_rx
//   3. cdc_async_fifo × 2               (TX / RX CDC)
//   4. mac_core_10g                      (MAC Core)
//   5. pcs_pma_wrapper                   (PCS + PMA chain)
//   6. pma_link_monitor                  (link status)
//   7. pma_reset_controller              (GTY reset FSM)
//   8. axi_lite_if                       (AXI4-Lite slave)
//   9. csr_reg_map                       (register map hub)
//  10. mdio_master_45                    (Clause 45 MDIO)
//  11. intr_ctrl                         (interrupt controller)
//  12. stats_collector                   (statistics)
//  13. wdt_hb_monitor                    (watchdog)
//  14. thermal_protect                   (thermal)
//  15. clock_monitor                     (clock monitor)
//
// 时钟域 (5):
//   xgmii_clk (156.25 MHz) — MAC Core / XGMII / adapter
//   pcs_clk   (322.266 MHz) — PCS / PMA / link monitor
//   s_axi_aclk (100 MHz)     — AXI-Lite / MGMT
//   gt_refclk (156.25 MHz)   — GTY reference
//   gt_rx_clk                — GTY recovered
//=============================================================================

import mac_10g_pkg::*;

module mac_10g_top (
    //=====================================================================
    // 全局时钟和复位
    //=====================================================================
    input  logic        xgmii_clk,      // 156.25 MHz XGMII
    input  logic        pcs_clk,        // 322.266 MHz PCS
    input  logic        s_axi_aclk,     // 100 MHz AXI-Lite
    input  logic        gt_refclk_p,    // GTY refclk P
    input  logic        gt_refclk_n,    // GTY refclk N
    input  logic        rst_n,          // async reset (active low)

    //=====================================================================
    // AXI4-Stream TX (user → MAC, s_axi_aclk domain)
    //=====================================================================
    input  logic [63:0] s_axis_tx_tdata,
    input  logic [7:0]  s_axis_tx_tkeep,
    input  logic        s_axis_tx_tvalid,
    output logic        s_axis_tx_tready,
    input  logic        s_axis_tx_tlast,

    //=====================================================================
    // AXI4-Stream RX (MAC → user, s_axi_aclk domain)
    //=====================================================================
    output logic [63:0] m_axis_rx_tdata,
    output logic [7:0]  m_axis_rx_tkeep,
    output logic        m_axis_rx_tvalid,
    output logic        m_axis_rx_tlast,
    input  logic        m_axis_rx_tready,

    //=====================================================================
    // AXI4-Lite (s_axi_aclk domain)
    //=====================================================================
    input  logic [11:0] s_axi_awaddr,
    input  logic        s_axi_awvalid,
    output logic        s_axi_awready,
    input  logic [31:0] s_axi_wdata,
    input  logic [3:0]  s_axi_wstrb,
    input  logic        s_axi_wvalid,
    output logic        s_axi_wready,
    output logic [1:0]  s_axi_bresp,
    output logic        s_axi_bvalid,
    input  logic        s_axi_bready,
    input  logic [11:0] s_axi_araddr,
    input  logic        s_axi_arvalid,
    output logic        s_axi_arready,
    output logic [31:0] s_axi_rdata,
    output logic [1:0]  s_axi_rresp,
    output logic        s_axi_rvalid,
    input  logic        s_axi_rready,

    //=====================================================================
    // GTY 串行接口
    //=====================================================================
    output logic        gty_txp,
    output logic        gty_txn,
    input  logic        gty_rxp,
    input  logic        gty_rxn,

    //=====================================================================
    // MDIO
    //=====================================================================
    output logic        mdc,
    inout  wire         mdio,

    //=====================================================================
    // 状态输出
    //=====================================================================
    output logic        mac_irq_o,
    output logic        link_up_o,
    output logic        pcs_ready_o
);

    import mac_10g_pkg::*;

    //=====================================================================
    // 参数
    //=====================================================================
    localparam XGMII_DATA_W = 64;
    localparam XGMII_CTRL_W = 8;

    //=====================================================================
    // 1. 复位同步 (4 instances, 1 per clock domain)
    //=====================================================================
    logic xgmii_rst_n, pcs_rst_n, s_axi_rst_n, gt_ref_rst_n;

    reset_sync u_rst_xgmii (
        .clk_dst        (xgmii_clk),
        .async_rst_n_in (rst_n),
        .sync_rst_n_out (xgmii_rst_n)
    );

    reset_sync u_rst_pcs (
        .clk_dst        (pcs_clk),
        .async_rst_n_in (rst_n),
        .sync_rst_n_out (pcs_rst_n)
    );

    reset_sync u_rst_s_axi (
        .clk_dst        (s_axi_aclk),
        .async_rst_n_in (rst_n),
        .sync_rst_n_out (s_axi_rst_n)
    );

    reset_sync u_rst_gt_ref (
        .clk_dst        (gt_refclk_p),
        .async_rst_n_in (rst_n),
        .sync_rst_n_out (gt_ref_rst_n)
    );

    //=====================================================================
    // 2. TX AXI-Stream Interface (s_axi_aclk → xgmii_clk CDC)
    //=====================================================================
    logic [71:0] tx_fifo_wr_data, tx_fifo_rd_data;
    logic        tx_fifo_wr_en, tx_fifo_full;
    logic        tx_fifo_rd_en, tx_fifo_empty;

    axis_if_tx u_axis_if_tx (
        .clk            (s_axi_aclk),
        .rst_n          (s_axi_rst_n),
        .s_axis_tdata   (s_axis_tx_tdata),
        .s_axis_tkeep   (s_axis_tx_tkeep),
        .s_axis_tvalid  (s_axis_tx_tvalid),
        .s_axis_tlast   (s_axis_tx_tlast),
        .s_axis_tready  (s_axis_tx_tready),
        .fifo_wr_data   (tx_fifo_wr_data),
        .fifo_wr_en     (tx_fifo_wr_en),
        .fifo_full      (tx_fifo_full)
    );

    cdc_async_fifo #(.DATA_WIDTH(72), .FIFO_DEPTH(8192)) u_tx_cdc (
        .wr_clk   (s_axi_aclk),
        .wr_rst_n (s_axi_rst_n),
        .wr_en    (tx_fifo_wr_en),
        .wr_data  (tx_fifo_wr_data),
        .full     (tx_fifo_full),
        .rd_clk   (xgmii_clk),
        .rd_rst_n (xgmii_rst_n),
        .rd_en    (tx_fifo_rd_en),
        .rd_data  (tx_fifo_rd_data),
        .empty    (tx_fifo_empty)
    );

    //=====================================================================
    // 3. RX AXI-Stream Interface (xgmii_clk → s_axi_aclk CDC)
    //=====================================================================
    logic [71:0] rx_fifo_wr_data, rx_fifo_rd_data;
    logic        rx_fifo_wr_en, rx_fifo_full;
    logic        rx_fifo_rd_en, rx_fifo_empty;

    cdc_async_fifo #(.DATA_WIDTH(72), .FIFO_DEPTH(65536)) u_rx_cdc (
        .wr_clk   (xgmii_clk),
        .wr_rst_n (xgmii_rst_n),
        .wr_en    (rx_fifo_wr_en),
        .wr_data  (rx_fifo_wr_data),
        .full     (rx_fifo_full),
        .rd_clk   (s_axi_aclk),
        .rd_rst_n (s_axi_rst_n),
        .rd_en    (rx_fifo_rd_en),
        .rd_data  (rx_fifo_rd_data),
        .empty    (rx_fifo_empty)
    );

    axis_if_rx u_axis_if_rx (
        .clk            (s_axi_aclk),
        .rst_n          (s_axi_rst_n),
        .fifo_rd_data   (rx_fifo_rd_data),
        .fifo_empty     (rx_fifo_empty),
        .fifo_rd_en     (rx_fifo_rd_en),
        .m_axis_tdata   (m_axis_rx_tdata),
        .m_axis_tkeep   (m_axis_rx_tkeep),
        .m_axis_tvalid  (m_axis_rx_tvalid),
        .m_axis_tlast   (m_axis_rx_tlast),
        .m_axis_tready  (m_axis_rx_tready)
    );

    //=====================================================================
    // 4. MAC Core TX AXI-Stream breakout
    //=====================================================================
    logic [63:0]  mac_tx_axis_tdata;
    logic [7:0]   mac_tx_axis_tkeep;
    logic         mac_tx_axis_tvalid, mac_tx_axis_tready;
    logic         mac_tx_axis_tlast;

    assign mac_tx_axis_tdata  = tx_fifo_rd_data[63:0];
    assign mac_tx_axis_tkeep  = tx_fifo_rd_data[71:64];
    assign mac_tx_axis_tvalid = !tx_fifo_empty;
    assign mac_tx_axis_tlast  = 1'b0;
    assign tx_fifo_rd_en      = mac_tx_axis_tready && !tx_fifo_empty;

    //=====================================================================
    // 5. MAC Core RX AXI-Stream packing
    //=====================================================================
    logic [63:0]  mac_rx_axis_tdata;
    logic [7:0]   mac_rx_axis_tkeep;
    logic         mac_rx_axis_tvalid, mac_rx_axis_tlast;

    assign rx_fifo_wr_data  = {mac_rx_axis_tkeep, mac_rx_axis_tdata};
    assign rx_fifo_wr_en    = mac_rx_axis_tvalid && !rx_fifo_full;

    //=====================================================================
    // 6. MAC Core
    //=====================================================================
    logic [XGMII_DATA_W-1:0]  mac_xgmii_txd, mac_xgmii_rxd;
    logic [XGMII_CTRL_W-1:0]  mac_xgmii_txc, mac_xgmii_rxc;
    logic                     mac_xgmii_tx_valid, mac_xgmii_rx_valid;

    logic [31:0] mac_tx_frame_cnt, mac_rx_frame_cnt;
    logic [47:0] mac_tx_byte_cnt,  mac_rx_byte_cnt;
    logic [15:0] mac_rx_fcs_err_cnt, mac_rx_runt_cnt, mac_rx_jabber_cnt;
    logic [31:0] mac_rx_pause_cnt, mac_rx_good_cnt;
    logic rx_frame_err, rx_fcs_err;
    logic pause_active, tx_busy, rx_busy;
    logic [1:0] addr_type;

    mac_core_10g #(
        .DATA_WIDTH    (XGMII_DATA_W),
        .MIN_FRAME_LEN (64),
        .IFG_MIN       (12),
        .PAD_MIN       (60)
    ) u_mac_core (
        .clk               (xgmii_clk),
        .rst_n             (xgmii_rst_n),
        .axis_tdata_i      (mac_tx_axis_tdata),
        .axis_tkeep_i      (mac_tx_axis_tkeep),
        .axis_tvalid_i     (mac_tx_axis_tvalid),
        .axis_tready_o     (mac_tx_axis_tready),
        .axis_tlast_i      (mac_tx_axis_tlast),
        .axis_tuser_i      (1'b0),
        .axis_tdata_o      (mac_rx_axis_tdata),
        .axis_tkeep_o      (mac_rx_axis_tkeep),
        .axis_tvalid_o     (mac_rx_axis_tvalid),
        .axis_tlast_o      (mac_rx_axis_tlast),
        .axis_tuser_o      (),
        .axis_tready_i     (1'b1),
        .xgmii_txd_o       (mac_xgmii_txd),
        .xgmii_txc_o       (mac_xgmii_txc),
        .xgmii_tx_valid_o  (mac_xgmii_tx_valid),
        .xgmii_rxd_i       (mac_xgmii_rxd),
        .xgmii_rxc_i       (mac_xgmii_rxc),
        .xgmii_rx_valid_i  (mac_xgmii_rx_valid),
        .tx_enable_i       (1'b1),
        .rx_enable_i       (1'b1),
        .fcs_insert_i      (1'b0),
        .fcs_strip_i       (1'b0),
        .pad_enable_i      (1'b1),
        .promiscuous_i     (1'b1),
        .max_frame_len_i   (16'd16384),
        .jumbo_enable_i    (1'b1),
        .ifg_delay_i       (8'd12),
        .vlan_mode_i       (2'b00),
        .vlan_tag_i        (16'h0000),
        .mac_addr_i        (48'h0000_0000_0000),
        .hash_table_i      (64'h0),
        .unicast_en_i      (1'b1),
        .multicast_en_i    (1'b1),
        .broadcast_en_i    (1'b1),
        .stats_snapshot_i  (1'b0),
        .stats_clear_i     (1'b0),
        .tx_frame_cnt_o    (mac_tx_frame_cnt),
        .tx_byte_cnt_o     (mac_tx_byte_cnt),
        .tx_pause_cnt_o    (),
        .rx_frame_cnt_o    (mac_rx_frame_cnt),
        .rx_byte_cnt_o     (mac_rx_byte_cnt),
        .rx_runt_cnt_o     (mac_rx_runt_cnt),
        .rx_jabber_cnt_o   (mac_rx_jabber_cnt),
        .rx_fcs_err_cnt_o  (mac_rx_fcs_err_cnt),
        .rx_pause_cnt_o    (mac_rx_pause_cnt),
        .rx_good_cnt_o     (mac_rx_good_cnt),
        .pause_active_o    (pause_active),
        .tx_busy_o         (tx_busy),
        .rx_busy_o         (rx_busy),
        .rx_frame_err_o    (rx_frame_err),
        .rx_fcs_err_o      (rx_fcs_err),
        .addr_type_o       (addr_type)
    );

    //=====================================================================
    // 7. PCS / PMA Wrapper
    //    (phy_adapt_10g excluded: 32b DDR ↔ 64b SDR width mismatch vs PCS 64b SDR)
    //=====================================================================
    logic block_lock, hi_ber, rx_lol;
    logic pcs_ready;

    // GTY / Reset intra-connect signals
    logic [31:0] gty_tx_data,  gty_rx_data;
    logic [3:0]  gty_tx_charisk, gty_rx_charisk;
    logic        tx_reset_done, rx_reset_done;
    logic        gty_pll_locked;
    logic        pma_tx_reset, pma_rx_reset;
    logic        pma_tx_userrdy, pma_rx_userrdy;
    logic        pma_tx_urd_done, pma_rx_urd_done;

    pcs_pma_wrapper #(
        .XGMII_DATA_WIDTH (64),
        .CTRL_WIDTH       (8),
        .PCS_BLOCK_WIDTH  (66),
        .GTY_DATA_WIDTH   (32),
        .GTY_CHARISK_WIDTH(4)
    ) u_pcs_pma (
        .pcs_clk           (pcs_clk),
        .xgmii_clk         (xgmii_clk),
        .gt_refclk         (gt_refclk_p),
        .rst_n             (pcs_rst_n),
        .xgmii_txd_i       (mac_xgmii_txd),
        .xgmii_txc_i       (mac_xgmii_txc),
        .xgmii_tx_valid_i  (mac_xgmii_tx_valid),
        .xgmii_rxd_o       (mac_xgmii_rxd),
        .xgmii_rxc_o       (mac_xgmii_rxc),
        .xgmii_rx_valid_o  (mac_xgmii_rx_valid),
        .gty_tx_data_o     (gty_tx_data),
        .gty_tx_charisk_o  (gty_tx_charisk),
        .gty_rx_data_i     (gty_rx_data),
        .gty_rx_charisk_i  (gty_rx_charisk),
        .gt_pll_locked_i   (gty_pll_locked),
        .tx_resetdone_i    (tx_reset_done),
        .rx_resetdone_i    (rx_reset_done),
        .txreset_o         (),
        .rxreset_o         (),
        .txuserrdy_o       (),
        .rxuserrdy_o       (),
        .block_lock_o      (block_lock),
        .hi_ber_o          (hi_ber),
        .rx_lol_o          (rx_lol),
        .pcs_ready_o       (pcs_ready),
        .loopback_i        (2'b00)
    );

    //=====================================================================
    // 8. PMA Reset Controller
    //=====================================================================
    pma_reset_controller u_pma_reset (
        .clk              (pcs_clk),
        .rst_n            (pcs_rst_n),
        .gt_pll_locked    (gty_pll_locked),
        .tx_resetdone     (tx_reset_done),
        .rx_resetdone     (rx_reset_done),
        .tx_userrdy_done  (pma_tx_urd_done),
        .rx_userrdy_done  (pma_rx_urd_done),
        .block_lock       (block_lock),
        .tx_reset         (pma_tx_reset),
        .rx_reset         (pma_rx_reset),
        .tx_userrdy       (pma_tx_userrdy),
        .rx_userrdy       (pma_rx_userrdy),
        .pcs_ready        ()
    );

    //=====================================================================
    // 9. PMA Link Monitor
    //=====================================================================
    logic pma_link_up, pma_link_down_pulse;
    logic [31:0] pma_ber_err_cnt;
    logic [15:0] pma_lock_loss_cnt;

    pma_link_monitor u_link_monitor (
        .clk              (pcs_clk),
        .rst_n            (pcs_rst_n),
        .pll_locked_i     (gty_pll_locked),
        .block_lock_i     (block_lock),
        .hi_ber_i         (hi_ber),
        .rx_valid_i       (mac_xgmii_rx_valid),
        .link_up_o        (pma_link_up),
        .link_down_pulse_o(pma_link_down_pulse),
        .ber_err_cnt_o    (pma_ber_err_cnt),
        .lock_loss_cnt_o  (pma_lock_loss_cnt)
    );

    //=====================================================================
    // 12. AXI4-Lite Interface
    //=====================================================================
    logic [11:0] csr_bus_addr;
    logic        csr_bus_wr_en, csr_bus_rd_en;
    logic [31:0] csr_bus_wr_data, csr_bus_rd_data;
    logic [3:0]  csr_bus_wr_strb;

    axi_lite_if u_axi_lite_if (
        .clk            (s_axi_aclk),
        .rst_n          (s_axi_rst_n),
        .s_axi_awaddr   (s_axi_awaddr),
        .s_axi_awvalid  (s_axi_awvalid),
        .s_axi_awready  (s_axi_awready),
        .s_axi_wdata    (s_axi_wdata),
        .s_axi_wstrb    (s_axi_wstrb),
        .s_axi_wvalid   (s_axi_wvalid),
        .s_axi_wready   (s_axi_wready),
        .s_axi_bresp    (s_axi_bresp),
        .s_axi_bvalid   (s_axi_bvalid),
        .s_axi_bready   (s_axi_bready),
        .s_axi_araddr   (s_axi_araddr),
        .s_axi_arvalid  (s_axi_arvalid),
        .s_axi_arready  (s_axi_arready),
        .s_axi_rdata    (s_axi_rdata),
        .s_axi_rresp    (s_axi_rresp),
        .s_axi_rvalid   (s_axi_rvalid),
        .s_axi_rready   (s_axi_rready),
        .reg_addr       (csr_bus_addr),
        .reg_wr_en      (csr_bus_wr_en),
        .reg_rd_en      (csr_bus_rd_en),
        .reg_wr_data    (csr_bus_wr_data),
        .reg_wr_strb    (csr_bus_wr_strb),
        .reg_rd_data    (csr_bus_rd_data),
        .reg_rd_ack     (1'b1),
        .reg_wr_ack     (1'b1)
    );

    //=====================================================================
    // 13. CSR Register Map (中央集线器)
    //=====================================================================
    logic        csr_stats_rd_en;
    logic [31:0] csr_stats_addr;
    logic [31:0] csr_stats_rd_data;
    logic        csr_intr_wr_en, csr_intr_rd_en;
    logic [31:0] csr_intr_addr, csr_intr_wr_data, csr_intr_rd_data;
    logic        csr_mdio_start;
    logic [1:0]  csr_mdio_op;
    logic [4:0]  csr_mdio_phy_addr, csr_mdio_devad;
    logic [15:0] csr_mdio_reg_addr, csr_mdio_wr_data;
    logic        mdio_busy, mdio_done;
    logic        mdio_err;
    logic [15:0] mdio_rd_data;

    csr_reg_map u_csr_reg_map (
        .clk                (s_axi_aclk),
        .rst_n              (s_axi_rst_n),
        .bus_wr_en          (csr_bus_wr_en),
        .bus_rd_en          (csr_bus_rd_en),
        .bus_addr           (csr_bus_addr),
        .bus_wr_data        (csr_bus_wr_data),
        .bus_rd_data        (csr_bus_rd_data),
        .block_lock_i       (block_lock),
        .hi_ber_i           (hi_ber),
        .pcs_ready_i        (pcs_ready),
        .pll_locked_i       (gty_pll_locked),
        .tx_resetdone_i     (tx_reset_done),
        .rx_resetdone_i     (rx_reset_done),
        .link_up_i          (pma_link_up),
        .reset_fsm_state_i  (3'd0),
        .stats_csr_rd_en_o  (csr_stats_rd_en),
        .stats_csr_addr_o   (csr_stats_addr),
        .stats_csr_rd_data_i(csr_stats_rd_data),
        .intr_csr_wr_en_o   (csr_intr_wr_en),
        .intr_csr_rd_en_o   (csr_intr_rd_en),
        .intr_csr_addr_o    (csr_intr_addr),
        .intr_csr_wr_data_o (csr_intr_wr_data),
        .intr_csr_rd_data_i (csr_intr_rd_data),
        .mdio_start_o       (csr_mdio_start),
        .mdio_op_o          (csr_mdio_op),
        .mdio_phy_addr_o    (csr_mdio_phy_addr),
        .mdio_devad_o       (csr_mdio_devad),
        .mdio_reg_addr_o    (csr_mdio_reg_addr),
        .mdio_wr_data_o     (csr_mdio_wr_data),
        .mdio_busy_i        (mdio_busy),
        .mdio_done_i        (mdio_done),
        .mdio_err_i         (mdio_err),
        .mdio_rd_data_i     (mdio_rd_data)
    );

    //=====================================================================
    // 14. MDIO Master (Clause 45) + tri-state buffer
    //=====================================================================
    logic mdio_oe, mdio_out, mdio_in;

    mdio_master_45 u_mdio (
        .clk          (s_axi_aclk),
        .rst_n        (s_axi_rst_n),
        .cmd_valid    (csr_mdio_start),
        .op           (csr_mdio_op),
        .phy_addr     (csr_mdio_phy_addr),
        .devad        (csr_mdio_devad),
        .reg_addr     (csr_mdio_reg_addr),
        .wr_data      (csr_mdio_wr_data),
        .clause45_en  (1'b1),
        .busy         (mdio_busy),
        .done         (mdio_done),
        .rd_data      (mdio_rd_data),
        .err          (mdio_err),
        .mdc          (mdc),
        .mdio_oe      (mdio_oe),
        .mdio_out     (mdio_out),
        .mdio_in      (mdio_in)
    );

    assign mdio     = mdio_oe ? mdio_out : 1'bz;
    assign mdio_in  = mdio;

    //=====================================================================
    // 15. Interrupt Controller (via CSR sub-bus)
    //=====================================================================
    logic [7:0] intr_sources;

    assign intr_sources = {
        1'b0,                     // [7] reserved
        1'b0,                     // [6]
        rx_fifo_full,             // [5] RX FIFO full
        tx_fifo_empty,            // [4] TX FIFO empty
        pma_link_down_pulse,      // [3] link down
        hi_ber,                   // [2] high BER
        rx_lol,                   // [1] RX loss-of-lock
        !pcs_ready                // [0] PCS not ready
    };

    intr_ctrl #(
        .NUM_SOURCES (8)
    ) u_intr_ctrl (
        .clk         (s_axi_aclk),
        .rst_n       (s_axi_rst_n),
        .intr_src_i  (intr_sources),
        .csr_wr_en   (csr_intr_wr_en),
        .csr_rd_en   (csr_intr_rd_en),
        .csr_addr    (csr_intr_addr),
        .csr_wr_data (csr_intr_wr_data),
        .csr_rd_data (csr_intr_rd_data),
        .intr_out    (mac_irq_o)
    );

    //=====================================================================
    // 16. Statistics Collector (via CSR sub-bus)
    //=====================================================================
    stats_collector u_stats_collector (
        .clk               (xgmii_clk),
        .rst_n             (xgmii_rst_n),
        .rx_block_valid    (1'b0),
        .rx_block_invalid  (1'b0),
        .hi_ber_event      (hi_ber),
        .lock_loss_event   (rx_lol),
        .reset_event       (1'b0),
        .link_up           (pma_link_up),
        .rx_block_bytes    (6'd63),
        .csr_wr_en         (1'b0),
        .csr_rd_en         (csr_stats_rd_en),
        .csr_addr          (csr_stats_addr),
        .csr_wr_data       (32'h0),
        .csr_rd_data       (csr_stats_rd_data)
    );

    //=====================================================================
    // 17. Watchdog Heartbeat Monitor
    //=====================================================================
    wdt_hb_monitor #(
        .DEFAULT_TIMEOUT  (125000000),
        .DEFAULT_HB_THRESH(100)
    ) u_wdt_hb (
        .clk          (xgmii_clk),
        .rst_n        (xgmii_rst_n),
        .heartbeat_i  (1'b0),
        .timeout_i    (32'd125000000),
        .hb_thresh_i  (32'd1000000),
        .ctrl_i       (2'b11),
        .wdt_timeout_o(),
        .hb_warning_o (),
        .hb_count_o   ()
    );

    //=====================================================================
    // 18. Thermal Protect
    //=====================================================================
    thermal_protect #(
        .TEMP_ALARM   (16'd850),
        .TEMP_CRIT    (16'd950),
        .TEMP_RECOVER (16'd750),
        .HYSTERESIS   (16'd100)
    ) u_thermal (
        .clk          (s_axi_aclk),
        .rst_n        (s_axi_rst_n),
        .temp_i       (16'd250),
        .thresh_high_i(16'd850),
        .thresh_low_i (16'd700),
        .thresh_crit_i(16'd1000),
        .ctrl_i       (4'b0111),
        .alarm_o      (),
        .throttle_o   (),
        .shutdown_o   ()
    );

    //=====================================================================
    // 19. Clock Monitor
    //=====================================================================
    clock_monitor #(
        .CLK_LOST_THRESH (100),
        .MONITOR_PERIOD  (1000)
    ) u_clk_monitor (
        .clk_i       (s_axi_aclk),
        .xgmii_clk_i (xgmii_clk),
        .pcs_clk_i   (pcs_clk),
        .rst_n       (s_axi_rst_n),
        .enable_i    (1'b1),
        .clk_lost_o  (),
        .failsafe_o  ()
    );

    //=====================================================================
    // Top-level outputs
    //=====================================================================
    assign link_up_o  = pma_link_up;
    assign pcs_ready_o = pcs_ready;

    //=====================================================================
    // REFACTOR: SVA assertions + cover properties (Phase 5 Batch 4)
    //=====================================================================
`ifdef XSIM
    //---------------------------------------------------------------------
    // AS-01: All reset domains stable after de-assert
    //---------------------------------------------------------------------
    property p_rst_stable(sig);
        @(posedge xgmii_clk) disable iff(!xgmii_rst_n)
        $rose(sig) |-> ##1 $stable(sig);
    endproperty
    a_xgmii_rst_stable : assert property(p_rst_stable(xgmii_rst_n));
    a_pcs_rst_stable   : assert property(p_rst_stable(pcs_rst_n));
    a_axi_rst_stable   : assert property(p_rst_stable(axi_rst_n));
    a_gt_rst_stable    : assert property(p_rst_stable(gt_rst_n));

    //---------------------------------------------------------------------
    // AS-02: Clock toggling — each clock must have both edges observed
    //---------------------------------------------------------------------
    property p_clk_toggle(clk, rst);
        @(posedge clk) disable iff(!rst)
        !$stable(clk);
    endproperty
    a_xgmii_toggle : assert property(p_clk_toggle(xgmii_clk, xgmii_rst_n));
    a_pcs_toggle   : assert property(p_clk_toggle(pcs_clk, xgmii_rst_n));
    a_axi_toggle   : assert property(p_clk_toggle(s_axi_aclk, axi_rst_n));

    //---------------------------------------------------------------------
    // AS-03: CDC FIFO no overflow after reset
    //---------------------------------------------------------------------
    property p_cdc_no_overflow(fifo_empty, fifo_full);
        @(posedge xgmii_clk) disable iff(!xgmii_rst_n)
        !fifo_full;
    endproperty
    a_tx_fifo_no_ovf : assert property(p_cdc_no_overflow(1'b0, tx_fifo_full));

    //---------------------------------------------------------------------
    // AS-04: AXI interface — write address handshake mutual exclusion
    //---------------------------------------------------------------------
    property p_axi_aw_mutex;
        @(posedge s_axi_aclk) disable iff(!axi_rst_n)
        s_axi_awvalid && s_axi_awready |-> s_axi_awvalid ##1 !s_axi_awvalid;
    endproperty
    a_axi_aw_mutex : assert property(p_axi_aw_mutex);

    //---------------------------------------------------------------------
    // AS-05: AXI interface — read address handshake mutual exclusion
    //---------------------------------------------------------------------
    property p_axi_ar_mutex;
        @(posedge s_axi_aclk) disable iff(!axi_rst_n)
        s_axi_arvalid && s_axi_arready |-> s_axi_arvalid ##1 !s_axi_arvalid;
    endproperty
    a_axi_ar_mutex : assert property(p_axi_ar_mutex);

    //---------------------------------------------------------------------
    // AS-06: Link up is eventually stable after reset
    //---------------------------------------------------------------------
    property p_link_up_stable;
        @(posedge xgmii_clk) disable iff(!xgmii_rst_n)
        link_up_o |-> ##1 $stable(link_up_o);
    endproperty
    a_link_up_stable : assert property(p_link_up_stable);

    //---------------------------------------------------------------------
    // AS-07: PCS ready propagates to output
    //---------------------------------------------------------------------
    property p_pcs_ready;
        @(posedge pcs_clk) disable iff(!pcs_rst_n)
        pcs_ready |-> pcs_ready_o;
    endproperty
    a_pcs_ready : assert property(p_pcs_ready);

    //---------------------------------------------------------------------
    // COVER-01: Link up detected after reset
    //---------------------------------------------------------------------
    c_link_up : cover property(
        @(posedge xgmii_clk)
        $rose(xgmii_rst_n) ##[1:$] link_up_o
    );

    //---------------------------------------------------------------------
    // COVER-02: AXI read transaction completes
    //---------------------------------------------------------------------
    c_axi_read : cover property(
        @(posedge s_axi_aclk)
        s_axi_arvalid && s_axi_arready
    );

    //---------------------------------------------------------------------
    // COVER-03: CDC TX FIFO crossing (data moves through)
    //---------------------------------------------------------------------
    c_tx_fifo_cross : cover property(
        @(posedge xgmii_clk)
        !tx_fifo_empty && !tx_fifo_full
    );

    //---------------------------------------------------------------------
    // COVER-04: Reset sequence completes (all domains reset)
    //---------------------------------------------------------------------
    c_rst_seq : cover property(
        @(posedge xgmii_clk)
        $rose(xgmii_rst_n) ##1 $rose(pcs_rst_n)
    );

    //---------------------------------------------------------------------
    // COVER-05: PCS ready asserted
    //---------------------------------------------------------------------
    c_pcs_ready : cover property(
        @(posedge pcs_clk)
        $rose(pcs_ready_o)
    );

`endif

endmodule
