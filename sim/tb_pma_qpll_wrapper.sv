`timescale 1ns / 1ps
//=============================================================================
// tb_pma_qpll_wrapper.sv — pma_qpll_wrapper (GTHE4_COMMON / QPLL0) 可判定 TB
// DUT: rtl/pma/pma_qpll_wrapper.sv
//
// 用例 (全部有明确期望):
//   TC-1 复位期间 (qpll0_reset_i=1) qpll0_lock_o 恒为 0
//   TC-2 复位期间 qpll0_clk_o 不翻转 (保持 0)
//   TC-3 复位释放后 <= 200 个参考时钟周期内 qpll0_lock_o 有效
//   TC-4 锁定后 qpll0_clk_o 持续翻转 (窗口内上升沿计数 >= 10)
//   TC-5 锁定后 qpll0_refclk_o 持续翻转 (窗口内上升沿计数 >= 10)
//   TC-6 gtrefclk_o 跟随参考时钟 (窗口内上升沿计数 >= 10)
//   TC-7 qpll0_pd_i 置位后 lock 掉锁, 且输出时钟停止翻转
//   TC-8 qpll0_pd_i 清零后 lock 恢复
//   TC-9 再次复位后 lock 归零
//   TC-10 复位释放期间所有输出无 X
//
// 实现说明 (重要):
//   1. 当前 rtl/pma/pma_qpll_wrapper.sv **没有** `ifdef XSIM/BEHAVIORAL 行为
//      分支, 它直接例化 IBUFDS_GTE4 与 GTHE4_COMMON 两个 unisim/secureip
//      原语 (只有 SVA 部分带 `ifdef XSIM)。XSim 里这些原语需要 unisim +
//      secureip 库, 行为模式下无法保证产生 lock。
//      因此本 TB 在 `ifdef BEHAVIORAL 下自带最小行为级占位模型
//      (IBUFDS_GTE4 / GTHE4_COMMON), 使 DUT 可以在不依赖 secureip 的情况下
//      完成可判定仿真; DUT 源码未做任何修改。
//   2. 占位模型只模拟"原语对 QPLL0RESET / QPLL0PD / QPLL0LOCKEN 的响应":
//      复位或 PD 期间 lock=0 且输出时钟为 0; 释放后计 64 个参考时钟沿锁定;
//      锁定后 QPLL0OUTCLK/QPLL0OUTREFCLK 每个参考沿翻转一次。因此本 TB
//      验证的是 DUT 的**连线与极性** (qpll0_reset_i→QPLL0RESET,
//      qpll0_pd_i→QPLL0PD, QPLL0LOCK/OUTCLK/OUTREFCLK→输出端口,
//      GTREFCLK00→IBUFDS_GTE4)。
//   3. 必须真实 GTY/GTY 硬件或 unisim+secureip 才能验证的项目:
//      - 真实锁定时间与 QPLL0_LOCK_CFG/LOCK_CFG_G3 门限
//      - FBDIV=66 / REFCLK_DIV=1 与 322.265625MHz 参考时钟组合出的实际
//        输出频率 (10.3125Gbps 线速率) 与抖动、相位噪声
//      - REFCLKLOST/FBCLKLOST 在参考时钟丢失时的行为
//      - DRP/SDM/BIAS 相关配置路径、SARC、PCIe 速率配置
//=============================================================================

module tb_pma_qpll_wrapper;

    localparam real REFCLK_HALF = 1.5515;   // 322.265625 MHz 半周期 (ns)
    localparam int  LOCK_MAX_CYC = 200;     // 复位/PD 释放后最大允许锁定周期数

    //---------------------------------------------------------------
    // DUT 接口
    //---------------------------------------------------------------
    logic refclk_p;
    logic refclk_n;
    logic qpll0_reset;
    logic qpll0_pd;
    wire  qpll0_clk;
    wire  qpll0_refclk;
    wire  qpll0_lock;
    wire  gtrefclk_o;

    //---------------------------------------------------------------
    // 计分/监测
    //---------------------------------------------------------------
    int   tc_pass = 0;
    int   tc_fail = 0;
    int   tc_total = 0;

    int   clk_edge_cnt      = 0;
    int   refclk_edge_cnt   = 0;
    int   gtrefclk_edge_cnt = 0;
    int   lock_nonzero_in_reset = 0;
    int   clk_high_in_reset     = 0;
    int   x_err                 = 0;
    int   lock_latency          = 0;
    bit   mon_en                = 1'b0;

    `define TC_CHECK(cond, msg) \
        begin \
            tc_total = tc_total + 1; \
            if (cond) begin \
                $display("[CASE-%0d] PASS: %s", tc_total, msg); \
                tc_pass = tc_pass + 1; \
            end else begin \
                $display("[CASE-%0d] FAIL: %s", tc_total, msg); \
                tc_fail = tc_fail + 1; \
            end \
        end

    //---------------------------------------------------------------
    // DUT
    //---------------------------------------------------------------
    pma_qpll_wrapper dut (
        .GTREFCLKP     (refclk_p),
        .GTREFCLKN     (refclk_n),
        .qpll0_reset_i (qpll0_reset),
        .qpll0_pd_i    (qpll0_pd),
        .qpll0_clk_o   (qpll0_clk),
        .qpll0_refclk_o(qpll0_refclk),
        .qpll0_lock_o  (qpll0_lock),
        .gtrefclk_o    (gtrefclk_o)
    );

    //---------------------------------------------------------------
    // 参考时钟 (差分)
    //---------------------------------------------------------------
    initial begin
        refclk_p = 1'b0;
        refclk_n = 1'b1;
    end

    always #(REFCLK_HALF) begin
        refclk_p = ~refclk_p;
        refclk_n = ~refclk_p;
    end

    //---------------------------------------------------------------
    // 翻转计数
    //---------------------------------------------------------------
    always @(posedge qpll0_clk)      clk_edge_cnt      = clk_edge_cnt + 1;
    always @(posedge qpll0_refclk)   refclk_edge_cnt   = refclk_edge_cnt + 1;
    always @(posedge gtrefclk_o)     gtrefclk_edge_cnt = gtrefclk_edge_cnt + 1;

    //---------------------------------------------------------------
    // 逐拍监测 (mon_en: 跳过时间 0 的未初始化状态;
    //   rst_pd_d: 上一拍处于复位/PD 的标志, 用于跳过置位当拍 — 该拍原语
    //   仍输出锁定值 (与非阻塞赋值同拍读), 不是真实违例)
    //---------------------------------------------------------------
    logic rst_pd_d = 1'b0;

    always @(posedge refclk_p)
        rst_pd_d <= (qpll0_reset === 1'b1) || (qpll0_pd === 1'b1);

    always @(posedge refclk_p) begin
        if (mon_en) begin
            if (rst_pd_d) begin
                if (qpll0_lock !== 1'b0)
                    lock_nonzero_in_reset = lock_nonzero_in_reset + 1;
                if (qpll0_clk !== 1'b0)
                    clk_high_in_reset = clk_high_in_reset + 1;
            end else if ($isunknown(qpll0_lock) || $isunknown(qpll0_clk) ||
                         $isunknown(qpll0_refclk) || $isunknown(gtrefclk_o)) begin
                x_err = x_err + 1;
            end
        end
    end

    //---------------------------------------------------------------
    // 任务: 等待锁定 (最多 max_cyc 个参考时钟周期, 不死等)
    //---------------------------------------------------------------
    task automatic wait_lock(input int max_cyc);
        int t;
        t = 0;
        while (qpll0_lock !== 1'b1 && t < max_cyc) begin
            @(posedge refclk_p);
            #0.1;
            t = t + 1;
        end
        lock_latency = t;
    endtask

    //---------------------------------------------------------------
    // 主流程
    //---------------------------------------------------------------
    int clk_mark;
    int ref_mark;
    int gt_mark;

    initial begin
        $display("============================================================");
        $display(" pma_qpll_wrapper — PASS/FAIL Testbench (QPLL0 / GTHE4_COMMON)");
        $display(" refclk = 322.265625 MHz (sim), BEHAVIORAL 占位原语模型");
        $display("============================================================");

        qpll0_reset = 1'b1;
        qpll0_pd    = 1'b0;

        repeat (10) @(posedge refclk_p);
        mon_en = 1'b1;

        //====================== TC-1/2: 复位期间 =====================
        repeat (40) @(posedge refclk_p);
        #0.1;
        `TC_CHECK(qpll0_lock === 1'b0 && lock_nonzero_in_reset == 0,
                  "复位期间 qpll0_lock_o 恒为 0")
        `TC_CHECK(qpll0_clk === 1'b0 && clk_high_in_reset == 0 && clk_edge_cnt == 0,
                  "复位期间 qpll0_clk_o 保持 0 (不翻转)")

        //====================== TC-3: 释放后锁定 =====================
        @(posedge refclk_p);
        #0.2 qpll0_reset = 1'b0;
        wait_lock(LOCK_MAX_CYC);
        $display("[INFO] lock latency = %0d refclk cycles (max %0d)", lock_latency, LOCK_MAX_CYC);
        `TC_CHECK(qpll0_lock === 1'b1 && lock_latency <= LOCK_MAX_CYC,
                  "复位释放后 lock 在允许周期内有效")

        //====================== TC-4/5/6: 锁定后时钟翻转 =============
        clk_mark = clk_edge_cnt;
        ref_mark = refclk_edge_cnt;
        gt_mark  = gtrefclk_edge_cnt;
        repeat (40) @(posedge refclk_p);
        `TC_CHECK(clk_edge_cnt - clk_mark >= 10,
                  "锁定后 qpll0_clk_o 持续翻转 (>=10 个上升沿/40 参考周期)")
        `TC_CHECK(refclk_edge_cnt - ref_mark >= 10,
                  "锁定后 qpll0_refclk_o 持续翻转 (>=10 个上升沿/40 参考周期)")
        `TC_CHECK(gtrefclk_edge_cnt - gt_mark >= 10,
                  "gtrefclk_o 跟随参考时钟翻转")

        //====================== TC-7: PD 掉锁 ========================
        @(posedge refclk_p);
        #0.2 qpll0_pd = 1'b1;
        repeat (6) @(posedge refclk_p);
        #0.1;
        `TC_CHECK(qpll0_lock === 1'b0,
                  "qpll0_pd_i 置位后 lock 掉锁")
        clk_mark = clk_edge_cnt;
        repeat (20) @(posedge refclk_p);
        `TC_CHECK(clk_edge_cnt == clk_mark,
                  "PD 期间 qpll0_clk_o 停止翻转")

        //====================== TC-8: PD 清零恢复 ====================
        @(posedge refclk_p);
        #0.2 qpll0_pd = 1'b0;
        wait_lock(LOCK_MAX_CYC);
        $display("[INFO] re-lock latency = %0d refclk cycles", lock_latency);
        `TC_CHECK(qpll0_lock === 1'b1 && lock_latency <= LOCK_MAX_CYC,
                  "qpll0_pd_i 清零后 lock 恢复")

        //====================== TC-9: 复位再次拉低 ==================
        @(posedge refclk_p);
        #0.2 qpll0_reset = 1'b1;
        repeat (6) @(posedge refclk_p);
        #0.1;
        `TC_CHECK(qpll0_lock === 1'b0,
                  "再次复位后 lock 归零")

        //====================== TC-10: 无 X =========================
        $display("[INFO] x_err=%0d lock_nonzero_in_reset=%0d clk_high_in_reset=%0d",
                 x_err, lock_nonzero_in_reset, clk_high_in_reset);
        `TC_CHECK(x_err == 0,
                  "复位释放期间所有输出无 X")

        $display("============================================================");
        $display("SUMMARY: PASS=%0d / FAIL=%0d / TOTAL=%0d", tc_pass, tc_fail, tc_total);
        if (tc_fail == 0 && tc_pass == tc_total) begin
            $display("RESULT: PASS");
        end else begin
            $display("RESULT: FAIL");
            $fatal(1);
        end
        $display("============================================================");
        $finish;
    end

    // 绝对超时保护
    initial begin
        #500000;
        $display("[WATCHDOG] 仿真超时 (500us): QPLL 未锁定");
        $display("RESULT: FAIL");
        $fatal(1);
    end

endmodule

//=============================================================================
// BEHAVIORAL 模式下的 unisim 原语行为级占位模型
//   - 仅用于仿真 (XSim BEHAVIORAL), 综合路径不含本段
//   - 端口/参数名与 Vivado 2020.2 unisim GTHE4_COMMON / IBUFDS_GTE4 一致,
//     保证 pma_qpll_wrapper 无需修改即可例化
//   - 真实锁定时间/频率/抖动需真实 GTY 环境 (见文件头说明 3)
//=============================================================================
`ifdef BEHAVIORAL

module IBUFDS_GTE4 (
    input  logic I,
    input  logic IB,
    input  logic CEB,
    output logic O,
    output logic ODIV2
);
    // CEB 为 active-high 使能屏蔽; 本工程固定接 0
    assign O     = CEB ? 1'b0 : I;
    assign ODIV2 = 1'b0;
endmodule

module GTHE4_COMMON #(
    parameter QPLL0_FBDIV = 0, QPLL0_FBDIV_G3 = 0, AEN_QPLL0_FBDIV = 0,
    parameter QPLL0_REFCLK_DIV = 0, QPLL0_LOCK_CFG = 0, QPLL0_LOCK_CFG_G3 = 0,
    parameter QPLL0_CP = 0, QPLL0_CP_G3 = 0, QPLL0_LPF = 0,
    parameter QPLL0_LPF_G3 = 0, QPLL0_CFG0 = 0, QPLL0_CFG1 = 0,
    parameter QPLL0_CFG1_G3 = 0, QPLL0_CFG2 = 0, QPLL0_CFG2_G3 = 0,
    parameter QPLL0_CFG3 = 0, QPLL0_CFG4 = 0, QPLL0_INIT_CFG0 = 0,
    parameter QPLL0_INIT_CFG1 = 0, QPLL0_SDM_CFG0 = 0, QPLL0_SDM_CFG1 = 0,
    parameter QPLL0_SDM_CFG2 = 0, QPLL0CLKOUT_RATE = "FULL", QPLL0_PCI_EN = 0,
    parameter QPLL0_RATE_SW_USE_DRP = 0, QPLL1_FBDIV = 0, QPLL1_FBDIV_G3 = 0,
    parameter AEN_QPLL1_FBDIV = 0, QPLL1_REFCLK_DIV = 0, QPLL1_LOCK_CFG = 0,
    parameter QPLL1_LOCK_CFG_G3 = 0, QPLL1_CP = 0, QPLL1_CP_G3 = 0,
    parameter QPLL1_LPF = 0, QPLL1_LPF_G3 = 0, QPLL1_CFG0 = 0,
    parameter QPLL1_CFG1 = 0, QPLL1_CFG1_G3 = 0, QPLL1_CFG2 = 0,
    parameter QPLL1_CFG2_G3 = 0, QPLL1_CFG3 = 0, QPLL1_CFG4 = 0,
    parameter QPLL1_INIT_CFG0 = 0, QPLL1_INIT_CFG1 = 0, QPLL1_SDM_CFG0 = 0,
    parameter QPLL1_SDM_CFG1 = 0, QPLL1_SDM_CFG2 = 0, QPLL1CLKOUT_RATE = "FULL",
    parameter QPLL1_PCI_EN = 0, QPLL1_RATE_SW_USE_DRP = 0, BIAS_CFG0 = 0,
    parameter BIAS_CFG1 = 0, BIAS_CFG2 = 0, BIAS_CFG3 = 0,
    parameter BIAS_CFG4 = 0, BIAS_CFG_RSVD = 0, COMMON_CFG0 = 0,
    parameter COMMON_CFG1 = 0, POR_CFG = 0, PPF0_CFG = 0,
    parameter PPF1_CFG = 0, RSVD_ATTR0 = 0, RSVD_ATTR1 = 0,
    parameter RSVD_ATTR2 = 0, RSVD_ATTR3 = 0, RXRECCLKOUT0_SEL = 0,
    parameter RXRECCLKOUT1_SEL = 0, SARC_ENB = 0, SARC_SEL = 0
) (
    output logic        QPLL0OUTCLK,
    output logic        QPLL0OUTREFCLK,
    output logic        QPLL0LOCK,
    output logic        QPLL0FBCLKLOST,
    output logic        QPLL0REFCLKLOST,
    output logic        QPLL1OUTCLK,
    output logic        QPLL1OUTREFCLK,
    output logic        QPLL1LOCK,
    output logic        QPLL1FBCLKLOST,
    output logic        QPLL1REFCLKLOST,
    output logic [15:0] DRPDO,
    output logic        DRPRDY,
    output logic [7:0]  PMARSVDOUT0,
    output logic [7:0]  PMARSVDOUT1,
    output logic [7:0]  QPLLDMONITOR0,
    output logic [7:0]  QPLLDMONITOR1,
    output logic        REFCLKOUTMONITOR0,
    output logic        REFCLKOUTMONITOR1,
    output logic [1:0]  RXRECCLK0SEL,
    output logic [1:0]  RXRECCLK1SEL,
    output logic [3:0]  SDM0FINALOUT,
    output logic [14:0] SDM0TESTDATA,
    output logic [3:0]  SDM1FINALOUT,
    output logic [14:0] SDM1TESTDATA,
    output logic [9:0]  TCONGPO,
    output logic [1:0]  TCONRSVDOUT0,

    input  logic        GTREFCLK00,
    input  logic        GTREFCLK01,
    input  logic        GTREFCLK10,
    input  logic        GTREFCLK11,
    input  logic        GTGREFCLK0,
    input  logic        GTGREFCLK1,
    input  logic        GTNORTHREFCLK00,
    input  logic        GTNORTHREFCLK01,
    input  logic        GTNORTHREFCLK10,
    input  logic        GTNORTHREFCLK11,
    input  logic        GTSOUTHREFCLK00,
    input  logic        GTSOUTHREFCLK01,
    input  logic        GTSOUTHREFCLK10,
    input  logic        GTSOUTHREFCLK11,
    input  logic        QPLL0RESET,
    input  logic        QPLL0PD,
    input  logic [2:0]  QPLL0REFCLKSEL,
    input  logic [7:0]  QPLL0FBDIV,
    input  logic        QPLL0LOCKDETCLK,
    input  logic        QPLL0LOCKEN,
    input  logic        QPLL0CLKRSVD0,
    input  logic        QPLL0CLKRSVD1,
    input  logic        QPLL1RESET,
    input  logic        QPLL1PD,
    input  logic [2:0]  QPLL1REFCLKSEL,
    input  logic [7:0]  QPLL1FBDIV,
    input  logic        QPLL1LOCKDETCLK,
    input  logic        QPLL1LOCKEN,
    input  logic        QPLL1CLKRSVD0,
    input  logic        QPLL1CLKRSVD1,
    input  logic [2:0]  PCIERATEQPLL0,
    input  logic [2:0]  PCIERATEQPLL1,
    input  logic        DRPCLK,
    input  logic        DRPEN,
    input  logic        DRPWE,
    input  logic [15:0] DRPADDR,
    input  logic [15:0] DRPDI,
    input  logic        BGBYPASSB,
    input  logic        BGMONITORENB,
    input  logic        BGPDB,
    input  logic [4:0]  BGRCALOVRD,
    input  logic        BGRCALOVRDENB,
    input  logic        RCALENB,
    input  logic [7:0]  PMARSVD0,
    input  logic [7:0]  PMARSVD1,
    input  logic [7:0]  QPLLRSVD1,
    input  logic [4:0]  QPLLRSVD2,
    input  logic [4:0]  QPLLRSVD3,
    input  logic [7:0]  QPLLRSVD4,
    input  logic [24:0] SDM0DATA,
    input  logic        SDM0RESET,
    input  logic        SDM0TOGGLE,
    input  logic [1:0]  SDM0WIDTH,
    input  logic [24:0] SDM1DATA,
    input  logic        SDM1RESET,
    input  logic        SDM1TOGGLE,
    input  logic [1:0]  SDM1WIDTH,
    input  logic [9:0]  TCONGPI,
    input  logic        TCONPOWERUP,
    input  logic [1:0]  TCONRESET,
    input  logic [1:0]  TCONRSVDIN1
);

    localparam int LOCK_EDGES = 64;   // 锁定所需参考时钟沿数 (行为模型)

    logic qpll0_lock_q     = 1'b0;
    logic qpll0_outclk_q   = 1'b0;
    logic qpll0_outrefclk_q = 1'b0;
    int   lock_cnt         = 0;

    always_ff @(posedge GTREFCLK00) begin
        if (QPLL0RESET || QPLL0PD || !QPLL0LOCKEN) begin
            lock_cnt            <= 0;
            qpll0_lock_q        <= 1'b0;
            qpll0_outclk_q      <= 1'b0;
            qpll0_outrefclk_q   <= 1'b0;
        end else if (!qpll0_lock_q) begin
            if (lock_cnt >= LOCK_EDGES) begin
                qpll0_lock_q <= 1'b1;
            end else begin
                lock_cnt <= lock_cnt + 1;
            end
        end else begin
            qpll0_outclk_q    <= ~qpll0_outclk_q;
            qpll0_outrefclk_q <= ~qpll0_outrefclk_q;
        end
    end

    assign QPLL0LOCK      = qpll0_lock_q;
    assign QPLL0OUTCLK    = qpll0_outclk_q;
    assign QPLL0OUTREFCLK = qpll0_outrefclk_q;

    // 其余未使用输出固定为 0 (避免 X 传播)
    assign QPLL0FBCLKLOST      = 1'b0;
    assign QPLL0REFCLKLOST     = 1'b0;
    assign QPLL1OUTCLK         = 1'b0;
    assign QPLL1OUTREFCLK      = 1'b0;
    assign QPLL1LOCK           = 1'b0;
    assign QPLL1FBCLKLOST      = 1'b0;
    assign QPLL1REFCLKLOST     = 1'b0;
    assign DRPDO               = 16'd0;
    assign DRPRDY              = 1'b0;
    assign PMARSVDOUT0         = 8'd0;
    assign PMARSVDOUT1         = 8'd0;
    assign QPLLDMONITOR0       = 8'd0;
    assign QPLLDMONITOR1       = 8'd0;
    assign REFCLKOUTMONITOR0   = 1'b0;
    assign REFCLKOUTMONITOR1   = 1'b0;
    assign RXRECCLK0SEL        = 2'd0;
    assign RXRECCLK1SEL        = 2'd0;
    assign SDM0FINALOUT        = 4'd0;
    assign SDM0TESTDATA        = 15'd0;
    assign SDM1FINALOUT        = 4'd0;
    assign SDM1TESTDATA        = 15'd0;
    assign TCONGPO             = 10'd0;
    assign TCONRSVDOUT0        = 2'd0;

endmodule

`endif  // BEHAVIORAL
