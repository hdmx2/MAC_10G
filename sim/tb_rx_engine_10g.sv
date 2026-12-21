//=============================================================================
// tb_rx_engine_10g.sv — RX Engine 10G Self-Checking Testbench — GREEN
// Phase 2 Batch 1 | TDD GREEN phase
// Compatible: Vivado 2020.2 XSim
//=============================================================================

`timescale 1ns / 1ps

module tb_rx_engine_10g;

    localparam CLK_PERIOD = 6.4;

    reg                 clk;
    reg                 rst_n;
    reg  [63:0]         xgmii_rxd_i;
    reg  [7:0]          xgmii_rxc_i;
    reg                 xgmii_rx_valid_i;
    wire [63:0]         axis_tdata_o;
    wire [7:0]          axis_tkeep_o;
    wire                axis_tvalid_o;
    wire                axis_tlast_o;
    wire                axis_tuser_o;
    reg                 rx_enable_i;
    reg                 promiscuous_i;
    reg                 fcs_strip_i;
    reg  [15:0]         max_frame_len_i;
    reg                 jumbo_enable_i;
    wire                rx_busy_o;
    wire                rx_frame_err_o;
    wire                rx_fcs_err_o;
    wire [31:0]         rx_frame_cnt_o;

    rx_engine_10g #(.DATA_WIDTH(64)) dut (
        .clk, .rst_n,
        .xgmii_rxd_i, .xgmii_rxc_i, .xgmii_rx_valid_i,
        .axis_tdata_o, .axis_tkeep_o, .axis_tvalid_o,
        .axis_tlast_o, .axis_tuser_o,
        .rx_enable_i, .promiscuous_i, .fcs_strip_i,
        .max_frame_len_i, .jumbo_enable_i,
        .rx_busy_o, .rx_frame_err_o, .rx_fcs_err_o, .rx_frame_cnt_o
    );

    initial begin clk=0; forever #(CLK_PERIOD/2) clk=~clk; end

    // MI-061-B3 / LL-R-017: 改 negedge 驱动, 消除 posedge 返回后 blocking 写入
    //   与 DUT always_ff 同沿竞争 (曾致第一个 data beat 整拍丢失, byte_cnt 少 8)
    task xb(input [63:0] d, input [7:0] c);
    begin @(negedge clk); xgmii_rxd_i=d; xgmii_rxc_i=c; xgmii_rx_valid_i=1; end
    endtask
    task xd(input [63:0] d); begin xb(d, 8'h00); end endtask
    task xi; begin xb(64'h0707070707070707, 8'hFF); end endtask

    function [31:0] crc8b(input [31:0] c, input [7:0] d); integer j;
    begin crc8b=c; for(j=0;j<8;j++) crc8b=(crc8b[31]^d[7-j])?{crc8b[30:0],1'b0}^32'h04C11DB7:{crc8b[30:0],1'b0}; end
    endfunction
    function [31:0] crc64b(input [31:0] c, input [63:0] d);
    begin crc64b=crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(c,d[7:0]),d[15:8]),d[23:16]),d[31:24]),d[39:32]),d[47:40]),d[55:48]),d[63:56]); end
    endfunction

    integer errors, tn, bi, j;
    // P0-03: 逐用例错误基线 (err0) 与帧计数快照 (cnt0) —— 原实现 errors 为全局累计,
    //   后续用例的 "... PASS" 受前面用例失败影响, 且既有失败会把后面的 PASS 全掩盖。
    integer err0, cnt0;
    reg [31:0] crc_calc;
    reg [63:0] td [0:7];

    integer tcnt;
    // P0-03: 超时看护必须产生非零退出码, 否则 $finish 以 exit 0 结束, 被回归脚本误判 PASS
    initial begin tcnt=0; repeat(20000) begin @(posedge clk); tcnt=tcnt+1; end
        $display("[FAIL] TIMEOUT after %0d cycles", tcnt);
        $fatal(1, "tb_rx_engine_10g: TIMEOUT after %0d cycles", tcnt); end

    initial begin
        errors=0; tn=0;
        xgmii_rxd_i=0; xgmii_rxc_i=0; xgmii_rx_valid_i=0;
        rx_enable_i=0; promiscuous_i=0; fcs_strip_i=0;
        max_frame_len_i=16384; jumbo_enable_i=1;
        rst_n=0; repeat(10) @(posedge clk);
        rst_n=1; @(posedge clk);
        repeat(5) xi();
        rx_enable_i=1;

        //===========================================================
        // TC-1: Normal 64B frame, CORRECT FCS → expect NO error
        //===========================================================
        tn=1; $display("TC-%0d: Normal 64B, correct FCS", tn);
        err0 = errors;   // P0-03: 本用例错误基线
        xb(64'hD5555555555555FB, 8'h01);
        td[0]=64'hAAAA000000000001; td[1]=64'hAAAA000000000009;
        td[2]=64'hAAAA000000000011; td[3]=64'hAAAA000000000019;
        td[4]=64'hAAAA000000000021; td[5]=64'hAAAA000000000029;
        td[6]=64'hAAAA000000000031; td[7]=64'hAAAA000000000039;
        crc_calc=32'hFFFFFFFF;
        for(bi=0;bi<8;bi++) begin crc_calc=crc64b(crc_calc,td[bi]); xd(td[bi]); end
        // MI-061-B3 / CRT-201: FCS beat 用 rxc=0xF0 (lanes4-7=控制, 同 TX txc=0xF0)
        //   旧 xd() 全数据 keep 使 lanes4-7 零字节污染 CRC 残差
        xb({32'h07070707, ~crc_calc[7:0],~crc_calc[15:8],~crc_calc[23:16],~crc_calc[31:24]}, 8'hF0); // MI-061-B1: FCS 拍 lanes4-7=0x07 idle (真实线格式, 覆盖 FCS 剥离路径)
        repeat(3) xi();
        repeat(20) @(posedge clk);
        if (rx_fcs_err_o)   begin $error("TC-1 FAIL: unexpected fcs_err");   errors=errors+1; end
        if (rx_frame_err_o) begin $error("TC-1 FAIL: unexpected frame_err"); errors=errors+1; end
        if (rx_frame_cnt_o!=1) begin $error("TC-1 FAIL: frame_cnt=%0d",rx_frame_cnt_o); errors=errors+1; end
        if (errors==err0) $display("TC-%0d PASS", tn);

        //===========================================================
        // TC-2: 48B frame, CORRECT FCS → expect frame_err (short)
        //===========================================================
        tn=2; $display("TC-%0d: 48B frame, expect frame_err", tn);
        err0 = errors;   // P0-03: 本用例错误基线
        xb(64'hD5555555555555FB, 8'h01);
        td[0]=64'hFEED000000000001; td[1]=64'hFEED000000000009;
        td[2]=64'hFEED000000000011; td[3]=64'hFEED000000000019;
        td[4]=64'hFEED000000000021; td[5]=64'hFEED000000000029;
        crc_calc=32'hFFFFFFFF;
        for(bi=0;bi<6;bi++) begin crc_calc=crc64b(crc_calc,td[bi]); xd(td[bi]); end
        xb({32'h07070707, ~crc_calc[7:0],~crc_calc[15:8],~crc_calc[23:16],~crc_calc[31:24]}, 8'hF0); // MI-061-B1: FCS 拍 lanes4-7=0x07 idle (真实线格式, 覆盖 FCS 剥离路径) // MI-061-B3
        repeat(3) xi();
        repeat(20) @(posedge clk);
        if (!rx_frame_err_o) begin $error("TC-2 FAIL: expected frame_err for short frame"); errors=errors+1; end
        if (rx_fcs_err_o)   begin $error("TC-2 FAIL: unexpected fcs_err"); errors=errors+1; end
        if (errors==err0) $display("TC-%0d PASS", tn);

        //===========================================================
        // TC-3: 64B frame, WRONG FCS → expect fcs_err
        //===========================================================
        tn=3; $display("TC-%0d: 64B frame, wrong FCS", tn);
        err0 = errors;   // P0-03: 本用例错误基线
        xb(64'hD5555555555555FB, 8'h01);
        td[0]=64'hDEAD000000000001; td[1]=64'hDEAD000000000009;
        td[2]=64'hDEAD000000000011; td[3]=64'hDEAD000000000019;
        td[4]=64'hDEAD000000000021; td[5]=64'hDEAD000000000029;
        td[6]=64'hDEAD000000000031; td[7]=64'hDEAD000000000039;
        crc_calc=32'hFFFFFFFF;
        for(bi=0;bi<8;bi++) begin crc_calc=crc64b(crc_calc,td[bi]); xd(td[bi]); end
        xb({32'h07070707, ~(crc_calc[7:0]^8'h01),~crc_calc[15:8],~crc_calc[23:16],~crc_calc[31:24]}, 8'hF0); // MI-061-B1: 真实线格式
        repeat(3) xi();
        repeat(20) @(posedge clk);
        if (!rx_fcs_err_o) begin $error("TC-3 FAIL: expected fcs_err for wrong FCS"); errors=errors+1; end
        if (errors==err0) $display("TC-%0d PASS", tn);

        //===========================================================
        // TC-4: Back-to-back x2, correct FCS
        //===========================================================
        tn=4; $display("TC-%0d: Back-to-back x2", tn);
        err0 = errors;   // P0-03: 本用例错误基线
        // Frame 1
        xb(64'hD5555555555555FB, 8'h01);
        td[0]=64'h1000100010001001; td[1]=64'h1000100010001009;
        td[2]=64'h1000100010001011; td[3]=64'h1000100010001019;
        td[4]=64'h1000100010001021; td[5]=64'h1000100010001029;
        td[6]=64'h1000100010001031; td[7]=64'h1000100010001039;
        crc_calc=32'hFFFFFFFF;
        for(bi=0;bi<8;bi++) begin crc_calc=crc64b(crc_calc,td[bi]); xd(td[bi]); end
        xb({32'h07070707, ~crc_calc[7:0],~crc_calc[15:8],~crc_calc[23:16],~crc_calc[31:24]}, 8'hF0); // MI-061-B1: FCS 拍 lanes4-7=0x07 idle (真实线格式, 覆盖 FCS 剥离路径) // MI-061-B3
        repeat(3) xi();
        // Frame 2
        xb(64'hD5555555555555FB, 8'h01);
        td[0]=64'h2000200020002001; td[1]=64'h2000200020002009;
        td[2]=64'h2000200020002011; td[3]=64'h2000200020002019;
        td[4]=64'h2000200020002021; td[5]=64'h2000200020002029;
        td[6]=64'h2000200020002031; td[7]=64'h2000200020002039;
        crc_calc=32'hFFFFFFFF;
        for(bi=0;bi<8;bi++) begin crc_calc=crc64b(crc_calc,td[bi]); xd(td[bi]); end
        xb({32'h07070707, ~crc_calc[7:0],~crc_calc[15:8],~crc_calc[23:16],~crc_calc[31:24]}, 8'hF0); // MI-061-B1: FCS 拍 lanes4-7=0x07 idle (真实线格式, 覆盖 FCS 剥离路径) // MI-061-B3
        repeat(3) xi();
        repeat(20) @(posedge clk);
        if (rx_fcs_err_o) begin $error("TC-4 FAIL: fcs_err"); errors=errors+1; end
        if (rx_frame_cnt_o<2) begin $error("TC-4 FAIL: frame_cnt=%0d",rx_frame_cnt_o); errors=errors+1; end
        if (errors==err0) $display("TC-%0d PASS", tn);

        //===========================================================
        // TC-5: RX disable/re-enable (frame after re-enable)
        //===========================================================
        tn=5; $display("TC-%0d: RX disable/re-enable", tn);
        err0 = errors;   // P0-03: 本用例错误基线
        rx_enable_i=0; repeat(20) @(posedge clk); rx_enable_i=1;
        xb(64'hD5555555555555FB, 8'h01);
        td[0]=64'hBEEF000000000001; td[1]=64'hBEEF000000000009;
        td[2]=64'hBEEF000000000011; td[3]=64'hBEEF000000000019;
        td[4]=64'hBEEF000000000021; td[5]=64'hBEEF000000000029;
        td[6]=64'hBEEF000000000031; td[7]=64'hBEEF000000000039;
        crc_calc=32'hFFFFFFFF;
        for(bi=0;bi<8;bi++) begin crc_calc=crc64b(crc_calc,td[bi]); xd(td[bi]); end
        xb({32'h07070707, ~crc_calc[7:0],~crc_calc[15:8],~crc_calc[23:16],~crc_calc[31:24]}, 8'hF0); // MI-061-B1: FCS 拍 lanes4-7=0x07 idle (真实线格式, 覆盖 FCS 剥离路径) // MI-061-B3
        repeat(3) xi();
        repeat(20) @(posedge clk);
        if (rx_fcs_err_o) begin $error("TC-5 FAIL: fcs_err"); errors=errors+1; end
        if (errors==err0) $display("TC-%0d PASS", tn);

        //===========================================================
        // TC-6: SFD 不在 lane0 的畸形拍 (SFD=0xD5 落在 lane3)
        //   P0-03: 原实现此处无条件打印 "TC-6 PASS (alignment not checked)", 属假 PASS。
        //   XGMII 规定前导/SFD 必须自 lane0 起; rx_engine 仅在 rxc==8'h01 (lane0 控制)
        //   起帧, 故该畸形帧的唯一正确行为是"丢弃不计帧"。
        //   这里改为严格校验: 帧计数不得变化, 且不得产生 fcs/frame 错误。
        //   注意: RX 块对齐本身仍未闭环 (评审 P1-02), 不在本用例判定范围内。
        //===========================================================
        tn=6; $display("TC-%0d: malformed SFD lane (must be dropped)", tn);
        err0 = errors;   // P0-03: 本用例错误基线
        cnt0 = rx_frame_cnt_o;
        xb(64'h55555555D5555555, 8'h01);
        td[0]=64'hCCCC000000000001; td[1]=64'hCCCC000000000009;
        td[2]=64'hCCCC000000000011; td[3]=64'hCCCC000000000019;
        td[4]=64'hCCCC000000000021; td[5]=64'hCCCC000000000029;
        td[6]=64'hCCCC000000000031; td[7]=64'hCCCC000000000039;
        crc_calc=32'hFFFFFFFF;
        for(bi=0;bi<8;bi++) begin crc_calc=crc64b(crc_calc,td[bi]); xd(td[bi]); end
        xb({32'h07070707, ~crc_calc[7:0],~crc_calc[15:8],~crc_calc[23:16],~crc_calc[31:24]}, 8'hF0); // MI-061-B1: FCS 拍 lanes4-7=0x07 idle (真实线格式, 覆盖 FCS 剥离路径) // MI-061-B3
        repeat(3) xi();
        repeat(20) @(posedge clk);
        if (rx_frame_cnt_o != cnt0) begin
            $error("TC-6 FAIL: 畸形帧被计入帧数 (frame_cnt %0d -> %0d)", cnt0, rx_frame_cnt_o);
            errors=errors+1;
        end
        if (rx_fcs_err_o)   begin $error("TC-6 FAIL: unexpected fcs_err");   errors=errors+1; end
        if (rx_frame_err_o) begin $error("TC-6 FAIL: unexpected frame_err"); errors=errors+1; end
        if (errors==err0) $display("TC-%0d PASS", tn);

        $display("\n========================================");
        if (errors==0) begin
            $display("  ALL %0d TESTS PASSED", tn);
            $display("RESULT: PASS");
            $display("========================================\n");
            $finish;
        end else begin
            $display("  %0d/%0d FAILED", errors, tn);
            $display("RESULT: FAIL");
            $display("========================================\n");
            $fatal(1, "tb_rx_engine_10g: %0d/%0d tests failed", errors, tn);
        end
    end

endmodule
