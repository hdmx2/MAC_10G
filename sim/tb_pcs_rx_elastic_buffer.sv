// tb_pcs_rx_elastic_buffer.sv — RED phase self-checking testbench
// WBS-5-A.3: ≥10 TC, verify stub FAILs

`timescale 1ns / 1ps

module tb_pcs_rx_elastic_buffer;

    localparam WR_CLK_PERIOD = 3100;  // ~322.265 MHz
    localparam RD_CLK_PERIOD = 6400;  // ~156.25 MHz

    // DUT signals
    logic        wr_clk;
    logic        rd_clk;
    logic        rst_n;
    // MI-065-CR: 读侧 (xgmii_clk 域) 复位, 与写侧复位独立
    logic        xgmii_rst_n;
    // MI-065-DP: 弹性缓冲条目宽度 74-bit ([73:72]=reserved, [71:64]=rxc, [63:0]=rxd)
    logic [73:0] wr_data_i;
    logic        wr_valid_i;
    logic [73:0] rd_data_o;
    logic        rd_valid_o;
    logic        half_full_o;
    logic        overflow_o;
    logic        underflow_o;
    logic [5:0]  fifo_level_o;

    localparam logic [73:0] EB_IDLE_ENTRY = {2'b00, 8'hFF, 64'h0707070707070707};

    integer tc_pass, tc_fail, tc_total;

    // PERF-RX-LAT-64NS: 本 TB 用显式参数覆盖固定为"深配置" 32/16/30,
    //   用于在深水位下验证算法本身(填满/半满/溢出/排空), 与 RTL 默认值
    //   8/4/2/settle2 解耦 —— RTL 默认(出货)配置由 tb_rx_latency_64ns.sv
    //   (整链延迟) 与 sim/latency/eb_drift_check.py (±ppm 漂移) 覆盖。
    pcs_rx_elastic_buffer #(
        .FIFO_DEPTH(32),
        .HALF_FULL_THRESHOLD(16),
        .OVERFLOW_THRESHOLD(30),
        .UNDERFLOW_THRESHOLD(2),
        .SETTLE_CYCLES(2)
    ) u_dut (
        .wr_clk      (wr_clk),
        .rd_clk      (rd_clk),
        .rst_n       (rst_n),
        .rd_rst_n    (xgmii_rst_n),   // MI-065-CR: 读侧 (xgmii) 复位
        .wr_data_i   (wr_data_i),
        .wr_valid_i  (wr_valid_i),
        .rd_data_o   (rd_data_o),
        .rd_valid_o  (rd_valid_o),
        .half_full_o (half_full_o),
        .overflow_o  (overflow_o),
        .underflow_o (underflow_o),
        .fifo_level_o(fifo_level_o)
    );

    // Clock generation
    always #(WR_CLK_PERIOD/2) wr_clk = ~wr_clk;
    always #(RD_CLK_PERIOD/2) rd_clk = ~rd_clk;

    task automatic do_reset();
        wr_clk = 1'b0;
        rd_clk = 1'b0;
        rst_n  = 1'b0;
        xgmii_rst_n = 1'b0;
        wr_data_i  = 74'd0;
        wr_valid_i = 1'b0;
        repeat(20) begin
            @(posedge wr_clk);
            @(posedge rd_clk);
        end
        rst_n = 1'b1;
        xgmii_rst_n = 1'b1;
        repeat(10) begin
            @(posedge wr_clk);
            @(posedge rd_clk);
        end
    endtask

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

    initial begin
        tc_pass  = 0;
        tc_fail  = 0;
        tc_total = 0;

        $display("========================================");
        $display(" tb_pcs_rx_elastic_buffer — RED Phase");
        $display("========================================");

        do_reset();

        // TC1: Reset state check
        @(posedge wr_clk);
        #1 check_tc(1, "RESET rd_data_o=0", (rd_data_o == 74'd0));
        @(posedge rd_clk);
        #1 check_tc(2, "RESET rd_valid_o=0", (rd_valid_o == 1'b0));
        @(posedge wr_clk);
        #1 check_tc(3, "RESET overflow=0", (overflow_o == 1'b0));
        @(posedge rd_clk);
        #1 check_tc(4, "RESET underflow=0", (underflow_o == 1'b0));
        @(posedge wr_clk);
        #1 check_tc(5, "RESET half_full=0 fifo_level=0", (half_full_o == 1'b0 && fifo_level_o == 6'd0));

        // TC6: Write data — expect readable output
        wr_data_i  = 74'h05_ABCDEF0123456789;
        wr_valid_i = 1'b1;
        repeat(10) @(posedge wr_clk);
        wr_valid_i = 1'b0;
        repeat(5) @(posedge wr_clk);
        // Sync to read domain
        repeat(40) @(posedge rd_clk);
        check_tc(6, "WRITE read valid", (rd_valid_o == 1'b1));

        // TC7: Read data must be the written entry (允许时钟补偿插入的 IDLE 列)
        check_tc(7, "WRITE read data = 写入条目 (或补偿 IDLE)",
                 (rd_data_o == wr_data_i) || (rd_data_o == EB_IDLE_ENTRY));

        // TC8: FIFO level tracking
        wr_data_i  = 74'h05_5555555555555555;
        wr_valid_i = 1'b1;
        repeat(20) @(posedge wr_clk);
        wr_valid_i = 1'b0;
        repeat(2) @(posedge wr_clk);
        check_tc(8, "FIFO level reflects fills", (fifo_level_o > 6'd0));

        // TC9: Half-full detection
        check_tc(9, "Half-full detection", (half_full_o == 1'b1 && fifo_level_o >= 6'd16));

        // TC10: Overflow detection — fill beyond depth
        wr_valid_i = 1'b1;
        repeat(20) @(posedge wr_clk);
        wr_valid_i = 1'b0;
        repeat(2) @(posedge wr_clk);
        check_tc(10, "Overflow detection", (overflow_o == 1'b1));

        // TC11: Underflow detection — drain FIFO
        repeat(80) @(posedge rd_clk);
        @(posedge rd_clk);
        #1 check_tc(11, "Underflow detection after drain", (underflow_o == 1'b1));

        // TC12: Normal operation after drain
        wr_data_i  = 74'h05_123456789ABCDEF0;
        wr_valid_i = 1'b1;
        repeat(5) @(posedge wr_clk);
        wr_valid_i = 1'b0;
        repeat(20) @(posedge rd_clk);
        check_tc(12, "Post-drain recovered read valid", (rd_valid_o == 1'b1));

        // TC13: 读侧复位 (xgmii_rst_n) 独立清读指针/输出, 不清写侧数据
        //   MI-065-CR: 读侧复位来自 xgmii_clk 域, 不得与 pcs 域复位混用
        xgmii_rst_n = 1'b0;
        repeat(3) @(posedge rd_clk);
        #1 check_tc(13, "xgmii_rst_n 拉低后 rd_valid_o=0", (rd_valid_o == 1'b0));
        xgmii_rst_n = 1'b1;
        repeat(30) @(posedge rd_clk);
        #1 check_tc(13, "xgmii_rst_n 释放后恢复读有效", (rd_valid_o == 1'b1));

        // Summary
        repeat(5) @(posedge wr_clk);
        $display("========================================");
        $display(" RESULT: %0d/%0d PASS, %0d FAIL", tc_pass, tc_total, tc_fail);
        $display("========================================");
        if (tc_fail > 0) begin
            $display(" RESULT: FAIL (%0d/%0d PASS, %0d FAIL)", tc_pass, tc_total, tc_fail);
            $fatal(1, "tb_pcs_rx_elastic_buffer: %0d failure(s)", tc_fail);
        end else begin
            $display(" RESULT: PASS (%0d/%0d)", tc_pass, tc_total);
        end
        $finish;
    end

endmodule
