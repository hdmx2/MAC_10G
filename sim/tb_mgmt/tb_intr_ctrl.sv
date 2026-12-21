// MI-064: 补齐时间精度声明 (与其他 TB 一致), 避免混合 timescale 报错
`timescale 1ns / 1ps
//===========================================================================
// Testbench:  tb_intr_ctrl
// Phase:      RED — all TC should FAIL
//===========================================================================
module tb_intr_ctrl;

    localparam NUM_SOURCES = 32;
    localparam ADDR_STATUS = 32'h000;
    localparam ADDR_ENABLE = 32'h004;
    localparam ADDR_SET    = 32'h008;
    localparam ADDR_CLEAR  = 32'h00C;

    logic                 clk, rst_n;
    logic [NUM_SOURCES-1:0] intr_src;
    logic                 csr_wr_en, csr_rd_en;
    logic [31:0]          csr_addr, csr_wr_data, csr_rd_data;
    logic                 intr_out;

    intr_ctrl #(.NUM_SOURCES(NUM_SOURCES)) u_dut (
        .clk(clk), .rst_n(rst_n),
        .intr_src_i (intr_src),
        .csr_wr_en (csr_wr_en), .csr_rd_en (csr_rd_en),
        .csr_addr  (csr_addr), .csr_wr_data(csr_wr_data),
        .csr_rd_data(csr_rd_data),
        .intr_out  (intr_out)
    );

    // Clock: 100MHz, 10ns period
    always #5 clk = ~clk;

    integer pass_cnt, fail_cnt;

    task automatic check(input string tc_name, input logic cond, input string msg);
        begin
            if (cond) begin
                $display("  [TC PASS] %s — %s", tc_name, msg);
                pass_cnt++;
            end else begin
                $display("  [TC FAIL] %s — %s", tc_name, msg);
                fail_cnt++;
            end
        end
    endtask

    // CSR read helper
    task automatic csr_read(input logic [31:0] addr, output logic [31:0] data);
        begin
            @(posedge clk);
            csr_rd_en  = 1'b1;
            csr_addr   = addr;
            @(posedge clk);
            data       = csr_rd_data;
            csr_rd_en  = 1'b0;
        end
    endtask

    // CSR write helper
    task automatic csr_write(input logic [31:0] addr, input logic [31:0] wdata);
        begin
            @(posedge clk);
            csr_wr_en   = 1'b1;
            csr_addr    = addr;
            csr_wr_data = wdata;
            @(posedge clk);
            csr_wr_en   = 1'b0;
        end
    endtask

    initial begin
        clk       = 0;
        rst_n     = 0;
        intr_src  = '0;
        csr_wr_en = 0;
        csr_rd_en = 0;
        csr_addr  = '0;
        csr_wr_data = '0;
        pass_cnt  = 0;
        fail_cnt  = 0;

        // Reset
        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);

        $display("=== GREEN PHASE: Expect ALL PASS ===");

        // ---------------------------------------------------
        // TC01: Reset state — intr_out = 0, STATUS = 0
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            csr_read(ADDR_STATUS, rdata);
            check("TC01", rdata == 32'h0, "STATUS cleared after reset");
            check("TC01", intr_out == 1'b0, "intr_out low after reset");
        end

        // ---------------------------------------------------
        // TC02: Single source raise → STATUS bit set
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            @(posedge clk); #1;
            intr_src[5] = 1'b1;
            @(posedge clk); #1;
            intr_src[5] = 1'b0;
            repeat(2) @(posedge clk);
            csr_read(ADDR_STATUS, rdata);
            check("TC02", rdata[5] == 1'b1, "STATUS[5] set after source edge");
        end

        // ---------------------------------------------------
        // TC03: intr_out asserts when STATUS & ENABLE
        // ---------------------------------------------------
        begin
            // Write ENABLE[5] = 1
            csr_write(ADDR_ENABLE, 32'h0000_0020);
            repeat(1) @(posedge clk);
            check("TC03", intr_out == 1'b1, "intr_out high when STATUS[5] & ENABLE[5]");
        end

        // ---------------------------------------------------
        // TC04: Clear via INTR_CLEAR
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            csr_write(ADDR_CLEAR, 32'h0000_0020);
            repeat(2) @(posedge clk);
            csr_read(ADDR_STATUS, rdata);
            check("TC04", rdata[5] == 1'b0, "STATUS[5] cleared");
            check("TC04", intr_out == 1'b0, "intr_out low after clear");
        end

        // ---------------------------------------------------
        // TC05: Enable mask blocks intr_out
        // ---------------------------------------------------
        begin
            // Set source 7, but ENABLE[7] = 0
            @(posedge clk); #1;
            intr_src[7] = 1'b1;
            @(posedge clk); #1;
            intr_src[7] = 1'b0;
            repeat(2) @(posedge clk);
            check("TC05", intr_out == 1'b0, "intr_out stays low when ENABLE=0");
        end

        // ---------------------------------------------------
        // TC06: Multiple sources → intr_out OR
        // ---------------------------------------------------
        begin
            // Enable 5 and 7
            csr_write(ADDR_ENABLE, 32'h0000_00A0); // bits 5+7
            @(posedge clk); #1; intr_src[5] = 1'b1;
            @(posedge clk); #1; intr_src[5] = 1'b0; intr_src[7] = 1'b1;
            @(posedge clk); #1; intr_src[7] = 1'b0;
            repeat(2) @(posedge clk);
            check("TC06", intr_out == 1'b1, "intr_out high on multi-source");
            // Clear all
            csr_write(ADDR_CLEAR, 32'hFFFF_FFFF);
            @(posedge clk);
            check("TC06", intr_out == 1'b0, "intr_out low after clear all");
        end

        // ---------------------------------------------------
        // TC07: INTR_SET writes set STATUS bits (test register)
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            csr_write(ADDR_SET, 32'h0000_000F); // set bits 0-3
            repeat(2) @(posedge clk);
            csr_read(ADDR_STATUS, rdata);
            check("TC07", rdata[3:0] == 4'b1111, "STATUS[3:0] set via INTR_SET");
            // Clean up
            csr_write(ADDR_CLEAR, 32'h0000_000F);
        end

        // ---------------------------------------------------
        // TC08: Back-pressure — source edge during CLEAR
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            // Pre-condition: set ENABLE[8]
            csr_write(ADDR_ENABLE, 32'h0000_0100);
            @(posedge clk); #1; intr_src[8] = 1'b1;
            @(posedge clk); #1; intr_src[8] = 1'b0;
            repeat(2) @(posedge clk);
            // Simultaneous clear + new edge
            csr_write(ADDR_CLEAR, 32'h0000_0100);
            @(posedge clk); #1; intr_src[8] = 1'b1;
            @(posedge clk); #1; intr_src[8] = 1'b0;
            repeat(2) @(posedge clk);
            csr_read(ADDR_STATUS, rdata);
            check("TC08", rdata[8] == 1'b1, "STATUS[8] re-captured after CLEAR+new edge");
        end

        $display("=== RESULT: %0d PASS, %0d FAIL ===", pass_cnt, fail_cnt);
        $display("GREEN PHASE: Expect ALL PASS");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail_cnt != 0) $fatal(1, "tb_intr_ctrl: %0d check(s) FAILED", fail_cnt);
        $finish;
    end

endmodule
