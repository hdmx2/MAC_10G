//=========================================================================
// thermal_protect — 三级过温保护模块 (WBS-5-C.2) GREEN implementation
//=========================================================================
// T1 (alarm):     temp >= thresh_high_i  → alarm_o    (hysteresis: recover at TEMP_RECOVER)
// T2 (throttle):  temp >= thresh_low_i   → throttle_o (hysteresis: recover at TEMP_RECOVER)
// T3 (shutdown):  temp >= thresh_crit_i  → shutdown_o (LATCHED, only reset clears)
//=========================================================================
`timescale 1ns/1ps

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
    // alarm_thresh_active: set when temp >= thresh_high_i, clear when < TEMP_RECOVER
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            alarm_thresh_active <= 1'b0;
        else if (temp_i >= thresh_high_i)
            alarm_thresh_active <= 1'b1;
        else if (temp_i < TEMP_RECOVER)
            alarm_thresh_active <= 1'b0;
    end

    //=========================================================================
    // throttle_thresh_active: set when temp >= thresh_low_i, clear when < TEMP_RECOVER
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            throttle_thresh_active <= 1'b0;
        else if (temp_i >= thresh_low_i)
            throttle_thresh_active <= 1'b1;
        else if (temp_i < TEMP_RECOVER)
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

endmodule

