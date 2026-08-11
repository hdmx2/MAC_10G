// pcs_pma_wrapper.sv — WBS-5-B.1 PCS/PMA 顶层集成封装
// RED phase: stub instantiation — all 11 submodules + GTY, compile-only

`timescale 1ns / 1ps

module pcs_pma_wrapper #(
    parameter XGMII_DATA_WIDTH  = 64,
    parameter CTRL_WIDTH        = 8,
    parameter PCS_BLOCK_WIDTH   = 66,
    parameter GTY_DATA_WIDTH    = 32,
    parameter GTY_CHARISK_WIDTH = 4
) (
    // System clocks and reset
    input  wire                      pcs_clk,
    input  wire                      xgmii_clk,
    input  wire                      gt_refclk,
    input  wire                      rst_n,

    // XGMII TX interface (from MAC)
    input  wire [XGMII_DATA_WIDTH-1:0] xgmii_txd_i,
    input  wire [  CTRL_WIDTH-1:0]     xgmii_txc_i,
    input  wire                        xgmii_tx_valid_i,

    // XGMII RX interface (to MAC)
    output wire [XGMII_DATA_WIDTH-1:0] xgmii_rxd_o,
    output wire [  CTRL_WIDTH-1:0]     xgmii_rxc_o,
    output wire                        xgmii_rx_valid_o,

    // GTY SerDes TX interface
    output wire [GTY_DATA_WIDTH-1:0]   gty_tx_data_o,
    output wire [GTY_CHARISK_WIDTH-1:0] gty_tx_charisk_o,

    // GTY SerDes RX interface
    input  wire [GTY_DATA_WIDTH-1:0]   gty_rx_data_i,
    input  wire [GTY_CHARISK_WIDTH-1:0] gty_rx_charisk_i,

    // GTY control and status
    input  wire gt_pll_locked_i,
    input  wire tx_resetdone_i,
    input  wire rx_resetdone_i,
    output wire txreset_o,
    output wire rxreset_o,
    output wire txuserrdy_o,
    output wire rxuserrdy_o,

    // PCS status outputs
    output wire pcs_ready_o,
    output wire block_lock_o,
    output wire hi_ber_o,
    output wire rx_lol_o,

    // Loopback control
    input  wire [1:0] loopback_i
);

    // ===================================================================
    // TX Data Path Signals (xgmii_clk → pcs_clk CDC → TX pipeline)
    // ===================================================================
    // CDC output side (pcs_clk domain)
    wire [PCS_BLOCK_WIDTH-1:0] cdc_tx_block0;
    wire [PCS_BLOCK_WIDTH-1:0] cdc_tx_block1;
    wire                        cdc_tx_valid;

    // RED: CDC bypass — pass-through from xgmii_clk to pcs_clk
    assign cdc_tx_block0 = {66{1'b0}};
    assign cdc_tx_block1 = {66{1'b0}};
    assign cdc_tx_valid  = 1'b0;

    // ---------------------------------------------------------------
    // pcs_64b66b_enc: XGMII 64-bit → 2×66-bit encoding blocks
    // ---------------------------------------------------------------
    wire [PCS_BLOCK_WIDTH-1:0] enc_block0;
    wire [PCS_BLOCK_WIDTH-1:0] enc_block1;
    wire                        enc_valid;

    pcs_64b66b_enc u_enc (
        .clk           (pcs_clk),
        .rst_n         (rst_n),
        .xgmii_txd_i   (64'd0),               // RED: tied low
        .xgmii_txc_i   (8'd0),                // RED: tied low
        .xgmii_valid_i (1'b0),
        .tx_block0_o   (enc_block0),
        .tx_block1_o   (enc_block1),
        .tx_valid_o    (enc_valid),
        .enc_busy_o    ()                     // unconnected in RED
    );

    // ---------------------------------------------------------------
    // pcs_scrambler: 66-bit block scrambler, G(x)=x^58+x^39+1
    // ---------------------------------------------------------------
    wire [PCS_BLOCK_WIDTH-1:0] scram_block;
    wire                        scram_valid;

    // RED: pass through block0 only (full dual-block in GREEN)
    pcs_scrambler u_scram (
        .clk      (pcs_clk),
        .rst_n    (rst_n),
        .block_i  (enc_block0),
        .valid_i  (enc_valid),
        .bypass_i (1'b0),
        .block_o  (scram_block),
        .valid_o  (scram_valid)
    );

    // ---------------------------------------------------------------
    // pcs_gearbox: 66↔32 bit width conversion
    // ---------------------------------------------------------------
    wire [GTY_DATA_WIDTH-1:0]   gb_tx_data;
    wire                        gb_tx_valid;

    pcs_gearbox u_gearbox (
        .clk                 (pcs_clk),
        .rst_n               (rst_n),
        .tx_block_i          (scram_block),
        .tx_valid_i          (scram_valid),
        .tx_data_o           (gb_tx_data),
        .tx_valid_o          (gb_tx_valid),
        .tx_ready_o          (),                 // unconnected in RED
        .rx_data_i           (GTY_DATA_WIDTH'(0)),
        .rx_valid_i          (1'b0),
        .rx_block_o          (),
        .rx_valid_o          (),
        .block_sync_offset_i (6'd0),
        .block_lock_i        (1'b0)
    );

    // ---------------------------------------------------------------
    // pma_loopback_mux: loopback mode multiplexer
    // ---------------------------------------------------------------
    wire [GTY_DATA_WIDTH-1:0] mux_tx_data;
    wire [GTY_DATA_WIDTH-1:0] mux_rx_data;

    pma_loopback_mux u_loopback_mux (
        .clk         (pcs_clk),
        .rst_n       (rst_n),
        .mode_i      (loopback_i),
        .tx_data_i   (gb_tx_data),
        .tx_valid_i  (gb_tx_valid),
        .rx_data_ext_i (GTY_DATA_WIDTH'(0)),
        .tx_data_o   (mux_tx_data),
        .rx_data_o   (mux_rx_data)
    );

    // ---------------------------------------------------------------
    // pma_gtys_wrapper: GTY transceiver wrapper
    // ---------------------------------------------------------------
    wire [GTY_DATA_WIDTH-1:0] gty_rx_data;
    wire                      gty_rx_valid;
    wire                      gty_tx_ready;

    pma_gtys_wrapper u_gtys (
        .clk            (pcs_clk),
        .rst_n          (rst_n),
        .tx_reset_i     (txreset_o),
        .rx_reset_i     (rxreset_o),
        .tx_userrdy_i   (txuserrdy_o),
        .rx_userrdy_i   (rxuserrdy_o),
        .tx_data_i      (mux_tx_data),
        .tx_valid_i     (gb_tx_valid),
        .tx_ready_o     (gty_tx_ready),
        .rx_data_o      (gty_rx_data),
        .rx_valid_o     (gty_rx_valid),
        .tx_resetdone_o (tx_resetdone_i),
        .rx_resetdone_o (rx_resetdone_i),
        .pll_locked_o   (gt_pll_locked_i)
    );

    // Drive GTY output ports
    assign gty_tx_data_o    = gty_rx_data;   // RED stub: loopback
    assign gty_tx_charisk_o = 4'd0;

    // ===================================================================
    // pma_reset_controller: reset sequencing FSM
    // ===================================================================
    wire pcs_ready_int;
    wire tx_rst, rx_rst, tx_rdy, rx_rdy;

    pma_reset_controller u_reset_ctrl (
        .clk            (pcs_clk),
        .rst_n          (rst_n),
        .gt_pll_locked  (gt_pll_locked_i),
        .tx_resetdone   (tx_resetdone_i),
        .rx_resetdone   (rx_resetdone_i),
        .block_lock     (block_lock_o),
        .tx_reset       (tx_rst),
        .rx_reset       (rx_rst),
        .tx_userrdy     (tx_rdy),
        .rx_userrdy     (rx_rdy),
        .pcs_ready      (pcs_ready_int),
        .tx_userrdy_done()
    );

    assign txreset_o   = tx_rst;
    assign rxreset_o   = rx_rst;
    assign txuserrdy_o = tx_rdy;
    assign rxuserrdy_o = rx_rdy;
    assign pcs_ready_o = pcs_ready_int;

    // ===================================================================
    // RX Data Path Signals (pcs_clk → xgmii_clk CDC)
    // ===================================================================
    wire [PCS_BLOCK_WIDTH-1:0] gb_rx_block;
    wire                        gb_rx_valid;

    // RED: route RX through gearbox (will be connected in GREEN)
    // For now, gearbox RX output is unconnected in stub

    // ---------------------------------------------------------------
    // pcs_block_sync: 66-bit block alignment FSM
    // ---------------------------------------------------------------
    wire [PCS_BLOCK_WIDTH-1:0] bs_aligned_block;
    wire                        bs_block_valid;
    wire                        bs_block_lock;
    wire                        bs_sh_invalid;

    pcs_block_sync u_block_sync (
        .clk            (pcs_clk),
        .rst_n          (rst_n),
        .rx_block_i     (gb_rx_block),
        .block_valid_i  (gb_rx_valid),
        .block_lock_o   (bs_block_lock),
        .aligned_block_o(bs_aligned_block),
        .sh_invalid_o   (bs_sh_invalid),
        .sync_offset_o  ()                    // unconnected in RED
    );

    assign block_lock_o = bs_block_lock;

    // ---------------------------------------------------------------
    // pcs_ber_monitor: BER monitoring with sliding window
    // ---------------------------------------------------------------
    pcs_ber_monitor u_ber_mon (
        .clk               (pcs_clk),
        .rst_n             (rst_n),
        .sh_invalid_i      (bs_sh_invalid),
        .block_lock_i      (bs_block_lock),
        .ctrl_err_i        (1'b0),
        .block_format_err_i(1'b0),
        .ber_mon_en_i      (1'b1),
        .ber_threshold_i   (16'd16),
        .hi_ber_o          (hi_ber_o),
        .window_err_cnt_o  ()
    );

    // ---------------------------------------------------------------
    // pcs_descrambler: self-synchronizing descrambler
    // ---------------------------------------------------------------
    wire [PCS_BLOCK_WIDTH-1:0] descram_block;
    wire                        descram_valid;

    pcs_descrambler u_descram (
        .clk      (pcs_clk),
        .rst_n    (rst_n),
        .block_i  (bs_aligned_block),
        .valid_i  (bs_block_valid),
        .bypass_i (1'b0),
        .block_o  (descram_block),
        .valid_o  (descram_valid)
    );

    // ---------------------------------------------------------------
    // pcs_64b66b_dec: 66-bit → XGMII 64-bit + 8-bit control
    // ---------------------------------------------------------------
    wire [XGMII_DATA_WIDTH-1:0] dec_rxd;
    wire [  CTRL_WIDTH-1:0]     dec_rxc;
    wire                        dec_valid;

    pcs_64b66b_dec u_dec (
        .clk            (pcs_clk),
        .rst_n          (rst_n),
        .rx_block_i     (descram_block),
        .rx_valid_i     (descram_valid),
        .block_lock_i   (bs_block_lock),
        .xgmii_rxd_o    (dec_rxd),
        .xgmii_rxc_o    (dec_rxc),
        .xgmii_valid_o  (dec_valid),
        .sh_err_o       (),
        .ctrl_err_o     (),
        .dec_busy_o     ()
    );

    // ---------------------------------------------------------------
    // pcs_rx_elastic_buffer: RX clock domain compensation
    // ---------------------------------------------------------------
    wire [PCS_BLOCK_WIDTH-1:0] eb_rd_data;
    wire                        eb_rd_valid;
    wire                        eb_overflow;
    wire                        eb_underflow;

    pcs_rx_elastic_buffer u_elastic_buf (
        .wr_clk     (pcs_clk),
        .rd_clk     (xgmii_clk),
        .rst_n      (rst_n),
        .wr_data_i  ({dec_rxc[1:0], dec_rxd[63:0]}), // 66-bit frame
        .wr_valid_i (dec_valid),
        .rd_data_o  (eb_rd_data),
        .rd_valid_o (eb_rd_valid),
        .overflow_o (eb_overflow),
        .underflow_o(eb_underflow)
    );

    assign rx_lol_o = eb_overflow || eb_underflow;

    // RED: CDC output pass-through (GREEN: proper CDC to xgmii_clk)
    assign xgmii_rxd_o     = eb_rd_data[63:0];
    assign xgmii_rxc_o     = {6'd0, eb_rd_data[65:64]};
    assign xgmii_rx_valid_o = eb_rd_valid;

endmodule
