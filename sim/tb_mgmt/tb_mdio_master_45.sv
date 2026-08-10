//==============================================================================
// tb_mdio_master_45 — Self-Checking Testbench
// WBS-4-C.3 RED Phase: expects ALL FAIL (stub outputs all 0)
//==============================================================================
`timescale 1ns / 1ps

module tb_mdio_master_45;

    localparam int CLK_PERIOD = 8;  // 125 MHz
    localparam int MDC_DIV    = 10; // mdc = 12.5 MHz (C45 compatible)

    logic clk, rst_n;

    // Command
    logic        cmd_valid;
    logic [1:0]  op;
    logic [4:0]  phy_addr;
    logic [4:0]  devad;
    logic [15:0] reg_addr;
    logic [15:0] wr_data;
    logic        clause45_en;

    // Response
    logic        busy, done, err;
    logic [15:0] rd_data;

    // MDIO
    logic mdc, mdio_oe, mdio_out, mdio_in;
    wire  mdio_line;

    // Tri-state buffer for MDIO slave simulation
    logic mdio_slave_out;
    logic mdio_slave_oe;
    assign mdio_line = mdio_oe ? mdio_out : (mdio_slave_oe ? mdio_slave_out : 1'bz);
    assign mdio_in   = mdio_line;

    mdio_master_45 #(.MDC_DIV(MDC_DIV)) dut (.*);

    //--------------------------------------------------------------------------
    // Clock & Reset
    //--------------------------------------------------------------------------
    always #(CLK_PERIOD/2) clk = ~clk;

    initial begin
        clk   = 0;
        rst_n = 0;
        cmd_valid = 0;
        op        = 2'b00;
        phy_addr  = 5'd0;
        devad     = 5'd0;
        reg_addr  = 16'd0;
        wr_data   = 16'd0;
        clause45_en = 1'b0;
        mdio_slave_out = 1'b0;
        mdio_slave_oe  = 1'b0;
        repeat(5) @(posedge clk);
        rst_n = 1;
    end

    //--------------------------------------------------------------------------
    // Helper: issue MDIO command and wait for done/timeout
    //--------------------------------------------------------------------------
    task automatic issue_cmd(
        input logic [1:0]  t_op,
        input logic [4:0]  t_phy,
        input logic [4:0]  t_dev,
        input logic [15:0] t_reg,
        input logic [15:0] t_wdata,
        input logic        t_c45
    );
        @(posedge clk);
        op          = t_op;
        phy_addr    = t_phy;
        devad       = t_dev;
        reg_addr    = t_reg;
        wr_data     = t_wdata;
        clause45_en = t_c45;
        cmd_valid   = 1'b1;
        @(posedge clk);
        cmd_valid   = 1'b0;
    endtask

    //--------------------------------------------------------------------------
    // Check helper
    //--------------------------------------------------------------------------
    int tc_pass, tc_fail;
    task automatic check(input logic condition, input string msg);
        if (condition) begin
            $display("  [TC PASS] %s", msg);
            tc_pass++;
        end else begin
            $display("  [TC FAIL] %s", msg);
            tc_fail++;
        end
    endtask

    task automatic tc_header(input string name);
        $display("  %s", name);
    endtask

    //--------------------------------------------------------------------------
    // MDIO Slave model — simple responder
    //--------------------------------------------------------------------------
    // For RED phase, the slave doesn't matter — all responses are 0.
    // This will be elaborated for GREEN phase.

    //--------------------------------------------------------------------------
    // Test Sequence
    //--------------------------------------------------------------------------
    initial begin
        tc_pass = 0;
        tc_fail = 0;

        wait(rst_n);
        repeat(2) @(posedge clk);

        //----------------------------------------------------------------------
        // TC01: Clause 22 Write
        //----------------------------------------------------------------------
        tc_header("TC01: Clause 22 Write (PHY=1, REG=2, DATA=0xAAAA)");
        issue_cmd(.t_op(2'b01), .t_phy(5'd1), .t_dev(5'd2), .t_reg(16'd0),
                  .t_wdata(16'hAAAA), .t_c45(1'b0));
        @(posedge clk); #1;
        check(busy == 1'b1, "busy should be 1 during transaction");

        //----------------------------------------------------------------------
        // TC02: Clause 22 Read
        //----------------------------------------------------------------------
        tc_header("TC02: Clause 22 Read (PHY=3, REG=5)");
        issue_cmd(.t_op(2'b10), .t_phy(5'd3), .t_dev(5'd5), .t_reg(16'd0),
                  .t_wdata(16'd0), .t_c45(1'b0));
        repeat(20) @(posedge clk);
        check(done == 1'b1, "done should pulse after C22 read");
        if (done) check(rd_data != 16'd0, "read data should be non-zero");

        //----------------------------------------------------------------------
        // TC03: Clause 45 Address Frame
        //----------------------------------------------------------------------
        tc_header("TC03: Clause 45 Address Frame (PHY=1, DEVAD=3, ADDR=0x0007)");
        issue_cmd(.t_op(2'b00), .t_phy(5'd1), .t_dev(5'd3), .t_reg(16'h0007),
                  .t_wdata(16'd0), .t_c45(1'b1));
        repeat(20) @(posedge clk);
        check(done == 1'b1, "done should pulse after C45 address");

        //----------------------------------------------------------------------
        // TC04: Clause 45 Write (after address)
        //----------------------------------------------------------------------
        tc_header("TC04: Clause 45 Write (PHY=1, DEVAD=3, DATA=0xDEAD)");
        issue_cmd(.t_op(2'b01), .t_phy(5'd1), .t_dev(5'd3), .t_reg(16'd0),
                  .t_wdata(16'hDEAD), .t_c45(1'b1));
        repeat(20) @(posedge clk);
        check(done == 1'b1, "done should pulse after C45 write");

        //----------------------------------------------------------------------
        // TC05: Clause 45 Read (after address)
        //----------------------------------------------------------------------
        tc_header("TC05: Clause 45 Read (PHY=1, DEVAD=3)");
        issue_cmd(.t_op(2'b10), .t_phy(5'd1), .t_dev(5'd3), .t_reg(16'd0),
                  .t_wdata(16'd0), .t_c45(1'b1));
        repeat(25) @(posedge clk);
        check(done == 1'b1, "done should pulse after C45 read");
        if (done) check(rd_data != 16'd0, "C45 read data should be non-zero");

        //----------------------------------------------------------------------
        // TC06: Back-to-back transactions
        //----------------------------------------------------------------------
        tc_header("TC06: Back-to-back Clause 22 writes");
        issue_cmd(.t_op(2'b01), .t_phy(5'd2), .t_dev(5'd1), .t_reg(16'd0),
                  .t_wdata(16'h1111), .t_c45(1'b0));
        repeat(15) @(posedge clk);
        issue_cmd(.t_op(2'b01), .t_phy(5'd3), .t_dev(5'd2), .t_reg(16'd0),
                  .t_wdata(16'h2222), .t_c45(1'b0));
        repeat(15) @(posedge clk);
        check(done == 1'b1, "done should pulse after back-to-back write");

        //----------------------------------------------------------------------
        // TC07: MDC generation check
        //----------------------------------------------------------------------
        tc_header("TC07: MDC should toggle during transaction");
        issue_cmd(.t_op(2'b01), .t_phy(5'd1), .t_dev(5'd1), .t_reg(16'd0),
                  .t_wdata(16'h3333), .t_c45(1'b0));
        repeat(5) @(posedge clk);
        // After some cycles, mdc should have toggled at least once from 0
        check(mdc == 1'b1, "MDC should be high at some point (toggle detected)");

        //----------------------------------------------------------------------
        // TC08: Error on invalid op during C22
        //----------------------------------------------------------------------
        tc_header("TC08: Error handling — invalid op (11) for C22");
        issue_cmd(.t_op(2'b11), .t_phy(5'd1), .t_dev(5'd1), .t_reg(16'd0),
                  .t_wdata(16'd0), .t_c45(1'b0));
        repeat(15) @(posedge clk);
        check(err == 1'b1, "err should be 1 for invalid C22 op");

        //----------------------------------------------------------------------
        // Summary
        //----------------------------------------------------------------------
        $display("\n=== RESULT: %0d PASS, %0d FAIL ===", tc_pass, tc_fail);
        $display("RED PHASE: Expect ALL FAIL (stub outputs fixed 0)\n");
        $finish;
    end

endmodule
