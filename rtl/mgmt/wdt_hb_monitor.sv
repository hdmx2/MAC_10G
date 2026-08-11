//=============================================================================
// WBS-5-C.1 wdt_hb_monitor — WDT Heartbeat Monitor (GREEN: Full Implementation)
// MAC_10G Phase 5 Batch 3
//=============================================================================
// 功能：监控系统心跳（heartbeat）是否在超时周期内到达，防止活锁/死锁
//   1. 活动超时检测：心跳超时未到 → wdt_timeout_o=1
//   2. 心跳频率异常：心跳间隔 > hb_thresh_i → hb_warning_o=1
//   3. 心跳计数：每次 heartbeat 脉冲递增 hb_count_o
//=============================================================================
`timescale 1ns / 1ps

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
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            hb_interval_cnt <= 32'd0;
            hb_warning      <= 1'b0;
        end else if (hb_posedge) begin
            hb_interval_cnt <= 32'd0;
            hb_warning      <= 1'b0;
        end else begin
            hb_interval_cnt <= hb_interval_cnt + 32'd1;
            if (hb_interval_cnt >= hb_thresh_i)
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
    // Output assignments
    //=========================================================================
    assign wdt_timeout_o = wdt_timeout;
    assign hb_warning_o  = hb_warning;
    assign hb_count_o    = hb_count;

endmodule
