`timescale 1ns / 1ps
//==============================================================================
// pma_gtys_wrapper.sv — GTHE4_CHANNEL Wrapper (封装层, MI-052-C)
// CRT-004 整改: 行为模型 → 真实 GTHE4 primitive 切换
// MI-057-B (LL-R-046): GTYE4→GTHE4 (xczu15eg 仅有 GTHE4, 无 GTYE4)
//
// 切换策略:
//   `define BEHAVIORAL  → 仿真使用 pma_gtys_behavioral (LFSR 假数据, 无需 secureip)
//   默认 (综合)         → 使用 pma_gthe4_real + pma_qpll_wrapper (真实 GTHE4 primitive)
//
// 接口设计:
//   - 简化接口 (clk + 数据 + valid): 向后兼容 pcs_pma_wrapper 现有连接
//   - 扩展接口 (GTY serial + QPLL): 综合时连接真实 GTYE4 primitive
//   - 扩展端口在 BEHAVIORAL 模式下忽略 (绑定 0)
//
// 端口规范: Detailed_Design §9.2.3
//==============================================================================
module pma_gtys_wrapper #(
    parameter DATA_WIDTH = 32,
    parameter PLL_LOCK_DELAY    = 100,
    parameter RESET_DONE_DELAY  = 16,
    parameter RX_PATTERN_SEED   = 32'hA5A5_5A5A
) (
    //────────────────────────────────────────────────────────────────────
    // 简化接口 (兼容现有 pcs_pma_wrapper)
    //────────────────────────────────────────────────────────────────────
    input  logic                   clk,            // pcs_clk (322.265MHz)
    input  logic                   rst_n,

    input  logic                   tx_reset_i,
    input  logic                   rx_reset_i,
    input  logic                   tx_userrdy_i,
    input  logic                   rx_userrdy_i,

    input  logic [DATA_WIDTH-1:0]  tx_data_i,
    input  logic                   tx_valid_i,
    output logic                   tx_ready_o,

    output logic [DATA_WIDTH-1:0]  rx_data_o,
    output logic                   rx_valid_o,

    output logic                   tx_resetdone_o,
    output logic                   rx_resetdone_o,
    output logic                   pll_locked_o,

    //────────────────────────────────────────────────────────────────────
    // 扩展接口 (MI-052-C 新增, 综合时使用, BEHAVIORAL 模式忽略)
    //────────────────────────────────────────────────────────────────────
    // MI-059-C2 / P2-010: 移除死端口 gty_txp_i (原声明为 input 但未使用, gty_txp_o 已作为输出存在)
    input  logic                   gty_rxp_i       = 1'b0,
    input  logic                   gty_rxn_i       = 1'b0,
    input  logic                   gt_refclk_p_i   = 1'b0,
    input  logic                   gt_refclk_n_i   = 1'b0,
    output logic                   gty_txp_o,
    output logic                   gty_txn_o,
    input  logic                   txusrclk2_i     = 1'b0,
    input  logic                   rxusrclk2_i     = 1'b0,
    input  logic [2:0]             loopback_i      = 3'b000,
    input  logic [3:0]             tx_charisk_i    = 4'b0000,
    output logic [3:0]             rx_charisk_o,
    output logic [3:0]             rx_disperr_o,
    output logic [3:0]             rx_notintable_o,
    output logic                   rx_byte_is_aligned_o,
    output logic                   rx_byte_realign_o,
    output logic                   rx_commadet_o,
    output logic                   rx_data_valid_o,
    // MI-065-CR: GT 用户时钟源 (供顶层 BUFG_GT 生成 txusrclk2/rxusrclk2)
    //   BEHAVIORAL 模式: 直接回送 clk (行为模型无 GT 时钟)
    output logic                   txoutclk_o,
    output logic                   rxoutclk_o
);

`ifdef BEHAVIORAL
    //==========================================================================
    // 行为模型模式 (仿真) — 使用 pma_gtys_behavioral
    // 扩展端口绑定 0, 保持接口兼容
    // MI-053: RX 输出增加流水线寄存器, 打断 behavioral→loopback_mux 0 级 hold 路径
    //==========================================================================
    logic [DATA_WIDTH-1:0] rx_data_beh;
    logic                  rx_valid_beh;

    pma_gtys_behavioral #(
        .DATA_WIDTH       (DATA_WIDTH),
        .PLL_LOCK_DELAY   (PLL_LOCK_DELAY),
        .RESET_DONE_DELAY (RESET_DONE_DELAY),
        .RX_PATTERN_SEED  (RX_PATTERN_SEED)
    ) u_behavioral (
        .clk             (clk),
        .rst_n           (rst_n),
        .tx_reset_i      (tx_reset_i),
        .rx_reset_i      (rx_reset_i),
        .tx_userrdy_i    (tx_userrdy_i),
        .rx_userrdy_i    (rx_userrdy_i),
        .tx_data_i       (tx_data_i),
        .tx_valid_i      (tx_valid_i),
        .tx_ready_o      (tx_ready_o),
        .rx_data_o       (rx_data_beh),     // MI-053: 连接中间信号
        .rx_valid_o      (rx_valid_beh),    // MI-053: 连接中间信号
        .tx_resetdone_o  (tx_resetdone_o),
        .rx_resetdone_o  (rx_resetdone_o),
        .pll_locked_o    (pll_locked_o)
    );

    // MI-053: RX 输出流水线寄存器 — 打断 behavioral→loopback_mux 0 级 hold 路径
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_data_o  <= '0;
            rx_valid_o <= 1'b0;
        end else begin
            rx_data_o  <= rx_data_beh;
            rx_valid_o <= rx_valid_beh;
        end
    end

    // 扩展端口绑定 (行为模型不使用)
    assign gty_txp_o              = 1'b0;
    assign gty_txn_o              = 1'b0;
    assign rx_charisk_o           = 4'b0;
    assign rx_disperr_o           = 4'b0;
    assign rx_notintable_o        = 4'b0;
    assign rx_byte_is_aligned_o   = 1'b0;
    assign rx_byte_realign_o      = 1'b0;
    assign rx_commadet_o          = 1'b0;
    assign rx_data_valid_o        = 1'b0;
    // MI-065-CR: 行为模型无 GT 时钟, 直接回送 clk (仿真时顶层 BUFG_GT 被 XSIM 分支旁路)
    assign txoutclk_o             = clk;
    assign rxoutclk_o             = clk;

`else
    //==========================================================================
    // 真实 GTHE4 primitive 模式 (综合) — 使用 pma_gthe4_real + pma_qpll_wrapper
    // MI-057-B (LL-R-046): GTYE4→GTHE4 (xczu15eg 仅有 GTHE4, 无 GTYE4)
    //==========================================================================

    // QPLL0 内部线网
    logic qpll0_clk;
    logic qpll0_refclk;
    logic qpll0_lock;
    logic gtrefclk_buf;       // MI-052-G: IBUFDS_GTE4 共享输出

    // QPLL0 复位控制 (上电复位 + PLL 失锁自动复位)
    logic qpll0_reset;
    logic qpll0_pd;

    // 上电复位 QPLL0 (500 周期高脉冲)
    //   MI-065-CR: 计数时钟由 clk (pcs_clk) 改为 gt_refclk_p_i (板级参考时钟)。
    //     pcs_clk 现由 TXOUTCLK 派生, 而 TXOUTCLK 依赖 TX PLL (QPLL0) 锁定;
    //     若仍用 clk 计数, QPLL 未锁时时钟不翻转 → 计数器永不推进 → QPLL 自举死锁。
    logic [9:0] qpll_rst_cnt;
    always_ff @(posedge gt_refclk_p_i or negedge rst_n) begin
        if (!rst_n) begin
            qpll_rst_cnt <= '0;
            qpll0_reset  <= 1'b1;
        end else begin
            if (qpll_rst_cnt < 10'd500) begin
                qpll_rst_cnt <= qpll_rst_cnt + 1'd1;
                qpll0_reset  <= 1'b1;
            end else begin
                qpll0_reset <= 1'b0;
            end
        end
    end
    assign qpll0_pd = 1'b0;  // 不 power down

    //----------------------------------------------------------------------
    // QPLL0 Wrapper (GTHE4_COMMON)
    //----------------------------------------------------------------------
    pma_qpll_wrapper u_qpll (
        .GTREFCLKP      (gt_refclk_p_i),
        .GTREFCLKN      (gt_refclk_n_i),
        .qpll0_reset_i  (qpll0_reset),
        .qpll0_pd_i     (qpll0_pd),
        .qpll0_clk_o    (qpll0_clk),
        .qpll0_refclk_o (qpll0_refclk),
        .qpll0_lock_o   (qpll0_lock),
        .gtrefclk_o     (gtrefclk_buf)   // MI-052-G: 共享 IBUFDS_GTE4 输出
    );

    //----------------------------------------------------------------------
    // GTHE4_CHANNEL Wrapper (pma_gthe4_real)
    // MI-057-B: GTYE4→GTHE4 (xczu15eg 仅有 GTHE4)
    //----------------------------------------------------------------------
    pma_gthe4_real #(
        .DATA_WIDTH (DATA_WIDTH)
    ) u_gthe4_real (
        // GTY Serial
        .TXP                    (gty_txp_o),
        .TXN                    (gty_txn_o),
        .RXP                    (gty_rxp_i),
        .RXN                    (gty_rxn_i),

        // 参考时钟 (MI-052-G: 共享 QPLL 的 IBUFDS_GTE4 输出)
        .gtrefclk_i             (gtrefclk_buf),

        // QPLL 接口
        .qpll0_clk_i            (qpll0_clk),
        .qpll0_refclk_i         (qpll0_refclk),
        .qpll0_lock_i           (qpll0_lock),

        // 用户时钟
        .txusrclk2_i            (txusrclk2_i),
        .rxusrclk2_i            (rxusrclk2_i),

        // 复位与控制
        .tx_reset_i             (tx_reset_i),
        .rx_reset_i             (rx_reset_i),
        .tx_userrdy_i           (tx_userrdy_i),
        .rx_userrdy_i           (rx_userrdy_i),
        .loopback_i             (loopback_i),

        // TX 数据
        .tx_data_i              (tx_data_i),
        .tx_valid_i             (tx_valid_i),
        .tx_charisk_i           (tx_charisk_i),

        // RX 数据
        .rx_data_o              (rx_data_o),
        .rx_valid_o             (rx_valid_o),
        .rx_charisk_o           (rx_charisk_o),
        .rx_disperr_o           (rx_disperr_o),
        .rx_notintable_o        (rx_notintable_o),

        // 状态
        .gt_pll_locked_o        (pll_locked_o),
        .tx_resetdone_o         (tx_resetdone_o),
        .rx_resetdone_o         (rx_resetdone_o),
        .tx_userrdy_done_o      (tx_ready_o),     // tx_ready = tx_resetdone
        .rx_userrdy_done_o      (),
        .rx_byte_is_aligned_o   (rx_byte_is_aligned_o),
        .rx_byte_realign_o      (rx_byte_realign_o),
        .rx_commadet_o          (rx_commadet_o),
        .rx_data_valid_o        (rx_data_valid_o),
        // MI-065-CR: GT 用户时钟源引出
        .txoutclk_o             (txoutclk_o),
        .rxoutclk_o             (rxoutclk_o)
    );

`endif

endmodule
