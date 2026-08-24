// tb_pcs_gearbox.sv — RED phase self-checking testbench
// WBS-5-A.1: ≥12 TC, verify stub FAILs

`timescale 1ns / 1ps

module tb_pcs_gearbox;

    // Parameters
    localparam CLK_PERIOD = 3100; // ~322.265 MHz (3.1ns)

    // DUT signals
    logic        clk;
    logic        rst_n;
    logic [65:0] tx_block_i;
    logic        tx_valid_i;
    logic        tx_ready_o;
    logic [31:0] tx_data_o;
    logic        tx_valid_o;
    logic [31:0] rx_data_i;
    logic        rx_valid_i;
    logic [65:0] rx_block_o;
    logic        rx_valid_o;
    logic [6:0]  block_sync_offset_i;  // MI-058-C6/P1-017: 6-bit→7-bit
    logic        block_lock_i;

    // Test control
    integer tc_pass, tc_fail, tc_total;

    // Sticky flags for continuous-operation TCs
    logic sticky_rst;
    logic tx_valid_o_sticky;
    logic rx_valid_o_sticky;

    always_ff @(posedge clk) begin
        if (sticky_rst) begin
            tx_valid_o_sticky <= 1'b0;
            rx_valid_o_sticky <= 1'b0;
        end else begin
            tx_valid_o_sticky <= tx_valid_o_sticky || tx_valid_o;
            rx_valid_o_sticky <= rx_valid_o_sticky || rx_valid_o;
        end
    end

    // DUT instantiation
    pcs_gearbox #(
        .TX_FIFO_DEPTH(16),
        .RX_FIFO_DEPTH(33)
    ) u_dut (
        .clk                 (clk),
        .rst_n               (rst_n),
        .tx_block_i          (tx_block_i),
        .tx_valid_i          (tx_valid_i),
        .tx_ready_o          (tx_ready_o),
        .tx_data_o           (tx_data_o),
        .tx_valid_o          (tx_valid_o),
        .rx_data_i           (rx_data_i),
        .rx_valid_i          (rx_valid_i),
        .rx_block_o          (rx_block_o),
        .rx_valid_o          (rx_valid_o),
        .block_sync_offset_i (block_sync_offset_i),
        .block_lock_i        (block_lock_i)
    );

    // Clock generation
    always #(CLK_PERIOD/2) clk = ~clk;

    // Reset + init
    task automatic do_reset();
        clk       = 1'b0;
        rst_n     = 1'b0;
        tx_block_i = 66'd0;
        tx_valid_i = 1'b0;
        rx_data_i  = 32'd0;
        rx_valid_i = 1'b0;
        block_sync_offset_i = 6'd0;
        block_lock_i = 1'b0;
        repeat(10) @(posedge clk);
        rst_n = 1'b1;
        repeat(5) @(posedge clk);
    endtask

    // Check helper
    task automatic check_tc(input integer tc_num, input string tc_name, input logic pass);
        tc_total++;
        if (pass) begin
            $display("TC%0d: %s - PASS", tc_num, tc_name);
            tc_pass++;
        end else begin
            $display("TC%0d: %s - FAIL", tc_num, tc_name);
            tc_fail++;
        end
    endtask

    // Main test
    initial begin
        tc_pass  = 0;
        tc_fail  = 0;
        tc_total = 0;

        $display("========================================");
        $display(" tb_pcs_gearbox — RED Phase");
        $display("========================================");

        do_reset();

        // TC1: Reset state check — tx_data_o should be 0
        fork
            @(posedge clk);
            #1 check_tc(1, "RESET tx_data_o=0", (tx_data_o == 32'd0));
            @(posedge clk);
            #1 check_tc(2, "RESET tx_valid_o=0", (tx_valid_o == 1'b0));
            @(posedge clk);
            #1 check_tc(3, "RESET rx_block_o=0", (rx_block_o == 66'd0));
            @(posedge clk);
            #1 check_tc(4, "RESET rx_valid_o=0", (rx_valid_o == 1'b0));
        join

        // TC5: TX drive — send 66-bit block, expect non-zero output
        @(posedge clk);
        tx_block_i = 66'h05_ABCDEF0123456789; // valid sync header 10
        tx_valid_i = 1'b1;
        @(posedge clk);
        tx_valid_i = 1'b0;
        repeat(20) @(posedge clk);
        // RED stub should produce 0 → FAIL expected
        check_tc(5, "TX drive data output non-zero", (tx_data_o != 32'd0 || tx_valid_o != 1'b0));

        // TC6: TX drive — second block
        @(posedge clk);
        tx_block_i = 66'h05_123456789ABCDEF0;
        tx_valid_i = 1'b1;
        @(posedge clk);
        tx_valid_i = 1'b0;
        repeat(20) @(posedge clk);
        check_tc(6, "TX second block output non-zero", (tx_data_o != 32'd0 || tx_valid_o != 1'b0));

        // TC7: TX ready check — stub returns 0, should be 1 when FIFO not full
        check_tc(7, "TX ready asserted when FIFO empty", (tx_ready_o == 1'b1));

        // TC8: RX drive — feed 32-bit word, expect block output
        rx_data_i  = 32'hABCD1234;
        rx_valid_i = 1'b1;
        block_lock_i = 1'b1;
        block_sync_offset_i = 6'd0;
        repeat(10) @(posedge clk);
        check_tc(8, "RX drive block output valid", (rx_valid_o == 1'b1));

        // TC9: RX block output non-zero
        check_tc(9, "RX block output non-zero", (rx_block_o != 66'd0));

        // TC10: RX without block_lock — should still function
        block_lock_i = 1'b0;
        sticky_rst = 1; @(posedge clk); sticky_rst = 0;
        rx_data_i = 32'h5555AAAA;
        rx_valid_i = 1'b1;
        repeat(40) @(posedge clk);
        check_tc(10, "RX unlocked explore mode", (rx_valid_o_sticky == 1'b1));

        // TC11: TX continuous stream
        block_lock_i = 1'b1;
        sticky_rst = 1; @(posedge clk); sticky_rst = 0;
        repeat(33) begin
            @(posedge clk);
            tx_block_i = {$urandom()} & 66'h3FFFFFFFFFFFFFFFF;
            tx_block_i[65:64] = 2'b10; // valid sync header
            tx_valid_i = 1'b1;
        end
        @(posedge clk);
        tx_valid_i = 1'b0;
        repeat(40) @(posedge clk);
        check_tc(11, "TX burst 33 blocks output", (tx_valid_o_sticky == 1'b1));

        // TC12: RX continuous stream
        sticky_rst = 1; @(posedge clk); sticky_rst = 0;
        repeat(68) begin
            @(posedge clk);
            rx_data_i = $urandom();
            rx_valid_i = 1'b1;
        end
        @(posedge clk);
        rx_valid_i = 1'b0;
        repeat(40) @(posedge clk);
        check_tc(12, "RX burst 68 words output", (rx_valid_o_sticky == 1'b1));

        // TC13: TX with block_lock change
        block_lock_i = 1'b0;
        @(posedge clk);
        tx_block_i = 66'h05555555555555555;
        tx_valid_i = 1'b1;
        @(posedge clk);
        tx_valid_i = 1'b0;
        repeat(10) @(posedge clk);
        check_tc(13, "TX with block_lock=0", (tx_data_o != 32'd0 || tx_valid_o != 1'b0));

        // TC14: RX with different offset
        block_sync_offset_i = 6'd33;
        block_lock_i = 1'b1;
        rx_data_i = 32'hDEADBEEF;
        rx_valid_i = 1'b1;
        repeat(5) @(posedge clk);
        check_tc(14, "RX with offset=33", (rx_block_o != 66'd0 || rx_valid_o != 1'b0));

        // Summary
        repeat(5) @(posedge clk);
        $display("========================================");
        $display(" RESULT: %0d/%0d PASS, %0d FAIL", tc_pass, tc_total, tc_fail);
        $display("========================================");
        if (tc_fail > 0)
            $display(" RED PHASE: Expected FAIL — stub confirmed");
        $finish;
    end

endmodule
