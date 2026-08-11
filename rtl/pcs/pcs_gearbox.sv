// pcs_gearbox.sv — RED stub
// WBS-5-A.1: 66-bit ↔ 32-bit bidirectional gearbox
// DD §5

module pcs_gearbox #(
    parameter TX_FIFO_DEPTH = 16,
    parameter RX_FIFO_DEPTH = 33
) (
    input  logic        clk,
    input  logic        rst_n,

    // TX channel (66→32)
    input  logic [65:0] tx_block_i,
    input  logic        tx_valid_i,
    output logic        tx_ready_o,
    output logic [31:0] tx_data_o,
    output logic        tx_valid_o,

    // RX channel (32→66)
    input  logic [31:0] rx_data_i,
    input  logic        rx_valid_i,
    output logic [65:0] rx_block_o,
    output logic        rx_valid_o,

    // Control
    input  logic [5:0]  block_sync_offset_i,
    input  logic        block_lock_i
);

    // RED stub: all outputs = 0
    assign tx_ready_o = 1'b0;
    assign tx_data_o  = 32'd0;
    assign tx_valid_o = 1'b0;
    assign rx_block_o = 66'd0;
    assign rx_valid_o = 1'b0;

endmodule
