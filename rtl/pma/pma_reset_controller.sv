//==============================================================================
// pma_reset_controller — GTY Reset Sequence Controller
// WBS-4-B.1  |  Phase 4 Batch 2  |  RED (STUB)
//
// Detailed Design §9.1: 6-state FSM for GTYE4_CHANNEL reset sequencing
//   IDLE → WAIT_PLL → PMA_RST → PCS_RST → WAIT_SYNC → READY
//==============================================================================
`timescale 1ns / 1ps

module pma_reset_controller #(
    parameter PLL_TIMEOUT_CYCLES      = 200,
    parameter PMA_RST_PULSE_CYCLES    = 32,
    parameter SYNC_TIMEOUT_CYCLES     = 200
) (
    input  logic        clk,
    input  logic        rst_n,

    input  logic        gt_pll_locked,
    input  logic        tx_resetdone,
    input  logic        rx_resetdone,
    input  logic        tx_userrdy_done,
    input  logic        rx_userrdy_done,
    input  logic        block_lock,

    output logic        tx_reset,
    output logic        rx_reset,
    output logic        tx_userrdy,
    output logic        rx_userrdy,
    output logic        pcs_ready
);

    // STUB: all outputs tied to 0 — expected FAIL in TB
    assign tx_reset     = 1'b0;
    assign rx_reset     = 1'b0;
    assign tx_userrdy   = 1'b0;
    assign rx_userrdy   = 1'b0;
    assign pcs_ready    = 1'b0;

endmodule
