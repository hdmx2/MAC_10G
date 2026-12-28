`timescale 1ns / 1ps
//=============================================================================
// clk_gate_ctrl.sv — Clock Gating Controller (MI-050-C / MAJ-013)
//
// ⚠ MI-067 状态: 预留、未实现 —— 本模块当前**未被顶层例化**, 不驱动任何
//   BUFGCE, 不产生任何功耗收益 (不得计入功耗预算或对外宣称节电)。
//   原因: 现有架构下四个门控使能对应的时钟域均与关键逻辑共用
//     (xgmii_clk: MAC 数据面 + RX CDC 写侧 + WDT;
//      pcs_clk:  PCS 数据面 + 统计;
//      s_axi_aclk: AXI-Lite/CSR 自身),
//   直接接 BUFGCE 会破坏 CDC 与看门狗。若要实现, 须先拆分独立时钟域。
//   保留该文件仅为参考实现与其 TB (sim/tb_clk_gate_ctrl_mi050.sv)。
//   详见 HLD §9.4.6 与 PRD §10.1。
//
// GJB 546A 时钟门控设计要求:
//   1. 高温降频: thermal throttle 时降低非关键模块时钟占空比
//   2. 链路空闲门控: link down 时门控 MAC core 相关时钟
//   3. 管理总线空闲门控: 无 MDIO/CSR 访问时门控对应模块
//
// 门控策略 (3 级):
//   Level 1 (throttle): 高温时 stats_collector 时钟使能降为 1/4
//   Level 2 (link idle): link down 时 MAC core 时钟使能关闭
//   Level 3 (bus idle): 无 MDIO 操作时 MDIO master 时钟使能关闭
//
// 安全约束:
//   - 门控使能信号在 s_axi_aclk 域生成, 经同步后使用
//   - BUFGCE 的 CE 信号为低电平有效 (CE=0 时钟关闭)
//   - 复位时所有门控使能为 1 (时钟全开, 安全默认)
//=============================================================================

module clk_gate_ctrl (
    // ── 时钟与复位 (s_axi_aclk 域) ─────────────────────────────────────
    input  logic clk,           // s_axi_aclk
    input  logic rst_n,

    // ── 门控控制输入 ────────────────────────────────────────────────────
    input  logic thermal_throttle_i,  // 温度降频请求 (来自 thermal_protect)
    input  logic link_up_i,           // 链路状态 (0=down, 1=up)
    input  logic mdio_busy_i,         // MDIO 正在使用
    input  logic csr_access_i,        // CSR 正在访问 (stats/intr)

    // ── 门控使能输出 (高=时钟开, 低=时钟关) ────────────────────────────
    output logic mac_core_clk_en,     // MAC core 时钟使能
    output logic stats_clk_en,        // 统计模块时钟使能
    output logic mdio_clk_en,         // MDIO 时钟使能
    output logic intr_clk_en,         // 中断控制器时钟使能

    // ── 状态输出 (用于 CSR 读取) ───────────────────────────────────────
    output logic [3:0] gate_status_o  // [3]mac [2]stats [1]mdio [0]intr
);

    //=====================================================================
    // 门控使能寄存器 (复位时全 1 = 安全默认, 时钟全开)
    //=====================================================================

    // MAC core: link down 时关闭 (throttle 时不关, 仍需处理数据)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            mac_core_clk_en <= 1'b1;  // 安全默认: 开
        else
            mac_core_clk_en <= link_up_i;  // link down → 关
    end

    // Stats: throttle 时降频 (周期性使能, 1/4 占空比)
    //       无 CSR 访问且 link down 时关闭
    logic [1:0] throttle_div;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            throttle_div <= 2'b00;
        else if (thermal_throttle_i)
            throttle_div <= throttle_div + 2'b01;
        else
            throttle_div <= 2'b00;
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            stats_clk_en <= 1'b1;
        else if (thermal_throttle_i)
            stats_clk_en <= (throttle_div == 2'b00);  // 1/4 占空比
        else if (!link_up_i && !csr_access_i)
            stats_clk_en <= 1'b0;  // link down + 无访问 → 关
        else
            stats_clk_en <= 1'b1;
    end

    // MDIO: 无操作时关闭
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            mdio_clk_en <= 1'b1;
        else
            mdio_clk_en <= mdio_busy_i;  // 无操作 → 关
    end

    // Interrupt controller: 始终开启 (安全关键)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            intr_clk_en <= 1'b1;
        else
            intr_clk_en <= 1'b1;  // 中断控制器不可门控
    end

    //=====================================================================
    // 状态输出
    //=====================================================================
    assign gate_status_o = {mac_core_clk_en, stats_clk_en,
                            mdio_clk_en, intr_clk_en};

    //=====================================================================
    // SVA 断言 (仅仿真)
    //=====================================================================
`ifdef XSIM
    // SVA-01: 复位时所有门控使能为 1 (安全默认)
    property p_rst_gate_en;
        @(posedge clk) !rst_n |-> (mac_core_clk_en && stats_clk_en &&
                                   mdio_clk_en && intr_clk_en);
    endproperty
    a_rst_gate_en : assert property(p_rst_gate_en);

    // SVA-02: intr_clk_en 始终为 1 (中断控制器不可门控)
    property p_intr_always_on;
        @(posedge clk) rst_n |-> intr_clk_en;
    endproperty
    a_intr_always_on : assert property(p_intr_always_on);

    // SVA-03: link down 时 mac_core_clk_en 在下一拍为 0
    property p_link_down_gate;
        @(posedge clk) disable iff(!rst_n)
        !link_up_i && rst_n |-> ##1 !mac_core_clk_en;
    endproperty
    a_link_down_gate : assert property(p_link_down_gate);

    // SVA-04: mdio_busy 时 mdio_clk_en 为 1
    property p_mdio_busy_on;
        @(posedge clk) disable iff(!rst_n)
        mdio_busy_i |-> ##1 mdio_clk_en;
    endproperty
    a_mdio_busy_on : assert property(p_mdio_busy_on);

    // COVER-01: throttle 降频覆盖
    c_throttle : cover property(@(posedge clk) disable iff(!rst_n)
        thermal_throttle_i && stats_clk_en);

    // COVER-02: link down 门控覆盖
    c_link_down : cover property(@(posedge clk) disable iff(!rst_n)
        !link_up_i && !mac_core_clk_en);
`endif

endmodule
