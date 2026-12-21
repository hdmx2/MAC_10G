`timescale 1ns / 1ps
//==============================================================================
// pma_gtye4_real.sv — GTHE4_CHANNEL 真实 Primitive 封装
// MI-052-A | CRT-004 整改: 替换行为模型为真实 GTYE4 primitive
// MI-057-B | CRT-103 整改: GTYE4→GTHE4 (xczu15eg 仅有 GTHE4, 无 GTYE4)
//
// 线速率: 10.3125 Gbps (10G Ethernet)
// 参考时钟: 322.265625 MHz (QPLL0 输入)
// 内部数据位宽: 32 bit
// 用户接口频率: 322.265625 MHz (TXUSRCLK2/RXUSRCLK2)
// 编码模式: RAW (64B/66B 由 PCS 层自研)
// 8B/10B: 旁路 (TX8B10BEN=0, RX8B10BEN=0)
//
// LL-R-032: GTHE4_CHANNEL primitive 端口/参数名必须以 unisim_comp.v 实际定义为准
//   - 串行端口: GTHTXP/GTHTXN/GTHRXP/GTHRXN (GTYE4 用 GTYTXP/GTYTXN/GTYRXP/GTYRXN)
//   - 复位端口: GTTXRESET/GTRXRESET (非 TXRESET/RXRESET)
//   - TX8B10BEN/RX8B10BEN 是端口, 不是参数
//   - TXCHARISK/RXCHARISK/RXDISPERR/RXNOTINTABLE 不存在 (RAW 模式不需要)
//   - 无 SCAN*/TSTOUT/PCSRSVDINOUT/PMARSVDIN 端口
// LL-R-046: xczu15eg-ffvb1156-2-i 有 GTHE4(28ch/7cm), 无 GTYE4; 必须使用 GTHE4
//==============================================================================
module pma_gthe4_real #(
    parameter DATA_WIDTH = 32
) (
    //────────────────────────────────────────────────────────────────────
    // GTY Serial 端口 (接 PCB / 光模块)
    //────────────────────────────────────────────────────────────────────
    output logic                 TXP,            // GTY TX 差分正端 (内部接 GTYTXP)
    output logic                 TXN,            // GTY TX 差分负端 (内部接 GTYTXN)
    input  logic                 RXP,            // GTY RX 差分正端 (内部接 GTYRXP)
    input  logic                 RXN,            // GTY RX 差分负端 (内部接 GTYRXN)

    //────────────────────────────────────────────────────────────────────
    // 参考时钟 (来自 pma_qpll_wrapper 的 IBUFDS_GTE4 输出, 共享)
    //────────────────────────────────────────────────────────────────────
    input  logic                 gtrefclk_i,     // IBUFDS_GTE4 输出 (单端)

    //────────────────────────────────────────────────────────────────────
    // QPLL 接口 (来自 pma_qpll_wrapper)
    //────────────────────────────────────────────────────────────────────
    input  logic                 qpll0_clk_i,    // QPLL0 输出时钟
    input  logic                 qpll0_refclk_i, // QPLL0 参考时钟
    input  logic                 qpll0_lock_i,   // QPLL0 锁定指示

    //────────────────────────────────────────────────────────────────────
    // 用户时钟 (BUFG_GT 输出, 由 TXOUTCLK/RXOUTCLK 生成)
    //────────────────────────────────────────────────────────────────────
    input  logic                 txusrclk2_i,    // TX 用户时钟 322.265625MHz
    input  logic                 rxusrclk2_i,    // RX 用户时钟 322.265625MHz

    //────────────────────────────────────────────────────────────────────
    // 复位与控制 (pcs_clk 域)
    //────────────────────────────────────────────────────────────────────
    input  logic                 tx_reset_i,     // TX 复位请求 → GTYE4 GTTXRESET
    input  logic                 rx_reset_i,     // RX 复位请求 → GTYE4 GTRXRESET
    input  logic                 tx_userrdy_i,   // TX user ready → GTYE4 TXUSERRDY
    input  logic                 rx_userrdy_i,   // RX user ready → GTYE4 RXUSERRDY
    input  logic [2:0]           loopback_i,     // GTY 内部环回模式 → LOOPBACK[2:0]

    //────────────────────────────────────────────────────────────────────
    // TX 数据接口 (PCS → GTY)
    //────────────────────────────────────────────────────────────────────
    input  logic [DATA_WIDTH-1:0] tx_data_i,     // TX 并行数据 (pcs_clk 域)
    input  logic                  tx_valid_i,    // TX 数据有效
    input  logic [3:0]            tx_charisk_i,  // TX K 字符指示 (RAW 模式固定 0)

    //────────────────────────────────────────────────────────────────────
    // RX 数据接口 (GTY → PCS)
    //────────────────────────────────────────────────────────────────────
    output logic [DATA_WIDTH-1:0] rx_data_o,     // RX 并行数据 (pcs_clk 域)
    output logic                  rx_valid_o,    // RX 数据有效 (同步后)
    output logic [3:0]            rx_charisk_o,  // RX K 字符指示 (RAW 模式固定 0)
    output logic [3:0]            rx_disperr_o,  // RX 8B/10B 差异错误 (RAW 模式固定 0)
    output logic [3:0]            rx_notintable_o, // RX 8B/10B 未在表中 (RAW 模式固定 0)

    //────────────────────────────────────────────────────────────────────
    // 状态输出 (→ pma_reset_controller / pma_link_monitor)
    //────────────────────────────────────────────────────────────────────
    output logic                  gt_pll_locked_o,    // QPLL 锁定 (透传 qpll0_lock_i)
    output logic                  tx_resetdone_o,     // TX 复位完成
    output logic                  rx_resetdone_o,     // RX 复位完成
    output logic                  tx_userrdy_done_o,  // TX user clock ready 确认
    output logic                  rx_userrdy_done_o,  // RX user clock ready 确认
    output logic                  rx_byte_is_aligned_o, // RX 字节对齐
    output logic                  rx_byte_realign_o,    // RX 字节重对齐脉冲
    output logic                  rx_commadet_o,        // RX comma 检测
    output logic                  rx_data_valid_o,      // RX 数据有效 (GTY 内部 PCS 锁定后)
    // MI-065-CR: GT 用户时钟源引出 (顶层经 BUFG_GT 生成统一用户时钟 txusrclk2)
    //   P1-02: TXUSRCLK2 = RXUSRCLK2 = txusrclk2 (RXBUF_EN=TRUE, ppm 差由 RX 缓冲吸收)
    //   TXOUTCLKSEL=RXOUTCLKSEL=TXOUTCLKPMA: 用户时钟 = 线速 ÷ DATA_WIDTH
    //   DATA_WIDTH=32 → 322.265625 MHz (BUFG_GT DIV=1); RXOUTCLK 不参与时钟树
    output logic                  txoutclk_o,          // GTHE4 TXOUTCLK (PMA 并行时钟)
    output logic                  rxoutclk_o           // GTHE4 RXOUTCLK (未使用, 供观测)
);

    //==========================================================================
    // 1. 内部线网声明
    //==========================================================================
    (* DONT_TOUCH = "TRUE" *) logic txoutclk_int;          // GTHE4_CHANNEL TXOUTCLK (MI-059-C2/P2-008: DONT_TOUCH 直接标注, 保留供顶层 BUFG_GT)
    (* DONT_TOUCH = "TRUE" *) logic rxoutclk_int;          // GTHE4_CHANNEL RXOUTCLK (MI-059-C2/P2-008: DONT_TOUCH 直接标注, 保留供顶层 BUFG_GT)

    // GTHE4_CHANNEL 数据/状态线网
    logic [DATA_WIDTH-1:0] gty_rxdata;
    logic                  gty_rxbyteisaligned;
    logic                  gty_rxbyterealign;
    logic                  gty_rxcommadet;
    logic                  gty_rxdatavalid;   // GTY RX 域原始信号
    logic                  gty_rxresetdone;
    logic                  gty_txresetdone;

    // RX 数据有效 CDC 同步链 (GTY RX 域 → pcs_clk 域)
    (* ASYNC_REG = "TRUE" *) logic rx_data_valid_meta;
    (* ASYNC_REG = "TRUE" *) logic rx_data_valid_sync;

    //==========================================================================
    // 2. GTHE4_CHANNEL Primitive 例化
    //    线速率 10.3125 Gbps, 32-bit RAW 模式, QPLL0
    //    LL-R-032: 仅使用 unisim_comp.v 中实际存在的参数/端口
    //    MI-052-G: IBUFDS_GTE4 由 pma_qpll_wrapper 统一例化, 共享 gtrefclk_i
    //    MI-057-B (LL-R-046): GTYE4→GTHE4 (xczu15eg 仅有 GTHE4)
    //==========================================================================
    GTHE4_CHANNEL #(
        // 仿真参数 (综合时 Vivado 自动忽略)
        .SIM_MODE            ("FAST"),
        .SIM_DEVICE          ("ULTRASCALE_PLUS"),
        .SIM_RESET_SPEEDUP   ("TRUE"),

        // 数据位宽 (32-bit RAW 模式)
        .TX_DATA_WIDTH       (32),
        .RX_DATA_WIDTH       (32),

        // TX/RX 缓冲使能
        .TXBUF_EN            ("TRUE"),
        .RXBUF_EN            ("TRUE"),

        // TX/RX 输出分频器 (QPLL0 VCO 10.3125G / 32 = 322.265625MHz)
        .TXOUT_DIV           (4),
        .RXOUT_DIV           (4),

        // 时钟交叉选择
        .TX_XCLK_SEL         ("TXOUT"),
        .RX_XCLK_SEL         ("RXDES"),

        // Comma 对齐 (RAW 模式由 PCS 处理 66B 同步头, GTY 内部禁用)
        .ALIGN_COMMA_WORD    (2)
    ) u_gthe4_channel (
        //────────────────────────────────────────────────────────────────
        // 串行差分端口 (LL-R-046: GTHE4 用 GTHTXP/GTHRXP; GTYE4 用 GTYTXP/GTYRXP)
        //────────────────────────────────────────────────────────────────
        .GTHTXP              (TXP),
        .GTHTXN              (TXN),
        .GTHRXP              (RXP),
        .GTHRXN              (RXN),

        //────────────────────────────────────────────────────────────────
        // 参考时钟输入 (来自 pma_qpll_wrapper 的 IBUFDS_GTE4 输出)
        //────────────────────────────────────────────────────────────────
        .GTREFCLK0           (gtrefclk_i),
        .GTREFCLK1           (1'b0),

        // QPLL 时钟输入 (来自 GTHE4_COMMON)
        .QPLL0CLK            (qpll0_clk_i),
        .QPLL0REFCLK         (qpll0_refclk_i),
        .QPLL0FREQLOCK       (qpll0_lock_i),
        .QPLL1CLK            (1'b0),
        .QPLL1REFCLK         (1'b0),
        .QPLL1FREQLOCK       (1'b0),

        //────────────────────────────────────────────────────────────────
        // 用户时钟输入 (BUFG_GT 输出)
        //────────────────────────────────────────────────────────────────
        .TXUSRCLK            (txusrclk2_i),
        .TXUSRCLK2           (txusrclk2_i),
        .RXUSRCLK            (rxusrclk2_i),
        .RXUSRCLK2           (rxusrclk2_i),

        //────────────────────────────────────────────────────────────────
        // PLL/系统时钟选择 (选择 QPLL0)
        //────────────────────────────────────────────────────────────────
        .TXSYSCLKSEL         (2'b00),    // QPLL0
        .RXSYSCLKSEL         (2'b00),    // QPLL0
        .TXPLLCLKSEL         (2'b00),    // QPLL0
        .RXPLLCLKSEL         (2'b00),    // QPLL0

        //────────────────────────────────────────────────────────────────
        // 输出时钟选择 (供 BUFG_GT 生成用户时钟)
        //────────────────────────────────────────────────────────────────
        .TXOUTCLKSEL         (3'b100),   // TXOUTCLKPMA
        .RXOUTCLKSEL         (3'b100),   // RXOUTCLKPMA
        .TXOUTCLK            (txoutclk_int),
        .RXOUTCLK            (rxoutclk_int),
        .TXOUTCLKFABRIC      (),
        .RXOUTCLKFABRIC      (),
        .TXOUTCLKPCS         (),
        .RXOUTCLKPCS         (),
        .RXRECCLKOUT         (),

        //────────────────────────────────────────────────────────────────
        // 复位 (LL-R-032: GTTXRESET/GTRXRESET)
        //────────────────────────────────────────────────────────────────
        .GTTXRESET           (tx_reset_i),
        .GTRXRESET           (rx_reset_i),
        .GTTXRESETSEL        (1'b0),
        .GTRXRESETSEL        (1'b0),
        .TXUSERRDY           (tx_userrdy_i),
        .RXUSERRDY           (rx_userrdy_i),
        .LOOPBACK            (loopback_i),

        //────────────────────────────────────────────────────────────────
        // TX 数据接口 (RAW 模式, 8B/10B 旁路)
        //────────────────────────────────────────────────────────────────
        .TXDATA              (tx_data_i),
        .TX8B10BEN           (1'b0),     // 端口, 非参数; 0=旁路 8B/10B
        .TX8B10BBYPASS       (4'b0),
        .TXCTRL0            (16'b0),
        .TXCTRL1            (16'b0),
        .TXCTRL2            (8'b0),

        //────────────────────────────────────────────────────────────────
        // RX 数据接口 (RAW 模式)
        //────────────────────────────────────────────────────────────────
        .RXDATA              (gty_rxdata),
        .RX8B10BEN           (1'b0),     // 端口, 非参数; 0=旁路 8B/10B
        .RXBYTEISALIGNED     (gty_rxbyteisaligned),
        .RXBYTEREALIGN       (gty_rxbyterealign),
        .RXCOMMADET          (gty_rxcommadet),
        .RXDATAVALID         (gty_rxdatavalid),
        .RXCTRL0            (),
        .RXCTRL1            (),
        .RXCTRL2            (),
        .RXCTRL3            (),

        //────────────────────────────────────────────────────────────────
        // 状态输出
        //────────────────────────────────────────────────────────────────
        .TXRESETDONE         (gty_txresetdone),
        .RXRESETDONE         (gty_rxresetdone),
        .TXBUFSTATUS         (),
        .RXBUFSTATUS         (),
        .TXPMARESETDONE      (),
        .RXPMARESETDONE      (),
        .TXRATEDONE          (),
        .RXRATEDONE          (),
        .RXCDRLOCK           (),
        .RXPHALIGNDONE       (),
        .RXPHALIGNERR        (),
        .TXPHALIGNDONE       (),
        .TXPHINITDONE        (),
        .TXDLYSRESETDONE     (),
        .RXDLYSRESETDONE     (),
        .TXSYNCDONE          (),
        .RXSYNCDONE          (),
        .TXSYNCOUT           (),
        .RXSYNCOUT           (),
        .PHYSTATUS           (),
        .GTPOWERGOOD         (),

        //────────────────────────────────────────────────────────────────
        // DRP (Dynamic Reconfiguration Port, 未使用)
        //────────────────────────────────────────────────────────────────
        .DRPCLK              (1'b0),
        .DRPEN               (1'b0),
        .DRPWE               (1'b0),
        .DRPADDR             (10'b0),
        .DRPDI               (16'b0),
        .DRPDO               (),
        .DRPRDY              (),

        //────────────────────────────────────────────────────────────────
        // RX CDR / DFE 控制 (默认值)
        //────────────────────────────────────────────────────────────────
        .RXCDRHOLD           (1'b0),
        .RXCDROVRDEN         (1'b0),
        .RXCDRRESET          (1'b0),
        .RXCDRFREQRESET      (1'b0),
        .RXLPMEN             (1'b1),     // LPM 模式 (10G BASE-R 推荐)
        .RXDFEAGCHOLD        (1'b0),
        .RXDFELFHOLD         (1'b0),
        .RXDFELPMRESET       (1'b0),
        .RXDFEXYDEN          (1'b0),
        .RXDFEKHHOLD         (1'b0),
        .RXDFEUTOVRDEN       (1'b0),

        //────────────────────────────────────────────────────────────────
        // RX 延迟/相位对齐 (旁路)
        //────────────────────────────────────────────────────────────────
        .RXDLYBYPASS         (1'b1),
        .RXDLYEN             (1'b0),
        .RXDLYOVRDEN         (1'b0),
        .RXDLYSRESET         (1'b0),
        .RXPHALIGN           (1'b0),
        .RXPHALIGNEN         (1'b0),
        .RXPHDLYPD           (1'b0),
        .RXPHDLYRESET        (1'b0),
        .RXSLIDE             (1'b0),
        .RXPCSRESET          (1'b0),
        .RXBUFRESET          (1'b0),
        .RXPMARESET          (1'b0),
        .RXPD                (2'b00),
        .RXPOLARITY          (1'b0),
        .RXRATE              (3'b000),

        //────────────────────────────────────────────────────────────────
        // TX 延迟/相位对齐 (旁路)
        //────────────────────────────────────────────────────────────────
        .TXDLYBYPASS         (1'b1),
        .TXDLYEN             (1'b0),
        .TXDLYOVRDEN         (1'b0),
        .TXDLYSRESET         (1'b0),
        .TXPHALIGN           (1'b0),
        .TXPHALIGNEN         (1'b0),
        .TXPHDLYPD           (1'b0),
        .TXPHDLYRESET        (1'b0),
        .TXPHINIT            (1'b0),
        .TXPCSRESET          (1'b0),
        .TXPMARESET          (1'b0),
        .TXPD                (2'b00),
        .TXPOLARITY          (1'b0),
        .TXRATE              (3'b000),
        .TXINHIBIT           (1'b0),
        .TXDIFFCTRL          (5'b0),
        .TXPRECURSOR         (5'b0),
        .TXPOSTCURSOR        (5'b0),
        .TXMAINCURSOR        (7'b0),

        //────────────────────────────────────────────────────────────────
        // 保留端口 (LL-R-032: 仅 GTRSVD/PCSRSVDIN/TSTIN 存在)
        //────────────────────────────────────────────────────────────────
        .GTRSVD              (16'b0),
        .PCSRSVDIN           (16'b0),
        .TSTIN               (20'b0),

        //────────────────────────────────────────────────────────────────
        // CPLL (未使用, 使用 QPLL0)
        //────────────────────────────────────────────────────────────────
        .CPLLREFCLKSEL       (3'b001),
        .CPLLLOCKEN          (1'b0),
        .CPLLPD              (1'b1),
        .CPLLRESET           (1'b1),
        .CPLLLOCKDETCLK      (1'b0),

        //────────────────────────────────────────────────────────────────
        // 其他控制 (未使用)
        //────────────────────────────────────────────────────────────────
        .CFGRESET            (1'b0),
        .RESETOVRD           (1'b0),
        .RXOOBRESET          (1'b0),
        .RXOSCALRESET        (1'b0),
        .RXOSHOLD            (1'b0),
        .RXOSOVRDEN          (1'b0),
        .RXCOMMADETEN        (1'b0),
        .RXMCOMMAALIGNEN     (1'b0),
        .RXPCOMMAALIGNEN     (1'b0),
        .EYESCANRESET        (1'b0),
        .EYESCANTRIGGER      (1'b0),
        .TXDETECTRX          (1'b0),
        .TXELECIDLE          (1'b0),
        .RXELECIDLEMODE      (2'b00),
        .RXPRBSCNTRESET      (1'b0),
        .RXPRBSSEL           (4'b0),
        .TXPRBSFORCEERR      (1'b0),
        .TXPRBSSEL           (4'b0),
        .DMONITORCLK         (1'b0),
        .DMONFIFORESET       (1'b0),
        .RXGEARBOXSLIP       (1'b0),
        .RXCKCALRESET        (1'b0),
        .RXCKCALSTART        (1'b0),
        .TXDCCRESET          (1'b0),
        .TXDCCFORCESTART     (1'b0)
    );

    //==========================================================================
    // 4. GT 用户时钟引出 (MI-065-CR)
    //    MI-059-C2 / P2-008: DONT_TOUCH 已直接标注在信号声明处 (行 93-94),
    //      不再用 logic 变量模拟 keep wire。
    //    MI-065-CR: 原顶层直接用板级 pcs_clk 作 TXUSRCLK2/RXUSRCLK2, 与 GT 实际
    //      用户时钟无关。现将 TXOUTCLK 引出到顶层, 由 BUFG_GT 生成统一用户时钟
    //      txusrclk2 后回灌本模块 TXUSRCLK2/RXUSRCLK2 与 PCS 逻辑 (P1-02)。
    //      RXOUTCLK 一并引出仅供观测, 不参与时钟树。
    //==========================================================================
    assign txoutclk_o = txoutclk_int;
    assign rxoutclk_o = rxoutclk_int;

    //==========================================================================
    // 5. 输出寄存器 (改善时序, 隔离 GTHE4 primitive 输出与下游 PCS)
    //    MI-058-C2 / P1-013: 添加异步复位 (统一复位约定, GJB 7400)
    //      rx_reset_i 为 GTHE4 GTRXRESET (高有效), 直接作为 RX 域异步复位
    //==========================================================================
    always_ff @(posedge rxusrclk2_i or posedge rx_reset_i) begin
        if (rx_reset_i) begin
            rx_data_o            <= '0;
            rx_byte_is_aligned_o <= 1'b0;
            rx_byte_realign_o    <= 1'b0;
            rx_commadet_o        <= 1'b0;
        end else begin
            rx_data_o            <= gty_rxdata;
            rx_byte_is_aligned_o <= gty_rxbyteisaligned;
            rx_byte_realign_o    <= gty_rxbyterealign;
            rx_commadet_o        <= gty_rxcommadet;
        end
    end

    // RAW 模式下 8B/10B 相关信号固定 0 (GTHE4_CHANNEL 无这些端口)
    assign rx_charisk_o    = 4'b0;
    assign rx_disperr_o    = 4'b0;
    assign rx_notintable_o = 4'b0;

    //==========================================================================
    // 6. RX 数据有效 CDC 同步链 (GTY RX 域 → RXUSRCLK2 域)
    //    MI-058-C2 / P1-012: 同步链从 txusrclk2 改为 rxusrclk2
    //      原设计 rx_data_o 在 rxusrclk2 域, rx_valid_o 在 txusrclk2 域
    //      数据与有效信号跨域不同步, 违反 GJB 7400 CDC
    //      修复: 均在 rxusrclk2 域, 下游 PCS 负责进一步 CDC
    //    MI-058-C2 / P1-013: 添加异步复位 (统一复位约定)
    //    Detailed_Design §9.2.6 设计要点 2: 2FF 同步 + ASYNC_REG
    //==========================================================================
    always_ff @(posedge rxusrclk2_i or posedge rx_reset_i) begin
        if (rx_reset_i) begin
            rx_data_valid_meta <= 1'b0;
            rx_data_valid_sync <= 1'b0;
        end else begin
            rx_data_valid_meta <= gty_rxdatavalid;   // GTY RX 域
            rx_data_valid_sync <= rx_data_valid_meta;
        end
    end
    assign rx_valid_o       = rx_data_valid_sync;
    assign rx_data_valid_o  = gty_rxdatavalid;   // 原始信号透传 (供监控)

    //==========================================================================
    // 7. 状态输出透传
    //==========================================================================
    assign gt_pll_locked_o    = qpll0_lock_i;
    assign tx_resetdone_o     = gty_txresetdone;
    assign rx_resetdone_o     = gty_rxresetdone;
    assign tx_userrdy_done_o  = gty_txresetdone;
    assign rx_userrdy_done_o  = gty_rxresetdone;

    //==========================================================================
    // 8. SVA 断言 (仅 XSIM 仿真启用)
    //==========================================================================
`ifdef XSIM
    // SVA-1: tx_resetdone 有效时, QPLL 必须已锁定
    //   tx_reset_i 与 GTTXRESET 同极性 (高有效), 复位期间断言不检查
    assert property (@(posedge txusrclk2_i) disable iff (tx_reset_i)
        tx_resetdone_o |-> gt_pll_locked_o);

    // SVA-2: rx_resetdone 有效时, QPLL 必须已锁定
    assert property (@(posedge rxusrclk2_i) disable iff (rx_reset_i)
        rx_resetdone_o |-> gt_pll_locked_o);

    // COVER: TX 复位完成序列
    cover property (@(posedge txusrclk2_i) disable iff (tx_reset_i)
        !tx_resetdone_o ##[1:100] tx_resetdone_o);

    // COVER: RX 数据有效序列
    cover property (@(posedge rxusrclk2_i) disable iff (rx_reset_i)
        rx_resetdone_o ##[1:50] rx_valid_o);
`endif

endmodule
