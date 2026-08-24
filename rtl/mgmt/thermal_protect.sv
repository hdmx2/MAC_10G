`timescale 1ns / 1ps
//=========================================================================
// thermal_protect — 三级过温保护模块 (WBS-5-C.2) GREEN implementation
//=========================================================================
// T1 (alarm):     temp >= thresh_high_i  → alarm_o    (hysteresis: recover at TEMP_RECOVER)
// T2 (throttle):  temp >= thresh_low_i   → throttle_o (hysteresis: recover at TEMP_RECOVER)
// T3 (shutdown):  temp >= thresh_crit_i  → shutdown_o (LATCHED, only reset clears)
//=========================================================================
module thermal_protect #(
    parameter [15:0] TEMP_ALARM    = 16'd850,   // 85.0°C (x10)
    parameter [15:0] TEMP_CRIT     = 16'd950,   // 95.0°C (x10)
    parameter [15:0] TEMP_RECOVER  = 16'd750,   // 75.0°C (x10)
    parameter [15:0] HYSTERESIS    = 16'd100    // 10.0°C (x10)
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [15:0] temp_i,          // temperature reading (x10)

    // CSR inputs
    input  wire [15:0] thresh_high_i,   // alarm threshold
    input  wire [15:0] thresh_low_i,    // throttle threshold
    input  wire [15:0] thresh_crit_i,   // shutdown threshold
    input  wire [ 3:0] ctrl_i,          // ctrl[0]=alarm_en, ctrl[1]=throttle_en, ctrl[2]=shutdown_en

    // Outputs
    output reg         alarm_o,         // T1: temperature alarm
    output reg         throttle_o,      // T2: throttle request
    output reg         shutdown_o       // T3: thermal shutdown (latch)
);

    //=========================================================================
    // Internal signals
    //=========================================================================
    wire alarm_en    = ctrl_i[0];
    wire throttle_en = ctrl_i[1];
    wire shutdown_en = ctrl_i[2];

    reg alarm_thresh_active;       // temp crossed alarm threshold (sticky with hysteresis)
    reg throttle_thresh_active;    // temp crossed throttle threshold (sticky with hysteresis)

    //=========================================================================
    // alarm_thresh_active: set when temp >= thresh_high_i, clear when < (thresh_high_i - HYSTERESIS)
    // MI-058-C4 / P1-029: 滞回点跟随阈值 (thresh_high_i - HYSTERESIS)
    //   原设计用固定 TEMP_RECOVER, 与阈值无关, 违反滞回语义
    //=========================================================================
    wire [15:0] alarm_recover_thresh  = (thresh_high_i > HYSTERESIS) ?
                                        (thresh_high_i - HYSTERESIS) : 16'h0;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            alarm_thresh_active <= 1'b0;
        else if (temp_i >= thresh_high_i)
            alarm_thresh_active <= 1'b1;
        else if (temp_i < alarm_recover_thresh)
            alarm_thresh_active <= 1'b0;
    end

    //=========================================================================
    // throttle_thresh_active: set when temp >= thresh_low_i, clear when < (thresh_low_i - HYSTERESIS)
    // MI-058-C4 / P1-029: 滞回点跟随阈值
    //=========================================================================
    wire [15:0] throttle_recover_thresh = (thresh_low_i > HYSTERESIS) ?
                                         (thresh_low_i - HYSTERESIS) : 16'h0;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            throttle_thresh_active <= 1'b0;
        else if (temp_i >= thresh_low_i)
            throttle_thresh_active <= 1'b1;
        else if (temp_i < throttle_recover_thresh)
            throttle_thresh_active <= 1'b0;
    end

    //=========================================================================
    // shutdown latch: set on temp >= thresh_crit_i, clear only by reset
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            shutdown_o <= 1'b0;
        else if (temp_i >= thresh_crit_i && shutdown_en)
            shutdown_o <= 1'b1;
        // no else: latch retains value
    end

    //=========================================================================
    // Output assignments (registered)
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            alarm_o    <= 1'b0;
            throttle_o <= 1'b0;
        end else begin
            alarm_o    <= alarm_thresh_active && alarm_en;
            throttle_o <= throttle_thresh_active && throttle_en;
        end
    end

`ifdef XSIM
    //=========================================================================
    // SVA: Thermal Protect Assertions & Cover (XSim 2020.2 compatible)
    //=========================================================================

    // SVA-01: alarm_o only asserted after temp_i >= thresh_high_i (2-cycle pipeline)
    a_alarm_threshold: assert property(
        @(posedge clk) disable iff(!rst_n)
        $rose(alarm_o) |-> $past(temp_i, 2) >= $past(thresh_high_i, 2)
    ) else $error("SVA-01 FAIL: alarm raised below threshold");

    // SVA-02: throttle_o only asserted after temp_i >= thresh_low_i (2-cycle pipeline)
    a_throttle_threshold: assert property(
        @(posedge clk) disable iff(!rst_n)
        $rose(throttle_o) |-> $past(temp_i, 2) >= $past(thresh_low_i, 2)
    ) else $error("SVA-02 FAIL: throttle raised below threshold");

    // SVA-03: shutdown_o only asserted after temp_i >= thresh_crit_i (1-cycle pipeline)
    a_shutdown_threshold: assert property(
        @(posedge clk) disable iff(!rst_n)
        $rose(shutdown_o) |-> $past(temp_i) >= $past(thresh_crit_i)
    ) else $error("SVA-03 FAIL: shutdown asserted below critical threshold");

    // SVA-04: shutdown_o never deasserts without reset (latch behavior)
    a_shutdown_latch: assert property(
        @(posedge clk) disable iff(!rst_n)
        shutdown_o |=> shutdown_o
    ) else $error("SVA-04 FAIL: shutdown deasserted without reset");

    // SVA-05: alarm clears only when temp_i < TEMP_RECOVER (hysteresis, 2-cycle pipeline)
    a_alarm_hysteresis: assert property(
        @(posedge clk) disable iff(!rst_n)
        $fell(alarm_o) |-> $past(temp_i, 2) < TEMP_RECOVER
    ) else $error("SVA-05 FAIL: alarm cleared above TEMP_RECOVER");

    // SVA-06: throttle clears only when temp_i < TEMP_RECOVER (hysteresis, 2-cycle pipeline)
    a_throttle_hysteresis: assert property(
        @(posedge clk) disable iff(!rst_n)
        $fell(throttle_o) |-> $past(temp_i, 2) < TEMP_RECOVER
    ) else $error("SVA-06 FAIL: throttle cleared above TEMP_RECOVER");

    // SVA-07: alarm_o and throttle_o are monotonic with temperature
    a_alarm_throttle_hierarchy: assert property(
        @(posedge clk) disable iff(!rst_n)
        throttle_o |-> alarm_o
    ) else $error("SVA-07 FAIL: throttle asserted without alarm");

    // Cover-01: alarm triggered
    c_alarm_trigger: cover property(
        @(posedge clk) disable iff(!rst_n)
        !alarm_o ##1 alarm_o);

    // Cover-02: throttle triggered
    c_throttle_trigger: cover property(
        @(posedge clk) disable iff(!rst_n)
        !throttle_o ##1 throttle_o);

    // Cover-03: shutdown triggered
    c_shutdown_trigger: cover property(
        @(posedge clk) disable iff(!rst_n)
        !shutdown_o ##1 shutdown_o);

    // Cover-04: full ramp: normal → alarm → throttle → shutdown
    c_full_ramp: cover property(
        @(posedge clk) disable iff(!rst_n)
        !alarm_o ##1 alarm_o ##1 !throttle_o [*0:$] ##1 throttle_o ##1 !shutdown_o [*0:$] ##1 shutdown_o);

    // Cover-05: hysteresis: alarm holds then clears on recovery
    c_hysteresis_recovery: cover property(
        @(posedge clk) disable iff(!rst_n)
        alarm_o [*2] ##1 !alarm_o);
`endif

endmodule

