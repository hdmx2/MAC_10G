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

    rx_engine_10g #(.DATA_WIDTH(64)) dut (.*);

    initial begin clk=0; forever #(CLK_PERIOD/2) clk=~clk; end

    function [31:0] crc8b(input [31:0] c, input [7:0] d); integer j;
    begin crc8b=c; for(j=0;j<8;j++) crc8b=(crc8b[31]^d[7-j])?{crc8b[30:0],1'b0}^32'h04C11DB7:{crc8b[30:0],1'b0}; end
    endfunction
    function [31:0] crc64b(input [31:0] c, input [63:0] d);
    begin crc64b=crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(c,d[7:0]),d[15:8]),d[23:16]),d[31:24]),d[39:32]),d[47:40]),d[55:48]),d[63:56]); end
    endfunction

    integer i,tcnt; reg [31:0] sw_crc;
    initial begin
        xgmii_rxd_i=0; xgmii_rxc_i=0; xgmii_rx_valid_i=0;
        rx_enable_i=0; promiscuous_i=0; fcs_strip_i=0;
        max_frame_len_i=16384; jumbo_enable_i=1;
        rst_n=0; repeat(10) @(posedge clk); rst_n=1; @(posedge clk);
        repeat(5) begin xgmii_rxd_i=64'h0707070707070707; xgmii_rxc_i=8'hFF; xgmii_rx_valid_i=1; @(posedge clk); end
        rx_enable_i=1;

        // Simple 64B frame
        $display("=== Preamble ===");
        xgmii_rxd_i=64'hD5555555555555FB; xgmii_rxc_i=8'h01; xgmii_rx_valid_i=1; @(posedge clk);

        sw_crc=32'hFFFFFFFF;
        for(i=0;i<8;i++) begin
            xgmii_rxd_i=(64'hAAAA000000000001 + i*8); xgmii_rxc_i=8'h00; xgmii_rx_valid_i=1;
            sw_crc=crc64b(sw_crc, xgmii_rxd_i);
            $display("Beat %0d: rxd=%h, sw_crc=%h", i, xgmii_rxd_i, sw_crc);
            @(posedge clk);
        end
        // FCS: lane0=~crc[31:24], lane1=~crc[23:16], lane2=~crc[15:8], lane3=~crc[7:0]
        xgmii_rxd_i={32'h0, ~sw_crc[7:0], ~sw_crc[15:8], ~sw_crc[23:16], ~sw_crc[31:24]};
        xgmii_rxc_i=8'h00; xgmii_rx_valid_i=1;
        sw_crc=crc64b(sw_crc, xgmii_rxd_i);
        $display("FCS:    rxd=%h, sw_crc(after+FCS)=%h", xgmii_rxd_i, sw_crc);
        @(posedge clk);
        // Idle
        for(i=0;i<3;i++) begin
            xgmii_rxd_i=64'h0707070707070707; xgmii_rxc_i=8'hFF; xgmii_rx_valid_i=1;
            @(posedge clk);
        end
        repeat(20) @(posedge clk);
        $display("=== Results ===");
        $display("fcs_err=%b frame_err=%b frame_cnt=%0d busy=%b crc_reg=%h",
            rx_fcs_err_o, rx_frame_err_o, rx_frame_cnt_o, rx_busy_o, dbg_crc_reg_o);
        $finish;
    end

    initial begin tcnt=0; repeat(5000) begin @(posedge clk); tcnt=tcnt+1; end $display("TIMEOUT"); $finish; end

    // Monitor
    always @(posedge clk) begin
        $display("[%0t] rxd_low=%h rxc=%h valid=%b busy=%b fcs=%b frame=%b crc=%h",
            $time, xgmii_rxd_i[31:0], xgmii_rxc_i, xgmii_rx_valid_i,
            rx_busy_o, rx_fcs_err_o, rx_frame_err_o, dbg_crc_reg_o);
    end
endmodule
