`timescale 1ns / 1ps
// pcs_pma_wrapper.sv ── WBS-5-B.1 PCS/PMA 顶层集成封装
// GREEN phase: full functional RTL ── 12 submodule instances
// TX: xgmii_clk CDC → enc → scram(block0→block1 seq) → gearbox → loopback_mux → gtys
// RX: gtys → loopback_mux → gearbox → block_sync → ber_mon → descram → dec → elastic_buf → xgmii_clk CDC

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
    input  wire                      rst_n,       // pcs_clk 域复位 (异步置位, reset_sync 同步释放)
    input  wire                      xgmii_rst_n, // MI-065-CR: xgmii_clk 域复位 (弹性缓冲读侧专用)

    // XGMII TX interface (from MAC, xgmii_clk domain)
    input  wire [XGMII_DATA_WIDTH-1:0] xgmii_txd_i,
    input  wire [  CTRL_WIDTH-1:0]     xgmii_txc_i,
    input  wire                        xgmii_tx_valid_i,

    // XGMII RX interface (to MAC, xgmii_clk domain)
    output wire [XGMII_DATA_WIDTH-1:0] xgmii_rxd_o,
    output wire [  CTRL_WIDTH-1:0]     xgmii_rxc_o,
    output wire                        xgmii_rx_valid_o,

    // GTY SerDes TX interface
    output wire [GTY_DATA_WIDTH-1:0]    gty_tx_data_o,
    output wire [GTY_CHARISK_WIDTH-1:0] gty_tx_charisk_o,

    // GTY SerDes RX interface
    input  wire [GTY_DATA_WIDTH-1:0]    gty_rx_data_i,
    input  wire [GTY_CHARISK_WIDTH-1:0] gty_rx_charisk_i,

    // MI-060-C / CRT-209: GTY status outputs (原 input 端口内部未用, 改为 output 回传顶层)
    //   原 gt_pll_locked_i/tx_resetdone_i/rx_resetdone_i 为输入但内部未引用,
    //   顶层 gty_pll_locked 无驱动源 (pma_link_monitor/CSR 全接收 0)
    output wire pll_locked_o,
    output wire tx_resetdone_o,
    output wire rx_resetdone_o,
    output wire txreset_o,
    output wire rxreset_o,
    output wire txuserrdy_o,
    output wire rxuserrdy_o,
    // MI-065-CR: GT 用户时钟源 (顶层 BUFG_GT 输入) + 复位 FSM 真实状态
    output wire txoutclk_o,
    output wire rxoutclk_o,
    output wire [2:0] fsm_state_o,

    // PCS status outputs
    output wire pcs_ready_o,
    output wire block_lock_o,
    output wire hi_ber_o,
    output wire rx_lol_o,
    // MI-065-DP: 弹性缓冲水位事件单独上报 (原实现 OR 进 rx_lol_o, 与 PCS 失锁混淆)
    output wire eb_overflow_o,
    output wire eb_underflow_o,
    // MI-056 (CRT-107 P0-019): RX block 统计输出 (供 stats_collector)
    output wire rx_block_valid_o,
    output wire rx_block_invalid_o,

    // Loopback control
    input  wire [1:0] loopback_i,

    // 0011: PCS/PMA 控制面 (PCS_CTRL/PMA_CTRL, 已由顶层同步到 pcs_clk 域)
    //   bypass_gearbox 无 66-bit 旁路通道, 未在本模块提供输入 (保持保留位)
    input  wire       bypass_scrambler_i,
    input  wire       bypass_descrambler_i,
    input  wire       force_hi_ber_i,
    input  wire       pcs_soft_reset_i,
    input  wire       pma_soft_reset_i,
    input  wire       tx_disable_i,
    input  wire       rx_disable_i,

    // MI-052-E: GTY Serial 端口 (真实 GTYE4 primitive 模式使用)
    // BEHAVIORAL 模式下这些端口被 pma_gtys_wrapper 忽略
    output wire gty_txp_o,
    output wire gty_txn_o,
    input  wire gty_rxp_i,
    input  wire gty_rxn_i,
    input  wire gt_refclk_p_i,
    input  wire gt_refclk_n_i,
    input  wire txusrclk2_i,
    input  wire rxusrclk2_i
);

    // ===================================================================
    // 1. TX CDC: xgmii_clk → pcs_clk (cdc_async_fifo, Gray 码指针, 消除 bit-skew)
    //    MI-058-C1 (LL-R-040): 替换 2 级同步器为异步 FIFO
    //      OLD: 73 位总线 2 级同步器 (xgmii_txd_s1/s2, ...) — bit-skew 风险 (LL-R-040)
    //      NEW: cdc_async_fifo (DATA_WIDTH=72, FWFT=1) — Gray 码指针保护多位总线
    //    写侧 (xgmii_clk): wr_en = xgmii_tx_valid_i, wr_data = {xgmii_txc_i, xgmii_txd_i}
    //    读侧 (pcs_clk): rd_en = !empty (FWFT), valid = !empty
    // ===================================================================
    localparam TX_CDC_WIDTH = XGMII_DATA_WIDTH + CTRL_WIDTH;  // 72-bit (64 txd + 8 txc)

    wire                    tx_cdc_full;
    wire                    tx_cdc_empty;
    wire [TX_CDC_WIDTH-1:0] tx_cdc_rd_data;
    wire                    tx_cdc_rd_en;

    cdc_async_fifo #(
        .DATA_WIDTH          (TX_CDC_WIDTH),
        .FIFO_DEPTH          (16),
        .ALMOST_FULL_THRESH  (2),
        .ALMOST_EMPTY_THRESH (2),
        .FWFT                (1)
    ) u_tx_cdc (
        .wr_clk        (xgmii_clk),
        .wr_rst_n      (rst_n),
        .wr_en         (xgmii_tx_valid_i),
        .wr_data       ({xgmii_txc_i, xgmii_txd_i}),
        .full          (tx_cdc_full),
        .almost_full   (),
        .prog_full     (),
        .rd_clk        (pcs_clk),
        .rd_rst_n      (rst_n),
        .rd_en         (tx_cdc_rd_en),
        .rd_data       (tx_cdc_rd_data),
        .empty         (tx_cdc_empty),
        .almost_empty  (),
        .prog_empty    (),
        .rd_count      (),
        .wr_count      ()
    );

    // FWFT: 读使能 = !empty (FIFO 非空时持续读取, 数据已在 rd_data)
    assign tx_cdc_rd_en = !tx_cdc_empty;

    // ===================================================================
    // 0011: PCS 数据通路软复位 (CSR PCS_CTRL[5], 单拍脉冲, pcs_clk 域)
    //   只复位 PCS 编解码/加扰/gearbox/块同步, 不影响 GT 与复位 FSM,
    //   避免软复位触发整条 GT 复位序列。
    // ===================================================================
    wire pcs_dp_rst_n = rst_n & ~pcs_soft_reset_i;

    // ===================================================================
    // 2. pcs_64b66b_enc ── 64-bit XGMII → dual 66-bit encoding blocks
    // ===================================================================
    wire [PCS_BLOCK_WIDTH-1:0] enc_block0, enc_block1;
    wire                       enc_valid;

    pcs_64b66b_enc u_enc (
        .clk           (pcs_clk),
        .rst_n         (pcs_dp_rst_n),
        .xgmii_txd_i   (tx_cdc_rd_data[XGMII_DATA_WIDTH-1:0]),
        .xgmii_txc_i   (tx_cdc_rd_data[TX_CDC_WIDTH-1:XGMII_DATA_WIDTH]),
        .xgmii_valid_i (!tx_cdc_empty),
        .tx_block0_o   (enc_block0),
        .tx_block1_o   (enc_block1),
        .tx_valid_o    (enc_valid),
        .enc_busy_o    ()
    );

    // ===================================================================
    // 3. pcs_scrambler ── sequential dual-block (block0→then→block1)
    //    Single scrambler processes 2 blocks over 2 pcs_clk cycles.
    // ===================================================================
    reg  [PCS_BLOCK_WIDTH-1:0] scram_hold_block;
    reg                        scram_hold_valid;
    reg                        scram_phase;   // 0→block0, 1→block1

    wire [PCS_BLOCK_WIDTH-1:0] scram_block_in;
    wire                       scram_valid_in;
    wire [PCS_BLOCK_WIDTH-1:0] scram_block;
    wire                       scram_valid;

    always @(posedge pcs_clk or negedge rst_n) begin
        if (!rst_n) begin
            scram_hold_block <= 66'd0;
            scram_hold_valid <= 1'b0;
            scram_phase      <= 1'b0;
        end else begin
            if (enc_valid) begin
                scram_hold_block <= enc_block1;
                scram_hold_valid <= 1'b1;
                scram_phase      <= 1'b0;
            end else if (scram_hold_valid && scram_phase) begin
                scram_hold_valid <= 1'b0;
            end
            if (scram_phase == 1'b0 && scram_hold_valid)
                scram_phase <= 1'b1;
        end
    end

    assign scram_block_in = scram_phase ? scram_hold_block : enc_block0;
    assign scram_valid_in = (scram_phase && scram_hold_valid) || enc_valid;

    pcs_scrambler u_scram (
        .clk      (pcs_clk),
        .rst_n    (pcs_dp_rst_n),
        .block_i  (scram_block_in),
        .valid_i  (scram_valid_in),
        .bypass_i (bypass_scrambler_i),
        .block_o  (scram_block),
        .valid_o  (scram_valid)
    );

    // ===================================================================
    // 4. pcs_gearbox ── 66↔32 bit width conversion
    // ===================================================================
    wire [GTY_DATA_WIDTH-1:0]   gb_tx_data;
    wire                        gb_tx_valid;
    wire [PCS_BLOCK_WIDTH-1:0]  gb_rx_block;
    wire                        gb_rx_valid;
    wire [GTY_DATA_WIDTH-1:0]   mux_tx_data;
    wire [GTY_DATA_WIDTH-1:0]   mux_rx_data;
    wire                        mux_rx_valid;
    wire [GTY_DATA_WIDTH-1:0]   gty_rx_data_int;
    wire                        gty_rx_valid_int;
    // MI-059-B: 前置声明 (gearbox 使用, block_sync 驱动)
    wire                       bs_block_lock;
    wire [6:0]                 bs_sync_offset;

    pcs_gearbox u_gearbox (
        .clk                 (pcs_clk),
        .rst_n               (pcs_dp_rst_n),
        .tx_block_i          (scram_block),
        .tx_valid_i          (scram_valid),
        .tx_ready_o          (),
        .tx_data_o           (gb_tx_data),
        .tx_valid_o          (gb_tx_valid),
        .rx_data_i           (mux_rx_data),
        .rx_valid_i          (mux_rx_valid),
        .rx_block_o          (gb_rx_block),
        .rx_valid_o          (gb_rx_valid),
        .block_sync_offset_i (bs_sync_offset),  // MI-059-C3/P2-011: 原硬连 7'd0, 现连接 block_sync 输出
        .block_lock_i        (bs_block_lock)    // MI-059-C3/P2-011: 原硬连 1'b0, 现连接 block_sync 锁定信号
    );

    // ===================================================================
    // 5. pma_loopback_mux ── loopback mode multiplexer
    // ===================================================================

    pma_loopback_mux u_loopback_mux (
        .clk            (pcs_clk),
        .rst_n          (rst_n),
        .mode_i         (loopback_i),
        .tx_data_i      (gb_tx_data),
        .tx_valid_i     (gb_tx_valid),
        .rx_data_ext_i  (gty_rx_data_int),
        .rx_valid_ext_i (gty_rx_valid_int),
        .tx_data_o      (mux_tx_data),
        .rx_data_o      (mux_rx_data),
        .rx_valid_o     (mux_rx_valid)
    );

    // ===================================================================
    // 6. pma_gtys_wrapper ── GTY transceiver wrapper (behavioral model)
    // ===================================================================
    wire gty_pll_locked, gty_tx_resetdone, gty_rx_resetdone;

    // MI-060-C / CRT-209: 输出端口回传 (原输入端口未用, 顶层 gty_pll_locked 无驱动源)
    assign pll_locked_o   = gty_pll_locked;
    assign tx_resetdone_o = gty_tx_resetdone;
    assign rx_resetdone_o = gty_rx_resetdone;

    pma_gtys_wrapper u_gtys (
        .clk            (pcs_clk),
        .rst_n          (rst_n),
        .tx_reset_i     (txreset_o),
        .rx_reset_i     (rxreset_o),
        .tx_userrdy_i   (txuserrdy_o),
        .rx_userrdy_i   (rxuserrdy_o),
        .tx_data_i      (mux_tx_data),
        .tx_valid_i     (gb_tx_valid & ~tx_disable_i),
        .tx_ready_o     (),
        .rx_data_o      (gty_rx_data_int),
        .rx_valid_o     (gty_rx_valid_int),
        .tx_resetdone_o (gty_tx_resetdone),
        .rx_resetdone_o (gty_rx_resetdone),
        .pll_locked_o   (gty_pll_locked),

        // MI-052-E: GTY serial 端口连接 (BEHAVIORAL 模式忽略)
        .gty_txp_o              (gty_txp_o),
        .gty_txn_o              (gty_txn_o),
        .gty_rxp_i              (gty_rxp_i),
        .gty_rxn_i              (gty_rxn_i),
        .gt_refclk_p_i          (gt_refclk_p_i),
        .gt_refclk_n_i          (gt_refclk_n_i),
        .txusrclk2_i            (txusrclk2_i),
        .rxusrclk2_i            (rxusrclk2_i),
        .loopback_i             ({1'b0, loopback_i}),
        .tx_charisk_i           (4'b0),
        .rx_charisk_o           (),
        .rx_disperr_o           (),
        .rx_notintable_o        (),
        .rx_byte_is_aligned_o   (),
        .rx_byte_realign_o      (),
        .rx_commadet_o          (),
        .rx_data_valid_o        (),
        // MI-065-CR: GT 用户时钟源引出到顶层
        .txoutclk_o             (txoutclk_o),
        .rxoutclk_o             (rxoutclk_o)
    );

    assign gty_tx_data_o    = mux_tx_data;
    assign gty_tx_charisk_o = 4'd0;

    // ===================================================================
    // 7. pma_reset_controller ── reset sequencing FSM
    // ===================================================================
    wire pcs_ready_int;
    wire tx_rst, rx_rst, tx_rdy, rx_rdy;

    pma_reset_controller u_reset_ctrl (
        .clk            (pcs_clk),
        .rst_n          (rst_n),
        .gt_pll_locked  (gty_pll_locked),
        .tx_resetdone   (gty_tx_resetdone),
        .rx_resetdone   (gty_rx_resetdone),
        .block_lock     (block_lock_o),
        .restart_i      (pma_soft_reset_i),   // 0011: PMA 软复位脉冲 → 重跑复位序列
        .tx_reset       (tx_rst),
        .rx_reset       (rx_rst),
        .tx_userrdy     (tx_rdy),
        .rx_userrdy     (rx_rdy),
        .pcs_ready      (pcs_ready_int),
        .tx_userrdy_done(gty_tx_resetdone),
        .rx_userrdy_done(gty_rx_resetdone),
        // MI-065-CR: 复位 FSM 真实状态输出 (原悬空, 顶层 CSR 读的是另一个实例)
        .fsm_state_o    (fsm_state_o)
    );

    assign txreset_o   = tx_rst;
    assign rxreset_o   = rx_rst;
    assign txuserrdy_o = tx_rdy;
    assign rxuserrdy_o = rx_rdy;
    assign pcs_ready_o = pcs_ready_int;

    // ===================================================================
    // 8. pcs_block_sync ── 66-bit block alignment FSM
    //    MI-053: 增加 gb_rx_block 流水线寄存器, 打断 gearbox→block_sync hold 路径
    // ===================================================================
    wire [PCS_BLOCK_WIDTH-1:0] bs_aligned_block;
    wire                       bs_block_valid;
    wire                       bs_sh_invalid;

    // MI-053: 流水线寄存器 — 打断 gearbox rx_block_o → block_sync shreg 0 级 hold 路径
    reg [PCS_BLOCK_WIDTH-1:0]  gb_rx_block_pipe;
    reg                        gb_rx_valid_pipe;
    always @(posedge pcs_clk or negedge rst_n) begin
        if (!rst_n) begin
            gb_rx_block_pipe <= 66'd0;
            gb_rx_valid_pipe <= 1'b0;
        end else begin
            gb_rx_block_pipe <= gb_rx_block;
            gb_rx_valid_pipe <= gb_rx_valid;
        end
    end

    pcs_block_sync u_block_sync (
        .clk             (pcs_clk),
        .rst_n           (pcs_dp_rst_n),
        .rx_block_i      (gb_rx_block_pipe),   // MI-053: 使用流水线寄存器
        .block_valid_i   (gb_rx_valid_pipe),   // MI-053: 使用流水线寄存器
        .block_lock_o    (bs_block_lock),
        .aligned_block_o (bs_aligned_block),
        .aligned_valid_o (bs_block_valid),     // MI-055: CRT-104 修复 — 原悬空, RX 通路切断
        .sh_invalid_o    (bs_sh_invalid),
        .sync_offset_o   (bs_sync_offset)  // MI-059-C3/P2-011: 原悬空, 现连接 gearbox
    );

    assign block_lock_o = bs_block_lock;
    // MI-056 (CRT-107 P0-019): RX block 统计输出 (替代 stats_collector 接常数)
    assign rx_block_valid_o   = bs_block_valid;
    assign rx_block_invalid_o = bs_sh_invalid;

    // ===================================================================
    // 9. pcs_ber_monitor ── BER monitoring with sliding window
    // ===================================================================
    // 0011: force_hi_ber (CSR PCS_CTRL[4]) 注入告警; 其余路径仍用真实 BER 结果
    wire ber_hi_ber;

    pcs_ber_monitor u_ber_mon (
        .clk                (pcs_clk),
        .rst_n              (pcs_dp_rst_n),
        .sh_invalid_i       (bs_sh_invalid),
        .block_lock_i       (bs_block_lock),
        .ctrl_err_i         (1'b0),
        .block_format_err_i (1'b0),
        .ber_mon_en_i       (1'b1),
        .ber_threshold_i    (16'd16),
        .hi_ber_o           (ber_hi_ber),
        .window_err_cnt_o   ()
    );

    assign hi_ber_o = ber_hi_ber | force_hi_ber_i;

    // ===================================================================
    // 10. pcs_descrambler ── self-synchronising descrambler
    // ===================================================================
    wire [PCS_BLOCK_WIDTH-1:0] descram_block;
    wire                       descram_valid;

    pcs_descrambler u_descram (
        .clk      (pcs_clk),
        .rst_n    (pcs_dp_rst_n),
        .block_i  (bs_aligned_block),
        .valid_i  (bs_block_valid),
        .bypass_i (bypass_descrambler_i),
        .block_o  (descram_block),
        .valid_o  (descram_valid)
    );

    // ===================================================================
    // 11. pcs_64b66b_dec ── 66-bit → XGMII 64-bit + 8-bit control
    // ===================================================================
    wire [XGMII_DATA_WIDTH-1:0] dec_rxd;
    wire [  CTRL_WIDTH-1:0]     dec_rxc;
    wire                        dec_valid;

    pcs_64b66b_dec u_dec (
        .clk            (pcs_clk),
        .rst_n          (pcs_dp_rst_n),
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

    // ===================================================================
    // 12. pcs_rx_elastic_buffer ── RX clock-domain compensation
    // ===================================================================
    // 74 bit entry: [63:0]=rxd, [71:64]=rxc, [73:72]=reserved
    wire [73:0] eb_rd_data;
    wire                       eb_rd_valid;
    wire                       eb_overflow;
    wire                       eb_underflow;

    pcs_rx_elastic_buffer u_elastic_buf (
        .wr_clk      (pcs_clk),
        .rd_clk      (xgmii_clk),
        .rst_n       (rst_n),          // 写侧: pcs_clk 域
        .rd_rst_n    (xgmii_rst_n),    // MI-065-CR: 读侧: xgmii_clk 域 (不再跨域借用 pcs 复位)
        .wr_data_i   ({2'b00, dec_rxc, dec_rxd[63:0]}),
        .wr_valid_i  (dec_valid),
        .rd_data_o   (eb_rd_data),
        .rd_valid_o  (eb_rd_valid),
        .overflow_o  (eb_overflow),
        .underflow_o (eb_underflow)
    );

    // MI-065-DP: RX LOL 只由 block_sync 失锁 / BER 窗口超限产生
    //   原实现 rx_lol_o = eb_overflow || eb_underflow 属"伪装 LOL":
    //   弹性缓冲水位事件表示时钟补偿余量不足, 与接收块同步失锁是两类故障,
    //   混在一起会掩盖真实失锁 (也会在链路正常时误报 LOL)。
    assign rx_lol_o = !bs_block_lock || hi_ber_o;

    // 弹性缓冲事件独立上报 (pcs_clk 域, 供 stats/中断单独使用)
    assign eb_overflow_o  = eb_overflow;
    assign eb_underflow_o = eb_underflow;

    // ===================================================================
    // 13. RX CDC → xgmii_clk domain output
    // ===================================================================
    assign xgmii_rxd_o      = eb_rd_data[63:0];
    assign xgmii_rxc_o      = eb_rd_data[71:64];
    assign xgmii_rx_valid_o = eb_rd_valid & ~rx_disable_i;

    // ===================================================================
    // SVA — Wrapper-level Assertions (XSim 2020.2 compatible)
    //   - All clocked with @(posedge pcs_clk) except cross-domain
    //   - disable iff(!rst_n) for reset-safe checking
    // ===================================================================
    `ifdef XSIM

    // SVA-W1: gty_tx_data_o not X after reset release + PLL locked
    property p_gty_tx_not_x;
        @(posedge pcs_clk) disable iff(!rst_n)
        gty_pll_locked |=> !$isunknown(gty_tx_data_o);
    endproperty
    assert property (p_gty_tx_not_x) else $error("SVA-W1: gty_tx_data_o is X after PLL lock");

    // SVA-W2: xgmii_rxd_o not X after reset release + PLL locked
    property p_xgmii_rx_not_x;
        @(posedge pcs_clk) disable iff(!rst_n)
        gty_pll_locked |=> !$isunknown(xgmii_rxd_o);
    endproperty
    assert property (p_xgmii_rx_not_x) else $error("SVA-W2: xgmii_rxd_o is X after PLL lock");

    // SVA-W3: txreset_o / rxreset_o mutually consistent (both asserted or both deasserted)
    property p_reset_consistent;
        @(posedge pcs_clk)
        (txreset_o == rxreset_o);
    endproperty
    assert property (p_reset_consistent) else $error("SVA-W3: txreset_o != rxreset_o (should be consistent)");

    // SVA-W4: txuserrdy_o / rxuserrdy_o mutually consistent
    property p_userrdy_consistent;
        @(posedge pcs_clk)
        (txuserrdy_o == rxuserrdy_o);
    endproperty
    assert property (p_userrdy_consistent) else $error("SVA-W4: txuserrdy_o != rxuserrdy_o");

    // SVA-W5: pcs_ready implies block_lock and PLL locked
    property p_pcs_ready_implies_lock;
        @(posedge pcs_clk) disable iff(!rst_n)
        pcs_ready_o |-> (block_lock_o && gty_pll_locked);
    endproperty
    assert property (p_pcs_ready_implies_lock) else $error("SVA-W5: pcs_ready without block_lock/PLL");

    // SVA-W6: hi_ber implies block_lock (BER only meaningful when locked)
    property p_hi_ber_implies_lock;
        @(posedge pcs_clk) disable iff(!rst_n)
        (hi_ber_o && !force_hi_ber_i) |-> block_lock_o;
    endproperty
    assert property (p_hi_ber_implies_lock) else $error("SVA-W6: hi_ber asserted without block_lock");

    // SVA-W7: txreset_o deassertion implies txuserrdy_o assertion within bounded cycles
    property p_tx_reset_to_userrdy;
        @(posedge pcs_clk) disable iff(!rst_n)
        $fell(txreset_o) |-> ##[1:20] txuserrdy_o;
    endproperty
    assert property (p_tx_reset_to_userrdy) else $error("SVA-W7: txuserrdy not asserted after txreset deassert");

    // SVA-W8 (MI-065-DP): rx_lol_o 只表示失锁/BER 超限, 不再由弹性缓冲水位产生
    property p_lol_definition;
        @(posedge pcs_clk) disable iff(!rst_n)
        rx_lol_o |-> (!bs_block_lock || hi_ber_o);
    endproperty
    assert property (p_lol_definition) else $error("SVA-W8: rx_lol_o 非 LOL 语义");

    // ===================================================================
    // COVER — Wrapper-level cover properties
    // ===================================================================

    // COV-W1: Full reset sequence completion (pcs_ready asserted)
    cover property (@(posedge pcs_clk) disable iff(!rst_n)
        $rose(pcs_ready_o));

    // COV-W2: TX data path active (gty_tx_data non-zero after PLL lock)
    cover property (@(posedge pcs_clk) disable iff(!rst_n)
        gty_pll_locked ##1 gty_tx_data_o != 32'd0);

    // COV-W3: RX block_lock achieved
    cover property (@(posedge pcs_clk) disable iff(!rst_n)
        $rose(block_lock_o));

    // COV-W4: hi_ber alarm triggered
    cover property (@(posedge pcs_clk) disable iff(!rst_n)
        $rose(hi_ber_o));

    // COV-W5: Loopback mode exercised (non-normal mode selected)
    cover property (@(posedge pcs_clk) disable iff(!rst_n)
        loopback_i != 2'd0);

    `endif

endmodule
