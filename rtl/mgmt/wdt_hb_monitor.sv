`timescale 1ns / 1ps
//=============================================================================
// WBS-5-C.1 wdt_hb_monitor — WDT Heartbeat Monitor (GREEN: Full Implementation)
// MAC_10G Phase 5 Batch 3
//=============================================================================
// 功能：监控系统心跳（heartbeat）是否在超时周期内到达，防止活锁/死锁
//   1. 活动超时检测：心跳超时未到 → wdt_timeout_o=1
//   2. 心跳频率异常：心跳间隔 > hb_thresh_i → hb_warning_o=1
//   3. 心跳计数：每次 heartbeat 脉冲递增 hb_count_o
//=============================================================================
module wdt_hb_monitor #(
    parameter DEFAULT_TIMEOUT  = 125000000,
    parameter DEFAULT_HB_THRESH = 100
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        heartbeat_i,
    input  wire [31:0] timeout_i,
    input  wire [31:0] hb_thresh_i,
    input  wire [ 1:0] ctrl_i,          // [0]=reset_en, [1]=irq_en
    output wire        wdt_timeout_o,
    // MI-065-SEC: 看门狗复位请求 (ctrl_i[0] 使能), 未收到心跳前保持
    output wire        wdt_reset_o,
    output wire        hb_warning_o,
    output wire [31:0] hb_count_o
);

    //=========================================================================
    // Internal registers
    //=========================================================================
    reg [31:0] timeout_cnt;
    reg [31:0] hb_interval_cnt;
    reg [31:0] hb_count;
    reg        wdt_timeout;
    reg        hb_warning;
    reg        hb_d1;

    // Heartbeat posedge detection
    wire hb_posedge;
    assign hb_posedge = heartbeat_i & ~hb_d1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            hb_d1 <= 1'b0;
        else
            hb_d1 <= heartbeat_i;
    end

    //=========================================================================
    // Timeout counter — free-running, reset on heartbeat posedge
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            timeout_cnt <= 32'd0;
        else if (hb_posedge)
            timeout_cnt <= 32'd0;
        else if (!wdt_timeout)
            timeout_cnt <= timeout_cnt + 32'd1;
    end

    //=========================================================================
    // WDT timeout flag — set when counter >= timeout_i, cleared on heartbeat
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            wdt_timeout <= 1'b0;
        else if (hb_posedge)
            wdt_timeout <= 1'b0;
        else if (timeout_cnt >= timeout_i)
            wdt_timeout <= 1'b1;
    end

    //=========================================================================
    // Heartbeat interval + warning
    // MI-051-B 修复: 比较器结果先寄存再驱动 CE, 避免 carry chain 直连 CE 路由失败
    //=========================================================================
    reg hb_thresh_met;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            hb_thresh_met <= 1'b0;
        else if (hb_posedge)
            hb_thresh_met <= 1'b0;
        else
            hb_thresh_met <= (hb_interval_cnt >= hb_thresh_i);
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            hb_interval_cnt <= 32'd0;
            hb_warning      <= 1'b0;
        end else if (hb_posedge) begin
            hb_interval_cnt <= 32'd0;
            hb_warning      <= 1'b0;
        end else begin
            hb_interval_cnt <= hb_interval_cnt + 32'd1;
            if (hb_thresh_met)
                hb_warning <= 1'b1;
        end
    end

    //=========================================================================
    // Heartbeat counter
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            hb_count <= 32'd0;
        else if (hb_posedge)
            hb_count <= hb_count + 32'd1;
    end

    //=========================================================================
    // MI-065-SEC: 看门狗复位请求
    //   ctrl_i[0]=reset_en: 超时后产生复位请求, 保持到下一条心跳到达
    //   ctrl_i[1]=irq_en  : 超时中断使能
    //   原实现 ctrl_i 悬空未使用, 且只有 wdt_timeout_o 一个引脚, 无法真正复位/门控数据面
    //=========================================================================
    wire wdt_reset_en = ctrl_i[0];
    wire wdt_irq_en   = ctrl_i[1];
    reg  wdt_reset_req;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            wdt_reset_req <= 1'b0;
        else if (hb_posedge)
            wdt_reset_req <= 1'b0;
        else if (wdt_timeout && wdt_reset_en)
            wdt_reset_req <= 1'b1;
    end

    //=========================================================================
    // Output assignments
    //=========================================================================
    assign wdt_timeout_o = wdt_timeout & wdt_irq_en;
    assign wdt_reset_o   = wdt_reset_req;
    assign hb_warning_o  = hb_warning;
    assign hb_count_o    = hb_count;

`ifdef XSIM
    //=========================================================================
    // SVA: WDT Heartbeat Monitor Assertions & Cover (XSim 2020.2 compatible)
    //=========================================================================

    // SVA-01: wdt_timeout only occurs when timeout_cnt has reached threshold
    a_wdt_timeout_threshold: assert property(
        @(posedge clk) disable iff(!rst_n)
        wdt_timeout |-> (timeout_cnt >= timeout_i)
    ) else $error("SVA-01 FAIL: wdt_timeout without threshold");

    // SVA-02: timeout_cnt resets to 0 on heartbeat posedge (next cycle)
    a_timeout_cnt_reset_on_hb: assert property(
        @(posedge clk) disable iff(!rst_n)
        hb_posedge |=> (timeout_cnt == 32'd0)
    ) else $error("SVA-02 FAIL: timeout_cnt not reset on hb_posedge");

    // SVA-03: wdt_timeout clears within 2 cycles of heartbeat arrival
    a_timeout_clear_on_hb: assert property(
        @(posedge clk) disable iff(!rst_n)
        hb_posedge |=> ##[1:2] !wdt_timeout
    ) else $error("SVA-03 FAIL: wdt_timeout not cleared after heartbeat");

    // SVA-04: hb_warning only asserts when interval >= hb_thresh_i
    // MI-051-B: 适配 hb_thresh_met 寄存器 (1 cycle delay)
    a_hb_warning_threshold: assert property(
        @(posedge clk) disable iff(!rst_n)
        hb_warning && !$past(hb_warning)
        |->
        $past(hb_thresh_met)
    ) else $error("SVA-04 FAIL: hb_warning threshold violation");

    // SVA-05: hb_warning clears on heartbeat posedge (next cycle)
    a_hb_warning_clear_on_hb: assert property(
        @(posedge clk) disable iff(!rst_n)
        hb_posedge |=> !hb_warning
    ) else $error("SVA-05 FAIL: hb_warning not cleared after heartbeat");

    // SVA-06: hb_count increments by 1 on hb_posedge
    a_hb_count_increment: assert property(
        @(posedge clk) disable iff(!rst_n)
        hb_posedge |=> (hb_count == $past(hb_count) + 32'd1)
    ) else $error("SVA-06 FAIL: hb_count not incremented");

    // SVA-07: wdt_timeout rising edge and hb_posedge are mutually exclusive
    a_timeout_hb_mutex: assert property(
        @(posedge clk) disable iff(!rst_n)
        !(!$past(wdt_timeout) && wdt_timeout && hb_posedge)
    ) else $error("SVA-07 FAIL: wdt_timeout asserted simultaneously with hb_posedge");

    // Cover-01: wdt_timeout occurs
    c_wdt_timeout_occurs: cover property(
        @(posedge clk) disable iff(!rst_n) wdt_timeout);

    // Cover-02: hb_warning occurs
    c_hb_warning_occurs: cover property(
        @(posedge clk) disable iff(!rst_n) hb_warning);

    // Cover-03: timeout recovery (timeout then heartbeat)
    c_timeout_recovery: cover property(
        @(posedge clk) disable iff(!rst_n)
            wdt_timeout ##1 !wdt_timeout [*0:$] ##1 hb_posedge);

    // Cover-04: normal heartbeat sequence
    c_normal_hb_seq: cover property(
        @(posedge clk) disable iff(!rst_n)
            hb_posedge ##1 !wdt_timeout [*5] ##1 hb_posedge);

    // Cover-05: long interval triggers hb_warning
    c_long_interval_warning: cover property(
        @(posedge clk) disable iff(!rst_n)
            hb_posedge ##1 (!hb_posedge && !hb_warning)[*0:$] ##1 hb_warning);
`endif

endmodule
