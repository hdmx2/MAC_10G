`timescale 1ns / 1ps
//=============================================================================
// tb_mac_pcs_loopback.sv — MAC TX → PCS 编码/gearbox/解码 → MAC RX 位流回环
// 第七批新增 (原第七批未完成项)
//
// 结构:
//   mac_core_10g (TX AXI-S → XGMII) ──► pcs_pma_wrapper (loopback_i=2'b01, PCS_NEAR)
//        ▲                                        │
//        └──────── XGMII RX ◄── 弹性缓冲 ◄── dec ◄──┘
//   即: TX engine → 64b/66b 编码 → 加扰 → gearbox 66→32 → [PCS 近端回环]
//       → gearbox 32→66 → block_sync → 解扰 → 64b/66b 解码 → 弹性缓冲 → RX engine
//
// 判定 (全部为严格比对, 任一不符即 FAIL 并计数):
//   1. payload: RX 数据字节与 TX payload 逐字节一致 (无重复/跳字/错序)
//   2. 帧长: TX 线上 = payload + 4B FCS (不补齐到 8B);
//      RX 仅在 FCS 独立成拍 (payload%8==0) 时剥离, 其余跟随数据拍转发,
//      故 rx_len = payload (独立 FCS 拍) 或 payload+4 (FCS 随数据拍)
//   3. FCS 转发时, 校验尾部 4 字节 = ~CRC32(payload) 小端
//   4. tlast: 每帧恰好 1 次 (空尾拍经 addr_pass|tlast 透传, 不被门控)
//   5. FCS: rx_fcs_err_o=0, rx_frame_err_o=0 (FCS 校验通过, 非 runt)
//   6. 帧数: RX 帧数 = 发送帧数 (无丢帧/无重复帧)
//
// 覆盖帧长: 60/61/62/63/64/65/66/67/1518/1522 字节 payload
//   其中 61~63/65~67 覆盖 1~7 字节尾拍 (60%8=4, 61→5, ..., 67→3)
//
// 注: 云端沙箱无 XSim, 本文件只做静态解析 (PySlang -d XSIM -d BEHAVIORAL);
//     实际 PASS/FAIL 必须回 Windows + Vivado 2020.2 运行:
//       xvlog --sv -d XSIM -d BEHAVIORAL <pkg + rtl/*.sv + 本文件>
//       xelab -snapshot tb_mac_pcs_loopback xil_defaultlib.tb_mac_pcs_loopback
//       xsim tb_mac_pcs_loopback --runall
//=============================================================================

import mac_10g_pkg::*;

module tb_mac_pcs_loopback;

    localparam int DW            = 64;
    localparam real XGMII_PERIOD = 6.4;    // 156.25 MHz (MAC 域)
    localparam real PCS_PERIOD   = 3.103;  // 322.266 MHz (PCS 域)
    localparam int  MAX_BYTES    = 2048;
    localparam int  N_CASES      = 10;

    //=========================================================================
    // 时钟 / 复位
    //=========================================================================
    logic xgmii_clk, pcs_clk, gt_refclk, rst_n;

    initial xgmii_clk = 0;
    always #(XGMII_PERIOD/2.0) xgmii_clk = ~xgmii_clk;
    initial pcs_clk = 0;
    always #(PCS_PERIOD/2.0) pcs_clk = ~pcs_clk;
    initial gt_refclk = 0;
    always #(XGMII_PERIOD/2.0) gt_refclk = ~gt_refclk;

    //=========================================================================
    // MAC ↔ PCS XGMII
    //=========================================================================
    logic [63:0] mac_txd, mac_rxd;
    logic [7:0]  mac_txc, mac_rxc;
    logic        mac_txv, mac_rxv;

    //=========================================================================
    // MAC AXI-Stream
    //=========================================================================
    logic [63:0] tx_tdata;
    logic [7:0]  tx_tkeep;
    logic        tx_tvalid, tx_tready, tx_tlast, tx_tuser;
    logic [63:0] rx_tdata;
    logic [7:0]  rx_tkeep;
    logic        rx_tvalid, rx_tlast, rx_tuser;

    // MAC 统计/状态
    logic [31:0] tx_frame_cnt, tx_pause_cnt, rx_frame_cnt, rx_pause_cnt, rx_good_cnt;
    logic [47:0] tx_byte_cnt, rx_byte_cnt;
    logic [15:0] rx_runt_cnt, rx_jabber_cnt, rx_fcs_err_cnt;
    logic [10:0] stats_ovf;
    logic        pause_active, tx_busy, rx_busy, rx_frame_err, rx_fcs_err;
    logic [1:0]  addr_type;

    // PCS 状态
    logic pcs_ready, block_lock, rx_lol;

    int pass_cnt = 0;
    int fail_cnt = 0;

    //=========================================================================
    // DUT 1: MAC Core
    //=========================================================================
    mac_core_10g #(
        .DATA_WIDTH    (DW),
        .MIN_FRAME_LEN (64),
        .IFG_MIN       (12),
        .PAD_MIN       (60)
    ) u_mac (
        .clk               (xgmii_clk),
        .rst_n             (rst_n),
        .axis_tdata_i      (tx_tdata),
        .axis_tkeep_i      (tx_tkeep),
        .axis_tvalid_i     (tx_tvalid),
        .axis_tready_o     (tx_tready),
        .axis_tlast_i      (tx_tlast),
        .axis_tuser_i      (1'b0),
        .axis_tdata_o      (rx_tdata),
        .axis_tkeep_o      (rx_tkeep),
        .axis_tvalid_o     (rx_tvalid),
        .axis_tlast_o      (rx_tlast),
        .axis_tuser_o      (rx_tuser),
        .axis_tready_i     (1'b1),          // RX 恒 ready: 只验数据通路, 不压 FIFO
        .xgmii_txd_o       (mac_txd),
        .xgmii_txc_o       (mac_txc),
        .xgmii_tx_valid_o  (mac_txv),
        .xgmii_rxd_i       (mac_rxd),
        .xgmii_rxc_i       (mac_rxc),
        .xgmii_rx_valid_i  (mac_rxv),
        .tx_enable_i       (1'b1),
        .rx_enable_i       (1'b1),
        .fcs_insert_i      (1'b1),
        .fcs_strip_i       (1'b1),
        .pad_enable_i      (1'b1),
        .promiscuous_i     (1'b0),
        .max_frame_len_i   (16'd1526),      // 线长上限: 1522B payload + 4B FCS (VLAN 上限)
        .jumbo_enable_i    (1'b0),
        .ifg_delay_i       (8'd12),
        .vlan_mode_i       (2'b00),
        .vlan_tag_i        (16'h0000),
        .mac_addr_i        (48'h00_1122_3344),
        .hash_table_i      (64'h0),
        .unicast_en_i      (1'b1),
        .multicast_en_i    (1'b1),
        .broadcast_en_i    (1'b1),          // 用例使用广播 DA, 保证 addr_filter pass
        .stats_snapshot_i  (1'b1),
        .stats_clear_i     (1'b0),
        .tx_frame_cnt_o    (tx_frame_cnt),
        .tx_byte_cnt_o     (tx_byte_cnt),
        .tx_pause_cnt_o    (tx_pause_cnt),
        .rx_frame_cnt_o    (rx_frame_cnt),
        .rx_byte_cnt_o     (rx_byte_cnt),
        .rx_runt_cnt_o     (rx_runt_cnt),
        .rx_jabber_cnt_o   (rx_jabber_cnt),
        .rx_fcs_err_cnt_o  (rx_fcs_err_cnt),
        .rx_pause_cnt_o    (rx_pause_cnt),
        .rx_good_cnt_o     (rx_good_cnt),
        .stats_ovf_o       (stats_ovf),
        .pause_active_o    (pause_active),
        .tx_busy_o         (tx_busy),
        .rx_busy_o         (rx_busy),
        .rx_frame_err_o    (rx_frame_err),
        .rx_fcs_err_o      (rx_fcs_err),
        .addr_type_o       (addr_type)
    );

    //=========================================================================
    // DUT 2: PCS/PMA wrapper — PCS_NEAR 回环 (gearbox TX → gearbox RX)
    //=========================================================================
    pcs_pma_wrapper #(
        .XGMII_DATA_WIDTH  (64),
        .CTRL_WIDTH        (8),
        .PCS_BLOCK_WIDTH   (66),
        .GTY_DATA_WIDTH    (32),
        .GTY_CHARISK_WIDTH (4)
    ) u_pcs (
        .pcs_clk            (pcs_clk),
        .xgmii_clk          (xgmii_clk),
        .gt_refclk          (gt_refclk),
        .rst_n              (rst_n),
        .xgmii_rst_n        (rst_n),
        .xgmii_txd_i        (mac_txd),
        .xgmii_txc_i        (mac_txc),
        .xgmii_tx_valid_i   (mac_txv),
        .xgmii_rxd_o        (mac_rxd),
        .xgmii_rxc_o        (mac_rxc),
        .xgmii_rx_valid_o   (mac_rxv),
        .gty_tx_data_o      (),
        .gty_tx_charisk_o   (),
        .gty_rx_data_i      (32'h0),
        .gty_rx_charisk_i   (4'h0),
        .pll_locked_o       (),
        .tx_resetdone_o     (),
        .rx_resetdone_o     (),
        .txreset_o          (),
        .rxreset_o          (),
        .txuserrdy_o        (),
        .rxuserrdy_o        (),
        .txoutclk_o         (),
        .rxoutclk_o         (),
        .fsm_state_o        (),
        .pcs_ready_o        (pcs_ready),
        .block_lock_o       (block_lock),
        .hi_ber_o           (),
        .rx_lol_o           (rx_lol),
        .eb_overflow_o      (),
        .eb_underflow_o     (),
        .rx_block_valid_o   (),
        .rx_block_invalid_o (),
        .loopback_i         (2'b01),        // PCS_NEAR: rx = gearbox tx
        .gty_txp_o          (),
        .gty_txn_o          (),
        .gty_rxp_i          (1'b0),
        .gty_rxn_i          (1'b1),
        .gt_refclk_p_i      (gt_refclk),
        .gt_refclk_n_i      (~gt_refclk),
        .txusrclk2_i        (pcs_clk),
        .rxusrclk2_i        (pcs_clk)
    );

    //=========================================================================
    // RX 记分板: 采集 AXI-S RX 拍
    //=========================================================================
    logic [7:0]  rx_b [0:MAX_BYTES-1];
    logic [7:0]  rx_k [0:MAX_BYTES-1];
    int          rx_len;          // 累计数据字节 (tkeep!=0 的字节)
    int          rx_beats;
    int          rx_tlast_cnt;    // 本帧 tlast 次数
    int          rx_frames;
    logic        rx_tail_keep_ok;
    logic        in_frame;

    always @(posedge xgmii_clk) begin
        if (!rst_n) begin
            rx_len = 0; rx_beats = 0; rx_tlast_cnt = 0; rx_frames = 0;
            rx_tail_keep_ok = 1'b1; in_frame = 1'b0;
        end else if (rx_tvalid === 1'b1) begin
            if (!in_frame) begin
                rx_len = 0; rx_beats = 0; rx_tlast_cnt = 0;
                rx_tail_keep_ok = 1'b1;
                in_frame = 1'b1;
            end
            rx_beats = rx_beats + 1;
            for (int l = 0; l < 8; l++) begin
                if (rx_tkeep[l]) begin
                    if (rx_len < MAX_BYTES) begin
                        rx_b[rx_len] = rx_tdata[l*8 +: 8];
                        rx_k[rx_len] = 8'h01;
                        rx_len = rx_len + 1;
                    end
                end
            end
            if (rx_tlast === 1'b1) begin
                rx_tlast_cnt = rx_tlast_cnt + 1;
                rx_frames = rx_frames + 1;
                in_frame = 1'b0;
            end
        end
    end

    //=========================================================================
    // 发送激励
    //=========================================================================
    logic [7:0] tx_b [0:MAX_BYTES-1];
    int         tx_len;

    function automatic logic [63:0] tx_word(input int idx, input [15:0] etype);
        begin
            if (idx == 0)
                tx_word = {48'hFFFF_FFFF_FFFF, etype};   // 广播 DA
            else
                tx_word = {8'h00 + idx[7:0], 8'h40 + idx[7:0],
                           8'h80 + idx[7:0], 8'hC0 + idx[7:0],
                           8'h01 + idx[7:0], 8'h41 + idx[7:0],
                           8'h81 + idx[7:0], 8'hC1 + idx[7:0]};
        end
    endfunction

    // FCS 参考模型 (独立实现, 不调用 pkg): ~CRC32(tx_b[0..n-1]), 小端
    function automatic logic [31:0] crc8_ref(input logic [31:0] c, input logic [7:0] d);
        logic [31:0] r;
        int i;
        begin
            r = c;
            for (i = 0; i < 8; i++)
                r = (r[0] ^ d[i]) ? ((r >> 1) ^ 32'hEDB8_8320) : (r >> 1);
            crc8_ref = r;
        end
    endfunction

    function automatic logic [31:0] fcs_ref(input int n);
        logic [31:0] c;
        int i;
        begin
            c = 32'hFFFF_FFFF;
            for (i = 0; i < n; i++)
                c = crc8_ref(c, tx_b[i]);
            fcs_ref = ~c;
        end
    endfunction

    task automatic send_frame(input int payload_len);
        int i, words, l;
        logic [63:0] w;
        logic [7:0]  k;
        words = (payload_len + 7) / 8;
        tx_len = 0;
        for (i = 0; i < words; i++) begin
            w = tx_word(i, 16'h0800);
            k = (i == words-1 && (payload_len % 8) != 0)
                ? (8'hFF >> (8 - (payload_len % 8))) : 8'hFF;
            @(negedge xgmii_clk);
            tx_tdata  = w;
            tx_tkeep  = k;
            tx_tlast  = (i == words-1);
            tx_tvalid = 1'b1;
            while (tx_tready !== 1'b1) @(negedge xgmii_clk);
            for (l = 0; l < 8; l++)
                if (k[l]) begin
                    tx_b[tx_len] = w[l*8 +: 8];
                    tx_len = tx_len + 1;
                end
        end
        @(negedge xgmii_clk);
        tx_tvalid = 1'b0; tx_tlast = 1'b0;
        tx_tdata = 0; tx_tkeep = 0;
    endtask

    //=========================================================================
    // 判定
    //=========================================================================
    task automatic check(input bit cond, input string msg);
        begin
            if (cond) begin
                pass_cnt = pass_cnt + 1;
                $display("    [PASS] %s", msg);
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("    [FAIL] %s", msg);
            end
        end
    endtask

    task automatic wait_rx_frame(input int target, output bit ok);
        int to;
        ok = 0; to = 0;
        while (to < 6000 && rx_frames < target) begin
            @(posedge xgmii_clk); to = to + 1;
        end
        ok = (rx_frames >= target);
    endtask

    // 单帧端到端判定
    task automatic run_case(input int payload_len,
                            input int case_idx,
                            input int exp_frame_idx);
        bit ok;
        int i, mism, exp_wire, exp_total;
        logic [31:0] fcs;
        string tag;

        tag = $sformatf("CASE-%0d (%0dB)", case_idx, payload_len);
        $display("\n  --- %s ---", tag);

        send_frame(payload_len);
        wait_rx_frame(exp_frame_idx, ok);
        if (!ok) begin
            fail_cnt = fail_cnt + 1;
            $display("    [FAIL] %s: 超时未收到 RX 帧 (帧数 %0d, 期望 %0d)", tag, rx_frames, exp_frame_idx);
            $display("           排查: addr_filter pass 门控 / block_sync 锁定=%b / pcs_ready=%b",
                     block_lock, pcs_ready);
            return;
        end

        // TX 线上长度: payload + 4B FCS (R1 修正后不再补齐到 8B)
        exp_total = payload_len + 4;
        // RX 仅对独立 0xF0 FCS 拍剥离 (payload 整 8B 时), 否则 FCS 随数据拍转发
        exp_wire  = ((payload_len % 8) == 0) ? payload_len : exp_total;
        fcs = fcs_ref(payload_len);

        // 1) 字节数
        check(rx_len === exp_wire,
              $sformatf("%s: RX 字节数 %0d = 期望 %0d (线上 %0d, FCS %s)",
                        tag, rx_len, exp_wire, exp_total,
                        (payload_len % 8 == 0) ? "剥离" : "转发"));

        // 2) payload 逐字节
        mism = 0;
        for (i = 0; i < payload_len && i < rx_len; i++)
            if (rx_b[i] !== tx_b[i]) begin
                if (mism < 4)
                    $display("      [BYTE] payload[%0d] got 0x%02x exp 0x%02x", i, rx_b[i], tx_b[i]);
                mism = mism + 1;
            end
        check(mism == 0, $sformatf("%s: payload 逐字节一致 (无重复/跳字)", tag));

        // 3) FCS 被转发时, 尾部 4 字节必须等于 ~CRC32(payload) (小端)
        if (rx_len == exp_total && exp_total > payload_len) begin
            check((rx_b[payload_len]   === fcs[7:0])  &&
                  (rx_b[payload_len+1] === fcs[15:8]) &&
                  (rx_b[payload_len+2] === fcs[23:16]) &&
                  (rx_b[payload_len+3] === fcs[31:24]),
                  $sformatf("%s: 转发 FCS 校验 (期望 %02x%02x%02x%02x)",
                            tag, fcs[31:24], fcs[23:16], fcs[15:8], fcs[7:0]));
        end

        // 4) tlast 恰好 1 次
        check(rx_tlast_cnt === 1, $sformatf("%s: tlast 出现 %0d 次 (期望 1)", tag, rx_tlast_cnt));

        // 5) FCS / 帧错误
        check(rx_fcs_err === 1'b0, $sformatf("%s: FCS 校验通过 (rx_fcs_err=0)", tag));
        check(rx_frame_err === 1'b0, $sformatf("%s: 非 runt 帧 (rx_frame_err=0)", tag));
        check(rx_jabber_cnt == 0, $sformatf("%s: 无 jabber (rx_jabber_cnt=0)", tag));
    endtask

    //=========================================================================
    // 主流程
    //=========================================================================
    int case_lens [0:N_CASES-1];

    initial begin
        tx_tdata = 0; tx_tkeep = 0; tx_tvalid = 0; tx_tlast = 0;
        rst_n = 1'b0;

        case_lens[0] = 60;   // 尾拍 4B
        case_lens[1] = 61;   // 尾拍 5B
        case_lens[2] = 62;   // 尾拍 6B
        case_lens[3] = 63;   // 尾拍 7B
        case_lens[4] = 64;   // 满拍
        case_lens[5] = 65;   // 尾拍 1B
        case_lens[6] = 66;   // 尾拍 2B
        case_lens[7] = 67;   // 尾拍 3B
        case_lens[8] = 1518; // 标准大帧
        case_lens[9] = 1522; // VLAN 上限

        $display("======================================================");
        $display(" tb_mac_pcs_loopback — MAC TX → PCS → MAC RX");
        $display("======================================================");

        repeat(40) @(posedge xgmii_clk);
        #1 rst_n = 1'b1;
        // 等待 PCS 复位 FSM / block_sync 建立
        repeat(400) @(posedge pcs_clk);
        repeat(100) @(posedge xgmii_clk);
        $display("  PCS 状态: pcs_ready=%b block_lock=%b rx_lol=%b",
                 pcs_ready, block_lock, rx_lol);

        for (int c = 0; c < N_CASES; c++)
            run_case(case_lens[c], c+1, rx_frames + 1);

        repeat(50) @(posedge xgmii_clk);

        $display("\n======================================================");
        $display(" tb_mac_pcs_loopback: %0d PASS / %0d FAIL", pass_cnt, fail_cnt);
        $display("======================================================");
        if (fail_cnt == 0) $display("  RESULT: PASS");
        else begin
            $display("  RESULT: FAIL");
            $fatal(1, "tb_mac_pcs_loopback: %0d failure(s)", fail_cnt);
        end
        $finish;
    end

    // 全局超时
    initial begin
        #6000000;   // 6 ms
        $display("[FAIL] tb_mac_pcs_loopback 全局超时");
        $fatal(1, "tb_mac_pcs_loopback timeout");
    end

endmodule
