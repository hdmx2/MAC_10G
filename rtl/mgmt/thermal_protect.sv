//=========================================================================
// thermal_protect — 三级过温保护模块 (WBS-5-C.2) RED stub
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
    input  wire [15:0] temp_i,          // temperature reading (x10, e.g. 850 = 85.0°C)

    // CSR inputs
    input  wire [15:0] thresh_high_i,   // alarm threshold
    input  wire [15:0] thresh_low_i,    // throttle threshold
    input  wire [15:0] thresh_crit_i,   // shutdown threshold
    input  wire [ 3:0] ctrl_i,          // ctrl[0] = alarm_en, ctrl[1] = throttle_en, ctrl[2] = shutdown_en

    // Outputs
    output wire        alarm_o,         // T1: temperature alarm
    output wire        throttle_o,      // T2: throttle request (dynamic clock gating)
    output wire        shutdown_o       // T3: thermal shutdown (latch until reset)
);

    // RED stub: all outputs tied to 0
    assign alarm_o    = 1'b0;
    assign throttle_o = 1'b0;
    assign shutdown_o = 1'b0;

endmodule
