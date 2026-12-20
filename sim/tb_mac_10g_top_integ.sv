`timescale 1ns / 1ps
//=============================================================================
// tb_mac_10g_top_integ.sv - MI-062-E (TR-2026-006 P1-01) 顶层集成 TB
//   DUT: mac_10g_top (非 mac_core_10g - 纠正 tb_mac_10g.sv L108-111 缺陷)
//   场景:
//     SC-1: 数据面使能 + MAC TX → XGMII 位流校验 (payload/txc/FCS/帧长)
//     SC-2: mgmt 通路 (AXI-Lite 读写 CSR + STATS_CTRL 0x660 自清)
//     SC-3: 安全逻辑协同 (thermal 关断 + WDT 超时 + sec_boot 锁定)
//   规范: GJB 9432-2018 集成测试充分性 / LL-R-040 模块级不能替代集成级
//=============================================================================
// 第七批整改说明:
//   旧版 SC-1/SC-2/SC-3 在 check() 之后无条件打印 [PASS] 并自增 pass_cnt,
//   即使 DUT 无任何输出也判 PASS。现改为:
//     - SC-1 在 dut 的 XGMII TX 引脚上做逐字节黄金模型比对 (前导/SFD/payload/
//       FCS/帧长/重复字), 且先经 0xFF0 解锁 + 写 PCS_CTRL 打开 tx/rx
//       (PCS_CTRL[0]=tx_enable, [16]=rx_enable, 复位值 0 — PRD S-002.4);
//     - SC-2 校验 PCS_CTRL 回读、MDIO_CTRL 精确回读、STATS_CTRL(0x660) 自清;
//     - SC-3 每项安全事件用严格条件判定, 不再有无条件 PASS。
//   注: 顶层 loopback_i 硬连 2'b00, RX 端到端 (payload/tkeep/tlast) 由
//       sim/tb_mac_pcs_loopback.sv 覆盖。
//=============================================================================

import mac_10g_pkg::*;

module tb_mac_10g_top_integ;

    //=========================================================================
    // 时钟与复位
    //=========================================================================
    localparam XGMII_CLK_PERIOD = 6.4;    // 156.25 MHz
    localparam PCS_CLK_PERIOD   = 3.1;    // 322.266 MHz
    localparam AXI_CLK_PERIOD   = 10.0;   // 100 MHz
    localparam GT_REFCLK_PERIOD = 6.4;    // 156.25 MHz
    localparam MAX_XGMII_BYTES  = 256;

    logic xgmii_clk;
    logic pcs_clk;
    logic s_axi_aclk;
    logic gt_refclk_p;
    logic gt_refclk_n;
    logic rst_n;

    //=========================================================================
    // AXI4-Stream TX (user -> MAC, s_axi_aclk domain)
    //=========================================================================
    logic [63:0] s_axis_tx_tdata;
    logic [7:0]  s_axis_tx_tkeep;
    logic        s_axis_tx_tvalid;
    logic        s_axis_tx_tready;
    logic        s_axis_tx_tlast;

    //=========================================================================
    // AXI4-Stream RX (MAC -> user, s_axi_aclk domain)
    //=========================================================================
    logic [63:0] m_axis_rx_tdata;
    logic [7:0]  m_axis_rx_tkeep;
    logic        m_axis_rx_tvalid;
    logic        m_axis_rx_tlast;
    logic        m_axis_rx_tready;

    //=========================================================================
    // AXI4-Lite (s_axi_aclk domain)
    //=========================================================================
    logic [11:0] s_axi_awaddr;
    logic        s_axi_awvalid;
    logic        s_axi_awready;
    logic [31:0] s_axi_wdata;
    logic [3:0]  s_axi_wstrb;
    logic        s_axi_wvalid;
    logic        s_axi_wready;
    logic [1:0]  s_axi_bresp;
    logic        s_axi_bvalid;
    logic        s_axi_bready;
    logic [11:0] s_axi_araddr;
    logic        s_axi_arvalid;
    logic        s_axi_arready;
    logic [31:0] s_axi_rdata;
    logic [1:0]  s_axi_rresp;
    logic        s_axi_rvalid;
    logic        s_axi_rready;

    //=========================================================================
    // GTY 串行接口 (回环)
    //=========================================================================
    logic gty_txp;
    logic gty_txn;
    logic gty_rxp;
    logic gty_rxn;

    //=========================================================================
    // MDIO
    //=========================================================================
    logic mdc;
    wire  mdio;

    //=========================================================================
    // 状态输出
    //=========================================================================
    logic mac_irq_o;
    logic link_up_o;
    logic pcs_ready_o;
    logic gty_txusrclk2_o;
    logic gty_rxusrclk2_o;
    logic pcs_eb_overflow_o;
    logic pcs_eb_underflow_o;

    //=========================================================================
    // 安全输出
    //=========================================================================
    logic wdt_timeout_o;
    logic wdt_reset_o;
    logic hb_warning_o;
    logic thermal_alarm_o;
    logic thermal_shutdown_o;
    logic clk_lost_o;
    logic failsafe_o;

    //=========================================================================
    // 安全输入
    //=========================================================================
    logic cfg_done_i;
    logic sec_boot_ok_i;
    logic tamper_detect_i;
    logic vccint_alarm_i;
    logic vccaux_alarm_i;
    logic [15:0] temp_sensor_i;
    logic heartbeat_i;

    //=========================================================================
    // 安全防护输出
    //=========================================================================
    logic boot_locked_o;
    logic boot_fail_o;
    logic tamper_alarm_o;
    logic glitch_alarm_o;
    logic sec_fault_o;

    //=========================================================================
    // 测试跟踪
    //=========================================================================
    int pass_cnt = 0;
    int fail_cnt = 0;
    string test_name;

    //=========================================================================
    // DUT 实例化 - mac_10g_top
    //=========================================================================
    mac_10g_top dut (
        .xgmii_clk          (xgmii_clk),
        .pcs_clk            (pcs_clk),
        .s_axi_aclk          (s_axi_aclk),
        .gt_refclk_p         (gt_refclk_p),
        .gt_refclk_n         (gt_refclk_n),
        .rst_n               (rst_n),
        // AXI4-Stream TX
        .s_axis_tx_tdata     (s_axis_tx_tdata),
        .s_axis_tx_tkeep     (s_axis_tx_tkeep),
        .s_axis_tx_tvalid    (s_axis_tx_tvalid),
        .s_axis_tx_tready    (s_axis_tx_tready),
        .s_axis_tx_tlast     (s_axis_tx_tlast),
        // AXI4-Stream RX
        .m_axis_rx_tdata     (m_axis_rx_tdata),
        .m_axis_rx_tkeep     (m_axis_rx_tkeep),
        .m_axis_rx_tvalid    (m_axis_rx_tvalid),
        .m_axis_rx_tlast     (m_axis_rx_tlast),
        .m_axis_rx_tready    (m_axis_rx_tready),
        // AXI4-Lite
        .s_axi_awaddr        (s_axi_awaddr),
        .s_axi_awvalid       (s_axi_awvalid),
        .s_axi_awready       (s_axi_awready),
        .s_axi_wdata         (s_axi_wdata),
        .s_axi_wstrb         (s_axi_wstrb),
        .s_axi_wvalid        (s_axi_wvalid),
        .s_axi_wready        (s_axi_wready),
        .s_axi_bresp         (s_axi_bresp),
        .s_axi_bvalid        (s_axi_bvalid),
        .s_axi_bready        (s_axi_bready),
        .s_axi_araddr        (s_axi_araddr),
        .s_axi_arvalid       (s_axi_arvalid),
        .s_axi_arready       (s_axi_arready),
        .s_axi_rdata         (s_axi_rdata),
        .s_axi_rresp         (s_axi_rresp),
        .s_axi_rvalid        (s_axi_rvalid),
        .s_axi_rready        (s_axi_rready),
        // GTY 串行 (回环)
        .gty_txp             (gty_txp),
        .gty_txn             (gty_txn),
        .gty_rxp             (gty_txp),  // 回环
        .gty_rxn             (gty_txn),  // 回环
        // MDIO
        .mdc                 (mdc),
        .mdio                (mdio),
        // 状态输出
        .mac_irq_o           (mac_irq_o),
        .link_up_o           (link_up_o),
        .pcs_ready_o         (pcs_ready_o),
        .gty_txusrclk2_o     (gty_txusrclk2_o),
        .gty_rxusrclk2_o     (gty_rxusrclk2_o),
        .pcs_eb_overflow_o   (pcs_eb_overflow_o),
        .pcs_eb_underflow_o  (pcs_eb_underflow_o),
        // 安全输出
        .wdt_timeout_o       (wdt_timeout_o),
        .wdt_reset_o         (wdt_reset_o),
        .hb_warning_o        (hb_warning_o),
        .thermal_alarm_o     (thermal_alarm_o),
        .thermal_shutdown_o  (thermal_shutdown_o),
        .clk_lost_o          (clk_lost_o),
        .failsafe_o          (failsafe_o),
        // 安全输入
        .cfg_done_i          (cfg_done_i),
        .sec_boot_ok_i       (sec_boot_ok_i),
        .tamper_detect_i     (tamper_detect_i),
        .vccint_alarm_i      (vccint_alarm_i),
        .vccaux_alarm_i      (vccaux_alarm_i),
        .temp_sensor_i       (temp_sensor_i),
        .heartbeat_i         (heartbeat_i),
        // 安全防护输出
        .boot_locked_o       (boot_locked_o),
        .boot_fail_o         (boot_fail_o),
        .tamper_alarm_o      (tamper_alarm_o),
        .glitch_alarm_o      (glitch_alarm_o),
        .sec_fault_o         (sec_fault_o)
    );

    //=========================================================================
    // 时钟生成
    //=========================================================================
    initial xgmii_clk = 0;
    always #(XGMII_CLK_PERIOD/2.0) xgmii_clk = ~xgmii_clk;

    initial pcs_clk = 0;
    always #(PCS_CLK_PERIOD/2.0) pcs_clk = ~pcs_clk;

    initial s_axi_aclk = 0;
    always #(AXI_CLK_PERIOD/2.0) s_axi_aclk = ~s_axi_aclk;

    // GTY refclk 差分对
    initial gt_refclk_p = 0;
    always #(GT_REFCLK_PERIOD/2.0) gt_refclk_p = ~gt_refclk_p;
    assign gt_refclk_n = ~gt_refclk_p;

    //=========================================================================
    // AXI-Lite 写任务 (s_axi_aclk 域, negedge 驱动避免竞争 LL-R-017)
    //=========================================================================
    task axi_lite_write(input [11:0] addr, input [31:0] data);
        begin
            @(negedge s_axi_aclk);
            s_axi_awaddr  <= #1 addr;
            s_axi_awvalid <= #1 1'b1;
            s_axi_wdata   <= #1 data;
            s_axi_wstrb   <= #1 4'hF;
            s_axi_wvalid  <= #1 1'b1;
            @(posedge s_axi_aclk);
            while (!s_axi_awready || !s_axi_wready) @(posedge s_axi_aclk);
            @(negedge s_axi_aclk);
            s_axi_awvalid <= #1 1'b0;
            s_axi_wvalid  <= #1 1'b0;
            @(posedge s_axi_aclk);
            while (!s_axi_bvalid) @(posedge s_axi_aclk);
            @(negedge s_axi_aclk);
            s_axi_bready  <= #1 1'b1;
            @(posedge s_axi_aclk);
            @(negedge s_axi_aclk);
            s_axi_bready  <= #1 1'b0;
        end
    endtask

    //=========================================================================
    // AXI-Lite 读任务 (s_axi_aclk 域)
    //=========================================================================
    task axi_lite_read(input [11:0] addr, output [31:0] data);
        begin
            @(negedge s_axi_aclk);
            s_axi_araddr  <= #1 addr;
            s_axi_arvalid <= #1 1'b1;
            @(posedge s_axi_aclk);
            while (!s_axi_arready) @(posedge s_axi_aclk);
            @(negedge s_axi_aclk);
            s_axi_arvalid <= #1 1'b0;
            @(posedge s_axi_aclk);
            while (!s_axi_rvalid) @(posedge s_axi_aclk);
            data = s_axi_rdata;
            @(negedge s_axi_aclk);
            s_axi_rready  <= #1 1'b1;
            @(posedge s_axi_aclk);
            @(negedge s_axi_aclk);
            s_axi_rready  <= #1 1'b0;
        end
    endtask

    //=========================================================================
    // TX 黄金模型: 64 字节广播帧
    //=========================================================================
    localparam int TX_PAYLOAD_LEN = 64;
    logic [7:0] tx_exp_b [0:TX_PAYLOAD_LEN-1];

    function automatic logic [63:0] tx_word(input int idx);
        begin
            if (idx == 0)
                tx_word = {48'hFFFF_FFFF_FFFF, 16'h0800};   // 广播 DA + EtherType
            else
                tx_word = {8'hA0 + idx[7:0], 8'hB0 + idx[7:0],
                           8'hC0 + idx[7:0], 8'hD0 + idx[7:0],
                           8'hE0 + idx[7:0], 8'hF0 + idx[7:0],
                           8'h10 + idx[7:0], 8'h20 + idx[7:0]};
        end
    endfunction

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

    function automatic logic [31:0] crc_payload_ref();
        logic [31:0] c;
        int i;
        begin
            c = 32'hFFFF_FFFF;
            for (i = 0; i < TX_PAYLOAD_LEN; i++)
                c = crc8_ref(c, tx_exp_b[i]);
            crc_payload_ref = ~c;
        end
    endfunction

    //=========================================================================
    // XGMII TX 监视器: 抓一帧 (前导 + 数据 + FCS)
    //   层级引用 dut.mac_xgmii_txd/txc/tx_valid (顶层内部 XGMII 总线)
    //=========================================================================
    logic [7:0] xg_b [0:MAX_XGMII_BYTES-1];
    logic [7:0] xg_fcs_b [0:3];
    int         xg_len;         // 数据字节数
    int         xg_fcs;         // 0 或 4
    int         xg_frames;
    int         xg_err;
    int         xg_cur_len;
    int         xg_cur_fcs;
    logic       xg_capturing;
    logic       xg_pre_ok;

    always @(negedge xgmii_clk) begin
        if (!rst_n) begin
            xg_len = 0; xg_fcs = 0; xg_frames = 0; xg_err = 0;
            xg_cur_len = 0; xg_cur_fcs = 0; xg_capturing = 1'b0; xg_pre_ok = 1'b0;
        end else if (dut.mac_xgmii_tx_valid !== 1'b1) begin
            // 无有效数据
        end else if (dut.mac_xgmii_txc == 8'h01) begin
            xg_pre_ok = (dut.mac_xgmii_txd[7:0] === 8'hFB) &&
                        (dut.mac_xgmii_txd[55:8] === 48'h5555_5555_5555) &&
                        (dut.mac_xgmii_txd[63:56] === 8'hD5);
            if (!xg_pre_ok) begin
                $display("  [XGMII-ERR] %0t: 前导/SFD 非法 txd=0x%016x", $time, dut.mac_xgmii_txd);
                xg_err = xg_err + 1;
            end
            xg_cur_len = 0; xg_cur_fcs = 0; xg_capturing = 1'b1;
        end else if (xg_capturing && dut.mac_xgmii_txc == 8'h00) begin
            for (int l = 0; l < 8; l++) begin
                if (xg_cur_len < MAX_XGMII_BYTES) begin
                    xg_b[xg_cur_len] = dut.mac_xgmii_txd[l*8 +: 8];
                    xg_cur_len = xg_cur_len + 1;
                end
            end
        end else if (xg_capturing && dut.mac_xgmii_txc == 8'hF0) begin
            for (int l = 0; l < 4; l++)
                xg_fcs_b[l] = dut.mac_xgmii_txd[l*8 +: 8];
            xg_cur_fcs = 4;
            xg_capturing = 1'b0;
            xg_len = xg_cur_len; xg_fcs = xg_cur_fcs;
            xg_frames = xg_frames + 1;
        end else if (xg_capturing) begin
            int n;
            n = 0;
            for (int l = 0; l < 8; l++) if (!dut.mac_xgmii_txc[l]) n = n + 1;
            for (int l = 0; l < n; l++) begin
                xg_b[xg_cur_len] = dut.mac_xgmii_txd[l*8 +: 8];
                xg_cur_len = xg_cur_len + 1;
            end
            xg_capturing = 1'b0;
            xg_len = xg_cur_len; xg_fcs = 0;
            xg_frames = xg_frames + 1;
        end
    end

    task automatic wait_xgmii_frame(output bit ok);
        int to;
        ok = 0; to = 0;
        while (to < 8000 && xg_frames == 0) begin
            @(posedge s_axi_aclk); to = to + 1;
        end
        ok = (xg_frames != 0);
    endtask

    //=========================================================================
    // 发送 AXI-S 帧 (TX, s_axi_aclk 域) — 同步填黄金模型
    //=========================================================================
    task automatic send_tx_frame();
        int i, l, accepted;
        logic [63:0] w;
        accepted = 0;
        for (i = 0; i < TX_PAYLOAD_LEN/8; i++) begin
            w = tx_word(i);
            @(negedge s_axi_aclk);
            s_axis_tx_tdata  <= #1 w;
            s_axis_tx_tkeep  <= #1 8'hFF;
            s_axis_tx_tvalid <= #1 1'b1;
            s_axis_tx_tlast  <= #1 ((i == TX_PAYLOAD_LEN/8 - 1) ? 1'b1 : 1'b0);
            // tready 在 negedge 采样 (组合稳定), 下一次 posedge 完成握手
            while (s_axis_tx_tready !== 1'b1) @(negedge s_axi_aclk);
            accepted = accepted + 1;
            for (l = 0; l < 8; l++) tx_exp_b[i*8 + l] = w[l*8 +: 8];
        end
        @(negedge s_axi_aclk);
        s_axis_tx_tvalid <= #1 1'b0;
        s_axis_tx_tlast  <= #1 1'b0;
        $display("  TX 侧接受 %0d 拍 AXI-S 数据", accepted);
    endtask

    //=========================================================================
    // 检查结果
    //=========================================================================
    task check(input cond, input string msg);
        begin
            if (cond) begin
                pass_cnt = pass_cnt + 1;
                $display("[PASS] %s", msg);
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] %s", msg);
            end
        end
    endtask

    //=========================================================================
    // 主测试流程
    //=========================================================================
    initial begin
        logic [31:0] rd_data;
        logic [31:0] fcs_exp;
        logic [31:0] fcs_got;
        int i, mism;
        bit frame_ok;

        //--- 初始化所有输入 ---
        s_axis_tx_tdata  = 64'd0;
        s_axis_tx_tkeep  = 8'd0;
        s_axis_tx_tvalid = 1'b0;
        s_axis_tx_tlast  = 1'b0;
        m_axis_rx_tready = 1'b1;
        s_axi_awaddr  = 12'd0;
        s_axi_awvalid = 1'b0;
        s_axi_wdata   = 32'd0;
        s_axi_wstrb   = 4'd0;
        s_axi_wvalid  = 1'b0;
        s_axi_bready  = 1'b0;
        s_axi_araddr  = 12'd0;
        s_axi_arvalid = 1'b0;
        s_axi_rready  = 1'b0;
        cfg_done_i       = 1'b0;
        sec_boot_ok_i    = 1'b0;
        tamper_detect_i  = 1'b0;
        vccint_alarm_i   = 1'b0;
        vccaux_alarm_i   = 1'b0;
        temp_sensor_i    = 16'd250;  // 25.0C 正常
        heartbeat_i      = 1'b0;
        rst_n = 1'b0;

        //--- 复位 + 时钟稳定 ---
        repeat(20) @(posedge s_axi_aclk);
        #1 rst_n = 1'b1;
        repeat(50) @(posedge xgmii_clk);
        repeat(50) @(posedge pcs_clk);
        repeat(50) @(posedge s_axi_aclk);

        //--- 安全启动序列 (连续稳定 8 拍才放行) ---
        cfg_done_i    <= #1 1'b1;
        sec_boot_ok_i <= #1 1'b1;
        repeat(20) @(posedge s_axi_aclk);
        check(boot_fail_o === 1'b0, "BOOT: 未超时, boot_fail_o=0");

        //--- 安全解锁 (0xFF0 写解锁码), 否则 PCS_CTRL 写被拒 (0x000 属安全关键区) ---
        axi_lite_write(12'hFF0, SEC_UNLOCK_CODE);
        repeat(5) @(posedge s_axi_aclk);
        check(boot_locked_o === 1'b0, "BOOT: 写解锁码后 boot_locked_o 释放");

        //=====================================================================
        // SC-1: 数据面使能 + MAC TX → XGMII 位流校验
        //=====================================================================
        test_name = "SC-1: TX datapath on XGMII";
        $display("\n=== %s ===", test_name);
        begin : sc1_tx_datapath
            // PCS_CTRL[0]=tx_enable, [16]=rx_enable (复位值 0)
            axi_lite_write(12'h000, 32'h0001_0001);
            repeat(10) @(posedge s_axi_aclk);
            axi_lite_read(12'h000, rd_data);
            check(rd_data === 32'h0001_0001, "SC-1: PCS_CTRL 回读 tx/rx 使能已置位");

            // RX 端不 ready, 制造反压后再发帧 (验证 tready 握手不丢拍)
            m_axis_rx_tready = 1'b0;
            repeat(5) @(posedge s_axi_aclk);

            send_tx_frame();
            wait_xgmii_frame(frame_ok);
            check(frame_ok, "SC-1: XGMII TX 上捕获到一帧");
            m_axis_rx_tready = 1'b1;

            if (frame_ok) begin
                // 帧长: 64B payload + 4B FCS
                check(xg_len === TX_PAYLOAD_LEN + 4,
                      $sformatf("SC-1: 帧长 %0d B (期望 %0d)", xg_len, TX_PAYLOAD_LEN + 4));
                // payload 逐字节 + 重复字检测
                mism = 0;
                for (i = 0; i < TX_PAYLOAD_LEN && i < xg_len; i++) begin
                    if (xg_b[i] !== tx_exp_b[i]) begin
                        if (mism < 4)
                            $display("  [BYTE-MISMATCH] byte[%0d] got 0x%02x exp 0x%02x",
                                     i, xg_b[i], tx_exp_b[i]);
                        mism = mism + 1;
                    end
                end
                check(mism == 0, "SC-1: XGMII payload 逐字节与 AXI-S 一致 (无重复/跳字)");
                // FCS
                fcs_exp = crc_payload_ref();
                fcs_got = {xg_fcs_b[3], xg_fcs_b[2], xg_fcs_b[1], xg_fcs_b[0]};
                check(xg_fcs === 4, "SC-1: 发出 4 字节 FCS");
                check(fcs_got === fcs_exp,
                      $sformatf("SC-1: FCS=0x%08x 期望 0x%08x (~CRC32 小端)", fcs_got, fcs_exp));
            end

            check(s_axis_tx_tvalid === 1'b0, "SC-1: 帧发送完成后 tvalid 撤销");
            check(xg_err == 0, "SC-1: XGMII 前导/SFD 无协议错误");
        end

        //=====================================================================
        // SC-1b (0017): VLAN 插入闭环 + 计数器 CSR 回读
        //=====================================================================
        test_name = "SC-1b: VLAN insert + counters";
        $display("\n=== %s ===", test_name);
        begin : sc1b_vlan_insert
            int frames_before;
            int to;

            // 配置 VLAN 插入: TCI=0x2037 (PCP=001, DEI=0, VID=0x037)
            axi_lite_write(12'h640, 32'h0000_0001);
            axi_lite_write(12'h644, 32'h0000_2037);
            repeat(10) @(posedge s_axi_aclk);
            axi_lite_read(12'h640, rd_data);
            check(rd_data === 32'h0000_0001, "SC-1b: VLAN_CONTROL(0x640) 回读 tx_insert=1");
            axi_lite_read(12'h644, rd_data);
            check(rd_data === 32'h0000_2037, "SC-1b: VLAN_TCI(0x644) 回读 0x2037");

            frames_before = xg_frames;
            send_tx_frame();
            to = 0;
            while (to < 8000 && xg_frames == frames_before) begin
                @(posedge s_axi_aclk);
                to = to + 1;
            end
            check(xg_frames == frames_before + 1, "SC-1b: XGMII 上捕获到插入后的帧");
            repeat(20) @(posedge s_axi_aclk);

            check({xg_b[12], xg_b[13], xg_b[14], xg_b[15]} === 32'h8100_2037,
                  "SC-1b: 字节 12..15 = 81 00 20 37 (TPID + TCI)");
            mism = 0;
            for (i = 0; i < TX_PAYLOAD_LEN; i++) begin
                if (xg_b[(i < 12) ? i : (i + 4)] !== tx_exp_b[i])
                    mism = mism + 1;
            end
            check(mism == 0, "SC-1b: 标签之后 payload 逐字节顺延一致");

            // 计数器: 软件快照后回读 0x648/0x64C/0x650
            axi_lite_write(12'h660, 32'h0000_0001);   // SNAPSHOT
            repeat(100) @(posedge s_axi_aclk);
            axi_lite_read(12'h648, rd_data);
            check(rd_data === 32'd1,
                  $sformatf("SC-1b: VLAN_INS_CNT(0x648)=%0d 期望 1", rd_data));
            axi_lite_read(12'h64C, rd_data);
            check(rd_data === 32'd0, "SC-1b: VLAN_STRIP_CNT(0x64C)=0 (仅插入)");
            axi_lite_read(12'h650, rd_data);
            check(rd_data === 32'd0, "SC-1b: VLAN_SHORT_CNT(0x650)=0 (64B 非短帧)");

            // CLEAR_ALL 后归零 (清零策略与其它统计一致)
            axi_lite_write(12'h660, 32'h0000_0002);   // CLEAR_ALL
            repeat(100) @(posedge s_axi_aclk);
            axi_lite_write(12'h660, 32'h0000_0001);   // SNAPSHOT
            repeat(100) @(posedge s_axi_aclk);
            axi_lite_read(12'h648, rd_data);
            check(rd_data === 32'd0, "SC-1b: CLEAR_ALL 后 VLAN_INS_CNT 归零");

            // 恢复透传, 不影响后续测试
            axi_lite_write(12'h640, 32'h0000_0000);
            repeat(10) @(posedge s_axi_aclk);
        end

        //=====================================================================
        // SC-2: mgmt 通路 (AXI-Lite CSR + STATS_CTRL 自清)
        //=====================================================================
        test_name = "SC-2: mgmt path (AXI-Lite CSR)";
        $display("\n=== %s ===", test_name);
        begin : sc2_mgmt_path
            // 版本寄存器 (0x008 PCS_VERSION)
            axi_lite_read(12'h008, rd_data);
            check(rd_data === 32'h0101_0001, "SC-2: PCS_VERSION 精确回读 0x01010001");
            $display("  CSR[0x008] = 0x%08x", rd_data);

            // MDIO_CTRL (0x200) 写读一致
            axi_lite_write(12'h200, 32'hCAFE_BABE);
            repeat(5) @(posedge s_axi_aclk);
            axi_lite_read(12'h200, rd_data);
            check(rd_data === 32'hCAFE_BABE, "SC-2: MDIO_CTRL 写读精确一致");

            // STATS_CTRL (0x660): CLEAR_ALL 写后自清, 回读 0
            axi_lite_write(12'h660, 32'h0000_0002);
            repeat(5) @(posedge s_axi_aclk);
            axi_lite_read(12'h660, rd_data);
            check(rd_data === 32'h0000_0000, "SC-2: STATS_CTRL(0x660) 写后自清回读 0");

            // STATS_CTRL 写入不得影响 MDIO_CTRL
            axi_lite_read(12'h200, rd_data);
            check(rd_data === 32'hCAFE_BABE, "SC-2: 0x660 写不影响 0x200");

            // 中断使能写读 (0x100 属 PMA 区, 已解锁)
            axi_lite_write(12'h100, 32'h0000_0001);
            repeat(5) @(posedge s_axi_aclk);
            axi_lite_read(12'h100, rd_data);
            check(rd_data === 32'h0000_0001, "SC-2: PMA_CTRL 写读一致");

            // RX/TX CDC FIFO 深度 (MI-067: RX 65536→16384)
            check(dut.u_rx_cdc.FIFO_DEPTH == 16384, "SC-2: RX CDC FIFO 深度 = 16384");
            check(dut.u_tx_cdc.FIFO_DEPTH == 8192,  "SC-2: TX CDC FIFO 深度 = 8192");
        end

        //=====================================================================
        // SC-3: 安全逻辑协同 (thermal 关断 + WDT 超时 + sec_boot 锁定)
        //=====================================================================
        test_name = "SC-3: safety logic coordination";
        $display("\n=== %s ===", test_name);
        begin : sc3_safety_coordination
            // 3a: 96.0C > 95.0C 关断阈值
            temp_sensor_i <= #1 16'd960;
            repeat(20) @(posedge s_axi_aclk);
            check(thermal_alarm_o === 1'b1, "SC-3a: 96C 触发 thermal_alarm_o");
            check(thermal_shutdown_o === 1'b1, "SC-3a: 96C 触发 thermal_shutdown_o");
            $display("  thermal_alarm_o=%b thermal_shutdown_o=%b", thermal_alarm_o, thermal_shutdown_o);
            temp_sensor_i <= #1 16'd250;
            repeat(20) @(posedge s_axi_aclk);
            check(thermal_shutdown_o === 1'b0, "SC-3a: 恢复 25C 后 thermal_shutdown_o 撤销");

            // 3b: 心跳停止 → WDT 超时 + 复位请求
            repeat(10) begin
                @(posedge xgmii_clk);
                #1 heartbeat_i = 1'b1;
                @(posedge xgmii_clk);
                #1 heartbeat_i = 1'b0;
                repeat(5) @(posedge xgmii_clk);
            end
            force dut.u_wdt_hb.timeout_i = 32'd50;
            heartbeat_i = 1'b0;
            repeat(500) @(posedge xgmii_clk);
            repeat(50) @(posedge s_axi_aclk);
            check(wdt_timeout_o === 1'b1, "SC-3b: 心跳丢失触发 wdt_timeout_o");
            check(wdt_reset_o === 1'b1, "SC-3b: 心跳丢失触发 wdt_reset_o (ctrl_i[0] 使能)");
            $display("  wdt_timeout_o=%b wdt_reset_o=%b failsafe_o=%b",
                     wdt_timeout_o, wdt_reset_o, failsafe_o);
            release dut.u_wdt_hb.timeout_i;

            // 恢复心跳
            heartbeat_i <= #1 1'b1;
            repeat(10) @(posedge s_axi_aclk);
            heartbeat_i <= #1 1'b0;

            // 3c: 篡改检测 → tamper_alarm + boot_locked + failsafe
            tamper_detect_i <= #1 1'b1;
            repeat(20) @(posedge s_axi_aclk);
            check(tamper_alarm_o === 1'b1, "SC-3c: 篡改触发 tamper_alarm_o");
            check(sec_fault_o === 1'b1, "SC-3c: 篡改触发 sec_fault_o");
            check(boot_locked_o === 1'b1, "SC-3c: 篡改后 boot_locked_o 重新锁定");
            check(failsafe_o === 1'b1, "SC-3c: 篡改接入 failsafe_o");
            $display("  tamper_alarm_o=%b sec_fault_o=%b boot_locked_o=%b failsafe_o=%b",
                     tamper_alarm_o, sec_fault_o, boot_locked_o, failsafe_o);
            tamper_detect_i <= #1 1'b0;
            repeat(10) @(posedge s_axi_aclk);
        end

        //=====================================================================
        // 测试结束
        //=====================================================================
        repeat(50) @(posedge s_axi_aclk);

        $display("\n========================================");
        $display("  MI-062-E tb_mac_10g_top_integ SUMMARY (第七批判定加固)");
        $display("  PASS: %0d / FAIL: %0d", pass_cnt, fail_cnt);
        $display("========================================");
        if (fail_cnt == 0) begin
            $display("  RESULT: PASS");
        end else begin
            $display("  RESULT: FAIL");
            $fatal(1, "tb_mac_10g_top_integ: %0d failure(s)", fail_cnt);
        end
        $display("========================================");
        $finish;
    end

    //=========================================================================
    // 超时保护
    //=========================================================================
    initial begin
        #2000000;
        $display("[FAIL] TB timeout - no $finish reached");
        $fatal(1, "tb_mac_10g_top_integ timeout");
    end

endmodule
