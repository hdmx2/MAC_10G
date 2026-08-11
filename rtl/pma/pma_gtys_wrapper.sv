//==============================================================================
// pma_gtys_wrapper — GTYE4_CHANNEL Wrapper (RED — stub)
// WBS-4-B.2  |  Phase 4 Batch 2  |  RED
//
// Behavioral model for XSim (GTYE4_CHANNEL is encrypted, cannot instantiate)
// RED stub: ports declared, all outputs tied to 0
//==============================================================================
`timescale 1ns / 1ps

module pma_gtys_wrapper #(
    parameter DATA_WIDTH = 32,
    parameter PLL_LOCK_DELAY    = 100,
    parameter RESET_DONE_DELAY  = 16,
    parameter RX_PATTERN_SEED   = 32'hA5A5_5A5A
) (
    input  logic                   clk,
    input  logic                   rst_n,

    input  logic                   tx_reset_i,
    input  logic                   rx_reset_i,
    input  logic                   tx_userrdy_i,
    input  logic                   rx_userrdy_i,

    input  logic [DATA_WIDTH-1:0]  tx_data_i,
    input  logic                   tx_valid_i,
    output logic                   tx_ready_o,

    output logic [DATA_WIDTH-1:0]  rx_data_o,
    output logic                   rx_valid_o,

    output logic                   tx_resetdone_o,
    output logic                   rx_resetdone_o,
    output logic                   pll_locked_o
);

    // RED stub: all outputs tied to 0
    assign tx_ready_o     = 1'b0;
    assign rx_data_o      = '0;
    assign rx_valid_o     = 1'b0;
    assign tx_resetdone_o = 1'b0;
    assign rx_resetdone_o = 1'b0;
    assign pll_locked_o   = 1'b0;

endmodule
