`timescale 1ns / 1ps
//=============================================================================
// tb_rx_latency_64ns.sv — RX 通路延迟守卫 TB (PERF-RX-LAT-64NS)
//
// 目的
//   为 PRD §4.3 / RTM P-005 的 "RX 延迟 ≤ 64 ns" 建立可失败判定:
//   在 XGMII RX 输入的首列 (/S/, lane0=0xFB, txc[0]=1) 与 AXI-Stream 输出的
//   首个有效拍 (tvalid && tkeep!=0) 各打一个时间戳, 统计 P50/P99/max 并断言
//   max <= 64 ns。同时记录弹性缓冲 fifo_level 直方图与 overflow/underflow 次数。
//
// DUT
//   mac_10g_top (完整 RX 链: gearbox → block_sync → descram → dec →
//   pcs_rx_elastic_buffer → rx_engine_10g → cdc_async_fifo → axis_if_rx)
//
// 数据注入
//   PCS 近端回环 (PCS_CTRL[7:6]=2'b01, 即 pma_loopback_mux 的 PCS_NEAR):
//     AXI-Stream TX → MAC TX → 64b/66b 编码/加扰 → gearbox 66→32
//       → loopback_mux → gearbox 32→66 → … → RX 链 → AXI-Stream RX
//   需先写 0xFF0 解锁, 再写 PCS_CTRL = tx_enable[0] | rx_enable[16] | loopback[7:6]=01
//   (复位值 0, PRD S-002.4; 见 rtl/top/mac_10g_top.sv:335/770)
//
// 测量口径 (两种, 均记录)
//   XGMII 口径 = PRD 口径: 起点 XGMII RX 首列 (/S/) 所在 xgmii_clk 沿,
//                          终点 m_axis_rx_tvalid && tkeep!=0 的首拍 s_axi 沿
//   GTY 线侧口径: 起点 = 含 /S/ 的 66-bit 块中第一个 32-bit 字进入 RX gearbox
//                 的 pcs 沿 (层次化探针 u_pcs_pma.u_gearbox.rx_data_i/rx_valid_i,
//                 块首字序号 = 66*b/32, 与模型 P_line 一致),
//                 终点同上。比 XGMII 口径多出 gearbox 组块 (结构性 6.4ns)。
//
// 帧间隔
//   每帧发完后等待 (拍数×10ns + 200ns) 再发下一帧, 保证 RX CDC FIFO 在下一帧
//   开始前排空 —— 即 PRD 的"单帧、下游无积压"前提 (与 sim/latency/rx_latency_model.py
//   的 isolated=True 一致)。AXIS 出口 s_axi_aclk=100MHz (6.4Gb/s) 低于线速,
//   若背靠背连发, 队列积压会把排队时延混进测量结果。
//
// 判定 (任一不满足即 FAIL)
//   J1: 每个帧长 × 每种口径的 latency max <= 64 ns
//   J2: RX 帧数 == TX 帧数 (无丢帧/无重复)
//   J3: 弹性缓冲 overflow/underflow 事件计数 == 0 (本场景为无频偏、单帧流)
//
// 沙箱说明: 云端无 XSim, 本文件只做静态解析 (pyslang -d XSIM -d BEHAVIORAL);
//   PASS/FAIL 必须回 Windows + Vivado 2020.2 运行:
//     cd sim
//     xvlog --sv -d XSIM -d BEHAVIORAL $(RTL) tb_rx_latency_64ns.sv
//     xelab -snapshot tb_rx_latency_64ns xil_defaultlib.tb_rx_latency_64ns
//     xsim tb_rx_latency_64ns --runall
//=============================================================================

import mac_10g_pkg::*;

module tb_rx_latency_64ns;

    //=========================================================================
    // 参数
    //=========================================================================
    localparam real XGMII_CLK_PERIOD = 6.4;     // 156.25 MHz
    localparam real PCS_CLK_PERIOD   = 3.103;   // 322.266 MHz
    localparam real AXI_CLK_PERIOD   = 10.0;    // 100 MHz
    localparam real GT_REFCLK_PERIOD = 6.4;

    localparam int  N_FRAMES         = 1000;    // 每个帧长的帧数 (>=1000)
    localparam real LAT_BUDGET_NS    = 64.0;    // PRD P-005 预算

    //=========================================================================
    // 时钟 / 复位
    //=========================================================================
    logic xgmii_clk, pcs_clk, s_axi_aclk, gt_refclk_p, gt_refclk_n, rst_n;

    initial xgmii_clk = 1'b0;
    always #(XGMII_CLK_PERIOD/2.0) xgmii_clk = ~xgmii_clk;
    initial pcs_clk = 1'b0;
    always #(PCS_CLK_PERIOD/2.0) pcs_clk = ~pcs_clk;
    initial s_axi_aclk = 1'b0;
    always #(AXI_CLK_PERIOD/2.0) s_axi_aclk = ~s_axi_aclk;
    initial gt_refclk_p = 1'b0;
    always #(GT_REFCLK_PERIOD/2.0) gt_refclk_p = ~gt_refclk_p;
    initial gt_refclk_n = 1'b0;
    always #(GT_REFCLK_PERIOD/2.0) gt_refclk_n = ~gt_refclk_n;

    //=========================================================================
    // AXI-Stream TX / RX
    //=========================================================================
    logic [63:0] s_axis_tx_tdata;
    logic [7:0]  s_axis_tx_tkeep;
    logic        s_axis_tx_tvalid, s_axis_tx_tready, s_axis_tx_tlast;

    logic [63:0] m_axis_rx_tdata;
    logic [7:0]  m_axis_rx_tkeep;
    logic        m_axis_rx_tvalid, m_axis_rx_tlast;
    logic        m_axis_rx_tready;

    //=========================================================================
    // AXI-Lite
    //=========================================================================
    logic [11:0] s_axi_awaddr;
    logic        s_axi_awvalid, s_axi_awready;
    logic [31:0] s_axi_wdata;
    logic [3:0]  s_axi_wstrb;
    logic        s_axi_wvalid, s_axi_wready;
    logic [1:0]  s_axi_bresp;
    logic        s_axi_bvalid, s_axi_bready;
    logic [11:0] s_axi_araddr;
    logic        s_axi_arvalid, s_axi_arready;
    logic [31:0] s_axi_rdata;
    logic [1:0]  s_axi_rresp;
    logic        s_axi_rvalid, s_axi_rready;

    //=========================================================================
    // GTY / 状态 / 安全
    //=========================================================================
    logic gty_txp, gty_txn, gty_rxp, gty_rxn;
    logic mdc;
    wire  mdio;                          // inout: 必须用 wire
    logic mac_irq_o, link_up_o, pcs_ready_o;
    logic gty_txusrclk2_o, gty_rxusrclk2_o;
    logic pcs_eb_overflow_o, pcs_eb_underflow_o;

    logic wdt_timeout_o, wdt_reset_o, hb_warning_o, thermal_alarm_o;
    logic thermal_shutdown_o, clk_lost_o, failsafe_o;
    logic cfg_done_i, sec_boot_ok_i, tamper_detect_i;
    logic vccint_alarm_i, vccaux_alarm_i;
    logic [15:0] temp_sensor_i;
    logic heartbeat_i;
    logic boot_locked_o, boot_fail_o, tamper_alarm_o, glitch_alarm_o, sec_fault_o;

    //=========================================================================
    // DUT
    //=========================================================================
    mac_10g_top dut (
        .xgmii_clk           (xgmii_clk),
        .pcs_clk             (pcs_clk),
        .s_axi_aclk          (s_axi_aclk),
        .gt_refclk_p         (gt_refclk_p),
        .gt_refclk_n         (gt_refclk_n),
        .rst_n               (rst_n),
        .s_axis_tx_tdata     (s_axis_tx_tdata),
        .s_axis_tx_tkeep     (s_axis_tx_tkeep),
        .s_axis_tx_tvalid    (s_axis_tx_tvalid),
        .s_axis_tx_tready    (s_axis_tx_tready),
        .s_axis_tx_tlast     (s_axis_tx_tlast),
        .m_axis_rx_tdata     (m_axis_rx_tdata),
        .m_axis_rx_tkeep     (m_axis_rx_tkeep),
        .m_axis_rx_tvalid    (m_axis_rx_tvalid),
        .m_axis_rx_tlast     (m_axis_rx_tlast),
        .m_axis_rx_tready    (m_axis_rx_tready),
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
        .gty_txp             (gty_txp),
        .gty_txn             (gty_txn),
        .gty_rxp             (gty_rxp),
        .gty_rxn             (gty_rxn),
        .mdc                 (mdc),
        .mdio                (mdio),
        .mac_irq_o           (mac_irq_o),
        .link_up_o           (link_up_o),
        .pcs_ready_o         (pcs_ready_o),
        .gty_txusrclk2_o     (gty_txusrclk2_o),
        .gty_rxusrclk2_o     (gty_rxusrclk2_o),
        .pcs_eb_overflow_o   (pcs_eb_overflow_o),
        .pcs_eb_underflow_o  (pcs_eb_underflow_o),
        .wdt_timeout_o       (wdt_timeout_o),
        .wdt_reset_o         (wdt_reset_o),
        .hb_warning_o        (hb_warning_o),
        .thermal_alarm_o     (thermal_alarm_o),
        .thermal_shutdown_o  (thermal_shutdown_o),
        .clk_lost_o          (clk_lost_o),
        .failsafe_o          (failsafe_o),
        .cfg_done_i          (cfg_done_i),
        .sec_boot_ok_i       (sec_boot_ok_i),
        .tamper_detect_i     (tamper_detect_i),
        .vccint_alarm_i      (vccint_alarm_i),
        .vccaux_alarm_i      (vccaux_alarm_i),
        .temp_sensor_i       (temp_sensor_i),
        .heartbeat_i         (heartbeat_i),
        .boot_locked_o       (boot_locked_o),
        .boot_fail_o         (boot_fail_o),
        .tamper_alarm_o      (tamper_alarm_o),
        .glitch_alarm_o      (glitch_alarm_o),
        .sec_fault_o         (sec_fault_o)
    );

    //=========================================================================
    // AXI-Lite 读写任务 (negedge 驱动, 避免与采样沿竞争)
    //=========================================================================
    task automatic axi_lite_write(input [11:0] addr, input [31:0] data);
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
    // 统计量
    //=========================================================================
    int    pass_cnt = 0;
    int    fail_cnt = 0;
    int    tx_frames_done = 0;
    int    rx_frames_done = 0;

    // 时间戳队列: XGMII 首列 → 帧序号
    real   t_xgmii_start [0:N_FRAMES*4-1];
    int    n_xgmii_start = 0;

    // 时间戳队列: GTY 线侧 (RX gearbox 输入 32-bit 字流) 首字 → 帧序号
    real   t_line_start [0:N_FRAMES*4-1];
    int    n_line_start = 0;

    // 延迟样本 (三段帧长连续存放: [0,N)=64B, [N,2N)=512B, [2N,3N)=1518B)
    real   lat_x [0:3*N_FRAMES-1];   // XGMII RX 首列 → AXIS 首拍 (PRD 口径)
    real   lat_l [0:3*N_FRAMES-1];   // GTY 线侧首字 → AXIS 首拍 (线侧口径)

    // fifo_level 直方图 (0..63)
    int    level_hist [0:63];
    int    eb_ovf_evt = 0;
    int    eb_unf_evt = 0;

    logic  prev_eb_ovf = 1'b0;
    logic  prev_eb_unf = 1'b0;

    //=========================================================================
    // XGMII RX 首列探针 + fifo_level 采样 (xgmii_clk 域)
    //   mac_xgmii_rxd / mac_xgmii_rx_valid 是 PCS→MAC 的内部 XGMII 总线
    //   (rtl/top/mac_10g_top.sv:611-613), 即 PRD 口径的测量起点
    //=========================================================================
    always @(posedge xgmii_clk) begin
        if (rst_n) begin
            if (dut.mac_xgmii_rx_valid && dut.mac_xgmii_rxc[0] &&
                (dut.mac_xgmii_rxd[7:0] == 8'hFB)) begin
                if (n_xgmii_start < N_FRAMES*4)
                    t_xgmii_start[n_xgmii_start] = $realtime;
                n_xgmii_start = n_xgmii_start + 1;
            end
            // 弹性缓冲水位直方图 (层次化引用: 只读观测, 不驱动)
            begin
                int lvl;
                lvl = dut.u_pcs_pma.u_elastic_buf.fifo_level_o;
                if (lvl < 0)  lvl = 0;
                if (lvl > 63) lvl = 63;
                level_hist[lvl] = level_hist[lvl] + 1;
            end
        end
    end

    //=========================================================================
    // 弹性缓冲水位事件计数 (电平 → 上升沿计数)
    //=========================================================================
    always @(posedge xgmii_clk) begin
        if (rst_n) begin
            if (pcs_eb_overflow_o && !prev_eb_ovf) eb_ovf_evt = eb_ovf_evt + 1;
            if (pcs_eb_underflow_o && !prev_eb_unf) eb_unf_evt = eb_unf_evt + 1;
        end
        prev_eb_ovf <= pcs_eb_overflow_o;
        prev_eb_unf <= pcs_eb_underflow_o;
    end

    //=========================================================================
    // GTY 线侧探针: RX gearbox 输入 32-bit 字流的"块首字"时间戳 (pcs_clk 域)
    //   口径与模型 P_line 一致: 含 /S/ 的 66-bit 块, 其第一个 32-bit 字进入
    //   RX gearbox 的 pcs 沿 (66bit/块 需 3 个 32-bit 字, 故块首字序号 = 66*b/32)
    //=========================================================================
    int  gb_w_cnt = 0;                 // 进入 RX gearbox 的 32-bit 字数
    int  gb_b_cnt = 0;                 // RX gearbox 已输出块数
    real gb_w_time [0:15];             // 最近 16 个字的到达时刻 (环形)

    always @(posedge pcs_clk) begin
        if (rst_n) begin
            if (dut.u_pcs_pma.u_gearbox.rx_valid_i) begin
                gb_w_time[gb_w_cnt % 16] = $realtime;
                gb_w_cnt = gb_w_cnt + 1;
            end
            if (dut.u_pcs_pma.u_gearbox.rx_valid_o) begin
                // 含 /S/ 的块: 同步头 2'b01 且 lane0 = 0xFB (payload[7:0])
                if ((dut.u_pcs_pma.u_gearbox.rx_block_o[1:0] == 2'b01) &&
                    (dut.u_pcs_pma.u_gearbox.rx_block_o[9:2] == 8'hFB)) begin
                    int widx;
                    widx = (66 * gb_b_cnt) / 32;
                    if (((gb_w_cnt - widx) <= 16) && (widx >= 0)) begin
                        if (n_line_start < N_FRAMES*4)
                            t_line_start[n_line_start] = gb_w_time[widx % 16];
                        n_line_start = n_line_start + 1;
                    end
                end
                gb_b_cnt = gb_b_cnt + 1;
            end
        end
    end

    //=========================================================================
    // AXI-Stream RX 首拍探针 (s_axi_clk 域)
    //=========================================================================
    logic rx_in_frame = 1'b0;

    always @(posedge s_axi_aclk) begin
        if (rst_n && m_axis_rx_tvalid && (m_axis_rx_tkeep != 8'h00)) begin
            if (!rx_in_frame) begin
                if (rx_frames_done < 3*N_FRAMES) begin
                    lat_x[rx_frames_done] = $realtime - t_xgmii_start[rx_frames_done];
                    lat_l[rx_frames_done] = $realtime - t_line_start[rx_frames_done];
                end
                rx_frames_done = rx_frames_done + 1;
            end
            if (m_axis_rx_tlast) rx_in_frame <= 1'b0;
            else                 rx_in_frame <= 1'b1;
        end
    end

    //=========================================================================
    // TX 帧驱动 (AXI-Stream TX, 100MHz)
    //   帧内容: 广播 DA + SA + EtherType + 递增 payload
    //   帧间等待: 按帧长给出足够空档, 让 RX CDC FIFO 排空 (单帧前提)
    //=========================================================================
    function automatic logic [63:0] tx_beat(input int fid, input int bidx);
        logic [63:0] v;
        begin
            if (bidx == 0)
                v = {48'hFFFF_FFFF_FFFF, 16'h0800};          // 广播 DA + EtherType
            else
                v = {8'hA0 + fid[7:0],  8'hB0 + bidx[7:0],
                     8'hC0 + fid[7:0],  8'hD0 + bidx[7:0],
                     8'hE0 + fid[7:0],  8'hF0 + bidx[7:0],
                     8'h10 + bidx[7:0], 8'h20 + fid[7:0]};
            tx_beat = v;
        end
    endfunction

    task automatic send_frame(input int fid, input int len, input real drain_gap_ns);
        int nbeats;
        int k;
        int tail;
        begin
            nbeats = (len + 7) / 8;
            tail   = len - (nbeats - 1) * 8;      // 尾拍有效字节数 (1..8)
            for (k = 0; k < nbeats; k = k + 1) begin
                @(negedge s_axi_aclk);
                s_axis_tx_tdata  <= tx_beat(fid, k);
                s_axis_tx_tkeep  <= (k == nbeats-1) ?
                                    ((8'hFF >> (8 - tail)) & 8'hFF) : 8'hFF;
                s_axis_tx_tvalid <= 1'b1;
                s_axis_tx_tlast  <= (k == nbeats-1);
                @(posedge s_axi_aclk);
                while (!s_axis_tx_tready) @(posedge s_axi_aclk);
            end
            @(negedge s_axi_aclk);
            s_axis_tx_tvalid <= 1'b0;
            s_axis_tx_tlast  <= 1'b0;
            s_axis_tx_tkeep  <= 8'h00;
            tx_frames_done = tx_frames_done + 1;
            #(drain_gap_ns);                       // 等 RX CDC 排空
        end
    endtask

    //=========================================================================
    // 统计工具: 对全局样本数组的 [base, base+n) 段求分位数/最大值
    //=========================================================================
    function automatic real pctl_seg(input int base, input int n,
                                     input real arr [0:3*N_FRAMES-1],
                                     input real q);
        real tmp [0:3*N_FRAMES-1];
        int  i, j, k;
        real key;
        begin
            if (n <= 0) begin
                pctl_seg = 0.0;
            end else begin
                for (i = 0; i < n; i = i + 1) tmp[i] = arr[base + i];
                for (i = 1; i < n; i = i + 1) begin
                    key = tmp[i];
                    j = i - 1;
                    while (j >= 0 && tmp[j] > key) begin
                        tmp[j+1] = tmp[j];
                        j = j - 1;
                    end
                    tmp[j+1] = key;
                end
                k = (n - 1) * q;
                if (k < 0) k = 0;
                if (k > n - 1) k = n - 1;
                pctl_seg = tmp[k];
            end
        end
    endfunction

    function automatic real amax_seg(input int base, input int n,
                                     input real arr [0:3*N_FRAMES-1]);
        real m;
        int i;
        begin
            m = 0.0;
            for (i = 0; i < n; i = i + 1) if (arr[base + i] > m) m = arr[base + i];
            amax_seg = m;
        end
    endfunction

    task automatic check(input bit cond, input string msg);
        if (cond) begin
            pass_cnt = pass_cnt + 1;
            $display("[PASS] %s", msg);
        end else begin
            fail_cnt = fail_cnt + 1;
            $error("[FAIL] %s", msg);
        end
    endtask

    //=========================================================================
    // 主流程
    //=========================================================================
    real p50, p99, mx;
    int  i;
    real drain;

    initial begin
        // 初始化
        rst_n            = 1'b0;
        s_axis_tx_tdata  = 64'd0;
        s_axis_tx_tkeep  = 8'h00;
        s_axis_tx_tvalid = 1'b0;
        s_axis_tx_tlast  = 1'b0;
        m_axis_rx_tready = 1'b1;          // 不背压, 保证测的是 RX 通路本身

        s_axi_awaddr  = 12'd0;  s_axi_awvalid = 1'b0;
        s_axi_wdata   = 32'd0;  s_axi_wstrb   = 4'h0;  s_axi_wvalid = 1'b0;
        s_axi_bready  = 1'b0;
        s_axi_araddr  = 12'd0;  s_axi_arvalid = 1'b0;  s_axi_rready = 1'b0;

        gty_rxp = 1'b0;  gty_rxn = 1'b1;

        cfg_done_i       = 1'b1;
        sec_boot_ok_i    = 1'b1;
        tamper_detect_i  = 1'b0;
        vccint_alarm_i   = 1'b0;
        vccaux_alarm_i   = 1'b0;
        temp_sensor_i    = 16'd45;
        heartbeat_i      = 1'b1;

        for (i = 0; i < 64; i = i + 1) level_hist[i] = 0;
        for (i = 0; i < N_FRAMES*4; i = i + 1) t_xgmii_start[i] = 0.0;

        $display("================================================================");
        $display(" tb_rx_latency_64ns — RX 延迟 <= 64ns 守卫 (PERF-RX-LAT-64NS)");
        $display(" 帧长 64/512/1518, 每段 %0d 帧, 预算 %0.1f ns", N_FRAMES, LAT_BUDGET_NS);
        $display(" 测量口径: XGMII RX 首列(/S/) → m_axis_rx 首拍");
        $display("================================================================");

        repeat (40) @(posedge pcs_clk);
        rst_n = 1'b1;
        repeat (40) @(posedge pcs_clk);

        //--- 安全解锁 + PCS_CTRL: tx_enable[0], rx_enable[16], loopback[7:6]=01 ---
        axi_lite_write(12'hFF0, SEC_UNLOCK_CODE);
        axi_lite_write(12'h000, 32'h0001_0041);
        repeat (200) @(posedge s_axi_aclk);

        //--- 三段帧长 ---
        for (i = 0; i < N_FRAMES; i = i + 1) begin
            drain = ((64 + 7) / 8) * AXI_CLK_PERIOD + 200.0;
            send_frame(i, 64, drain);
        end
        for (i = 0; i < N_FRAMES; i = i + 1) begin
            drain = ((512 + 7) / 8) * AXI_CLK_PERIOD + 200.0;
            send_frame(i, 512, drain);
        end
        for (i = 0; i < N_FRAMES; i = i + 1) begin
            drain = ((1518 + 7) / 8) * AXI_CLK_PERIOD + 200.0;
            send_frame(i, 1518, drain);
        end

        // 等待尾部排空
        repeat (2000) @(posedge s_axi_aclk);

        //--- 统计与判定: 两种口径 × 三段帧长 ---
        for (i = 0; i < 3; i = i + 1) begin
            int base, cnt, len;
            real px, lx, ll;
            case (i)
                0:       begin base = 0;          len = 64;   end
                1:       begin base = N_FRAMES;   len = 512;  end
                default: begin base = 2*N_FRAMES; len = 1518; end
            endcase
            cnt = rx_frames_done - base;
            if (cnt > N_FRAMES) cnt = N_FRAMES;
            if (cnt < 0) cnt = 0;
            if (cnt > 0) begin
                px = pctl_seg(base, cnt, lat_x, 0.50);
                p99 = pctl_seg(base, cnt, lat_x, 0.99);
                mx  = amax_seg(base, cnt, lat_x);
                lx  = pctl_seg(base, cnt, lat_l, 0.50);
                ll  = amax_seg(base, cnt, lat_l);
                $display("  %4dB 帧 xgmii口径: n=%4d P50=%7.2f P99=%7.2f max=%7.2f | 线侧口径: P50=%7.2f max=%7.2f",
                         len, cnt, px, p99, mx, lx, ll);
                check(mx <= LAT_BUDGET_NS,
                      $sformatf("J1[%0dB,XGMII口径] max=%0.2fns <= %0.1fns", len, mx, LAT_BUDGET_NS));
                check(ll <= LAT_BUDGET_NS,
                      $sformatf("J1[%0dB,GTY线侧] max=%0.2fns <= %0.1fns", len, ll, LAT_BUDGET_NS));
            end else begin
                check(1'b0, $sformatf("J1[%0dB] 无样本 (RX 通路未通, 检查 loopback/PCS_CTRL)", len));
            end
        end

        //--- J2: 无丢帧/重复 ---
        $display("----------------------------------------------------------------");
        $display(" TX 帧数 %0d / RX 帧数 %0d / XGMII 首列 %0d / 线侧首字 %0d",
                 tx_frames_done, rx_frames_done, n_xgmii_start, n_line_start);
        check(rx_frames_done == tx_frames_done,
              $sformatf("J2: RX 帧数(%0d) == TX 帧数(%0d)", rx_frames_done, tx_frames_done));

        //--- J3: 弹性缓冲水位事件 ---
        $display("----------------------------------------------------------------");
        $display(" 弹性缓冲: overflow 事件 %0d, underflow 事件 %0d",
                 eb_ovf_evt, eb_unf_evt);
        $write(" fifo_level 直方图: ");
        for (i = 0; i < 64; i = i + 1) begin
            if (level_hist[i] != 0) $write("%0d:%0d ", i, level_hist[i]);
        end
        $write("\n");
        check(eb_ovf_evt == 0 && eb_unf_evt == 0,
              $sformatf("J3: 无 overflow/underflow 事件 (ovf=%0d, unf=%0d)",
                        eb_ovf_evt, eb_unf_evt));

        $display("================================================================");
        $display(" RESULT: %s (PASS=%0d FAIL=%0d)",
                 (fail_cnt == 0) ? "PASS" : "FAIL", pass_cnt, fail_cnt);
        $display("================================================================");
        $finish;
    end

    // 全局超时保护
    initial begin
        #(200_000_000);                       // 200 ms 仿真时间
        $error("[FAIL] 全局超时: 仿真未在 200ms 内结束");
        $finish;
    end

endmodule
