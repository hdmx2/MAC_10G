`timescale 1ns / 1ps

module tb_rx_debug;
    localparam CLK_PERIOD = 6.4;
    reg clk, rst_n;
    reg [63:0] xgmii_rxd_i;
    reg [7:0]  xgmii_rxc_i;
    reg        xgmii_rx_valid_i;
    wire       rx_busy_o, rx_frame_err_o, rx_fcs_err_o;
    wire [31:0] rx_frame_cnt_o;
    wire [31:0] dbg_crc_reg_o;

    reg  rx_enable_i;
    reg  promiscuous_i;
    reg  fcs_strip_i;
    reg [15:0] max_frame_len_i;
    reg  jumbo_enable_i;
    wire [63:0] axis_tdata_o;
    wire [7:0]  axis_tkeep_o;
    wire axis_tvalid_o, axis_tlast_o, axis_tuser_o;
    // MI-060-G fix: rx_engine_10g ports missing for implicit .* connection.
    //   axis_tready_i (input) + 4 RX stat-counter outputs were undeclared,
    //   causing VRFC 10-2996 "not found for implicit .* port connection".
    wire axis_tready_i = 1'b1;
    wire [31:0] rx_runt_cnt_o, rx_jabber_cnt_o, rx_fcs_err_cnt_o, rx_good_cnt_o;
    // MI-061-B1: rx_engine 新增 PAUSE 检测输出端口 (.* 连接需同名信号)
    wire rx_pause_req_o;
    wire [15:0] rx_pause_quanta_o;
    // MI-064: rx_engine_10g 的帧长输出端口缺同名 net, .* 连接会报
    //   "could not find connection for implicit named port 'rx_frame_len_o'"
    wire [15:0] rx_frame_len_o;

    rx_engine_10g #(.DATA_WIDTH(64)) dut (.*);

    initial begin clk=0; forever #(CLK_PERIOD/2) clk=~clk; end

    function [31:0] crc8b(input [31:0] c, input [7:0] d); integer j;
    begin crc8b=c; for(j=0;j<8;j++) crc8b=(crc8b[31]^d[7-j])?{crc8b[30:0],1'b0}^32'h04C11DB7:{crc8b[30:0],1'b0}; end
    endfunction
    function [31:0] crc64b(input [31:0] c, input [63:0] d);
    begin crc64b=crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(c,d[7:0]),d[15:8]),d[23:16]),d[31:24]),d[39:32]),d[47:40]),d[55:48]),d[63:56]); end
    endfunction

    integer i,tcnt,err_cnt; reg [31:0] sw_crc;
    // MI-061-B3 / LL-R-017: negedge 驱动 + FCS beat rxc=0xF0 (lanes4-7=控制)
    task automatic xb(input [63:0] d, input [7:0] c);
    begin @(negedge clk); xgmii_rxd_i=d; xgmii_rxc_i=c; xgmii_rx_valid_i=1; end
    endtask
    initial begin
        xgmii_rxd_i=0; xgmii_rxc_i=0; xgmii_rx_valid_i=0;
        rx_enable_i=0; promiscuous_i=0; fcs_strip_i=0;
        max_frame_len_i=16384; jumbo_enable_i=1;
        rst_n=0; repeat(10) @(posedge clk); rst_n=1; @(posedge clk);
        repeat(5) xb(64'h0707070707070707, 8'hFF);
        rx_enable_i=1;

        // Simple 64B frame
        $display("=== Preamble ===");
        xb(64'hD5555555555555FB, 8'h01);

        sw_crc=32'hFFFFFFFF;
        begin : data_loop
            reg [63:0] beat_val;
            for(i=0;i<8;i++) begin
                beat_val = (64'hAAAA000000000001 + i*8);
                sw_crc=crc64b(sw_crc, beat_val);
                $display("Beat %0d: rxd=%h, sw_crc=%h", i, beat_val, sw_crc);
                xb(beat_val, 8'h00);
            end
        end
        // FCS: lane0=~crc[31:24], lane1=~crc[23:16], lane2=~crc[15:8], lane3=~crc[7:0]
        // MI-061-B3: rxc=0xF0 — lanes4-7 控制, 仅 lanes0-3 (FCS) 参与 CRC
        //   注: rxd/rxc 必须在 xb() 内同拍原子写入, 若提前在 negedge 返回点
        //   先写 rxd 而 rxc 仍=0x00, FCS beat 会被全数据 keep 处理两次
        $display("FCS:    rxd=%h, sw_crc(after+FCS)=%h",
                 {32'h0, ~sw_crc[7:0], ~sw_crc[15:8], ~sw_crc[23:16], ~sw_crc[31:24]}, sw_crc);
        xb({32'h0, ~sw_crc[7:0], ~sw_crc[15:8], ~sw_crc[23:16], ~sw_crc[31:24]}, 8'hF0);
        // Idle
        for(i=0;i<3;i++) xb(64'h0707070707070707, 8'hFF);
        repeat(20) @(posedge clk);
        $display("=== Results ===");
        $display("fcs_err=%b frame_err=%b frame_cnt=%0d busy=%b crc_reg=%h",
            rx_fcs_err_o, rx_frame_err_o, rx_frame_cnt_o, rx_busy_o, dbg_crc_reg_o);
        // P0-03: 本 TB 原为纯调试脚手架 (无自检, 恒 exit 0 → 假 PASS 通道)。
        //   按最小判定强度补失败出口: 期望帧被收到 (frame_cnt>=1), 且无 fcs/frame 错误。
        //   判定仍弱 (不检查数据内容), 清单 judge 保持 exit, 此处只保证"红灯可见"。
        err_cnt = 0;
        if (rx_frame_cnt_o == 0) begin
            $display("[FAIL] frame_cnt=0 (帧未被接收)");
            err_cnt = err_cnt + 1;
        end
        if (rx_frame_err_o) begin
            $display("[FAIL] frame_err asserted");
            err_cnt = err_cnt + 1;
        end
        if (rx_fcs_err_o) begin
            $display("[FAIL] fcs_err asserted");
            err_cnt = err_cnt + 1;
        end
        $display("=== Summary: %0d FAIL ===", err_cnt);
        if (err_cnt != 0) $fatal(1, "tb_rx_debug: %0d check(s) FAILED", err_cnt);
        $display("RESULT: PASS");
        $finish;
    end

    initial begin tcnt=0; repeat(5000) begin @(posedge clk); tcnt=tcnt+1; end
        $display("[FAIL] TIMEOUT after %0d cycles", tcnt);
        $fatal(1, "tb_rx_debug: TIMEOUT after %0d cycles", tcnt); end

    // Monitor
    always @(posedge clk) begin
        $display("[%0t] rxd_low=%h rxc=%h valid=%b busy=%b fcs=%b frame=%b crc=%h",
            $time, xgmii_rxd_i[31:0], xgmii_rxc_i, xgmii_rx_valid_i,
            rx_busy_o, rx_fcs_err_o, rx_frame_err_o, dbg_crc_reg_o);
    end
endmodule
