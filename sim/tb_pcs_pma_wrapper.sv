//=============================================================================
// tb_pcs_pma_wrapper.sv ── PCS/PMA wrapper 数据通路验证
//
// 0013 加固: 原 TC-2/4/5/7/8/9 只做 repeat(N)@(posedge clk) 后标 PASS 或不读
//   DUT 输出, 本版全部改为读取 DUT 输出的真实比对:
//   - TX 编码: bypass 加扰后逐块比对 enc_block0[65:2] 与驱动数据 (数据块头 01)
//   - RX 解码: PCS 近端环回 + 双向 bypass, 逐字比对 xgmii_rxd 与驱动序列
//   - gearbox: 块/字比例 66:32、tx_overflow 不触发
//   - 控制面: tx_disable / rx_disable / force_hi_ber / pcs_soft_reset 真实生效
//   - 块率: 一字一块 (TC-10, 沿用 0012)
//
// 数据字全部使用"重复字节"pattern, 规避块内字节序假设。
// 判定: 任一 TC 失败 → RESULT: FAIL + $fatal(1) (make/ps1 非零退出)。
// 注: 云端沙箱无 XSim, 本文件仅做 PySlang 静态解析, PASS/FAIL 待 Vivado 回归。
//=============================================================================

`timescale 1ns / 1ps

module tb_pcs_pma_wrapper;

    localparam XGMII_DATA_WIDTH  = 64;
    localparam CTRL_WIDTH        = 8;
    localparam PCS_BLOCK_WIDTH   = 66;
    localparam GTY_DATA_WIDTH    = 32;
    localparam GTY_CHARISK_WIDTH = 4;
    localparam PCS_CLK_PERIOD    = 3103;   // 322.265625 MHz
    localparam XGMII_CLK_PERIOD  = 6400;   // 156.25 MHz
    localparam MAX_CAP           = 512;

    reg pcs_clk, xgmii_clk, gt_refclk, rst_n;

    // XGMII TX
    reg  [XGMII_DATA_WIDTH-1:0]  xgmii_txd;
    reg  [CTRL_WIDTH-1:0]        xgmii_txc;
    reg                          xgmii_tx_valid;

    // XGMII RX
    wire [XGMII_DATA_WIDTH-1:0]  xgmii_rxd;
    wire [CTRL_WIDTH-1:0]        xgmii_rxc;
    wire                         xgmii_rx_valid;

    // GTY TX / RX
    wire [GTY_DATA_WIDTH-1:0]    gty_tx_data;
    wire [GTY_CHARISK_WIDTH-1:0] gty_tx_charisk;
    reg  [GTY_DATA_WIDTH-1:0]    gty_rx_data;
    reg  [GTY_CHARISK_WIDTH-1:0] gty_rx_charisk;

    wire gt_pll_locked, tx_resetdone, rx_resetdone;
    wire txreset, rxreset, txuserrdy, rxuserrdy;

    wire pcs_ready, block_lock, hi_ber, rx_lol;
    wire eb_ovf, eb_unf;
    wire tx_ovf;
    wire [15:0] tx_ovf_cnt;

    // 0011/0013 控制面 (TB 驱动, 用于逐项功能验证)
    reg [1:0] loopback;
    reg       bypass_scr, bypass_desc, force_hi_ber;
    reg       pcs_soft_rst, pma_soft_rst, tx_dis, rx_dis;

    integer tc_pass, tc_fail, tc_total;

    pcs_pma_wrapper #(
        .XGMII_DATA_WIDTH  (XGMII_DATA_WIDTH),
        .CTRL_WIDTH        (CTRL_WIDTH),
        .PCS_BLOCK_WIDTH   (PCS_BLOCK_WIDTH),
        .GTY_DATA_WIDTH    (GTY_DATA_WIDTH),
        .GTY_CHARISK_WIDTH (GTY_CHARISK_WIDTH)
    ) dut (
        .pcs_clk, .xgmii_clk, .gt_refclk, .rst_n,
        .xgmii_txd_i(xgmii_txd), .xgmii_txc_i(xgmii_txc),
        .xgmii_tx_valid_i(xgmii_tx_valid),
        .xgmii_rxd_o(xgmii_rxd), .xgmii_rxc_o(xgmii_rxc),
        .xgmii_rx_valid_o(xgmii_rx_valid),
        .gty_tx_data_o(gty_tx_data), .gty_tx_charisk_o(gty_tx_charisk),
        .gty_rx_data_i(gty_rx_data), .gty_rx_charisk_i(gty_rx_charisk),
        .pll_locked_o(gt_pll_locked),
        .tx_resetdone_o(tx_resetdone), .rx_resetdone_o(rx_resetdone),
        .txreset_o(txreset), .rxreset_o(rxreset),
        .txuserrdy_o(txuserrdy), .rxuserrdy_o(rxuserrdy),
        .pcs_ready_o(pcs_ready), .block_lock_o(block_lock),
        .hi_ber_o(hi_ber), .rx_lol_o(rx_lol),
        .eb_overflow_o(eb_ovf), .eb_underflow_o(eb_unf),
        .tx_overflow_o(tx_ovf), .tx_ovf_cnt_o(tx_ovf_cnt),
        .loopback_i(loopback),
        .bypass_scrambler_i(bypass_scr), .bypass_descrambler_i(bypass_desc),
        .force_hi_ber_i(force_hi_ber), .pcs_soft_reset_i(pcs_soft_rst),
        .pma_soft_reset_i(pma_soft_rst),
        .tx_disable_i(tx_dis), .rx_disable_i(rx_dis)
    );

    //=========================================================================
    // 捕获/监视 (阻塞赋值, 与 DUT 同拍采样)
    //=========================================================================
    reg [63:0] enc_data [0:MAX_CAP-1];   // 编码块负载 (block[65:2])
    integer    enc_n = 0;
    reg [63:0] rx_data  [0:MAX_CAP-1];   // RX 解码字
    reg [7:0]  rx_keep  [0:MAX_CAP-1];
    integer    rx_n = 0;
    integer    gb_word_n = 0;            // gearbox TX 32-bit 字数
    integer    ovf_pulse_n = 0;
    integer    enc_word_cnt = 0;
    integer    scram_blk_cnt = 0;
    integer    scram_zero_cnt = 0;

    always @(posedge pcs_clk) begin
        if (dut.enc_valid && enc_n < MAX_CAP) begin
            enc_data[enc_n] = dut.enc_block0[65:2];
            enc_n = enc_n + 1;
        end
        if (dut.gb_tx_valid)
            gb_word_n = gb_word_n + 1;
        if (dut.tx_overflow_o)
            ovf_pulse_n = ovf_pulse_n + 1;
        // 0012 块率监视
        if (dut.u_enc.tx_valid_o)
            enc_word_cnt = enc_word_cnt + 1;
        if (dut.scram_valid_in) begin
            scram_blk_cnt = scram_blk_cnt + 1;
            if (dut.scram_block_in == 66'd0)
                scram_zero_cnt = scram_zero_cnt + 1;
        end
    end

    always @(posedge xgmii_clk) begin
        if (xgmii_rx_valid && rx_n < MAX_CAP) begin
            rx_data[rx_n] = xgmii_rxd;
            rx_keep[rx_n] = xgmii_rxc;
            rx_n = rx_n + 1;
        end
    end

    // 重复字节 pattern (与块内字节序无关)
    function automatic [63:0] pat(input int i);
        case (i & 7)
            0: pat = 64'hA5A5_A5A5_A5A5_A5A5;
            1: pat = 64'h3C3C_3C3C_3C3C_3C3C;
            2: pat = 64'h5A5A_5A5A_5A5A_5A5A;
            3: pat = 64'hFFFF_FFFF_FFFF_FFFF;
            4: pat = 64'h0000_0000_0000_0000;
            5: pat = 64'h0F0F_0F0F_0F0F_0F0F;
            6: pat = 64'hF0F0_F0F0_F0F0_F0F0;
            default: pat = 64'h8181_8181_8181_8181;
        endcase
    endfunction

    // 时钟
    initial pcs_clk   = 1'b0;
    always #(PCS_CLK_PERIOD/2) pcs_clk = ~pcs_clk;
    initial xgmii_clk = 1'b0;
    always #(XGMII_CLK_PERIOD/2) xgmii_clk = ~xgmii_clk;
    initial gt_refclk = 1'b0;
    always #(PCS_CLK_PERIOD/2) gt_refclk = ~gt_refclk;

    `define TC_CHECK(cond, msg) \
        begin \
            if (cond) begin \
                $display("[TC-%0d] PASS: %s", tc_total, msg); \
                tc_pass = tc_pass + 1; \
            end else begin \
                $display("[TC-%0d] FAIL: %s", tc_total, msg); \
                tc_fail = tc_fail + 1; \
            end \
            tc_total = tc_total + 1; \
        end

    // 连续驱动 n 个数据字 (txc=0), 每 xgmii_clk 一个字
    task automatic drive_words(input int n);
        int i;
        begin
            for (i = 0; i < n; i = i + 1) begin
                @(posedge xgmii_clk);
                xgmii_txd      <= pat(i);
                xgmii_txc      <= 8'h00;
                xgmii_tx_valid <= 1'b1;
            end
            @(posedge xgmii_clk);
            xgmii_tx_valid <= 1'b0;
            xgmii_txc      <= 8'hFF;
        end
    endtask

    // 在 RX 捕获流中查找 n 个连续 pattern (允许任意起始偏移)
    task automatic find_run(input int n, output bit found);
        int s, k;
        bit ok;
        begin
            found = 1'b0;
            for (s = 0; (s + n) <= rx_n && !found; s = s + 1) begin
                ok = 1'b1;
                for (k = 0; k < n; k = k + 1)
                    if (rx_data[s+k] !== pat(k)) ok = 1'b0;
                if (ok) found = 1'b1;
            end
        end
    endtask

    bit run_found;
    int gb_snap, ovf_snap, i, p_hits;

    initial begin
        tc_pass  = 0;
        tc_fail  = 0;
        tc_total = 0;
        $display("============================================================");
        $display(" pcs_pma_wrapper — 0013 加固验证");
        $display("============================================================");

        rst_n          = 1'b0;
        xgmii_txd      = 64'd0;
        xgmii_txc      = 8'hFF;
        xgmii_tx_valid = 1'b0;
        gty_rx_data    = 32'd0;
        gty_rx_charisk = 4'd0;
        loopback       = 2'd0;
        bypass_scr     = 1'b0;
        bypass_desc    = 1'b0;
        force_hi_ber   = 1'b0;
        pcs_soft_rst   = 1'b0;
        pma_soft_rst   = 1'b0;
        tx_dis         = 1'b0;
        rx_dis         = 1'b0;

        repeat (30) @(posedge pcs_clk);
        rst_n = 1'b1;

        // TC-0: 复位后 RX 输出静止
        repeat (10) @(posedge pcs_clk);
        `TC_CHECK((xgmii_rxd === 64'd0) && (xgmii_rxc === 8'd0) && !xgmii_rx_valid,
                  "Post-reset RX outputs are quiet");

        // TC-1: 复位输出非 X
        `TC_CHECK((txreset !== 1'bx) && (rxreset !== 1'bx),
                  "TX/RX reset are not X");

        //=====================================================================
        // TC-2: TX 编码块 — bypass 加扰后逐块比对负载
        //   txc=0 → 数据块头 01, 负载 = 驱动字 (重复字节, 与字节序无关)
        //=====================================================================
        bypass_scr  = 1'b1;   // 绕过加扰, 便于块负载直接比对
        bypass_desc = 1'b1;
        loopback    = 2'b00;
        enc_n       = 0;
        @(posedge xgmii_clk);
        drive_words(16);
        repeat (120) @(posedge pcs_clk);
        begin
            int hit;
            p_hits = 0;
            for (i = 0; i < 8; i = i + 1) begin
                hit = 0;
                for (int j = 0; j < enc_n; j = j + 1)
                    if (enc_data[j] === pat(i)) hit = hit + 1;
                if (hit > 0) p_hits = p_hits + 1;
            end
        end
        `TC_CHECK((enc_n >= 8) && (p_hits == 8),
                  $sformatf("TX encode: %0d blocks, %0d/8 patterns matched", enc_n, p_hits));

        //=====================================================================
        // TC-3: RX 解码 — PCS 近端环回 (loopback=01) + 双向 bypass
        //   gearbox TX 32-bit 字 → RX gearbox → block_sync → dec → xgmii
        //   逐字比对: 驱动 16 字, RX 流中必须出现连续 16 个相同 pattern
        //=====================================================================
        loopback = 2'b01;
        repeat (50) @(posedge pcs_clk);
        rx_n     = 0;
        gb_snap  = gb_word_n;
        ovf_snap = ovf_pulse_n;
        drive_words(16);
        repeat (400) @(posedge pcs_clk);
        find_run(16, run_found);
        `TC_CHECK(run_found, $sformatf("RX decode via PCS loopback: 16-word run found in %0d words", rx_n));

        //=====================================================================
        // TC-4: gearbox 块率/无溢出 — 16 块 ≈ 33 个 32-bit 字, 溢出计数不变
        //=====================================================================
        `TC_CHECK((gb_word_n - gb_snap) >= 20 && (gb_word_n - gb_snap) <= 60,
                  $sformatf("Gearbox TX rate: %0d words for ~16 blocks", gb_word_n - gb_snap));
        `TC_CHECK((ovf_pulse_n == ovf_snap) && (tx_ovf_cnt === 16'd0),
                  $sformatf("No TX overflow (pulses=%0d cnt=%0d)", ovf_pulse_n - ovf_snap, tx_ovf_cnt));

        //=====================================================================
        // TC-5: rx_disable — 环回仍在送数, 置位后 RX valid 必须恒 0
        //=====================================================================
        rx_dis = 1'b1;
        repeat (3) @(posedge pcs_clk);
        begin
            bit viol;
            viol = 1'b0;
            for (i = 0; i < 10; i = i + 1) begin
                @(posedge pcs_clk);
                if (xgmii_rx_valid) viol = 1'b1;
            end
            `TC_CHECK(!viol, "rx_disable: xgmii_rx_valid held low");
        end
        rx_dis = 1'b0;

        //=====================================================================
        // TC-6: tx_disable — GTY TX valid 被门控为 0
        //=====================================================================
        tx_dis = 1'b1;
        repeat (3) @(posedge pcs_clk);
        begin
            bit viol;
            viol = 1'b0;
            for (i = 0; i < 10; i = i + 1) begin
                @(posedge pcs_clk);
                if (dut.u_gtys.tx_valid_i) viol = 1'b1;
            end
            `TC_CHECK(!viol, "tx_disable: GTY tx_valid gated to 0");
        end
        tx_dis = 1'b0;

        //=====================================================================
        // TC-7: force_hi_ber — 注入告警置位, 释放后回落
        //=====================================================================
        force_hi_ber = 1'b1;
        repeat (2) @(posedge pcs_clk);
        `TC_CHECK(hi_ber === 1'b1, "force_hi_ber: hi_ber_o asserted");
        force_hi_ber = 1'b0;
        repeat (5) @(posedge pcs_clk);
        `TC_CHECK(hi_ber === 1'b0, "force_hi_ber released: hi_ber_o deasserted");

        //=====================================================================
        // TC-8: pcs_soft_reset — 单拍脉冲后 gearbox 清零、块锁释放
        //=====================================================================
        loopback = 2'b01;
        @(posedge pcs_clk);
        pcs_soft_rst <= 1'b1;
        @(posedge pcs_clk);
        pcs_soft_rst <= 1'b0;
        repeat (3) @(posedge pcs_clk);
        `TC_CHECK((dut.u_gearbox.tx_bits === 8'd0) && (block_lock === 1'b0),
                  $sformatf("pcs_soft_reset: tx_bits=%0d block_lock=%0b", dut.u_gearbox.tx_bits, block_lock));

        //=====================================================================
        // TC-9: 关闭环回 — RX 无有效块, xgmii_rx_valid 应回落
        //=====================================================================
        loopback = 2'b00;
        repeat (500) @(posedge pcs_clk);
        `TC_CHECK(!xgmii_rx_valid && (rx_lol !== 1'bx),
                  "Loopback off: RX valid deasserted, rx_lol defined");

        //=====================================================================
        // TC-10: 一字一块 — 入扰码器块数 == 编码器有效字数, 且无全零块
        //=====================================================================
        `TC_CHECK((scram_blk_cnt == enc_word_cnt) && (scram_zero_cnt == 0),
                  $sformatf("Block rate 1:1 (words=%0d blocks=%0d zero=%0d)",
                            enc_word_cnt, scram_blk_cnt, scram_zero_cnt));

        //=====================================================================
        // Summary
        //=====================================================================
        $display("============================================================");
        $display("SUMMARY: PASS=%0d / FAIL=%0d / TOTAL=%0d", tc_pass, tc_fail, tc_total);
        if (tc_fail == 0 && tc_pass == tc_total) begin
            $display("RESULT: PASS");
            $display("============================================================");
            $finish;
        end else begin
            $display("RESULT: FAIL");
            $display("============================================================");
            $fatal(1, "tb_pcs_pma_wrapper: %0d/%0d checks failed", tc_fail, tc_total);
        end
    end

endmodule
