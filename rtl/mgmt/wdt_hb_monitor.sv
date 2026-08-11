//=============================================================================
// WBS-5-C.1 wdt_hb_monitor — WDT Heartbeat Monitor (RED: STUB)
// MAC_10G Phase 5 Batch 3
//=============================================================================
`timescale 1ns / 1ps

module wdt_hb_monitor #(
    parameter DEFAULT_TIMEOUT = 125000000,  // 1s @ 125MHz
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

    // RED stub: all outputs tied to 0
    assign wdt_timeout_o = 1'b0;
    assign hb_warning_o  = 1'b0;
    assign hb_count_o    = 32'h0000_0000;

endmodule
