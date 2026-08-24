`timescale 1ns / 1ps
//==============================================================================
// pma_qpll_wrapper.sv — GTHE4_COMMON (QPLL0) Primitive 封装
// MI-052-B | CRT-004 整改: QPLL0 供 GTHE4_CHANNEL 使用
// MI-057-B | CRT-103 整改: GTYE4→GTHE4 (xczu15eg 仅有 GTHE4, 无 GTYE4)
//
// 线速率: 10.3125 Gbps (10G Ethernet)
// 参考时钟: 322.265625 MHz
// QPLL0 配置: FBDIV=66, REFCLK_DIV=1
//
// 参考: Vivado 2020.2 unisim GTHE4_COMMON.v 实际端口定义
// LL-R-046: xczu15eg-ffvb1156-2-i 有 GTHE4(7cm), 无 GTYE4
//==============================================================================
module pma_qpll_wrapper (
    //────────────────────────────────────────────────────────────────────
    // 参考时钟 (差分输入,来自 PCB 晶振)
    //────────────────────────────────────────────────────────────────────
    input  logic GTREFCLKP,        // QPLL 参考时钟差分正端
    input  logic GTREFCLKN,        // QPLL 参考时钟差分负端

    //────────────────────────────────────────────────────────────────────
    // 复位与控制
    //────────────────────────────────────────────────────────────────────
    input  logic qpll0_reset_i,    // QPLL0 复位 (active high)
    input  logic qpll0_pd_i,       // QPLL0 Power Down (active high)

    //────────────────────────────────────────────────────────────────────
    // QPLL0 输出 (→ GTHE4_CHANNEL)
    //────────────────────────────────────────────────────────────────────
    output logic qpll0_clk_o,      // QPLL0 输出时钟 → GTHE4 QPLL0CLK
    output logic qpll0_refclk_o,   // QPLL0 参考时钟 → GTHE4 QPLL0REFCLK
    output logic qpll0_lock_o,     // QPLL0 锁定指示

    //────────────────────────────────────────────────────────────────────
    // IBUFDS_GTE4 输出 (→ GTHE4_CHANNEL GTREFCLK0, MI-052-G 共享)
    //────────────────────────────────────────────────────────────────────
    output logic gtrefclk_o        // IBUFDS_GTE4 单端输出 (供 GTHE4_CHANNEL)
);

    //==========================================================================
    // 1. 内部线网
    //==========================================================================
    logic gtrefclk_int;            // IBUFDS_GTE4 输出
    logic qpll0_lock_int;
    logic qpll0outclk_int;
    logic qpll0outrefclk_int;

    //==========================================================================
    // 2. IBUFDS_GTE4 — 参考时钟差分输入缓冲
    //==========================================================================
    IBUFDS_GTE4 ibufds_gtrefclk (
        .O      (gtrefclk_int),
        .ODIV2  (),
        .CEB    (1'b0),
        .I      (GTREFCLKP),
        .IB     (GTREFCLKN)
    );

    //==========================================================================
    // 3. GTHE4_COMMON Primitive 例化
    //    QPLL0: 10.3125 Gbps, refclk 322.265625 MHz, FBDIV=66
    //    使用 Vivado 2020.2 unisim GTHE4_COMMON.v 实际端口名
    //    MI-057-B (LL-R-046): GTYE4→GTHE4 (xczu15eg 仅有 GTHE4)
    //==========================================================================
    GTHE4_COMMON #(
        // QPLL0 反馈分频 (66 → VCO 10.6266G with 322.265625M refclk)
        .QPLL0_FBDIV         (66),
        .QPLL0_FBDIV_G3      (80),
        .AEN_QPLL0_FBDIV     (1'b1),

        // QPLL0 参考时钟分频 (1 → 不分频)
        .QPLL0_REFCLK_DIV    (1),

        // QPLL0 锁定检测配置
        .QPLL0_LOCK_CFG      (16'h01E8),
        .QPLL0_LOCK_CFG_G3   (16'h21E8),

        // QPLL0 CP (Charge Pump) / LPF (Loop Filter)
        .QPLL0_CP            (10'b0000011111),
        .QPLL0_CP_G3         (10'b0000011111),
        .QPLL0_LPF           (10'b1011111111),
        .QPLL0_LPF_G3        (10'b1111111111),

        // QPLL0 配置寄存器 (UG580 推荐值, 10G BASE-R)
        .QPLL0_CFG0          (16'h391C),
        .QPLL0_CFG1          (16'h0000),
        .QPLL0_CFG1_G3       (16'h0020),
        .QPLL0_CFG2          (16'h0F80),
        .QPLL0_CFG2_G3       (16'h0F80),
        .QPLL0_CFG3          (16'h0120),
        .QPLL0_CFG4          (16'h0002),

        // QPLL0 初始化配置
        .QPLL0_INIT_CFG0     (16'h0000),
        .QPLL0_INIT_CFG1     (8'h00),

        // QPLL0 SDM (Sigma-Delta Modulator) 配置
        .QPLL0_SDM_CFG0      (16'h0040),
        .QPLL0_SDM_CFG1      (16'h0000),
        .QPLL0_SDM_CFG2      (16'h0000),

        // QPLL0 输出速率
        .QPLL0CLKOUT_RATE    ("FULL"),

        // QPLL0 其他
        .QPLL0_PCI_EN        (1'b0),
        .QPLL0_RATE_SW_USE_DRP (1'b0),

        // QPLL1 配置 (未使用, 保留默认值)
        .QPLL1_FBDIV         (66),
        .QPLL1_FBDIV_G3      (80),
        .AEN_QPLL1_FBDIV     (1'b1),
        .QPLL1_REFCLK_DIV    (1),
        .QPLL1_LOCK_CFG      (16'h01E8),
        .QPLL1_LOCK_CFG_G3   (16'h21E8),
        .QPLL1_CP            (10'b0000011111),
        .QPLL1_CP_G3         (10'b0000011111),
        .QPLL1_LPF           (10'b1011111111),
        .QPLL1_LPF_G3        (10'b1111111111),
        .QPLL1_CFG0          (16'h691C),
        .QPLL1_CFG1          (16'h0020),
        .QPLL1_CFG1_G3       (16'h0020),
        .QPLL1_CFG2          (16'h0F80),
        .QPLL1_CFG2_G3       (16'h0F80),
        .QPLL1_CFG3          (16'h0120),
        .QPLL1_CFG4          (16'h0002),
        .QPLL1_INIT_CFG0     (16'h0000),
        .QPLL1_INIT_CFG1     (8'h00),
        .QPLL1_SDM_CFG0      (16'h0000),
        .QPLL1_SDM_CFG1      (16'h0000),
        .QPLL1_SDM_CFG2      (16'h0000),
        .QPLL1CLKOUT_RATE    ("FULL"),
        .QPLL1_PCI_EN        (1'b0),
        .QPLL1_RATE_SW_USE_DRP (1'b0),

        // BIAS / COMMON / POR 配置
        .BIAS_CFG0           (16'h0000),
        .BIAS_CFG1           (16'h0000),
        .BIAS_CFG2           (16'h0000),
        .BIAS_CFG3           (16'h0000),
        .BIAS_CFG4           (16'h0000),
        .BIAS_CFG_RSVD       (16'h0000),
        .COMMON_CFG0         (16'h0000),
        .COMMON_CFG1         (16'h0000),
        .POR_CFG             (16'h0000),
        .PPF0_CFG            (16'h0F00),
        .PPF1_CFG            (16'h0F00),

        // 保留属性
        .RSVD_ATTR0          (16'h0000),
        .RSVD_ATTR1          (16'h0000),
        .RSVD_ATTR2          (16'h0000),
        .RSVD_ATTR3          (16'h0000),

        // RXRECCLK 选择
        .RXRECCLKOUT0_SEL    (2'b00),
        .RXRECCLKOUT1_SEL    (2'b00),

        // SARC (SAR ADC) 配置
        .SARC_ENB            (1'b0),
        .SARC_SEL            (1'b0)
    ) u_gthe4_common (
        //────────────────────────────────────────────────────────────────
        // 输出 (QPLL0)
        //────────────────────────────────────────────────────────────────
        .QPLL0OUTCLK          (qpll0outclk_int),
        .QPLL0OUTREFCLK       (qpll0outrefclk_int),
        .QPLL0LOCK            (qpll0_lock_int),
        .QPLL0FBCLKLOST       (),
        .QPLL0REFCLKLOST      (),

        //────────────────────────────────────────────────────────────────
        // 输出 (QPLL1, 未使用)
        //────────────────────────────────────────────────────────────────
        .QPLL1OUTCLK          (),
        .QPLL1OUTREFCLK       (),
        .QPLL1LOCK            (),
        .QPLL1FBCLKLOST       (),
        .QPLL1REFCLKLOST      (),

        //────────────────────────────────────────────────────────────────
        // 输出 (其他)
        //────────────────────────────────────────────────────────────────
        .DRPDO                (),
        .DRPRDY               (),
        .PMARSVDOUT0          (),
        .PMARSVDOUT1          (),
        .QPLLDMONITOR0        (),
        .QPLLDMONITOR1        (),
        .REFCLKOUTMONITOR0    (),
        .REFCLKOUTMONITOR1    (),
        .RXRECCLK0SEL         (),
        .RXRECCLK1SEL         (),
        .SDM0FINALOUT         (),
        .SDM0TESTDATA         (),
        .SDM1FINALOUT         (),
        .SDM1TESTDATA         (),
        // LL-R-047: GTHE4_COMMON 无 UB* 端口 (UB* 仅 GTYE4_COMMON 独有)
        // 移除: UBDADDR/UBDEN/UBDI/UBDWE/UBMDMTDO/UBRSVDOUT/UBTXUART (MI-057-B)
        .TCONGPO              (),
        .TCONRSVDOUT0         (),

        //────────────────────────────────────────────────────────────────
        // 输入: 参考时钟 (GTREFCLK00 = 差分缓冲后的 gtrefclk_int)
        //────────────────────────────────────────────────────────────────
        .GTREFCLK00           (gtrefclk_int),
        .GTREFCLK01           (1'b0),
        .GTREFCLK10           (1'b0),
        .GTREFCLK11           (1'b0),
        .GTGREFCLK0           (1'b0),
        .GTGREFCLK1           (1'b0),
        .GTNORTHREFCLK00      (1'b0),
        .GTNORTHREFCLK01      (1'b0),
        .GTNORTHREFCLK10      (1'b0),
        .GTNORTHREFCLK11      (1'b0),
        .GTSOUTHREFCLK00      (1'b0),
        .GTSOUTHREFCLK01      (1'b0),
        .GTSOUTHREFCLK10      (1'b0),
        .GTSOUTHREFCLK11      (1'b0),

        //────────────────────────────────────────────────────────────────
        // 输入: QPLL0 控制
        //────────────────────────────────────────────────────────────────
        .QPLL0RESET           (qpll0_reset_i),
        .QPLL0PD              (qpll0_pd_i),
        .QPLL0REFCLKSEL       (3'b001),   // 选择 GTREFCLK00
        .QPLL0FBDIV           (8'd66),    // FBDIV 端口 (与参数一致)
        .QPLL0LOCKDETCLK      (1'b0),
        .QPLL0LOCKEN          (1'b1),
        .QPLL0CLKRSVD0        (1'b0),
        .QPLL0CLKRSVD1        (1'b0),

        //────────────────────────────────────────────────────────────────
        // 输入: QPLL1 控制 (未使用, 复位+PD)
        //────────────────────────────────────────────────────────────────
        .QPLL1RESET           (1'b1),
        .QPLL1PD              (1'b1),
        .QPLL1REFCLKSEL       (3'b000),
        .QPLL1FBDIV           (8'd66),
        .QPLL1LOCKDETCLK      (1'b0),
        .QPLL1LOCKEN          (1'b0),
        .QPLL1CLKRSVD0        (1'b0),
        .QPLL1CLKRSVD1        (1'b0),

        //────────────────────────────────────────────────────────────────
        // 输入: PCIe 速率 (未使用)
        //────────────────────────────────────────────────────────────────
        .PCIERATEQPLL0        (3'b000),
        .PCIERATEQPLL1        (3'b000),

        //────────────────────────────────────────────────────────────────
        // 输入: DRP (Dynamic Reconfiguration Port, 未使用)
        //────────────────────────────────────────────────────────────────
        .DRPCLK                (1'b0),
        .DRPEN                 (1'b0),
        .DRPWE                 (1'b0),
        .DRPADDR               (16'b0),
        .DRPDI                 (16'b0),

        //────────────────────────────────────────────────────────────────
        // 输入: BIAS (Bias Circuit)
        //────────────────────────────────────────────────────────────────
        .BGBYPASSB             (1'b1),
        .BGMONITORENB          (1'b1),
        .BGPDB                 (1'b1),
        .BGRCALOVRD            (5'b0),
        .BGRCALOVRDENB         (1'b1),
        .RCALENB               (1'b1),

        //────────────────────────────────────────────────────────────────
        // 输入: 保留端口
        //────────────────────────────────────────────────────────────────
        .PMARSVD0              (8'b0),
        .PMARSVD1              (8'b0),
        .QPLLRSVD1             (8'b0),
        .QPLLRSVD2             (5'b0),
        .QPLLRSVD3             (5'b0),
        .QPLLRSVD4             (8'b0),

        //────────────────────────────────────────────────────────────────
        // 输入: SDM (未使用)
        //────────────────────────────────────────────────────────────────
        .SDM0DATA              (25'b0),
        .SDM0RESET             (1'b0),
        .SDM0TOGGLE            (1'b0),
        .SDM0WIDTH             (2'b0),
        .SDM1DATA              (25'b0),
        .SDM1RESET             (1'b0),
        .SDM1TOGGLE            (1'b0),
        .SDM1WIDTH             (2'b0),

        //────────────────────────────────────────────────────────────────
        // 输入: TCON (Test Controller, GTHE4_COMMON 独有, 未使用)
        // LL-R-047: GTHE4_COMMON 用 TCON* 替代 GTYE4_COMMON 的 UB*
        //────────────────────────────────────────────────────────────────
        .TCONGPI               (10'b0),
        .TCONPOWERUP           (1'b0),
        .TCONRESET             (2'b0),
        .TCONRSVDIN1           (2'b0)
    );

    //==========================================================================
    // 4. 输出
    //    MI-059-C2 / P2-008: 移除冗余 keep 变量 (信号已驱动 assign 输出, 无需 DONT_TOUCH 模拟)
    //==========================================================================
    assign qpll0_clk_o    = qpll0outclk_int;
    assign qpll0_refclk_o = qpll0outrefclk_int;
    assign qpll0_lock_o   = qpll0_lock_int;
    assign gtrefclk_o     = gtrefclk_int;   // MI-052-G: 共享 IBUFDS_GTE4 输出

    //==========================================================================
    // 5. SVA 断言 (仅 XSIM 仿真启用)
    //==========================================================================
`ifdef XSIM
    // SVA-1: QPLL0 锁定后保持 (除非复位或 PD)
    assert property (@(posedge gtrefclk_int) disable iff (qpll0_reset_i || qpll0_pd_i)
        qpll0_lock_o |=> qpll0_lock_o);

    // COVER: QPLL0 锁定序列
    cover property (@(posedge gtrefclk_int) disable iff (qpll0_reset_i)
        !qpll0_lock_o ##[1:200] qpll0_lock_o);
`endif

endmodule
