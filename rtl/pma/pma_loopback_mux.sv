//==============================================================================
// pma_loopback_mux — PMA Loopback Multiplexer (RED — stub)
// WBS-4-B.3  |  Phase 4 Batch 2  |  RED
//
// Detailed Design §9.3: 4-mode loopback MUX
//   NORMAL / PCS_NEAR / PCS_FAR / GTY_INT
//==============================================================================
`timescale 1ns / 1ps

module pma_loopback_mux #(
    parameter DATA_WIDTH = 32
) (
    input  logic                   clk,
    input  logic                   rst_n,

    input  logic [1:0]             mode_i,

    input  logic [DATA_WIDTH-1:0]  tx_data_i,
    input  logic                   tx_valid_i,

    input  logic [DATA_WIDTH-1:0]  rx_data_ext_i,
    input  logic                   rx_valid_ext_i,

    output logic [DATA_WIDTH-1:0]  tx_data_o,
    output logic                   tx_valid_o,

    output logic [DATA_WIDTH-1:0]  rx_data_o,
    output logic                   rx_valid_o
);

    // RED stub: all outputs tied to 0
    assign tx_data_o  = '0;
    assign tx_valid_o = 1'b0;
    assign rx_data_o  = '0;
    assign rx_valid_o = 1'b0;

endmodule
