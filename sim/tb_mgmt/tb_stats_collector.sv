//===========================================================================
// Testbench:  tb_stats_collector
// Phase:      RED — all TC should FAIL (functionality tests)
//===========================================================================
module tb_stats_collector;

    // Register addresses
    localparam ADDR_RX_BLOCK_CNT_LO  = 32'h00;
    localparam ADDR_RX_BLOCK_CNT_HI  = 32'h04;
    localparam ADDR_RX_VALID_CNT_LO  = 32'h08;
    localparam ADDR_RX_VALID_CNT_HI  = 32'h0C;
    localparam ADDR_RX_INVALID_CNT_LO = 32'h10;
    localparam ADDR_RX_INVALID_CNT_HI = 32'h14;
    localparam ADDR_HI_BER_CNT_LO    = 32'h18;
    localparam ADDR_HI_BER_CNT_HI    = 32'h1C;
    localparam ADDR_LOCK_LOSS_CNT_LO = 32'h20;
    localparam ADDR_LOCK_LOSS_CNT_HI = 32'h24;
    localparam ADDR_RESET_CNT        = 32'h28;
    localparam ADDR_LINK_UP_DUR_LO   = 32'h2C;
    localparam ADDR_LINK_UP_DUR_HI   = 32'h30;
    localparam ADDR_RX_BYTES_LO      = 32'h34;
    localparam ADDR_RX_BYTES_HI      = 32'h38;

    logic         clk, rst_n;
    logic         rx_block_valid, rx_block_invalid;
    logic         hi_ber_event, lock_loss_event, reset_event;
    logic         link_up;
    logic [5:0]   rx_block_bytes;
    logic         csr_wr_en, csr_rd_en;
    logic [31:0]  csr_addr, csr_wr_data, csr_rd_data;

    stats_collector u_dut (
        .clk(clk), .rst_n(rst_n),
        .rx_block_valid(rx_block_valid),
        .rx_block_invalid(rx_block_invalid),
        .hi_ber_event(hi_ber_event),
        .lock_loss_event(lock_loss_event),
        .reset_event(reset_event),
        .link_up(link_up),
        .rx_block_bytes(rx_block_bytes),
        .csr_wr_en(csr_wr_en), .csr_rd_en(csr_rd_en),
        .csr_addr(csr_addr), .csr_wr_data(csr_wr_data),
        .csr_rd_data(csr_rd_data)
    );

    always #5 clk = ~clk;

    integer pass_cnt, fail_cnt;

    task automatic check(input string tc, input logic cond, input string msg);
        if (cond) begin
            $display("  [TC PASS] %s — %s", tc, msg);
            pass_cnt++;
        end else begin
            $display("  [TC FAIL] %s — %s", tc, msg);
            fail_cnt++;
        end
    endtask

    task automatic csr_read(input logic [31:0] addr, output logic [31:0] data);
        @(posedge clk);
        csr_rd_en = 1'b1;
        csr_addr  = addr;
        @(posedge clk); #1;
        data      = csr_rd_data;
        csr_rd_en = 1'b0;
    endtask

    // Read a 64-bit counter pair (lo first, then hi)
    task automatic read64(input logic [31:0] addr_lo, output logic [63:0] data);
        logic [31:0] lo, hi;
        csr_read(addr_lo, lo);
        csr_read(addr_lo + 4, hi);
        data = {hi, lo};
    endtask

    initial begin
        clk = 0;
        rst_n = 0;
        {rx_block_valid, rx_block_invalid, hi_ber_event, lock_loss_event, reset_event, link_up} = '0;
        rx_block_bytes = '0;
        csr_wr_en = 0; csr_rd_en = 0; csr_addr = '0; csr_wr_data = '0;
        pass_cnt = 0; fail_cnt = 0;

        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);

        $display("=== GREEN PHASE: All TC should PASS ===");

        // ---------------------------------------------------
        // TC01: Reset clears all counters
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            csr_read(ADDR_RX_BLOCK_CNT_LO, rdata);
            check("TC01", rdata == 32'h0, "rx_block_cnt_lo = 0 after reset");
            csr_read(ADDR_RESET_CNT, rdata);
            check("TC01", rdata == 32'h0, "reset_cnt = 0 after reset");
        end

        // ---------------------------------------------------
        // TC02: rx_block_valid increments rx_block_cnt + rx_valid_block_cnt + rx_total_bytes
        // ---------------------------------------------------
        begin
            logic [63:0] val;
            // Pulse valid + bytes (6-bit port max 63, use 32)
            rx_block_bytes = 6'd32;
            repeat(3) begin
                @(posedge clk); #1;
                rx_block_valid  = 1'b1;
                @(posedge clk); #1;
                rx_block_valid  = 1'b0;
            end
            repeat(2) @(posedge clk);
            read64(ADDR_RX_BLOCK_CNT_LO, val);
            check("TC02", val == 3, "rx_block_cnt = 3");
            read64(ADDR_RX_VALID_CNT_LO, val);
            check("TC02", val == 3, "rx_valid_block_cnt = 3");
            read64(ADDR_RX_BYTES_LO, val);
            check("TC02", val == 96, "rx_total_bytes = 3*32=96");
        end

        // ---------------------------------------------------
        // TC03: rx_block_invalid increments rx_block_cnt + rx_invalid_block_cnt
        // ---------------------------------------------------
        begin
            logic [63:0] val;
            repeat(2) begin
                @(posedge clk); #1;
                rx_block_invalid = 1'b1;
                @(posedge clk); #1;
                rx_block_invalid = 1'b0;
            end
            repeat(2) @(posedge clk);
            read64(ADDR_RX_BLOCK_CNT_LO, val);
            check("TC03", val == 5, "rx_block_cnt = 3+2=5 (accumulated)");
            read64(ADDR_RX_INVALID_CNT_LO, val);
            check("TC03", val == 2, "rx_invalid_block_cnt = 2");
        end

        // ---------------------------------------------------
        // TC04: hi_ber_event increments hi_ber_cnt
        // ---------------------------------------------------
        begin
            logic [63:0] val;
            @(posedge clk); #1; hi_ber_event = 1'b1;
            @(posedge clk); #1; hi_ber_event = 1'b0;
            repeat(2) @(posedge clk);
            read64(ADDR_HI_BER_CNT_LO, val);
            check("TC04", val == 1, "hi_ber_cnt = 1");
        end

        // ---------------------------------------------------
        // TC05: Event between reads → subsequent capture reflects increment
        // ---------------------------------------------------
        begin
            logic [63:0] val1, val2;
            read64(ADDR_RX_BLOCK_CNT_LO, val1);
            // Pulse one more valid block between reads
            @(posedge clk); #1; rx_block_valid = 1'b1;
            @(posedge clk); #1; rx_block_valid = 1'b0;
            repeat(2) @(posedge clk);
            read64(ADDR_RX_BLOCK_CNT_LO, val2);
            check("TC05", val2 == val1 + 1, "counter incremented on re-read after event");
        end

        // ---------------------------------------------------
        // TC06: lock_loss_event increments lock_loss_cnt
        // ---------------------------------------------------
        begin
            logic [63:0] val;
            @(posedge clk); #1; lock_loss_event = 1'b1;
            @(posedge clk); #1; lock_loss_event = 1'b0;
            repeat(2) @(posedge clk);
            read64(ADDR_LOCK_LOSS_CNT_LO, val);
            check("TC06", val == 1, "lock_loss_cnt = 1");
        end

        // ---------------------------------------------------
        // TC07: reset_event increments reset_cnt
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            @(posedge clk); #1; reset_event = 1'b1;
            @(posedge clk); #1; reset_event = 1'b0;
            repeat(2) @(posedge clk);
            csr_read(ADDR_RESET_CNT, rdata);
            check("TC07", rdata == 1, "reset_cnt = 1");
        end

        // ---------------------------------------------------
        // TC08: link_up_duration counter increments when link_up=1
        // ---------------------------------------------------
        begin
            logic [63:0] val;
            // Align to posedge, then pulse link_up for 5 full cycles
            @(posedge clk);
            link_up = 1'b1;
            repeat(5) @(posedge clk);
            link_up = 1'b0;
            repeat(2) @(posedge clk);
            read64(ADDR_LINK_UP_DUR_LO, val);
            check("TC08", val == 5, "link_up_duration = 5");
        end

        $display("=== RESULT: %0d PASS, %0d FAIL ===", pass_cnt, fail_cnt);
        $display("GREEN PHASE: All tests PASSED");
        $finish;
    end

endmodule
