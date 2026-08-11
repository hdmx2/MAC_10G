// pcs_rx_elastic_buffer.sv — RED stub
// WBS-5-A.3: Dual-clock elastic FIFO with IDLE insertion/deletion
// DD §8

module pcs_rx_elastic_buffer #(
    parameter FIFO_DEPTH            = 32,
    parameter HALF_FULL_THRESHOLD   = 16,
    parameter OVERFLOW_THRESHOLD    = 30,
    parameter UNDERFLOW_THRESHOLD   = 2
) (
    // Write domain (pcs_clk, 322.265625 MHz)
    input  logic        wr_clk,
    // Read domain (xgmii_clk, 156.25 MHz)
    input  logic        rd_clk,
    input  logic        rst_n,

    // Write port
    input  logic [65:0] wr_data_i,
    input  logic        wr_valid_i,

    // Read port
    output logic [65:0] rd_data_o,
    output logic        rd_valid_o,

    // Status (cross-domain)
    output logic        half_full_o,
    output logic        overflow_o,
    output logic        underflow_o,
    output logic [5:0]  fifo_level_o
);

    // RED stub: all outputs = 0
    assign rd_data_o   = 66'd0;
    assign rd_valid_o  = 1'b0;
    assign half_full_o = 1'b0;
    assign overflow_o  = 1'b0;
    assign underflow_o = 1'b0;
    assign fifo_level_o = 6'd0;

endmodule
