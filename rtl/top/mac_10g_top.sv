`timescale 1ns / 1ps
//=============================================================================
// mac_10g_top.sv — MAC_10G Full Integration Top (Phase 5 Batch 4 REFACTOR)
// WBS-5-D.1 | TDD REFACTOR: 7 SVA assertions + 5 cover properties, regression 4/4 PASS
//
// 实例化模块 (实际统计, 0015 核对):
//   功能模块 18 类 / 22 个实例:
//     mac_core_10g ×1, pcs_pma_wrapper ×1, axi_lite_if ×1,
//     axis_if_tx ×1, axis_if_rx ×1, cdc_async_fifo ×2 (TX/RX),
//     csr_reg_map ×1, mdio_master_45 ×1, intr_ctrl ×1,
//     stats_collector ×1, stats_cdc_bridge ×1, wdt_hb_monitor ×1,
//     thermal_protect ×1, clock_monitor ×1, sec_boot_protect ×1,
//     pma_link_monitor ×1, reset_sync ×3 (xgmii/pcs/s_axi),
//     cdc_handshake_sync ×2 (复位 FSM / 统计 512bit)
//   CDC/时钟原语:
//     cdc_sync_2ff ×29, cdc_pulse_sync ×8, BUFG_GT ×2,
//     BUFG_GT_SYNC ×2, IOBUF ×1
//   合计 23 类 / 64 个实例 (含原语)。
//   注: pma_reset_controller 在 pcs_pma_wrapper 内例化, 不在本层。
//
// 时钟域 (5):
//   xgmii_clk (156.25 MHz) — MAC Core / XGMII / adapter
//   pcs_clk   (322.266 MHz) — PCS / PMA / link monitor
//   s_axi_aclk (100 MHz)     — AXI-Lite / MGMT
//   gt_refclk (156.25 MHz)   — GTY reference
//   gt_rx_clk                — GTY recovered
//=============================================================================

import mac_10g_pkg::*;

module mac_10g_top (
    //=====================================================================
    // 全局时钟和复位
    //=====================================================================
    input  logic        xgmii_clk,      // 156.25 MHz XGMII
    input  logic        pcs_clk,        // 322.266 MHz (MI-065-CR: 仅 XSIM 分支使用; 综合时由 GT 用户时钟派生)
    input  logic        s_axi_aclk,     // 100 MHz AXI-Lite
    input  logic        gt_refclk_p,    // GTY refclk P
    input  logic        gt_refclk_n,    // GTY refclk N
    input  logic        rst_n,          // async reset (active low)

    //=====================================================================
    // AXI4-Stream TX (user → MAC, s_axi_aclk domain)
    //=====================================================================
    input  logic [63:0] s_axis_tx_tdata,
    input  logic [7:0]  s_axis_tx_tkeep,
    input  logic        s_axis_tx_tvalid,
    output logic        s_axis_tx_tready,
    input  logic        s_axis_tx_tlast,

    //=====================================================================
    // AXI4-Stream RX (MAC → user, s_axi_aclk domain)
    //=====================================================================
    output logic [63:0] m_axis_rx_tdata,
    output logic [7:0]  m_axis_rx_tkeep,
    output logic        m_axis_rx_tvalid,
    output logic        m_axis_rx_tlast,
    // P1-05: AXI-Stream 用户错误位 (HLD §6.3.1 已定义, RTL 原缺失)
    //   tuser=1: 本帧在 MAC RX 边界被整帧丢弃 (FIFO 将满) → 下游必须丢弃该帧
    //   tuser=0: 正常帧 (含 tkeep=0 的空帧尾拍, CDC 链路上的"0 字节正常帧")
    output logic        m_axis_rx_tuser,
    input  logic        m_axis_rx_tready,

    //=====================================================================
    // AXI4-Lite (s_axi_aclk domain)
    //=====================================================================
    input  logic [11:0] s_axi_awaddr,
    input  logic        s_axi_awvalid,
    output logic        s_axi_awready,
    input  logic [31:0] s_axi_wdata,
    input  logic [3:0]  s_axi_wstrb,
    input  logic        s_axi_wvalid,
    output logic        s_axi_wready,
    output logic [1:0]  s_axi_bresp,
    output logic        s_axi_bvalid,
    input  logic        s_axi_bready,
    input  logic [11:0] s_axi_araddr,
    input  logic        s_axi_arvalid,
    output logic        s_axi_arready,
    output logic [31:0] s_axi_rdata,
    output logic [1:0]  s_axi_rresp,
    output logic        s_axi_rvalid,
    input  logic        s_axi_rready,

    //=====================================================================
    // GTY 串行接口
    //=====================================================================
    output logic        gty_txp,
    output logic        gty_txn,
    input  logic        gty_rxp,
    input  logic        gty_rxn,

    //=====================================================================
    // MDIO
    //=====================================================================
    output logic        mdc,
    inout  wire         mdio,

    //=====================================================================
    // 状态输出
    //=====================================================================
    output logic        mac_irq_o,
    output logic        link_up_o,
    output logic        pcs_ready_o,
    // MI-065-CR: GT 用户时钟 (BUFG_GT 输出, 供板级观测/下一批拆分 RX 域)
    output logic        gty_txusrclk2_o,
    output logic        gty_rxusrclk2_o,
    // MI-065-DP: PCS 弹性缓冲水位事件 (与 RX LOL 分离上报, s_axi_aclk 域)
    output logic        pcs_eb_overflow_o,
    output logic        pcs_eb_underflow_o,
    // 0012: TX gearbox 溢出事件 + 累计计数 (s_axi_aclk 域)
    output logic        pcs_tx_ovf_o,
    output logic [15:0] pcs_tx_ovf_cnt_o,

    //=====================================================================
    // 安全输出 (MI-043: Failsafe 输出连接)
    //=====================================================================
    output logic        wdt_timeout_o,      // 看门狗超时
    output logic        wdt_reset_o,        // MI-065-SEC: 看门狗复位请求 (已同步 s_axi 域)
    output logic        hb_warning_o,       // 心跳警告
    output logic        thermal_alarm_o,    // 温度告警
    output logic        thermal_shutdown_o, // 温度关断
    output logic        clk_lost_o,         // 时钟丢失
    output logic        failsafe_o,         // 综合故障指示

    //=====================================================================
    // 安全输入 (MI-048-A: 安全启动/防篡改/故障注入防护)
    //=====================================================================
    input  logic        cfg_done_i,         // FPGA 配置完成 (DONE)
    input  logic        sec_boot_ok_i,      // 安全启动校验通过
    input  logic        tamper_detect_i,    // 篡改检测 (Tamper Monitor)
    input  logic        vccint_alarm_i,     // 内核电压告警
    input  logic        vccaux_alarm_i,     // 辅助电压告警

    //=====================================================================
    // MI-056 (CRT-107 P0-018): 板级温度传感器输入 (替代原 25°C 硬编码)
    //   GJB 546A: 热保护必须基于真实温度, 不得接常数
    //=====================================================================
    input  logic [15:0] temp_sensor_i,      // 外部温度传感器 (0.1°C 单位, 如 850=85.0°C)

    //=====================================================================
    // MI-060-B (CRT-202): 板级系统心跳输入 (WDT 监控源)
    //   GJB 546A: 看门狗必须基于真实心跳, 不得接常数
    //=====================================================================
    input  logic        heartbeat_i,        // 板级系统心跳 (WDT 监控源, 原硬编码 1'b0 致看门狗失效)

    //=====================================================================
    // 安全防护输出 (MI-048-A)
    //=====================================================================
    output logic        boot_locked_o,      // 启动锁定状态
    output logic        boot_fail_o,        // MI-065-SEC: 安全启动失败 (fail-closed)
    output logic        tamper_alarm_o,     // 篡改告警
    output logic        glitch_alarm_o,     // 故障注入告警
    output logic        sec_fault_o         // 安全故障 (接入 Failsafe)
);

    //=====================================================================
    // 参数 (XGMII_DATA_W / XGMII_CTRL_W 由 mac_10g_pkg 统一提供, 0015)
    //=====================================================================

    //=====================================================================
    // 0. GT 用户时钟 (MI-065-CR / P1-02)
    //   P1-02 结论: 采用"统一用户时钟"配置 — TXUSRCLK2 = RXUSRCLK2 = txusrclk2。
    //     txoutclk (TXOUTCLKSEL=TXOUTCLKPMA) --BUFG_GT(DIV=1)--> txusrclk2
    //     → TXUSRCLK2 / RXUSRCLK2 / PCS 域全部由该时钟驱动
    //   依据: rtl/pma/pma_gtye4_real.sv:133 RXBUF_EN="TRUE" — RX 弹性缓冲在 GT 内部
    //     完成"恢复时钟域 → RXUSRCLK2 域"的转移并吸收收发 ppm 差, 因此 RXUSRCLK2
    //     可与 TXUSRCLK2 同源; RXOUTCLK 不参与本设计时钟树。
    //   原实现同时引出 RXOUTCLK→BUFG_GT→rxusrclk2 但无任何逻辑使用 (死时钟树),
    //     现删除, 避免"双用户时钟"歧义; gty_rxusrclk2_o 改接统一用户时钟上报实际值。
    //   待 Vivado 复核 (未在本沙箱执行): GT 用户时钟参数 (TXOUT_DIV/RXOUT_DIV) 与
    //     DRC 频率一致性、report_cdc 域划分 — 见整改报告 P1-02 验证项。
    //   仿真 (XSIM): 无 GT/BUFG_GT 原语, 用户时钟沿用板级 pcs_clk 输入。
    //=====================================================================
    logic pcs_clk_int;      // PCS 域工作时钟 (= txusrclk2, GT TX 用户时钟)
    logic gty_txoutclk;     // GT TXOUTCLK (BUFG_GT 输入)
    logic gty_txusrclk2;    // GT 用户时钟 (BUFG_GT 输出) = TXUSRCLK2 = RXUSRCLK2
    logic gty_rxusrclk2;    // RX 用户时钟 (统一时钟, 仅用于状态上报)

`ifdef XSIM
    // 仿真: 无 GT 原语与 BUFG_GT, 直接使用板级 pcs_clk
    assign gty_txusrclk2 = pcs_clk;
    assign gty_rxusrclk2 = gty_txusrclk2;
    assign pcs_clk_int   = pcs_clk;
`else
    logic bufg_gt_ce_tx, bufg_gt_clr_tx;

    // BUFG_GT_SYNC: 把 CE/CLR 同步到 GT 用户时钟域 (UG576 推荐模板)
    BUFG_GT_SYNC u_bufg_gt_sync_tx (
        .CE      (1'b1),
        .CLK     (gty_txoutclk),
        .CLR     (~rst_n),
        .CESYNC  (bufg_gt_ce_tx),
        .CLRSYNC (bufg_gt_clr_tx)
    );
    BUFG_GT u_bufg_gt_txusrclk2 (
        .O       (gty_txusrclk2),
        .CE      (bufg_gt_ce_tx),
        .CEMASK  (1'b0),
        .CLR     (bufg_gt_clr_tx),
        .CLRMASK (1'b0),
        .DIV     (3'b000),        // DIV=1: 322.265625 MHz
        .I       (gty_txoutclk)
    );

    // 统一用户时钟: RX 侧直接使用 TX 用户时钟 (RXBUF_EN=TRUE 吸收 ppm 差)
    assign gty_rxusrclk2 = gty_txusrclk2;
    assign pcs_clk_int   = gty_txusrclk2;
`endif

    //=====================================================================
    // 1. 复位同步 (4 instances, 1 per clock domain)
    //=====================================================================
    logic xgmii_rst_n, pcs_rst_n, s_axi_rst_n;

    reset_sync u_rst_xgmii (
        .clk_dst        (xgmii_clk),
        .async_rst_n_in (rst_n),
        .sync_rst_n_out (xgmii_rst_n)
    );

    reset_sync u_rst_pcs (
        .clk_dst        (pcs_clk_int),
        .async_rst_n_in (rst_n),
        .sync_rst_n_out (pcs_rst_n)
    );

    reset_sync u_rst_s_axi (
        .clk_dst        (s_axi_aclk),
        .async_rst_n_in (rst_n),
        .sync_rst_n_out (s_axi_rst_n)
    );
    // MI-052-G: u_rst_gt_ref 已移除 (gt_ref_rst_n 未使用; gt_refclk_p 仅允许接 IBUFDS_GTE4)

    //=====================================================================
    // 1a. MI-065-SEC: 安全/监控输入同步 (板级异步输入 → 目标时钟域 3-FF)
    //   tamper/cfg_done/sec_boot_ok/vcc 告警在 s_axi_aclk 域被 sec_boot_protect 使用;
    //   heartbeat 在 xgmii_clk 域被 wdt_hb_monitor 使用;
    //   temp_sensor 为 16-bit 并行总线, 采用"双拍一致才提交"的稳定采样 (防总线撕裂)。
    //   原实现这些输入直接跨域进入功能逻辑 (GJB 7400 CDC 违例)。
    //=====================================================================
    logic cfg_done_sync, sec_boot_ok_sync;
    logic tamper_detect_sync, vccint_alarm_sync, vccaux_alarm_sync;
    logic heartbeat_sync;

    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_cfg_done (
        .clk_dst (s_axi_aclk), .rst_n_dst (s_axi_rst_n),
        .signal_in (cfg_done_i),      .signal_out (cfg_done_sync));
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_sec_boot_ok (
        .clk_dst (s_axi_aclk), .rst_n_dst (s_axi_rst_n),
        .signal_in (sec_boot_ok_i),   .signal_out (sec_boot_ok_sync));
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_tamper (
        .clk_dst (s_axi_aclk), .rst_n_dst (s_axi_rst_n),
        .signal_in (tamper_detect_i), .signal_out (tamper_detect_sync));
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_vccint (
        .clk_dst (s_axi_aclk), .rst_n_dst (s_axi_rst_n),
        .signal_in (vccint_alarm_i),  .signal_out (vccint_alarm_sync));
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_vccaux (
        .clk_dst (s_axi_aclk), .rst_n_dst (s_axi_rst_n),
        .signal_in (vccaux_alarm_i),  .signal_out (vccaux_alarm_sync));
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_heartbeat (
        .clk_dst (xgmii_clk), .rst_n_dst (xgmii_rst_n),
        .signal_in (heartbeat_i),     .signal_out (heartbeat_sync));

    // 温度总线稳定采样: stage1/stage2 两拍一致才提交到 temp_stable
    logic [15:0] temp_stage1, temp_stage2, temp_stable;
    always_ff @(posedge s_axi_aclk or negedge s_axi_rst_n) begin
        if (!s_axi_rst_n) begin
            temp_stage1 <= 16'd0;
            temp_stage2 <= 16'd0;
            temp_stable <= 16'd0;
        end else begin
            temp_stage1 <= temp_sensor_i;      // 第一级
            temp_stage2 <= temp_stage1;        // 第二级
            if (temp_stage1 == temp_stage2)    // 连续两拍一致才认账 (拒绝撕裂值)
                temp_stable <= temp_stage2;
        end
    end

    //=====================================================================
    // 1b. MI-065-SEC: 数据面使能与 PCS 锁定
    //   使能来源: CSR PCS_CTRL[0]=tx_enable / [1]=rx_enable (复位值 0, PRD S-002.4)
    //   失效保护生效时硬件强制关闭数据面 (不只拉引脚); 跨域用 2-FF 同步。
    //=====================================================================
    logic [31:0] pcs_ctrl_sw;          // CSR PCS_CTRL (0x000)
    logic [31:0] pma_ctrl_sw;          // CSR PMA_CTRL (0x100)  — 0011
    // 0011: 自清控制位单拍脉冲 (s_axi 域) → pcs_clk 域
    logic        pcs_sw_reset_axi, pma_soft_reset_axi;
    logic        pcs_sw_reset_pcs, pma_soft_reset_pcs;
    logic [5:0]  pcs_ctrl_lvl, pcs_ctrl_pcs;
    logic [1:0]  pma_dis_pcs;          // {rx_disable, tx_disable}
    logic        failsafe_combined;    // 综合失效保护 (s_axi_aclk 域, 赋值见第 17 节)
    logic        pcs_lock_sec;         // sec_boot_protect 的 PCS 锁定请求 (s_axi 域)
    logic        pcs_lock_pcs;         // 同步到 pcs_clk 域
    logic        pcs_rst_n_eff;        // 锁定期间保持 PCS/PMA 复位
    logic [1:0]  mac_enable_gated;     // {rx_enable, tx_enable} s_axi 域 (已与失效保护与)
    logic [1:0]  mac_enable_xgmii;     // 同步到 xgmii_clk 域

    wire  failsafe_data_block = failsafe_combined;   // 失效保护 → 关闭数据面

    // PCS_CTRL[0]=tx_enable (DD 4548 定义), PCS_CTRL[16]=rx_enable (MI-065-SEC 新增,
    //   [1] 已被 bypass_scrambler 占用, 故 rx_enable 放在保留位 [16])
    //   两者复位值均为 0 → 上电默认禁止收发 (PRD S-002.4), 需 CSR 显式使能
    assign mac_enable_gated = {pcs_ctrl_sw[16], pcs_ctrl_sw[0]} & {2{~failsafe_data_block}};

    cdc_sync_2ff #(.N(2), .SYNC_STAGES(2)) u_sync_mac_enable_xgmii (
        .clk_dst    (xgmii_clk),
        .rst_n_dst  (xgmii_rst_n),
        .signal_in  (mac_enable_gated),
        .signal_out (mac_enable_xgmii)
    );

    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_pcs_lock_pcs (
        .clk_dst    (pcs_clk_int),
        .rst_n_dst  (pcs_rst_n),
        .signal_in  (pcs_lock_sec),
        .signal_out (pcs_lock_pcs)
    );

    assign pcs_rst_n_eff = pcs_rst_n & ~pcs_lock_pcs;

    //=====================================================================
    // 0011: PCS/PMA 控制面 CDC (s_axi_aclk → pcs_clk)
    //   PCS_CTRL[7:6]=loopback_mode, [4]=force_hi_ber,
    //   [3]=bypass_gearbox(保留, 无旁路通道), [2]=bypass_descrambler,
    //   [1]=bypass_scrambler; 自清位 [5] 走单拍脉冲同步
    //   PMA_CTRL[4:3]={rx_disable,tx_disable} 电平; [0] 走单拍脉冲同步
    //   准静态电平信号用 3-FF 同步, 脉冲用 cdc_pulse_sync (toggle+边沿)
    //=====================================================================
    assign pcs_ctrl_lvl = {pcs_ctrl_sw[7:6], pcs_ctrl_sw[4], pcs_ctrl_sw[3],
                           pcs_ctrl_sw[2], pcs_ctrl_sw[1]};

    cdc_sync_2ff #(.N(6), .SYNC_STAGES(3)) u_sync_pcs_ctrl_pcs (
        .clk_dst    (pcs_clk_int),
        .rst_n_dst  (pcs_rst_n),
        .signal_in  (pcs_ctrl_lvl),
        .signal_out (pcs_ctrl_pcs)
    );

    cdc_sync_2ff #(.N(2), .SYNC_STAGES(3)) u_sync_pma_dis_pcs (
        .clk_dst    (pcs_clk_int),
        .rst_n_dst  (pcs_rst_n),
        .signal_in  (pma_ctrl_sw[4:3]),
        .signal_out (pma_dis_pcs)
    );

    cdc_pulse_sync u_sync_pcs_sw_reset (
        .src_clk   (s_axi_aclk),
        .src_rst_n (s_axi_rst_n),
        .pulse_in  (pcs_sw_reset_axi),
        .dst_clk   (pcs_clk_int),
        .dst_rst_n (pcs_rst_n),
        .pulse_out (pcs_sw_reset_pcs)
    );

    cdc_pulse_sync u_sync_pma_soft_reset (
        .src_clk   (s_axi_aclk),
        .src_rst_n (s_axi_rst_n),
        .pulse_in  (pma_soft_reset_axi),
        .dst_clk   (pcs_clk_int),
        .dst_rst_n (pcs_rst_n),
        .pulse_out (pma_soft_reset_pcs)
    );

    //=====================================================================
    // 2. TX AXI-Stream Interface (s_axi_aclk → xgmii_clk CDC)
    // MI-055 (CRT-106): FIFO 扩展到 73 位 (data + keep + tlast)
    //=====================================================================
    logic [72:0] tx_fifo_wr_data, tx_fifo_rd_data;
    logic        tx_fifo_wr_en, tx_fifo_full;
    logic        tx_fifo_rd_en, tx_fifo_empty;

    axis_if_tx u_axis_if_tx (
        .clk            (s_axi_aclk),
        .rst_n          (s_axi_rst_n),
        .s_axis_tdata   (s_axis_tx_tdata),
        .s_axis_tkeep   (s_axis_tx_tkeep),
        .s_axis_tvalid  (s_axis_tx_tvalid),
        .s_axis_tlast   (s_axis_tx_tlast),
        .s_axis_tready  (s_axis_tx_tready),
        .fifo_wr_data   (tx_fifo_wr_data),
        .fifo_wr_en     (tx_fifo_wr_en),
        .fifo_full      (tx_fifo_full)
    );

    cdc_async_fifo #(.DATA_WIDTH(73), .FIFO_DEPTH(TX_CDC_FIFO_DEPTH)) u_tx_cdc (
        .wr_clk   (s_axi_aclk),
        .wr_rst_n (s_axi_rst_n),
        .wr_en    (tx_fifo_wr_en),
        .wr_data  (tx_fifo_wr_data),
        .full     (tx_fifo_full),
        .rd_clk   (xgmii_clk),
        .rd_rst_n (xgmii_rst_n),
        .rd_en    (tx_fifo_rd_en),
        .rd_data  (tx_fifo_rd_data),
        .empty    (tx_fifo_empty)
    );

    //=====================================================================
    // 3. RX AXI-Stream Interface (xgmii_clk → s_axi_aclk CDC)
    // MI-055 (CRT-106): FIFO 扩展到 73 位 (data + keep + tlast)
    // P1-05: 再扩展到 74 位, [73]=tuser 错误位 — 下游据此区分
    //   "0 字节正常帧尾拍 (tuser=0)" 与 "MAC RX 整帧丢弃界标 (tuser=1)"
    //=====================================================================
    logic [73:0] rx_fifo_wr_data, rx_fifo_rd_data;
    logic        rx_fifo_wr_en, rx_fifo_full;
    logic        rx_fifo_rd_en, rx_fifo_empty;
    // 写侧水位 (xgmii_clk 域, 与 mac_core 同域): full 用于实际丢弃, almost_full 用于丢弃门限
    logic        rx_fifo_almost_full;

    // MI-067: RX FIFO 深度 65536 → 16384 条目 (资源收敛)
    //   容量核算 (HLD §5.4.2): 16384 × 8 B = 131072 B, 10 Gb/s 线速可缓冲 104.9 µs,
    //   满足"最大帧 + 100 µs 背压窗口"; 原 65536 为 4× 过度设计 (~131 个 RAMB36)。
    //   ALMOST_FULL_THRESH=64: 提前 64 条目 (512 B) 置 almost_full, 作为丢弃门限,
    //   给"整帧丢弃界标"留出确定的空间 (界标写入时 FIFO 必未满)。
    cdc_async_fifo #(.DATA_WIDTH(74), .FIFO_DEPTH(RX_CDC_FIFO_DEPTH),
                     .ALMOST_FULL_THRESH(64)) u_rx_cdc (
        .wr_clk      (xgmii_clk),
        .wr_rst_n    (xgmii_rst_n),
        .wr_en       (rx_fifo_wr_en),
        .wr_data     (rx_fifo_wr_data),
        .full        (rx_fifo_full),
        .almost_full (rx_fifo_almost_full),
        .rd_clk      (s_axi_aclk),
        .rd_rst_n    (s_axi_rst_n),
        .rd_en       (rx_fifo_rd_en),
        .rd_data     (rx_fifo_rd_data),
        .empty       (rx_fifo_empty)
    );

    axis_if_rx u_axis_if_rx (
        .clk            (s_axi_aclk),
        .rst_n          (s_axi_rst_n),
        .fifo_rd_data   (rx_fifo_rd_data),
        .fifo_empty     (rx_fifo_empty),
        .fifo_rd_en     (rx_fifo_rd_en),
        .m_axis_tdata   (m_axis_rx_tdata),
        .m_axis_tkeep   (m_axis_rx_tkeep),
        .m_axis_tvalid  (m_axis_rx_tvalid),
        .m_axis_tlast   (m_axis_rx_tlast),
        .m_axis_tuser   (m_axis_rx_tuser),   // P1-05: 74-bit 条目 [73]
        .m_axis_tready  (m_axis_rx_tready)
    );

    //=====================================================================
    // 4. MAC Core TX AXI-Stream breakout
    // MI-055 (CRT-106 P0-023): 修正解包顺序, 解锁 tlast
    //=====================================================================
    logic [63:0]  mac_tx_axis_tdata;
    logic [7:0]   mac_tx_axis_tkeep;
    logic         mac_tx_axis_tvalid, mac_tx_axis_tready;
    logic         mac_tx_axis_tlast;

    assign mac_tx_axis_tdata  = tx_fifo_rd_data[63:0];
    assign mac_tx_axis_tkeep  = tx_fifo_rd_data[71:64];
    // MI-054 (CRT-101): tx_fifo_empty 现为寄存器版 (empty_reg),
    //   打断 "empty→tvalid→tx_engine→tready→rd_en→rptr_gray_next→empty" 组合环
    assign mac_tx_axis_tvalid = !tx_fifo_empty;
    // MI-055 (CRT-106 P0-022): 从 FIFO 解包 tlast (原硬编码 1'b0)
    assign mac_tx_axis_tlast  = tx_fifo_rd_data[72];
    assign tx_fifo_rd_en      = mac_tx_axis_tready && !tx_fifo_empty;

    // MI-067: 统计清零/快照跨域脉冲与 MAC 统计回读前置声明
    //   _xgmii: xgmii_clk 域 (MAC 数据面), _pcs: pcs_clk 域 (stats_collector)
    logic        stats_clr_all_xgmii, stats_snap_xgmii;
    logic        stats_clr_all_pcs,   stats_clr_ovf_pcs;
    logic [10:0] mac_stats_ovf;      // MAC 计数器溢出标志 (xgmii 域)
    logic [31:0] mac_tx_pause_cnt;   // TX PAUSE 计数 (原未连接)
    logic        mac_stats_snapshot; // MAC 统计快照脉冲 (周期 | 软件触发)

    //=====================================================================
    // 5. MAC Core RX AXI-Stream packing + 整帧丢弃保护 (MI-065-DP / P1-05)
    // MI-055 (CRT-106 P0-024): 修正打包顺序, 携带 tlast
    //=====================================================================
    logic [63:0]  mac_rx_axis_tdata;
    logic [7:0]   mac_rx_axis_tkeep;
    logic         mac_rx_axis_tvalid, mac_rx_axis_tlast;
    logic         mac_rx_axis_tready;   // MI-065-DP: MAC RX 背压

    // P1-05: MAC RX 数据面按 XGMII 线速运行 (PCS 弹性缓冲无 ready), 无法真正停顿,
    //   因此本层不做上游背压 —— mac_core/axis_tready 恒 1, vlan_tag/rx_engine 不会
    //   在"还有余量"时被停住而造成静默丢拍。唯一的丢弃点是本 CDC 写级:
    //     - 门限用 almost_full (提前 64 条目), 保证"整帧丢弃界标"一定有空间写入;
    //     - 帧内任一拍被丢 → 本帧余下拍全部丢弃, 帧尾后补一个界标
    //       (tuser=1, tlast=1, tkeep=0, tdata=0), 下游据此整帧丢弃。
    //   原实现把 almost_full 回接 axis_tready_i, 而丢弃判据只认 full: 门限生效到
    //   真正写满之间, rx_engine 仍按线速输出却被 vlan_tag 停住 → 拍被静默覆盖。
    assign mac_rx_axis_tready = 1'b1;

    logic rx_beat_drop;        // 本拍无法写入 FIFO (将满/本帧已残/本拍是界标)
    logic rx_frame_drop_r;     // 本帧已发生丢拍
    logic rx_abort_pending_r;  // 待补"整帧丢弃"界标
    logic rx_abort_beat_r;     // 本拍写入界标

    assign rx_beat_drop = mac_rx_axis_tvalid &&
                          (rx_fifo_almost_full || rx_frame_drop_r || rx_abort_beat_r);

    always_ff @(posedge xgmii_clk or negedge xgmii_rst_n) begin
        if (!xgmii_rst_n) begin
            rx_frame_drop_r    <= 1'b0;
            rx_abort_pending_r <= 1'b0;
            rx_abort_beat_r    <= 1'b0;
        end else begin
            rx_abort_beat_r <= 1'b0;

            if (rx_beat_drop) begin
                if (mac_rx_axis_tlast) begin
                    // 帧尾也被丢: 本帧结束, 排队补界标
                    rx_frame_drop_r    <= 1'b0;
                    rx_abort_pending_r <= 1'b1;
                end else begin
                    rx_frame_drop_r <= 1'b1;
                end
            end

            // 待 FIFO 有空位时写入界标 (背压期间不会无限增长)
            if (rx_abort_pending_r && !rx_fifo_full) begin
                rx_abort_pending_r <= 1'b0;
                rx_abort_beat_r    <= 1'b1;
            end
        end
    end

    // MI-055 / P1-05: {tuser, tlast, tkeep, tdata} → [73]=tuser, [72]=tlast,
    //   [71:64]=tkeep, [63:0]=tdata
    assign rx_fifo_wr_en   = rx_abort_beat_r | (mac_rx_axis_tvalid && !rx_beat_drop);
    assign rx_fifo_wr_data = rx_abort_beat_r
                             // 整帧丢弃界标: tuser=1, tlast=1, tkeep=0
                             ? {1'b1, 1'b1, 8'h00, 64'h0}
                             // 正常拍: tuser=0 (含 rx_engine 的 0 字节帧尾空拍)
                             : {1'b0, mac_rx_axis_tlast, mac_rx_axis_tkeep, mac_rx_axis_tdata};

    //=====================================================================
    // 5b. MI-067 / P1-05: RX 整帧丢弃计数 (FIFO 将满导致丢拍 → 整帧丢弃)
    //   每丢弃一帧计 1 次 (按帧首丢拍计, 不按拍计), 溢出置 rx_drop_ovf.
    //   丢弃门限与写法一致 (almost_full), 保证计数与界标一一对应。
    //   由 STATS_CTRL.CLEAR_ALL 清零, 经 MAC 统计库回读 (0x470 / 0x46C[11])
    //=====================================================================
    logic [31:0] rx_drop_cnt;
    logic        rx_drop_ovf;
    wire         rx_frame_drop_event = mac_rx_axis_tvalid && rx_fifo_almost_full && !rx_frame_drop_r;

    always_ff @(posedge xgmii_clk or negedge xgmii_rst_n) begin
        if (!xgmii_rst_n) begin
            rx_drop_cnt <= 32'h0;
            rx_drop_ovf <= 1'b0;
        end else if (stats_clr_all_xgmii) begin
            rx_drop_cnt <= 32'h0;
            rx_drop_ovf <= 1'b0;
        end else if (rx_frame_drop_event) begin
            if (rx_drop_cnt == 32'hFFFF_FFFF)
                rx_drop_ovf <= 1'b1;
            else
                rx_drop_cnt <= rx_drop_cnt + 32'd1;
        end
    end

    //=====================================================================
    // 5c. 0017: VLAN 事件计数 (xgmii_clk, 32 位饱和)
    //   计数源为 mac_core 的 VLAN 单拍事件脉冲; 清零与其它统计计数器一致
    //   (STATS_CTRL.CLEAR_ALL → stats_clr_all_xgmii); 经 MAC 统计快照握手
    //   搬到 s_axi 域后映射到 0x648/0x64C/0x650 (只读)
    //=====================================================================
    logic        vlan_ins_evt_xgmii, vlan_strip_evt_xgmii, vlan_short_evt_xgmii;
    logic [31:0] vlan_ins_cnt, vlan_strip_cnt, vlan_short_cnt;

    always_ff @(posedge xgmii_clk or negedge xgmii_rst_n) begin
        if (!xgmii_rst_n) begin
            vlan_ins_cnt   <= 32'h0;
            vlan_strip_cnt <= 32'h0;
            vlan_short_cnt <= 32'h0;
        end else if (stats_clr_all_xgmii) begin
            vlan_ins_cnt   <= 32'h0;
            vlan_strip_cnt <= 32'h0;
            vlan_short_cnt <= 32'h0;
        end else begin
            if (vlan_ins_evt_xgmii && (vlan_ins_cnt != 32'hFFFF_FFFF))
                vlan_ins_cnt <= vlan_ins_cnt + 32'd1;
            if (vlan_strip_evt_xgmii && (vlan_strip_cnt != 32'hFFFF_FFFF))
                vlan_strip_cnt <= vlan_strip_cnt + 32'd1;
            if (vlan_short_evt_xgmii && (vlan_short_cnt != 32'hFFFF_FFFF))
                vlan_short_cnt <= vlan_short_cnt + 32'd1;
        end
    end

    //=====================================================================
    // 6. MAC Core
    //=====================================================================
    // MI-056 (CRT-107 P0-020): 周期性统计快照脉冲 (原 stats_snapshot_i=1'b0 致统计恒 0)
    //   每 65536 xgmii_clk 周期 (~419us @156.25MHz) 产生一拍 snapshot,
    //   配合 mac_core 内部锁存, 使 TX/RX 统计寄存器周期刷新可读
    logic stats_snapshot_pulse;
    logic [15:0] stats_snap_cnt;
    always_ff @(posedge xgmii_clk or negedge xgmii_rst_n) begin
        if (!xgmii_rst_n) begin
            stats_snap_cnt    <= '0;
            stats_snapshot_pulse <= 1'b0;
        end else begin
            if (stats_snap_cnt == 16'hFFFF) begin
                stats_snap_cnt    <= '0;
                stats_snapshot_pulse <= 1'b1;
            end else begin
                stats_snap_cnt    <= stats_snap_cnt + 16'd1;
                stats_snapshot_pulse <= 1'b0;
            end
        end
    end

    logic [XGMII_DATA_W-1:0]  mac_xgmii_txd, mac_xgmii_rxd;
    logic [XGMII_CTRL_W-1:0]  mac_xgmii_txc, mac_xgmii_rxc;
    logic                     mac_xgmii_tx_valid, mac_xgmii_rx_valid;

    logic [31:0] mac_tx_frame_cnt, mac_rx_frame_cnt;
    logic [47:0] mac_tx_byte_cnt,  mac_rx_byte_cnt;
    logic [15:0] mac_rx_fcs_err_cnt, mac_rx_runt_cnt, mac_rx_jabber_cnt;
    logic [31:0] mac_rx_pause_cnt, mac_rx_good_cnt;
    logic rx_frame_err, rx_fcs_err;
    logic pause_active, tx_busy, rx_busy;
    logic [1:0] addr_type;

    // MI-059-B: 前置声明 (mac_core 使用, CSR+CDC 驱动)
    logic [47:0] mac_addr_xgmii;
    logic [63:0] hash_table_xgmii;
    // 0016: VLAN 配置 (CSR s_axi 域 → xgmii 域)
    logic [2:0]  vlan_ctrl_axi, vlan_ctrl_xgmii;
    logic [15:0] vlan_tci_axi,  vlan_tci_xgmii;
    logic        stats_rd_ack_axi;  // stats_cdc_bridge 读应答
    // 0017: MAC 统计快照库 (16×32bit) 前置声明 — CSR 读 MAC 区 0x648/0x64C/0x650 使用
    logic [15:0][31:0] mac_stats_pack;      // xgmii_clk 域
    logic [15:0][31:0] mac_stats_bank;      // s_axi_aclk 域 (握手后锁存)
    logic [15:0][31:0] mac_stats_bank_raw;

    // 周期快照或软件快照 (STATS_CTRL[0] / 0x5FC) 均触发 MAC 域统计锁存
    assign mac_stats_snapshot = stats_snapshot_pulse | stats_snap_xgmii;

    mac_core_10g #(
        .DATA_WIDTH    (XGMII_DATA_W),
        .MIN_FRAME_LEN (64),
        .IFG_MIN       (12),
        .PAD_MIN       (60)
    ) u_mac_core (
        .clk               (xgmii_clk),
        .rst_n             (xgmii_rst_n),
        .axis_tdata_i      (mac_tx_axis_tdata),
        .axis_tkeep_i      (mac_tx_axis_tkeep),
        .axis_tvalid_i     (mac_tx_axis_tvalid),
        .axis_tready_o     (mac_tx_axis_tready),
        .axis_tlast_i      (mac_tx_axis_tlast),
        .axis_tuser_i      (1'b0),
        .axis_tdata_o      (mac_rx_axis_tdata),
        .axis_tkeep_o      (mac_rx_axis_tkeep),
        .axis_tvalid_o     (mac_rx_axis_tvalid),
        .axis_tlast_o      (mac_rx_axis_tlast),
        .axis_tuser_o      (),
        .axis_tready_i     (mac_rx_axis_tready),   // P1-05: 恒 1 (丢弃点在本层 CDC 写级)
        .xgmii_txd_o       (mac_xgmii_txd),
        .xgmii_txc_o       (mac_xgmii_txc),
        .xgmii_tx_valid_o  (mac_xgmii_tx_valid),
        .xgmii_rxd_i       (mac_xgmii_rxd),
        .xgmii_rxc_i       (mac_xgmii_rxc),
        .xgmii_rx_valid_i  (mac_xgmii_rx_valid),
        .tx_enable_i       (mac_enable_xgmii[0]),   // MI-065-SEC: PCS_CTRL[0] (复位 0) & 失效保护
        .rx_enable_i       (mac_enable_xgmii[1]),   // MI-065-SEC: PCS_CTRL[16] (复位 0) & 失效保护
        .fcs_insert_i      (1'b1),             // MI-058-C3 / P1-020: 启用 FCS 插入 (IEEE 802.3)
        .fcs_strip_i       (1'b1),             // MI-058-C3 / P1-020: 启用 FCS 剥离 (IEEE 802.3)
        .pad_enable_i      (1'b1),
        .promiscuous_i     (1'b0),  // MI-060-B / CRT-202: 安全默认非混杂模式 (原硬编码 1 旁路 MAC 地址过滤, 违反 GJB 5435)
        .max_frame_len_i   (16'd1518),         // MI-058-C3 / P1-019: 标准帧长 1518 (非 jumbo 16384)
        .jumbo_enable_i    (1'b0),             // MI-058-C3 / P1-019: 禁用 jumbo, 启用 jabber 检测
        .ifg_delay_i       (8'd12),
        .vlan_insert_en_i  (vlan_ctrl_xgmii[0]),   // 0016: VLAN_CTRL[0] (复位 0)
        .vlan_strip_en_i   (vlan_ctrl_xgmii[1]),   // 0016: VLAN_CTRL[1]
        .vlan_passthru_en_i(vlan_ctrl_xgmii[2]),   // 0016: VLAN_CTRL[2]
        .vlan_tci_i        (vlan_tci_xgmii),       // 0016: VLAN_TCI[15:0]
        // MI-059-C3 / P2-017: 原硬连 0 致地址过滤不可配置, 现接 CSR (经 CDC 同步)
        .mac_addr_i        (mac_addr_xgmii),
        .hash_table_i      (hash_table_xgmii),
        .unicast_en_i      (1'b1),
        .multicast_en_i    (1'b1),
        .broadcast_en_i    (1'b1),
        .stats_snapshot_i  (mac_stats_snapshot),   // MI-056 (P0-020) + MI-067: 周期/软件快照
        .stats_clear_i     (stats_clr_all_xgmii),  // MI-067: STATS_CTRL.CLEAR_ALL (原恒 0)
        .tx_frame_cnt_o    (mac_tx_frame_cnt),
        .tx_byte_cnt_o     (mac_tx_byte_cnt),
        .tx_pause_cnt_o    (mac_tx_pause_cnt),
        .rx_frame_cnt_o    (mac_rx_frame_cnt),
        .rx_byte_cnt_o     (mac_rx_byte_cnt),
        .rx_runt_cnt_o     (mac_rx_runt_cnt),
        .rx_jabber_cnt_o   (mac_rx_jabber_cnt),
        .rx_fcs_err_cnt_o  (mac_rx_fcs_err_cnt),
        .rx_pause_cnt_o    (mac_rx_pause_cnt),
        .rx_good_cnt_o     (mac_rx_good_cnt),
        .stats_ovf_o       (mac_stats_ovf),        // MI-067: 溢出(饱和)标志
        // 0017: VLAN 事件脉冲 → 本地计数
        .vlan_ins_evt_o    (vlan_ins_evt_xgmii),
        .vlan_strip_evt_o  (vlan_strip_evt_xgmii),
        .vlan_short_evt_o  (vlan_short_evt_xgmii),
        .pause_active_o    (pause_active),
        .tx_busy_o         (tx_busy),
        .rx_busy_o         (rx_busy),
        .rx_frame_err_o    (rx_frame_err),
        .rx_fcs_err_o      (rx_fcs_err),
        .addr_type_o       (addr_type)
    );

    //=====================================================================
    // 7. PCS / PMA Wrapper
    //    (phy_adapt_10g excluded: 32b DDR ↔ 64b SDR width mismatch vs PCS 64b SDR)
    //=====================================================================
    logic block_lock, hi_ber, rx_lol;
    logic pcs_ready;
    // MI-056 (CRT-107 P0-019): PCS RX block 统计信号 (供 stats_collector)
    logic pcs_rx_block_valid, pcs_rx_block_invalid;
    // MI-065-DP: 弹性缓冲水位事件 (pcs_clk 域), 与 rx_lol 分开上报
    logic pcs_eb_overflow, pcs_eb_underflow;
    // 0012: TX gearbox 溢出事件/计数 (pcs_clk 域) → s_axi 域
    logic        pcs_tx_ovf_pcs, pcs_tx_ovf_axi;
    logic [15:0] pcs_tx_ovf_cnt_pcs, pcs_tx_ovf_cnt;

    // GTY / Reset intra-connect signals
    logic [31:0] gty_tx_data,  gty_rx_data;
    logic [3:0]  gty_tx_charisk, gty_rx_charisk;
    logic        tx_reset_done, rx_reset_done;
    logic        gty_pll_locked;
    logic [2:0]  pma_reset_fsm_state;  // MI-065-CR: 取 wrapper 内部 reset FSM 真实状态

    pcs_pma_wrapper #(
        .XGMII_DATA_WIDTH (64),
        .CTRL_WIDTH       (8),
        .PCS_BLOCK_WIDTH  (66),
        .GTY_DATA_WIDTH   (32),
        .GTY_CHARISK_WIDTH(4)
    ) u_pcs_pma (
        .pcs_clk           (pcs_clk_int),
        .xgmii_clk         (xgmii_clk),
        .gt_refclk         (gt_refclk_p),
        .rst_n             (pcs_rst_n_eff),          // MI-065-SEC: 安全锁定期间保持 PCS/PMA 复位
        .xgmii_rst_n       (xgmii_rst_n),           // MI-065-CR: 弹性缓冲读侧复位 (xgmii 域)
        .xgmii_txd_i       (mac_xgmii_txd),
        .xgmii_txc_i       (mac_xgmii_txc),
        .xgmii_tx_valid_i  (mac_xgmii_tx_valid),
        .xgmii_rxd_o       (mac_xgmii_rxd),
        .xgmii_rxc_o       (mac_xgmii_rxc),
        .xgmii_rx_valid_o  (mac_xgmii_rx_valid),
        .gty_tx_data_o     (gty_tx_data),
        .gty_tx_charisk_o  (gty_tx_charisk),
        .gty_rx_data_i     (gty_rx_data),
        .gty_rx_charisk_i  (gty_rx_charisk),
        .pll_locked_o      (gty_pll_locked),  // MI-060-C / CRT-209: PMA 输出驱动 (原 input 无驱动源)
        .tx_resetdone_o    (tx_reset_done),
        .rx_resetdone_o    (rx_reset_done),
        .txreset_o         (),
        .rxreset_o         (),
        .txuserrdy_o       (),
        .rxuserrdy_o       (),
        .block_lock_o      (block_lock),
        .hi_ber_o          (hi_ber),
        .rx_lol_o          (rx_lol),
        .eb_overflow_o     (pcs_eb_overflow),       // MI-065-DP: 弹性缓冲事件单独上报
        .eb_underflow_o    (pcs_eb_underflow),      // MI-065-DP
        .tx_overflow_o     (pcs_tx_ovf_pcs),        // 0012: gearbox TX 溢出脉冲
        .tx_ovf_cnt_o      (pcs_tx_ovf_cnt_pcs),    // 0012: 溢出计数
        .rx_block_valid_o  (pcs_rx_block_valid),    // MI-056 (P0-019)
        .rx_block_invalid_o(pcs_rx_block_invalid),  // MI-056 (P0-019)
        .pcs_ready_o       (pcs_ready),
        .fsm_state_o       (pma_reset_fsm_state),   // MI-065-CR: 真实 FSM 状态 (原取重复实例)
        // 0011: 环回与控制面来自 CSR (PCS_CTRL/PMA_CTRL), 复位值 0 → 默认正常模式
        .loopback_i            (pcs_ctrl_pcs[5:4]),
        .bypass_scrambler_i    (pcs_ctrl_pcs[1]),
        .bypass_descrambler_i  (pcs_ctrl_pcs[2]),
        .force_hi_ber_i        (pcs_ctrl_pcs[0]),
        .pcs_soft_reset_i      (pcs_sw_reset_pcs),
        .pma_soft_reset_i      (pma_soft_reset_pcs),
        .tx_disable_i          (pma_dis_pcs[0]),
        .rx_disable_i          (pma_dis_pcs[1]),

        // MI-052-E: GTY serial 端口连接
        .gty_txp_o         (gty_txp),
        .gty_txn_o         (gty_txn),
        .gty_rxp_i         (gty_rxp),
        .gty_rxn_i         (gty_rxn),
        .gt_refclk_p_i     (gt_refclk_p),
        .gt_refclk_n_i     (gt_refclk_n),
        // P1-02: 统一用户时钟 — TXUSRCLK2/RXUSRCLK2 同源 (TXOUTCLK→BUFG_GT)
        .txusrclk2_i       (pcs_clk_int),   // = BUFG_GT(TXOUTCLK), 322.265625 MHz
        .rxusrclk2_i       (gty_rxusrclk2), // = 同一 BUFG_GT 输出, RXBUF_EN=TRUE 吸收 ppm
`ifdef XSIM
        .txoutclk_o        (),              // 仿真无 GT, 时钟由 TB 提供
        .rxoutclk_o        ()
`else
        .txoutclk_o        (gty_txoutclk),  // GT TXOUTCLK → 顶层 BUFG_GT
        .rxoutclk_o        ()               // P1-02: RXOUTCLK 不参与时钟树 (RXBUF 模式)
`endif
    );

    //=====================================================================
    // 8. (MI-065-CR 删除) 原 pma_reset_controller 重复实例
    //   原顶层实例的 tx_userrdy_done/rx_userrdy_done 输入未驱动 (恒 0), 且与
    //   pcs_pma_wrapper 内部唯一的 reset FSM 并行运行, CSR 读到的状态来自该无效
    //   实例。现统一由 wrapper 内部 FSM 输出 fsm_state_o, 顶层只做 CDC 同步。
    //=====================================================================

    // MI-060-J C-B: 握手 CDC 同步 FSM 状态 (pcs_clk → s_axi_aclk)
    //   替换 cdc_sync_2ff(N=3) — 多比特并行 2FF 存在 bit-skew, Vivado 标记 Unsafe
    //   握手协议 (req/ack + 2FF) 保证多比特原子性, 数据路径转为 Unknown (非 Unsafe)
    logic [2:0] pma_reset_fsm_state_sync;
    logic [2:0] fsm_hs_dst_data;
    logic       fsm_hs_dst_valid;
    logic       fsm_hs_src_valid;
    logic       fsm_hs_src_ready_unused;
    logic [2:0] fsm_prev_state;

    // 变化检测: FSM 状态变化时产生 src_valid 脉冲触发握手传输
    always_ff @(posedge pcs_clk_int or negedge pcs_rst_n) begin
        if (!pcs_rst_n)
            fsm_prev_state <= 3'd0;
        else
            fsm_prev_state <= pma_reset_fsm_state;
    end
    assign fsm_hs_src_valid = (pma_reset_fsm_state != fsm_prev_state);

    cdc_handshake_sync #(.N(3)) u_hs_sync_reset_fsm (
        .src_clk    (pcs_clk_int),
        .src_rst_n  (pcs_rst_n),
        .src_data   (pma_reset_fsm_state),
        .src_valid  (fsm_hs_src_valid),
        .src_ready  (fsm_hs_src_ready_unused),
        .dst_clk    (s_axi_aclk),
        .dst_rst_n  (s_axi_rst_n),
        .dst_data   (fsm_hs_dst_data),
        .dst_valid  (fsm_hs_dst_valid)
    );

    // s_axi_aclk 域保持寄存器: dst_valid 脉冲时锁存数据
    //   握手保证 dst_valid 时 fsm_hs_dst_data 已稳定, 持续输出直到下次更新
    always_ff @(posedge s_axi_aclk or negedge s_axi_rst_n) begin
        if (!s_axi_rst_n)
            pma_reset_fsm_state_sync <= 3'd0;
        else if (fsm_hs_dst_valid)
            pma_reset_fsm_state_sync <= fsm_hs_dst_data;
    end

    //=====================================================================
    // 9. PMA Link Monitor
    //=====================================================================
    logic pma_link_up, pma_link_down_pulse;
    logic [31:0] pma_ber_err_cnt;
    logic [15:0] pma_lock_loss_cnt;

    // MI-058-C5 / P1-030: mac_xgmii_rx_valid (xgmii_clk) → pma_link_monitor (pcs_clk_int) CDC
    //   原设计直接跨域, 违反 GJB 7400 CDC
    //   修复: 2-FF 同步器 (rx_valid_i 在 pma_link_monitor 内未使用, 但 CDC 合规)
    logic mac_xgmii_rx_valid_pcs;
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_rx_valid_pcs (
        .clk_dst    (pcs_clk_int),
        .rst_n_dst  (pcs_rst_n),
        .signal_in  (mac_xgmii_rx_valid),
        .signal_out (mac_xgmii_rx_valid_pcs)
    );

    pma_link_monitor u_link_monitor (
        .clk              (pcs_clk_int),
        .rst_n            (pcs_rst_n),
        .pll_locked_i     (gty_pll_locked),
        .block_lock_i     (block_lock),
        .hi_ber_i         (hi_ber),
        .rx_valid_i       (mac_xgmii_rx_valid_pcs),  // MI-058-C5 / P1-030: CDC 同步
        .link_up_o        (pma_link_up),
        .link_down_pulse_o(pma_link_down_pulse),
        .ber_err_cnt_o    (pma_ber_err_cnt),
        .lock_loss_cnt_o  (pma_lock_loss_cnt)
    );

    // MI-058-C5 / P0-029: pma_link_up (pcs_clk_int) → s_axi_aclk CDC
    //   原设计直接跨域至 csr_reg_map / clk_gate_ctrl / link_up_o, 违反 GJB 7400 CDC
    //   修复: 2-FF 同步器 (电平信号, 单比特)
    logic pma_link_up_axi;
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_link_up_axi (
        .clk_dst    (s_axi_aclk),
        .rst_n_dst  (s_axi_rst_n),
        .signal_in  (pma_link_up),
        .signal_out (pma_link_up_axi)
    );

    // MI-065-DP: 弹性缓冲 overflow/underflow (pcs_clk_int) → s_axi_aclk 状态输出
    //   与 rx_lol 分离, 单独指示时钟补偿余量不足, 不再被当作 PCS 失锁
    logic pcs_eb_overflow_axi, pcs_eb_underflow_axi;
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_eb_ovf_axi (
        .clk_dst    (s_axi_aclk),
        .rst_n_dst  (s_axi_rst_n),
        .signal_in  (pcs_eb_overflow),
        .signal_out (pcs_eb_overflow_axi)
    );
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_eb_unf_axi (
        .clk_dst    (s_axi_aclk),
        .rst_n_dst  (s_axi_rst_n),
        .signal_in  (pcs_eb_underflow),
        .signal_out (pcs_eb_underflow_axi)
    );
    assign pcs_eb_overflow_o  = pcs_eb_overflow_axi;
    assign pcs_eb_underflow_o = pcs_eb_underflow_axi;

    // 0012: TX gearbox 溢出 (pcs_clk 单拍) → s_axi_aclk; 计数为慢变多比特, 3-FF 同步
    cdc_pulse_sync u_pulse_tx_ovf_axi (
        .src_clk   (pcs_clk_int),
        .src_rst_n (pcs_rst_n),
        .pulse_in  (pcs_tx_ovf_pcs),
        .dst_clk   (s_axi_aclk),
        .dst_rst_n (s_axi_rst_n),
        .pulse_out (pcs_tx_ovf_axi)
    );
    cdc_sync_2ff #(.N(16), .SYNC_STAGES(3)) u_sync_tx_ovf_cnt (
        .clk_dst    (s_axi_aclk),
        .rst_n_dst  (s_axi_rst_n),
        .signal_in  (pcs_tx_ovf_cnt_pcs),
        .signal_out (pcs_tx_ovf_cnt)
    );
    assign pcs_tx_ovf_o     = pcs_tx_ovf_axi;
    assign pcs_tx_ovf_cnt_o = pcs_tx_ovf_cnt;

    // MI-058-C5: pma_link_down_pulse (pcs_clk, 单周期) → s_axi_aclk CDC
    //   单周期脉冲跨域必须使用脉冲同步器 (toggle-based), 不能用 2-FF 直采
    //   供 intr_ctrl.intr_sources[3] (s_axi_aclk 域)
    logic pma_link_down_pulse_axi;
    cdc_pulse_sync u_pulse_link_down_axi (
        .src_clk    (pcs_clk_int),
        .src_rst_n  (pcs_rst_n),
        .pulse_in   (pma_link_down_pulse),
        .dst_clk    (s_axi_aclk),
        .dst_rst_n  (s_axi_rst_n),
        .pulse_out  (pma_link_down_pulse_axi)
    );

    // MI-058-C5 / P0-029 扩展: PCS/PMA 状态信号 (pcs_clk_int) → s_axi_aclk CDC
    //   原设计 block_lock/hi_ber/pcs_ready/pll_locked/tx_resetdone/rx_resetdone/rx_lol
    //   直接跨域至 csr_reg_map + intr_ctrl (s_axi_aclk), 违反 GJB 7400 CDC
    //   修复: 2-FF 同步器 (均为单比特电平信号)
    logic block_lock_axi, hi_ber_axi, pcs_ready_axi;
    logic pll_locked_axi, tx_resetdone_axi, rx_resetdone_axi, rx_lol_axi;

    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_block_lock_axi (.clk_dst(s_axi_aclk), .rst_n_dst(s_axi_rst_n), .signal_in(block_lock),     .signal_out(block_lock_axi));
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_hi_ber_axi     (.clk_dst(s_axi_aclk), .rst_n_dst(s_axi_rst_n), .signal_in(hi_ber),         .signal_out(hi_ber_axi));
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_pcs_ready_axi  (.clk_dst(s_axi_aclk), .rst_n_dst(s_axi_rst_n), .signal_in(pcs_ready),      .signal_out(pcs_ready_axi));
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_pll_locked_axi (.clk_dst(s_axi_aclk), .rst_n_dst(s_axi_rst_n), .signal_in(gty_pll_locked), .signal_out(pll_locked_axi));
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_tx_rstdone_axi (.clk_dst(s_axi_aclk), .rst_n_dst(s_axi_rst_n), .signal_in(tx_reset_done),  .signal_out(tx_resetdone_axi));
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_rx_rstdone_axi (.clk_dst(s_axi_aclk), .rst_n_dst(s_axi_rst_n), .signal_in(rx_reset_done),  .signal_out(rx_resetdone_axi));
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_rx_lol_axi     (.clk_dst(s_axi_aclk), .rst_n_dst(s_axi_rst_n), .signal_in(rx_lol),         .signal_out(rx_lol_axi));

    //=====================================================================
    // 12. AXI4-Lite Interface
    //=====================================================================
    logic [11:0] csr_bus_addr;
    logic        csr_bus_wr_en, csr_bus_rd_en;
    logic [31:0] csr_bus_wr_data, csr_bus_rd_data;
    logic [3:0]  csr_bus_wr_strb;

    // MI-048-B: 安全访问控制信号
    logic        sec_unlock_wr;
    logic [31:0] sec_unlock_data;
    logic        sec_access_denied;
    logic [31:0] sec_status;
    // MI-068-SEC (P1-06): 显式 re-lock 与解锁窗口续期
    logic        sec_relock;
    logic        sec_mgmt_wr;

    logic        mdio_wr_denied;

    // MI-058-C5 / P1-031: stats CSR 读需经 CDC 桥, 非立即返回
    //   is_stats_read: 当前读访问落在 STATS 区 (0x400-0x5FF)
    //   reg_rd_ack: 非.stats 立即应答; stats 等待桥 ack (多周期 CDC 延迟)
    // MI-058-E 修复: 移除 csr_bus_rd_en 依赖, 仅用地址判定 STATS 区
    //   原逻辑 csr_bus_rd_en → is_stats_read → reg_rd_ack_combined → reg_rd_ack → reg_rd_en 形成组合环路 (LUTLP-1)
    //   修复后 is_stats_read 仅依赖 csr_bus_addr, 断开环路
    //   rd_state==READ 已保证读事务进行中, 无需 csr_bus_rd_en 额外限定
    wire is_stats_read = (csr_bus_addr[11:8] >= 4'h4) && (csr_bus_addr[11:8] <= 4'h5);
    wire reg_rd_ack_combined = !is_stats_read || stats_rd_ack_axi;

    axi_lite_if u_axi_lite_if (
        .clk                (s_axi_aclk),
        .rst_n              (s_axi_rst_n),
        .s_axi_awaddr       (s_axi_awaddr),
        .s_axi_awvalid      (s_axi_awvalid),
        .s_axi_awready      (s_axi_awready),
        .s_axi_wdata        (s_axi_wdata),
        .s_axi_wstrb        (s_axi_wstrb),
        .s_axi_wvalid       (s_axi_wvalid),
        .s_axi_wready       (s_axi_wready),
        .s_axi_bresp        (s_axi_bresp),
        .s_axi_bvalid       (s_axi_bvalid),
        .s_axi_bready       (s_axi_bready),
        .s_axi_araddr       (s_axi_araddr),
        .s_axi_arvalid      (s_axi_arvalid),
        .s_axi_arready      (s_axi_arready),
        .s_axi_rdata        (s_axi_rdata),
        .s_axi_rresp        (s_axi_rresp),
        .s_axi_rvalid       (s_axi_rvalid),
        .s_axi_rready       (s_axi_rready),
        .reg_addr           (csr_bus_addr),
        .reg_wr_en          (csr_bus_wr_en),
        .reg_rd_en          (csr_bus_rd_en),
        .reg_wr_data        (csr_bus_wr_data),
        .reg_wr_strb        (csr_bus_wr_strb),
        .reg_rd_data        (csr_bus_rd_data),
        .reg_rd_ack         (reg_rd_ack_combined),  // MI-058-C5: stats 读经 CDC 桥
        .reg_wr_ack         (1'b1),
        // MI-048-B: 安全访问控制
        .boot_locked_i      (boot_locked_o),
        .sec_unlock_wr_o    (sec_unlock_wr),
        .sec_unlock_data_o  (sec_unlock_data),
        .sec_access_denied_o(sec_access_denied),
        // MI-068-SEC (P1-06): 显式 re-lock (0xFF4) / 解锁窗口续期
        .sec_relock_o       (sec_relock),
        .sec_mgmt_wr_o      (sec_mgmt_wr)
    );

    //=====================================================================
    // 13. CSR Register Map (中央集线器)
    //=====================================================================
    logic        csr_stats_rd_en;
    logic        csr_stats_wr_en;       // MI-067: 统计区写选通 (0x400-0x5FF)
    logic [31:0] csr_stats_addr;
    logic [31:0] csr_stats_rd_data;
    logic [31:0] stats_bridge_rd_data;  // MI-067: 桥读数据 (PCS 域计数), 与 MAC 统计库多路选择
    logic        csr_stats_ctrl_wr;     // MI-067: STATS_CTRL (0x660) 写选通
    logic [2:0]  csr_stats_ctrl_bits;   // MI-067: bit0 snapshot / bit1 clear_all / bit2 clear_ovf
    logic        csr_intr_wr_en, csr_intr_rd_en;
    logic [31:0] csr_intr_addr, csr_intr_wr_data, csr_intr_rd_data;
    logic        csr_mdio_start;
    logic [1:0]  csr_mdio_op;
    logic [4:0]  csr_mdio_phy_addr, csr_mdio_devad;
    logic [15:0] csr_mdio_reg_addr, csr_mdio_wr_data;
    logic        mdio_busy, mdio_done;
    logic        mdio_err;
    logic [15:0] mdio_rd_data;

    // MI-059-C3 / P2-017: MAC 地址过滤配置 (CSR 输出, s_axi_aclk 域)
    logic [47:0] csr_mac_addr;       // 由 CSR MAC 区域寄存器聚合
    logic [63:0] csr_hash_table;     // 由 CSR MAC 区域寄存器聚合
    // CDC 同步后 (xgmii_clk 域), 供 mac_core_10g 使用
    //   准静态配置寄存器, 多比特 2-FF 同步可接受 (GJB 7400: 配置变更频率远低于时钟周期)
    // MI-059-B: mac_addr_xgmii / hash_table_xgmii 已前置声明 (line 306-307)

    csr_reg_map u_csr_reg_map (
        .clk                (s_axi_aclk),
        .rst_n              (s_axi_rst_n),
        .bus_wr_en          (csr_bus_wr_en),
        .bus_rd_en          (csr_bus_rd_en),
        .bus_addr           (csr_bus_addr),
        .bus_wr_data        (csr_bus_wr_data),
        .bus_rd_data        (csr_bus_rd_data),
        .block_lock_i       (block_lock_axi),     // MI-058-C5: CDC 同步
        .hi_ber_i           (hi_ber_axi),         // MI-058-C5: CDC 同步
        .pcs_ready_i        (pcs_ready_axi),      // MI-058-C5: CDC 同步
        .pll_locked_i       (pll_locked_axi),     // MI-058-C5: CDC 同步
        .tx_resetdone_i     (tx_resetdone_axi),   // MI-058-C5: CDC 同步
        .rx_resetdone_i     (rx_resetdone_axi),   // MI-058-C5: CDC 同步
        .link_up_i          (pma_link_up_axi),  // MI-058-C5 / P0-029: CDC 同步
        .reset_fsm_state_i  (pma_reset_fsm_state_sync),  // MI-058-C4 / P1-033
        // MI-065-SEC: 导出 PCS_CTRL (bit0=tx_enable, bit1=rx_enable, 复位 0)
        .pcs_ctrl_o         (pcs_ctrl_sw),
        // 0011: PMA_CTRL + 自清脉冲导出 (接通 PCS/PMA 控制面)
        .pma_ctrl_o         (pma_ctrl_sw),
        .pcs_sw_reset_o     (pcs_sw_reset_axi),
        .pma_soft_reset_o   (pma_soft_reset_axi),
        .stats_csr_rd_en_o  (csr_stats_rd_en),
        .stats_csr_addr_o   (csr_stats_addr),
        .stats_csr_rd_data_i(csr_stats_rd_data),
        // MI-067: 真实统计写使能 + STATS_CTRL (原 stats_csr_wr_en_o 悬空)
        .stats_csr_wr_en_o  (csr_stats_wr_en),
        .stats_ctrl_wr_o    (csr_stats_ctrl_wr),
        .stats_ctrl_o       (csr_stats_ctrl_bits),
        .intr_csr_wr_en_o   (csr_intr_wr_en),
        .intr_csr_rd_en_o   (csr_intr_rd_en),
        .intr_csr_addr_o    (csr_intr_addr),
        .intr_csr_wr_data_o (csr_intr_wr_data),
        .intr_csr_rd_data_i (csr_intr_rd_data),
        .mdio_start_o       (csr_mdio_start),
        .mdio_op_o          (csr_mdio_op),
        .mdio_phy_addr_o    (csr_mdio_phy_addr),
        .mdio_devad_o       (csr_mdio_devad),
        .mdio_reg_addr_o    (csr_mdio_reg_addr),
        .mdio_wr_data_o     (csr_mdio_wr_data),
        .mdio_busy_i        (mdio_busy),
        .mdio_done_i        (mdio_done),
        .mdio_err_i         (mdio_err),
        .mdio_rd_data_i     (mdio_rd_data),
        // MI-059-C3 / P2-017: MAC 地址过滤配置输出
        .mac_addr_o         (csr_mac_addr),
        .hash_table_o       (csr_hash_table),
        // 0016: VLAN 配置寄存器 (0x640/0x644)
        .vlan_ctrl_o        (vlan_ctrl_axi),
        .vlan_tci_o         (vlan_tci_axi),
        // 0017: VLAN 事件计数 (只读 0x648/0x64C/0x650), 来自 MAC 统计快照库
        .vlan_ins_cnt_i     (mac_stats_bank[13]),
        .vlan_strip_cnt_i   (mac_stats_bank[14]),
        .vlan_short_cnt_i   (mac_stats_bank[15]),
        // MI-064: 安全状态可观测寄存器 (只读 0x610/0x614)
        .sec_status_i       (sec_status),
        .sec_access_denied_i(sec_access_denied),
        .mdio_wr_denied_i   (mdio_wr_denied)
    );

    // MI-059-C3 / P2-017: MAC 地址/哈希表 CSR(s_axi_aclk) → MAC(xgmii_clk) CDC 同步
    //   准静态配置寄存器, 使用 cdc_sync_2ff (3-FF) 多比特同步
    //   ASYNC_REG 已在 cdc_sync_2ff RTL 内标注, XDC 备份约束见 cdc_timing.xdc 3n
    cdc_sync_2ff #(.N(48), .SYNC_STAGES(3)) u_sync_mac_addr_xgmii (
        .clk_dst    (xgmii_clk),
        .rst_n_dst  (xgmii_rst_n),
        .signal_in  (csr_mac_addr),
        .signal_out (mac_addr_xgmii)
    );
    cdc_sync_2ff #(.N(64), .SYNC_STAGES(3)) u_sync_hash_table_xgmii (
        .clk_dst    (xgmii_clk),
        .rst_n_dst  (xgmii_rst_n),
        .signal_in  (csr_hash_table),
        .signal_out (hash_table_xgmii)
    );
    // 0016: VLAN 配置准静态寄存器 → xgmii 域 (3-FF 多比特同步)
    cdc_sync_2ff #(.N(3), .SYNC_STAGES(3)) u_sync_vlan_ctrl_xgmii (
        .clk_dst    (xgmii_clk),
        .rst_n_dst  (xgmii_rst_n),
        .signal_in  (vlan_ctrl_axi),
        .signal_out (vlan_ctrl_xgmii)
    );
    cdc_sync_2ff #(.N(16), .SYNC_STAGES(3)) u_sync_vlan_tci_xgmii (
        .clk_dst    (xgmii_clk),
        .rst_n_dst  (xgmii_rst_n),
        .signal_in  (vlan_tci_axi),
        .signal_out (vlan_tci_xgmii)
    );

    //=====================================================================
    // 14. MDIO Master (Clause 45) + tri-state buffer
    //=====================================================================
    logic mdio_oe, mdio_out, mdio_in;

    // MI-048-C: MDIO 写保护 (boot_locked 时禁止 MDIO 写操作)

    mdio_master_45 u_mdio (
        .clk              (s_axi_aclk),
        .rst_n            (s_axi_rst_n),
        .cmd_valid        (csr_mdio_start),
        .op               (csr_mdio_op),
        .phy_addr         (csr_mdio_phy_addr),
        .devad            (csr_mdio_devad),
        .reg_addr         (csr_mdio_reg_addr),
        .wr_data          (csr_mdio_wr_data),
        .clause45_en      (1'b1),
        // MI-048-C: 写保护
        .wr_protect_en_i  (boot_locked_o),   // 启动锁定时禁止 MDIO 写
        .wr_denied_o      (mdio_wr_denied),
        .busy             (mdio_busy),
        .done             (mdio_done),
        .rd_data          (mdio_rd_data),
        .err              (mdio_err),
        .mdc              (mdc),
        .mdio_oe          (mdio_oe),
        .mdio_out         (mdio_out),
        .mdio_in          (mdio_in)
    );

    // MI-060-C / CRT-209: 显式 IOBUF 替代 assign 三态 (修复 RPBF-3/HPDR-1)
    //   原 assign mdio = mdio_oe ? mdio_out : 1'bz 综合器推断不完整 (DRC RPBF-3 + HPDR-1)
    IOBUF u_mdio_iobuf (
        .O  (mdio_in),   // 输入读回
        .IO (mdio),      // 双向 pad
        .I  (mdio_out),  // 输出驱动
        .T  (~mdio_oe)   // T=0 输出使能, T=1 高阻输入
    );

    //=====================================================================
    // 15. Interrupt Controller (via CSR sub-bus)
    //=====================================================================
    // MI-060-B / CRT-202: failsafe_combined (s_axi_aclk 域) 接入中断控制器
    //   (声明在第 1b 节, 此处只做使用)

    logic [7:0] intr_sources;

    //=====================================================================
    // 15a. MI-065-CR: FIFO 状态进 intr_ctrl 前补 3-FF 同步 (xgmii_clk → s_axi_aclk)
    //   原 tx_fifo_empty / rx_fifo_full 直接跨域接入中断矩阵, 违反 GJB 7400 CDC；
    //   tx_fifo_empty 在空载时恒高, 作为中断源会造成中断风暴, 故改为
    //   "TX FIFO 空 且 MAC 正在发送" (真实断流/underrun 风险) 才告警。
    //=====================================================================
    logic tx_fifo_empty_axi, rx_fifo_full_axi, tx_busy_axi;
    logic tx_fifo_starve_axi;

    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_txfifo_empty_axi (
        .clk_dst    (s_axi_aclk),
        .rst_n_dst  (s_axi_rst_n),
        .signal_in  (tx_fifo_empty),
        .signal_out (tx_fifo_empty_axi)
    );
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_rxfifo_full_axi (
        .clk_dst    (s_axi_aclk),
        .rst_n_dst  (s_axi_rst_n),
        .signal_in  (rx_fifo_full),
        .signal_out (rx_fifo_full_axi)
    );
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_txbusy_axi (
        .clk_dst    (s_axi_aclk),
        .rst_n_dst  (s_axi_rst_n),
        .signal_in  (tx_busy),
        .signal_out (tx_busy_axi)
    );
    assign tx_fifo_starve_axi = tx_fifo_empty_axi & tx_busy_axi;

    assign intr_sources = {
        pcs_tx_ovf_axi,           // [7] 0012: TX gearbox 溢出 (块被丢弃)
        failsafe_combined,        // [6] MI-060-B / CRT-202: 综合故障 (WDT/热关断/时钟丢失/安全故障)
        rx_fifo_full_axi,         // [5] RX FIFO full (MI-065-CR: 3-FF 同步)
        tx_fifo_starve_axi,       // [4] TX 断流 (FIFO 空 且 发送中; 原 tx_fifo_empty 空载恒高)
        pma_link_down_pulse_axi,  // [3] link down (MI-058-C5: CDC 同步)
        hi_ber_axi,               // [2] high BER (MI-058-C5: CDC 同步)
        rx_lol_axi,               // [1] RX loss-of-lock (MI-058-C5: CDC 同步)
        !pcs_ready_axi            // [0] PCS not ready (MI-058-C5: CDC 同步)
    };

    intr_ctrl #(
        .NUM_SOURCES (8)
    ) u_intr_ctrl (
        .clk         (s_axi_aclk),
        .rst_n       (s_axi_rst_n),
        .intr_src_i  (intr_sources),
        .csr_wr_en   (csr_intr_wr_en),
        .csr_rd_en   (csr_intr_rd_en),
        .csr_addr    (csr_intr_addr),
        .csr_wr_data (csr_intr_wr_data),
        .csr_rd_data (csr_intr_rd_data),
        .intr_out    (mac_irq_o)
    );

    //=====================================================================
    // 16. Statistics Collector (MI-058-C5: 移至 pcs_clk 域 + CDC 桥)
    //    MI-058-C5 / P1-031: 原设计 stats_collector 在 xgmii_clk, 与 csr_reg_map
    //      (s_axi_aclk) 读接口无 CDC; 且事件输入 (pcs_clk_int) 跨域至 xgmii_clk.
    //      修复: 移至 pcs_clk (事件源域, 无需事件 CDC), CSR 读接口经 stats_cdc_bridge.
    //=====================================================================
    logic        stats_capture;       // pcs_clk: 桥 → stats_collector 捕获脉冲
    logic [31:0] stats_addr_pcs;      // pcs_clk: 桥 → stats_collector 地址
    logic [31:0] stats_rd_data_pcs;   // pcs_clk: stats_collector → 桥 数据
    logic        stats_rd_valid_pcs;  // pcs_clk: stats_collector → 桥 有效

    stats_collector u_stats_collector (
        .clk               (pcs_clk_int),               // MI-058-C5: xgmii_clk → pcs_clk (事件源域)
        .rst_n             (pcs_rst_n),
        .rx_block_valid    (pcs_rx_block_valid),    // pcs_clk 原生 (无 CDC)
        .rx_block_invalid  (pcs_rx_block_invalid),  // pcs_clk 原生 (无 CDC)
        .hi_ber_event      (hi_ber),                // pcs_clk 原生 (无 CDC)
        .lock_loss_event   (rx_lol),                // pcs_clk 原生 (无 CDC)
        .reset_event       (pma_link_down_pulse),   // pcs_clk 原生 (无 CDC)
        .link_up           (pma_link_up),           // pcs_clk 原生 (无 CDC)
        .rx_block_bytes    (6'd8),
        // MI-067: csr_wr_en 不再接 1'b0, 改由已跨域同步的统计写命令脉冲驱动;
        //   清零语义按粒度由 clr_all_i / clr_ovf_i 承担 (本端口为兼容保留)
        .csr_wr_en         (stats_clr_all_pcs | stats_clr_ovf_pcs),
        .csr_wr_data       (32'h0),
        .csr_rd_en         (stats_capture),         // MI-058-C5: 经 CDC 桥驱动
        .csr_addr          (stats_addr_pcs),        // MI-058-C5: 经 CDC 桥同步
        .csr_rd_data       (stats_rd_data_pcs),     // MI-058-C5: 经 CDC 桥返回
        .csr_rd_valid_o    (stats_rd_valid_pcs),    // MI-058-C5: 新增, 供桥握手
        // MI-067: 统计清零命令 (pcs_clk 域单周期脉冲)
        .clr_all_i         (stats_clr_all_pcs),
        .clr_ovf_i         (stats_clr_ovf_pcs)
    );

    // MI-058-C5 / P1-031: stats CSR 读接口 CDC 握手桥 (s_axi_aclk ↔ pcs_clk)
    stats_cdc_bridge u_stats_cdc_bridge (
        .s_axi_aclk         (s_axi_aclk),
        .s_axi_rst_n        (s_axi_rst_n),
        .rd_req_i           (csr_stats_rd_en),      // csr_reg_map stats 读选通 (s_axi_aclk)
        .rd_addr_i          (csr_stats_addr),       // csr_reg_map stats 地址 (s_axi_aclk)
        .rd_data_o          (stats_bridge_rd_data), // 返回 csr_reg_map (s_axi_aclk) — 经 MI-067 回读多路选择
        .rd_ack_o           (stats_rd_ack_axi),     // 读完成 (s_axi_aclk)
        .pcs_clk            (pcs_clk_int),
        .pcs_rst_n          (pcs_rst_n),
        .stats_capture_o    (stats_capture),
        .stats_addr_o       (stats_addr_pcs),
        .stats_rd_data_i    (stats_rd_data_pcs),
        .stats_rd_valid_i   (stats_rd_valid_pcs)
    );

    //=====================================================================
    // 16b. MI-067: 统计清零/快照控制 + MAC 统计回读库
    //   (1) STATS_CTRL (0x660) / STATS_SNAPSHOT (0x5FC) 在 s_axi_clk 域译码,
    //       转成单比特请求后经 cdc_pulse_sync 送到 xgmii_clk / pcs_clk,
    //       不引入任何多比特跨域 (GJB 7400)。
    //   (2) MAC 计数 (帧/字节/FCS 错/runt/jabber/丢弃) 在 xgmii_clk 域, 快照后
    //       打包成 13×32-bit, 经 cdc_handshake_sync 一次性搬到 s_axi_clk,
    //       保证 64-bit 计数器不会读到半更新值。
    //   (3) 回读地址 0x440-0x470 (见 CSR_Register_Map §2.5)。
    //=====================================================================
    // ---- (1) 请求译码 (s_axi_aclk 域) ----
    wire stats_snap_req_axi = (csr_stats_ctrl_wr && csr_stats_ctrl_bits[0])
                            | (csr_stats_wr_en && (csr_stats_addr[11:0] == 12'h5FC));
    wire stats_clr_all_req_axi = csr_stats_ctrl_wr && csr_stats_ctrl_bits[1];
    wire stats_clr_ovf_req_axi = csr_stats_ctrl_wr && csr_stats_ctrl_bits[2];

    cdc_pulse_sync u_sync_stats_snap_xgmii (
        .src_clk   (s_axi_aclk), .src_rst_n (s_axi_rst_n),
        .pulse_in  (stats_snap_req_axi),
        .dst_clk   (xgmii_clk),  .dst_rst_n (xgmii_rst_n),
        .pulse_out (stats_snap_xgmii)
    );
    cdc_pulse_sync u_sync_stats_clr_all_xgmii (
        .src_clk   (s_axi_aclk), .src_rst_n (s_axi_rst_n),
        .pulse_in  (stats_clr_all_req_axi),
        .dst_clk   (xgmii_clk),  .dst_rst_n (xgmii_rst_n),
        .pulse_out (stats_clr_all_xgmii)
    );
    cdc_pulse_sync u_sync_stats_clr_all_pcs (
        .src_clk   (s_axi_aclk), .src_rst_n (s_axi_rst_n),
        .pulse_in  (stats_clr_all_req_axi),
        .dst_clk   (pcs_clk_int), .dst_rst_n (pcs_rst_n),
        .pulse_out (stats_clr_all_pcs)
    );
    cdc_pulse_sync u_sync_stats_clr_ovf_pcs (
        .src_clk   (s_axi_aclk), .src_rst_n (s_axi_rst_n),
        .pulse_in  (stats_clr_ovf_req_axi),
        .dst_clk   (pcs_clk_int), .dst_rst_n (pcs_rst_n),
        .pulse_out (stats_clr_ovf_pcs)
    );

    // ---- (2) MAC 统计打包 + 快照握手搬移 (xgmii_clk → s_axi_aclk) ----
    //   0x440 tx_frame / 0x444 tx_byte_lo / 0x448 tx_byte_hi / 0x44C tx_pause
    //   0x450 rx_frame / 0x454 rx_byte_lo / 0x458 rx_byte_hi / 0x45C runt|jabber
    //   0x460 fcs_err / 0x464 rx_pause / 0x468 rx_good
    //   0x46C 溢出标志 {drop_ovf, stats_ovf[10:0]} / 0x470 rx_drop_cnt
    //   0017: 打包 13→16 字 (416→512bit), 末尾 3 字为 VLAN 事件计数,
    //         不在 STATS 区回读, 而是映射到 MAC 区 0x648/0x64C/0x650
    // 注: mac_stats_pack / mac_stats_bank / mac_stats_bank_raw 已在 §6 前
    //     前置声明 (CSR 例化需引用 bank), 此处不再重复声明
    logic              mac_stats_bank_valid;
    logic [31:0]       mac_stats_rd_word;   // 选中字 (s_axi_aclk 域)

    always_comb begin
        mac_stats_pack[0]  = mac_tx_frame_cnt;
        mac_stats_pack[1]  = mac_tx_byte_cnt[31:0];
        mac_stats_pack[2]  = {16'h0, mac_tx_byte_cnt[47:32]};
        mac_stats_pack[3]  = mac_tx_pause_cnt;
        mac_stats_pack[4]  = mac_rx_frame_cnt;
        mac_stats_pack[5]  = mac_rx_byte_cnt[31:0];
        mac_stats_pack[6]  = {16'h0, mac_rx_byte_cnt[47:32]};
        mac_stats_pack[7]  = {mac_rx_jabber_cnt, mac_rx_runt_cnt};
        mac_stats_pack[8]  = {16'h0, mac_rx_fcs_err_cnt};
        mac_stats_pack[9]  = mac_rx_pause_cnt;
        mac_stats_pack[10] = mac_rx_good_cnt;
        mac_stats_pack[11] = {20'h0, rx_drop_ovf, mac_stats_ovf};
        mac_stats_pack[12] = rx_drop_cnt;
        // 0017: VLAN 事件计数 (0x648/0x64C/0x650, MAC 区只读)
        mac_stats_pack[13] = vlan_ins_cnt;
        mac_stats_pack[14] = vlan_strip_cnt;
        mac_stats_pack[15] = vlan_short_cnt;
    end

    // 快照后一拍启动握手 (此时 stats_block 影子寄存器已锁存新值)
    logic mac_stats_snap_d1;
    always_ff @(posedge xgmii_clk or negedge xgmii_rst_n) begin
        if (!xgmii_rst_n)
            mac_stats_snap_d1 <= 1'b0;
        else
            mac_stats_snap_d1 <= mac_stats_snapshot;
    end

    cdc_handshake_sync #(.N(512)) u_sync_mac_stats (
        .src_clk   (xgmii_clk),
        .src_rst_n (xgmii_rst_n),
        .src_data  (mac_stats_pack),
        .src_valid (mac_stats_snap_d1),
        .src_ready (),
        .dst_clk   (s_axi_aclk),
        .dst_rst_n (s_axi_rst_n),
        .dst_data  (mac_stats_bank_raw),
        .dst_valid (mac_stats_bank_valid)
    );

    always_ff @(posedge s_axi_aclk or negedge s_axi_rst_n) begin
        if (!s_axi_rst_n)
            mac_stats_bank <= '0;
        else if (mac_stats_bank_valid)
            mac_stats_bank <= mac_stats_bank_raw;
    end

    // ---- (3) 回读多路选择 (0x440-0x470 → s_axi 域统计库) ----
    wire mac_stats_sel = (csr_stats_addr[11:8] == 4'h4)
                      && (csr_stats_addr[7:6] == 2'b01)
                      && (csr_stats_addr[5:2]  <= 6'd12)
                      && (csr_stats_addr[1:0] == 2'b00);

    always_comb begin
        mac_stats_rd_word = 32'h0;
        if (csr_stats_addr[5:2] <= 6'd12)
            mac_stats_rd_word = mac_stats_bank[csr_stats_addr[5:2]];
    end

    assign csr_stats_rd_data = mac_stats_sel ? mac_stats_rd_word : stats_bridge_rd_data;

    //=====================================================================
    // 17. Watchdog Heartbeat Monitor
    //=====================================================================
    logic wdt_reset_req;   // MI-065-SEC: 看门狗复位请求 (xgmii_clk 域)
    wdt_hb_monitor #(
        .DEFAULT_TIMEOUT  (125000000),
        .DEFAULT_HB_THRESH(100)
    ) u_wdt_hb (
        .clk          (xgmii_clk),
        .rst_n        (xgmii_rst_n),
        .heartbeat_i  (heartbeat_sync),  // MI-065-SEC: 3-FF 同步后的板级心跳
        .timeout_i    (32'd125000000),
        .hb_thresh_i  (32'd1000000),
        .ctrl_i       (2'b11),           // S-002.1/2.3: 复位使能 & 心跳监测默认开
        .wdt_timeout_o(wdt_timeout_o),
        .wdt_reset_o  (wdt_reset_req),   // MI-065-SEC: 看门狗复位请求 (门控数据面)
        .hb_warning_o (hb_warning_o),
        .hb_count_o   ()
    );

    // MI-060-B / CRT-202: wdt_timeout_o (xgmii_clk 域) CDC 同步至 s_axi_aclk 域
    //   供 intr_ctrl 中断源 + failsafe_combined 使用 (原 failsafe_combined 死逻辑)
    logic wdt_timeout_axi;
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_wdt_timeout_axi (
        .clk_dst    (s_axi_aclk),
        .rst_n_dst  (s_axi_rst_n),
        .signal_in  (wdt_timeout_o),
        .signal_out (wdt_timeout_axi)
    );

    // MI-065-SEC: wdt_reset_req (xgmii_clk 域) → s_axi_aclk 域
    logic wdt_reset_axi;
    cdc_sync_2ff #(.N(1), .SYNC_STAGES(3)) u_sync_wdt_reset_axi (
        .clk_dst    (s_axi_aclk),
        .rst_n_dst  (s_axi_rst_n),
        .signal_in  (wdt_reset_req),
        .signal_out (wdt_reset_axi)
    );

    // MI-060-B / CRT-202: failsafe_combined 赋值 (wdt_timeout_axi 同步后)
    // MI-065-SEC: 增加 wdt_reset_axi (真正的看门狗复位请求) 与 boot_fail_o (启动失败)
    assign failsafe_combined = wdt_timeout_axi | wdt_reset_axi | thermal_shutdown_o |
                               clk_lost_o | sec_fault_o | boot_fail_o;

    // MI-065-SEC: 看门狗复位请求对外输出 (s_axi_aclk 域)
    assign wdt_reset_o = wdt_reset_axi;

     //=====================================================================
    // 18. Thermal Protect (MI-050-C: throttle_o 预留, MI-067 起不接时钟门控)
    //=====================================================================
    logic thermal_throttle;  // MI-050-C: 温度降频请求 (预留, 当前无消费者)

    thermal_protect #(
        .TEMP_ALARM   (16'd850),
        .TEMP_CRIT    (16'd950),
        .TEMP_RECOVER (16'd750),
        .HYSTERESIS   (16'd100)
    ) u_thermal (
        .clk          (s_axi_aclk),
        .rst_n        (s_axi_rst_n),
        .temp_i       (temp_stable),  // MI-065-SEC: 16-bit 总线稳定采样 (双拍一致才提交)
        .thresh_high_i(16'd850),   // MI-065-SEC: 告警 85.0°C (规格)
        .thresh_low_i (16'd950),   // MI-065-SEC: 严重 95.0°C → 降频 (throttle)
        .thresh_crit_i(16'd1000),  // MI-065-SEC: 关断 100.0°C (保留)
        .ctrl_i       (4'b0111),
        .alarm_o      (thermal_alarm_o),
        .throttle_o   (thermal_throttle),  // MI-050-C: 连接至时钟门控
        .shutdown_o   (thermal_shutdown_o)
    );

    //=====================================================================
    // 21. 时钟门控 (MI-050-C / MAJ-013) — 预留、未实现
    //   MI-067: 原 clk_gate_ctrl 实例的 mac_core_clk_en / stats_clk_en /
    //   mdio_clk_en / intr_clk_en / gate_status 全部悬空, 既不驱动任何 BUFGCE,
    //   也未参与任何逻辑, 却对外宣称功耗收益, 属虚假声明。
    //
    //   本批评估结论: 现有架构下无法在不破坏 CDC 的前提下接入 BUFGCE。
    //     - mac_core_clk_en 对应 xgmii_clk: 同时驱动 MAC 数据面、RX CDC 写侧、
    //       WDT、tx/rx_engine, 门控会冻结看门狗与跨域写指针;
    //     - stats_clk_en 对应 pcs_clk: 统计与 PCS 数据面共用同一时钟;
    //     - mdio_clk_en / intr_clk_en 对应 s_axi_aclk: 与 AXI-Lite/CSR 同源,
    //       门控等于关断管理总线自身。
    //   若要做真实门控, 需先拆分独立时钟域 (每域独立 BUFGCE + 独立 CDC),
    //   属架构级改造, 不在本批范围。
    //   因此删除该死逻辑, rtl/mgmt/clk_gate_ctrl.sv 仅保留为预留模块
    //   (未例化、无功耗收益), 见 HLD §6 与 PRD 相应说明。
    //=====================================================================

    //=====================================================================
    // 19. Clock Monitor
    //=====================================================================
    logic clk_mon_failsafe;  // clock_monitor 内部 failsafe 输出
    logic [2:0] clk_lost_status;  // MI-051-D: clock_monitor 3位时钟丢失状态 [xgmii, pcs, axi]

    clock_monitor #(
        .CLK_LOST_THRESH (100),
        .MONITOR_PERIOD  (1000)
    ) u_clk_monitor (
        .clk_i       (s_axi_aclk),
        .xgmii_clk_i (xgmii_clk),
        .pcs_clk_i   (pcs_clk_int),
        .rst_n       (s_axi_rst_n),
        .enable_i    (1'b1),
        .clk_lost_o  (clk_lost_status),  // MI-051-D: 3-bit [xgmii, pcs, axi]
        .failsafe_o  (clk_mon_failsafe)
    );

    // MI-051-D: clk_lost_o 汇总 (clock_monitor 输出 3 位, 顶层端口 1 位汇总)
    assign clk_lost_o = |clk_lost_status;  // 任一时钟丢失即拉高

    //=====================================================================
    // 20. Security Boot Protect (MI-048-A: 安全启动/防篡改/故障注入防护)
    //=====================================================================

    // MI-060-B / CRT-202: 移除明文参数覆盖, 使用 sec_boot_protect 默认值
    //   mac_10g_pkg::SEC_UNLOCK_CODE (KEY^MASK 混淆), 符合 GJB 5435 信息安全
    //   原 mac_10g_top.sv 以明文 32'h5EC4_A001 覆盖, 绕过 LL-R-043 混淆机制
    sec_boot_protect u_sec_boot_protect (
        .clk              (s_axi_aclk),
        .rst_n            (s_axi_rst_n),
        // MI-065-SEC: 全部改用 3-FF 同步后的输入 (原直接接异步端口)
        .cfg_done_i       (cfg_done_sync),
        .sec_boot_ok_i    (sec_boot_ok_sync),
        .tamper_detect_i  (tamper_detect_sync),
        .vccint_alarm_i   (vccint_alarm_sync),
        .vccaux_alarm_i   (vccaux_alarm_sync),
        .sec_unlock_wr_i  (sec_unlock_wr),
        .sec_unlock_data_i(sec_unlock_data),
        // MI-068-SEC (P1-06): 显式 re-lock / 管理写活动 (解锁窗口续期)
        .sec_relock_i     (sec_relock),
        .sec_mgmt_wr_i    (sec_mgmt_wr),
        .boot_locked_o    (boot_locked_o),
        .boot_fail_o      (boot_fail_o),        // MI-065-SEC
        .pcs_lock_o       (pcs_lock_sec),       // MI-065-SEC: 锁 PCS/PMA
        .tamper_alarm_o   (tamper_alarm_o),
        .glitch_alarm_o   (glitch_alarm_o),
        .sec_fault_o      (sec_fault_o),
        .sec_status_o     (sec_status)
    );

    //=====================================================================
    // Top-level outputs
    //=====================================================================
    assign link_up_o  = pma_link_up_axi;   // MI-058-C5 / P0-029: CDC 同步 (s_axi_aclk 域)
    assign pcs_ready_o = pcs_ready_axi;    // MI-058-C5: CDC 同步 (s_axi_aclk 域)
    // MI-065-CR: GT 用户时钟观测输出 (BUFG_GT 输出, 时钟网络)
    assign gty_txusrclk2_o = gty_txusrclk2;
    assign gty_rxusrclk2_o = gty_rxusrclk2;

    //=====================================================================
    // MI-043/MI-048: Failsafe 综合故障指示
    //=====================================================================
    // failsafe_o: clock_monitor failsafe + 时钟丢失 + 安全故障 (篡改/Glitch)
    // MI-060-B / CRT-202: failsafe_o 扩展包含 WDT 超时 + 热关断
    //   原遗漏 wdt_timeout_o / thermal_shutdown_o, failsafe 仅含 clk/sec 故障
    assign failsafe_o = clk_mon_failsafe | clk_lost_o | sec_fault_o
                      | wdt_timeout_o | thermal_shutdown_o;

    //=====================================================================
    // REFACTOR: SVA assertions + cover properties (Phase 5 Batch 4)
    //=====================================================================
`ifdef XSIM
    //---------------------------------------------------------------------
    // AS-01: All reset domains stable after de-assert
    //---------------------------------------------------------------------
    property p_rst_stable(sig);
        @(posedge xgmii_clk) disable iff(!xgmii_rst_n)
        $rose(sig) |-> ##1 $stable(sig);
    endproperty
    a_xgmii_rst_stable : assert property(p_rst_stable(xgmii_rst_n));
    a_pcs_rst_stable   : assert property(p_rst_stable(pcs_rst_n));
    a_axi_rst_stable   : assert property(p_rst_stable(s_axi_rst_n));  // MI-060-C / CRT-209: axi_rst_n→s_axi_rst_n
    // MI-060-C / CRT-209: a_gt_rst_stable 移除 (gt_rst_n 在 MI-052-G 已移除, 引用未声明信号致仿真编译失败)

    //---------------------------------------------------------------------
    // AS-02: Clock toggling — each clock must have both edges observed
    //---------------------------------------------------------------------
    property p_clk_toggle(clk, rst);
        @(posedge clk) disable iff(!rst)
        !$stable(clk);
    endproperty
    a_xgmii_toggle : assert property(p_clk_toggle(xgmii_clk, xgmii_rst_n));
    a_pcs_toggle   : assert property(p_clk_toggle(pcs_clk, xgmii_rst_n));
    a_axi_toggle   : assert property(p_clk_toggle(s_axi_aclk, s_axi_rst_n));  // MI-060-C / CRT-209: axi_rst_n→s_axi_rst_n

    //---------------------------------------------------------------------
    // AS-03: CDC FIFO no overflow after reset
    //---------------------------------------------------------------------
    property p_cdc_no_overflow(fifo_empty, fifo_full);
        @(posedge xgmii_clk) disable iff(!xgmii_rst_n)
        !fifo_full;
    endproperty
    a_tx_fifo_no_ovf : assert property(p_cdc_no_overflow(1'b0, tx_fifo_full));

    //---------------------------------------------------------------------
    // AS-04: AXI AW — VALID 不得在握手前撤销 (0015 修正)
    //   原断言要求握手后下一拍立即撤 awvalid, 会误报合法的背靠背写;
    //   改为 AXI 协议本身要求: valid && !ready 时下一拍 valid 必须保持
    //---------------------------------------------------------------------
    property p_axi_aw_mutex;
        @(posedge s_axi_aclk) disable iff(!s_axi_rst_n)
        s_axi_awvalid && !s_axi_awready |-> ##1 s_axi_awvalid;
    endproperty
    a_axi_aw_mutex : assert property(p_axi_aw_mutex);

    //---------------------------------------------------------------------
    // AS-05: AXI AR — VALID 不得在握手前撤销 (0015 修正, 同 AS-04)
    //---------------------------------------------------------------------
    property p_axi_ar_mutex;
        @(posedge s_axi_aclk) disable iff(!s_axi_rst_n)
        s_axi_arvalid && !s_axi_arready |-> ##1 s_axi_arvalid;
    endproperty
    a_axi_ar_mutex : assert property(p_axi_ar_mutex);

    //---------------------------------------------------------------------
    // AS-06: Link up is eventually stable after reset
    //   0015: link_up_o 为 s_axi_aclk 域信号 (pma_link_up_axi), 原在 xgmii
    //   域采样属跨域断言; 改到其目标域 (s_axi_aclk/s_axi_rst_n)
    //---------------------------------------------------------------------
    property p_link_up_stable;
        @(posedge s_axi_aclk) disable iff(!s_axi_rst_n)
        link_up_o |-> ##1 $stable(link_up_o);
    endproperty
    a_link_up_stable : assert property(p_link_up_stable);

    //---------------------------------------------------------------------
    // AS-07: PCS ready propagates to output (0015: 3-FF CDC 滞后)
    //   pcs_ready_o = pcs_ready_axi, 经 3 级同步, 不能同拍检查;
    //   改为 rose 后 3~6 个 pcs_clk 内到达输出
    //---------------------------------------------------------------------
    property p_pcs_ready;
        @(posedge pcs_clk_int) disable iff(!pcs_rst_n)
        $rose(pcs_ready) |-> ##[3:6] pcs_ready_o;
    endproperty
    a_pcs_ready : assert property(p_pcs_ready);

    //---------------------------------------------------------------------
    // COVER-01: Link up detected after reset
    //---------------------------------------------------------------------
    c_link_up : cover property(
        @(posedge xgmii_clk)
        $rose(xgmii_rst_n) ##[1:$] link_up_o
    );

    //---------------------------------------------------------------------
    // COVER-02: AXI read transaction completes
    //---------------------------------------------------------------------
    c_axi_read : cover property(
        @(posedge s_axi_aclk)
        s_axi_arvalid && s_axi_arready
    );

    //---------------------------------------------------------------------
    // COVER-03: CDC TX FIFO crossing (data moves through)
    //---------------------------------------------------------------------
    c_tx_fifo_cross : cover property(
        @(posedge xgmii_clk)
        !tx_fifo_empty && !tx_fifo_full
    );

    //---------------------------------------------------------------------
    // COVER-04: Reset sequence completes (all domains reset)
    //---------------------------------------------------------------------
    c_rst_seq : cover property(
        @(posedge xgmii_clk)
        $rose(xgmii_rst_n) ##1 $rose(pcs_rst_n)
    );

    //---------------------------------------------------------------------
    // COVER-05: PCS ready asserted
    //---------------------------------------------------------------------
    c_pcs_ready : cover property(
        @(posedge pcs_clk_int)
        $rose(pcs_ready_o)
    );

`endif

endmodule
