//=============================================================================
// tb_tx_engine_10g.sv — TX Engine Self-Checking Testbench — RED phase
// WBS-2.1 | TDD RED: expects all tests to fail against stub
//=============================================================================

`timescale 1ns / 1ps

module tb_tx_engine_10g;

    localparam CLK_PERIOD = 6.4; // 156.25 MHz
    localparam TC = CLK_PERIOD / 2;
    localparam DW = 64;

    logic clk;
    logic rst_n;
    logic [DW-1:0] axis_tdata_i;
    logic [7:0]    axis_tkeep_i;
    logic          axis_tvalid_i;
    logic          axis_tready_o;
    logic          axis_tlast_i;
    logic          axis_tuser_i;
    logic [DW-1:0] xgmii_txd_o;
    logic [7:0]    xgmii_txc_o;
    logic          xgmii_tx_valid_o;
    logic          tx_enable_i;
    logic          fcs_insert_i;
    logic          pad_enable_i;
    logic [15:0]   max_frame_len_i;
    logic          tx_busy_o;
    logic          tx_frame_done_o;
    logic [31:0]   tx_frame_cnt_o;
    // MI-060-G fix: tx_engine_10g REFACTOR added these ports; undeclared
    //   signals broke the implicit .* connection (VRFC 10-2996 on pad_enable_i
    //   and these). pad_insert_i was also renamed to pad_enable_i to match RTL.
    logic [7:0]    ifg_delay_i;
    logic [7:0]    ifg_deficit_i;
    logic          jumbo_enable_i;
    wire           tx_underrun_o;

    int pass_cnt, fail_cnt;
    string test_name;

    tx_engine_10g #(.DATA_WIDTH(DW)) dut (.*);

    // Clock
    initial begin clk=0; forever #TC clk=~clk; end

    // Test runner
    initial begin
        pass_cnt=0; fail_cnt=0;

        rst_n=0; tx_enable_i=0; fcs_insert_i=1; pad_enable_i=1;
        axis_tvalid_i=0; axis_tdata_i=0; axis_tkeep_i=0; axis_tlast_i=0; axis_tuser_i=0;
        max_frame_len_i=1518;
        ifg_delay_i=8'd12; ifg_deficit_i=8'd0; jumbo_enable_i=1'b0;
        #(50); rst_n=1; #(20);

        tc1_normal_frame();
        tc2_min_frame_64b();
        tc3_long_frame_1518b();
        tc4_pad_insert();
        tc5_no_fcs();
        tc6_back_to_back();

        #(200);
        report();
        $finish;
    end

    //=========================================================================
    // TC-1: Normal 128-byte frame (DA+SA+Type+120B Data + 4B FCS)
    //=========================================================================
    task tc1_normal_frame();
        logic [31:0] exp_cnt;
        test_name="TC-1 Normal 128B frame";
        $display("\n=== %s ===", test_name);

        tx_enable_i=1;
        exp_cnt = tx_frame_cnt_o + 1;
        send_frame(128, 16'h0800);
        #(200);

        if (tx_frame_cnt_o == exp_cnt) begin
            pass_cnt++; $display("  PASS");
        end else begin
            fail_cnt++; $display("  FAIL (frame_cnt=%0d exp=%0d)", tx_frame_cnt_o, exp_cnt);
        end
    endtask

    //=========================================================================
    // TC-2: Minimum valid frame 64 bytes
    //=========================================================================
    task tc2_min_frame_64b();
        logic [31:0] exp_cnt;
        test_name="TC-2 Min 64B frame";
        $display("\n=== %s ===", test_name);

        exp_cnt = tx_frame_cnt_o + 1;
        send_frame(60, 16'h0800); // 60B payload + 4B FCS = 64B
        #(200);

        if (tx_frame_cnt_o == exp_cnt) begin
            pass_cnt++; $display("  PASS");
        end else begin
            fail_cnt++; $display("  FAIL (frame_cnt=%0d exp=%0d)", tx_frame_cnt_o, exp_cnt);
        end
    endtask

    //=========================================================================
    // TC-3: Long frame 1518 bytes
    //=========================================================================
    task tc3_long_frame_1518b();
        logic [31:0] exp_cnt;
        test_name="TC-3 1518B frame";
        $display("\n=== %s ===", test_name);

        exp_cnt = tx_frame_cnt_o + 1;
        send_frame(1514, 16'h0800);
        #(300);

        if (tx_frame_cnt_o == exp_cnt) begin
            pass_cnt++; $display("  PASS");
        end else begin
            fail_cnt++; $display("  FAIL (frame_cnt=%0d exp=%0d)", tx_frame_cnt_o, exp_cnt);
        end
    endtask

    //=========================================================================
    // TC-4: Pad insertion (14B payload → pad to 64B)
    //=========================================================================
    task tc4_pad_insert();
        logic [31:0] exp_cnt;
        test_name="TC-4 Pad insertion 14B→64B";
        $display("\n=== %s ===", test_name);

        pad_enable_i=1;
        exp_cnt = tx_frame_cnt_o + 1;
        send_frame(14, 16'h0800);
        #(200);

        if (tx_frame_cnt_o == exp_cnt) begin
            pass_cnt++; $display("  PASS");
        end else begin
            fail_cnt++; $display("  FAIL (frame_cnt=%0d exp=%0d)", tx_frame_cnt_o, exp_cnt);
        end
    endtask

    //=========================================================================
    // TC-5: FCS disabled
    //=========================================================================
    task tc5_no_fcs();
        logic [31:0] exp_cnt;
        test_name="TC-5 FCS insert=0";
        $display("\n=== %s ===", test_name);

        fcs_insert_i=0;
        exp_cnt = tx_frame_cnt_o + 1;
        send_frame(120, 16'h0800);
        #(200);
        fcs_insert_i=1;

        if (tx_frame_cnt_o == exp_cnt) begin
            pass_cnt++; $display("  PASS");
        end else begin
            fail_cnt++; $display("  FAIL (frame_cnt=%0d exp=%0d)", tx_frame_cnt_o, exp_cnt);
        end
    endtask

    //=========================================================================
    // TC-6: Back-to-back frames (IFG ≥ 12 bytes)
    //=========================================================================
    task tc6_back_to_back();
        logic [31:0] exp_cnt;
        test_name="TC-6 Back-to-back";
        $display("\n=== %s ===", test_name);

        exp_cnt = tx_frame_cnt_o + 2;
        send_frame(100, 16'h0800);
        send_frame(80, 16'h86DD);
        #(400);

        if (tx_frame_cnt_o == exp_cnt) begin
            pass_cnt++; $display("  PASS");
        end else begin
            fail_cnt++; $display("  FAIL (frame_cnt=%0d exp=%0d)", tx_frame_cnt_o, exp_cnt);
        end
    endtask

    //=========================================================================
    // AXI-Stream frame sender (with timeout for RED stub)
    //=========================================================================
    task send_frame(input int len_bytes, input [15:0] eth_type);
        int i, words, to_cnt;
        words = (len_bytes+7)/8;
        @(posedge clk);
        axis_tvalid_i=1;
        for(i=0; i<words; i++) begin
            axis_tdata_i = gen_word(i, len_bytes, eth_type);
            axis_tkeep_i = (i==words-1 && (len_bytes%8)!=0)
                ? (8'hFF >> (8-(len_bytes%8)))
                : 8'hFF;
            axis_tlast_i = (i==words-1);
            @(posedge clk);
            to_cnt=0;
            while (!axis_tready_o && i<words-1 && to_cnt<100) begin
                @(posedge clk); to_cnt++;
            end
            if (to_cnt>=100) begin
                axis_tvalid_i=0; axis_tlast_i=0;
                return;
            end
        end
        axis_tvalid_i=0; axis_tlast_i=0;
    endtask

    function automatic logic [DW-1:0] gen_word(input int idx, input int total, input [15:0] etype);
        logic [DW-1:0] w;
        if (idx==0)      w = {48'h000102030405, etype}; // DA + Type
        else if (idx==1) w = 64'h060708090A0B0C0D;
        else             w = {32'h0, idx[15:0], idx[15:0]};
        return w;
    endfunction

    //=========================================================================
    task report();
        $display("\n========================================");
        $display("  TX ENGINE RED TB: %0d/%0d PASS", pass_cnt, pass_cnt+fail_cnt);
        $display("========================================");
    endtask

endmodule
