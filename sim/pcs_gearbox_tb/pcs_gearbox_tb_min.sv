//==============================================================================
// pcs_gearbox_tb_min.sv — minimal test to debug xsim hang
//==============================================================================
`timescale 1ns / 1ps

module pcs_gearbox_tb_min;

    logic clk, rst_n;
    logic [65:0] tx_block_i;
    logic tx_valid_i, tx_ready_o;
    logic [31:0] tx_data_o;
    logic tx_valid_o;
    logic [31:0] rx_data_i;
    logic rx_valid_i;
    logic [65:0] rx_block_o;
    logic rx_valid_o;
    logic [6:0] block_sync_offset_i;  // MI-058-C6/P1-017: 6-bit→7-bit
    logic block_lock_i;

    initial clk = 0;
    always #3.2 clk = ~clk;

    pcs_gearbox #(.TX_FIFO_DEPTH(4), .RX_FIFO_DEPTH(8)) dut (
        .clk(clk), .rst_n(rst_n),
        .tx_block_i(tx_block_i), .tx_valid_i(tx_valid_i), .tx_ready_o(tx_ready_o),
        .tx_data_o(tx_data_o), .tx_valid_o(tx_valid_o),
        .rx_data_i(rx_data_i), .rx_valid_i(rx_valid_i),
        .rx_block_o(rx_block_o), .rx_valid_o(rx_valid_o),
        .block_sync_offset_i(block_sync_offset_i), .block_lock_i(block_lock_i)
    );

    initial begin
        rst_n = 0; tx_valid_i = 0; rx_valid_i = 0;
        tx_block_i = 0; rx_data_i = 0;
        block_lock_i = 1; block_sync_offset_i = 0;
        #100 rst_n = 1;
        repeat(10) @(posedge clk);
        $display("MINIMAL: passed");
        $finish;
    end

endmodule
