# 10G MAC IP 集成手册

> **文档编号**: MAC10G-IRS-001（沿用 `MAC10G-<TYPE>-001` 页头体系；编号待配置管理员确认）  
> **文档版本**: v1.0  
> **日期**: 2026-08-12  
> **WBS**: 5-E.2  
> **目标器件**: Xilinx Zynq UltraScale+ xczu15eg-ffvb1156-2  
> **Vivado 版本**: 2020.2  
> **设计**: mac_10g_top

---

## 1. 概述

本手册指导将 10G MAC IP 集成到 Xilinx Zynq UltraScale+ FPGA 项目中的完整流程，涵盖 Vivado 工程创建、RTL 集成、引脚分配、时序约束配置、综合实现及上板调试。

### 1.1 先决条件

| 项目 | 要求 |
|------|------|
| Vivado | 2020.2 或更高 |
| 目标器件 | xczu15eg-ffvb1156-2-i (或同族) |
| 参考时钟 | 322.265625 MHz 差分时钟 (GTY REFCLK) |
| 系统时钟 | 156.25 MHz (XGMII), 100 MHz (AXI) |
| 存储 | ≥ 4 GB RAM (综合), ≥ 8 GB (实现) |

### 1.2 设计资源预估

> **MI-058-D/P1-037 声明**: 下表"原值"列基于 GTY 行为模型存根 (behavioral stub), 未含真实 GTHE4 primitive 资源, 利用率严重偏低。"MI-057 实测"列为真实 GTHE4_CHANNEL + GTHE4_COMMON 实现后的实测值 (impl_mi057/utilization.rpt)。

| 资源 | 原值 (GTY 存根) | MI-057 实测 (GTHE4 真实) | 可用 | 实测利用率 |
|------|----------------|------------------------|------|----------|
| CLB LUTs | 889 | ~21,000 | 341,280 | ~6.2% (< 60% 门禁) |
| CLB Registers | 756 | ~26,000 | 682,560 | ~3.8% |
| BRAM Tile | 128 | 148.5 | 744 | 19.96% |
| CARRY8 | 11 | ~280 | 42,660 | ~0.7% |
| GTHE4_CHANNEL | 0 (存根) | 1 | 24 | 4.2% (1 通道) |
| GTHE4_COMMON | 0 (存根) | 1 | 6 | 16.7% (1 COMMON) |

> **注**: MI-057 实测 LUT/FF 为估算值 (基于综合报告比例), 精确值以 impl_mi057/utilization.rpt 为准。GTY 存根原值仅 889 LUT (0.26%) 严重低估, 不可作为资源规划依据。

---

## 2. Vivado 工程创建

### 2.1 新建工程

```
1. 启动 Vivado 2020.2
2. Create Project → Next
3. Project name: mac_10g (或自定义)
4. Project location: <工作目录>
5. Project Type: RTL Project
6. 勾选 "Do not specify sources at this time"
7. Default Part: xczu15eg-ffvb1156-2-i
8. Finish
```

### 2.2 添加 RTL 源文件

```
在 Sources 窗口:
  Add Sources → Add or Create Design Sources → Add Directories
  → 选择 C:\work\MAC_10G\rtl\ 及其所有子目录

  包含以下子目录:
    rtl/mac/       — MAC 数据通路 (tx_engine_10g, rx_engine_10g, etc.)
    rtl/pcs/       — PCS 子模块 (64b66b_enc/dec, scrambler, gearbox, etc.)
    rtl/pma/       — PMA 子模块 (gtys_wrapper, reset_controller, link_monitor)
    rtl/phy/       — PHY 适配 (phy_adapt_10g)
    rtl/xgmii/     — XGMII 接口 (xgmii_if)
    rtl/axis/      — AXI-Stream 接口 (axis_if_rx, axis_if_tx)
    rtl/mgmt/      — 管理子系统 (csr_reg_map, mdio_master_45, intr_ctrl, etc.)
    rtl/cdc/       — CDC 模块 (cdc_async_fifo, cdc_sync_2ff, cdc_handshake_sync)
    rtl/util/      — 工具模块 (reset_sync, clk_gen)
    rtl/pkg/       — 包定义 (mac_10g_pkg.sv)
    rtl/top/       — 顶层集成 (mac_10g_top.sv)
```

### 2.3 添加约束文件

```
Add Sources → Add or Create Constraints → Add Files
→ 选择 C:\work\MAC_10G\constraints\mac_10g.xdc
→ 选择 C:\work\MAC_10G\constraints\cdc_timing.xdc
```

---

## 3. RTL 顶层集成

### 3.1 模块实例化模板

```systemverilog
// 在用户顶层模块中实例化 mac_10g_top

mac_10g_top #(
    .DATA_WIDTH     (64),
    .MAC_ADDR       (48'h00_11_22_33_44_55)  // 默认 MAC 地址
) u_mac_10g (
    // 时钟
    .xgmii_clk      (xgmii_clk),
    .pcs_clk        (pcs_clk),
    .s_axi_aclk     (s_axi_aclk),
    .serdes_ref_clk (serdes_ref_clk),
    .glbl_rstn      (glbl_rstn),

    // AXI-Stream TX (用户 → MAC)
    .s_axis_tdata   (s_axis_tdata),
    .s_axis_tkeep   (s_axis_tkeep),
    .s_axis_tvalid  (s_axis_tvalid),
    .s_axis_tready  (s_axis_tready),
    .s_axis_tlast   (s_axis_tlast),
    .s_axis_tuser   (s_axis_tuser),

    // AXI-Stream RX (MAC → 用户)
    .m_axis_tdata   (m_axis_tdata),
    .m_axis_tkeep   (m_axis_tkeep),
    .m_axis_tvalid  (m_axis_tvalid),
    .m_axis_tlast   (m_axis_tlast),
    .m_axis_tuser   (m_axis_tuser),
    .m_axis_tready  (m_axis_tready),

    // GTY SerDes
    .gty_txp        (gty_txp),
    .gty_txn        (gty_txn),
    .gty_rxp        (gty_rxp),
    .gty_rxn        (gty_rxn),
    .gty_ref_clk_p  (gty_ref_clk_p),
    .gty_ref_clk_n  (gty_ref_clk_n),

    // AXI4-Lite 管理
    .s_axi_awaddr   (s_axi_awaddr),
    .s_axi_awvalid  (s_axi_awvalid),
    .s_axi_awready  (s_axi_awready),
    .s_axi_wdata    (s_axi_wdata),
    .s_axi_wstrb    (s_axi_wstrb),
    .s_axi_wvalid   (s_axi_wvalid),
    .s_axi_wready   (s_axi_wready),
    .s_axi_bresp    (s_axi_bresp),
    .s_axi_bvalid   (s_axi_bvalid),
    .s_axi_bready   (s_axi_bready),
    .s_axi_araddr   (s_axi_araddr),
    .s_axi_arvalid  (s_axi_arvalid),
    .s_axi_arready  (s_axi_arready),
    .s_axi_rdata    (s_axi_rdata),
    .s_axi_rresp    (s_axi_rresp),
    .s_axi_rvalid   (s_axi_rvalid),
    .s_axi_rready   (s_axi_rready),

    // 中断
    .mac_irq        (mac_irq),

    // MDIO
    .mdio           (mdio),
    .mdc            (mdc)
);
```

### 3.2 时钟生成

用户需要在顶层生成以下时钟：

| 时钟 | 频率 | 来源 | 生成方式 |
|------|------|------|---------|
| `xgmii_clk` | 156.25 MHz | 板载晶振或 MMCM | MMCM 从 100MHz/125MHz 板载晶振分频 |
| `pcs_clk` | 322.266 MHz | GTHE4 PLL 输出 | GTHE4 CPLL/QPLL 内部分频 (MI-058-D 修正: 原 390.625MHz 错误, 实际 322.266MHz) |
| `s_axi_aclk` | 100 MHz | PS FCLK 或板载晶振 | PS FCLK0 (推荐) |
| `serdes_ref_clk` | 322.265625 MHz | 外部差分晶振 | Si5341 或等效时钟芯片 |

---

## 4. 引脚分配

### 4.1 GTY SerDes 引脚

> GTY Quad 位置需根据实际 PCB 布线确定，以下为示例 (xczu15eg-ffvb1156)。

| 信号 | 方向 | 引脚 | IOSTANDARD | 描述 |
|------|------|------|-----------|------|
| `gty_txp[0]` | O | GTY_QUAD_X0Y0_TX0_P | — | Lane 0 TX+ |
| `gty_txn[0]` | O | GTY_QUAD_X0Y0_TX0_N | — | Lane 0 TX− |
| `gty_rxp[0]` | I | GTY_QUAD_X0Y0_RX0_P | — | Lane 0 RX+ |
| `gty_rxn[0]` | I | GTY_QUAD_X0Y0_RX0_N | — | Lane 0 RX− |
| `gty_ref_clk_p` | I | GTY_QUAD_X0Y0_REFCLK0_P | — | GTY 参考时钟+ |
| `gty_ref_clk_n` | I | GTY_QUAD_X0Y0_REFCLK0_N | — | GTY 参考时钟− |

### 4.2 AXI4-Lite / MDIO / 中断引脚

| 信号 | 方向 | 建议 IOSTANDARD | 描述 |
|------|------|----------------|------|
| `s_axi_*` | I/O | LVCMOS18 | AXI4-Lite (连到 PS M_AXI_GP0) |
| `mac_irq` | O | LVCMOS18 | 中断输出 → PS IRQ_F2P |
| `mdio` | IO | LVCMOS18 | MDIO 数据 (需上拉 1.5kΩ 到 Vcco) |
| `mdc` | O | LVCMOS18 | MDIO 时钟 |

### 4.3 XDC 管脚约束示例

```tcl
# GTY SerDes
set_property PACKAGE_PIN <PIN>  [get_ports gty_txp]
set_property PACKAGE_PIN <PIN>  [get_ports gty_txn]
set_property PACKAGE_PIN <PIN>  [get_ports gty_rxp]
set_property PACKAGE_PIN <PIN>  [get_ports gty_rxn]
set_property PACKAGE_PIN <PIN>  [get_ports gty_ref_clk_p]
set_property PACKAGE_PIN <PIN>  [get_ports gty_ref_clk_n]

# AXI4-Lite (PS 连接)
set_property PACKAGE_PIN <PIN>  [get_ports s_axi_*]
set_property IOSTANDARD LVCMOS18 [get_ports s_axi_*]

# MDIO
set_property PACKAGE_PIN <PIN>  [get_ports mdio]
set_property PACKAGE_PIN <PIN>  [get_ports mdc]
set_property IOSTANDARD LVCMOS18 [get_ports {mdio mdc}]
set_property PULLUP TRUE [get_ports mdio]

# 中断
set_property PACKAGE_PIN <PIN>  [get_ports mac_irq]
set_property IOSTANDARD LVCMOS18 [get_ports mac_irq]
```

---

## 5. 时序约束

### 5.1 时钟定义 (mac_10g.xdc)

```tcl
# XGMII clock: 156.25 MHz, period = 6.4 ns
create_clock -period 6.400 -name xgmii_clk [get_ports xgmii_clk]

# PCS clock: 322.265625 MHz (actual period ≈ 3.103 ns)
create_clock -period 3.103 -name pcs_clk [get_ports pcs_clk]

# AXI4-Lite clock: 100 MHz, period = 10.0 ns
create_clock -period 10.000 -name s_axi_aclk [get_ports s_axi_aclk]

# GT reference clock
create_clock -period 6.400 -name gt_refclk [get_ports gt_refclk_p]
```

### 5.2 异步时钟组

```tcl
set_clock_groups -asynchronous \
    -group [get_clocks xgmii_clk]   \
    -group [get_clocks pcs_clk]     \
    -group [get_clocks s_axi_aclk]  \
    -group [get_clocks gt_refclk]
```

> **关键**: 所有四个时钟域互不同步，必须声明为 asynchronous，避免 Vivado 做无意义的跨域时序分析。

### 5.3 输入/输出延迟约束

```tcl
# XGMII RX 输入延迟 (从外部 PHY)
# 根据 PHY 数据手册调整
set_input_delay -clock xgmii_clk -max 1.5 [get_ports xgmii_rxd_*]
set_input_delay -clock xgmii_clk -min 0.5 [get_ports xgmii_rxd_*]
set_input_delay -clock xgmii_clk -max 1.5 [get_ports xgmii_rxc_*]
set_input_delay -clock xgmii_clk -min 0.5 [get_ports xgmii_rxc_*]

# AXI-Stream TX 输入延迟 (从用户逻辑)
set_input_delay -clock xgmii_clk -max 2.0 [get_ports s_axis_*]
set_input_delay -clock xgmii_clk -min 0.5 [get_ports s_axis_*]

# AXI-Stream RX 输出延迟 (到用户逻辑)
set_output_delay -clock xgmii_clk -max 2.0 [get_ports m_axis_*]
set_output_delay -clock xgmii_clk -min 0.5 [get_ports m_axis_*]
```

### 5.4 综合后时序结果

> **MI-058-D/P1-037 更新**: 原时序结果基于 GTY 存根 (WNS=1.233ns), 以下为 MI-053/MI-057 真实 GTHE4 primitive 实现后的实测值。

| 时钟域 | Worst Slack (Setup) | Worst Slack (Hold) | 状态 | 来源 |
|--------|---------------------|--------------------|------|------|
| pcs_clk (322.266 MHz) | +0.810 ns | +0.218 ns | MET | MI-053 impl 实测 |
| s_axi_aclk (100 MHz) | +7.539 ns | +0.210 ns | MET | MI-053 impl 实测 |
| xgmii_clk (156.25 MHz) | MET | +0.235 ns | MET | MI-053 impl 实测 |

> **结论**: MI-053 两阶段 hold 优化策略 (set_clock_uncertainty -hold 0.2ns + phys_opt_design) 后, 所有时钟域 WNS ≥ 0ns, WHS ≥ 0.2ns (目标达成: pcs 0.218ns / axi 0.210ns / xgmii 0.235ns)。原 GTY 存根值 (WNS=1.233ns, WHS=0.104ns) 已废止。

---

## 6. 综合与实现

### 6.1 综合策略

```
Flow Navigator → Synthesis → Synthesis Settings:
  Strategy: Vivado Synthesis Defaults
  Options:
    -flatten_hierarchy: rebuilt
    -fsm_extraction: auto
    -resource_sharing: auto

Run Synthesis
```

### 6.2 实现策略

```
Flow Navigator → Implementation → Implementation Settings:
  Strategy: Vivado Implementation Defaults
  Options:
    -directive: Explore (时序优化)

Run Implementation → Generate Bitstream
```

### 6.3 关键报告检查清单

| 报告 | 检查项 | 通过标准 |
|------|--------|---------|
| `timing_summary.rpt` | WNS/WHS | ≥ 0 ns (无违规) |
| `utilization.rpt` | LUT/FF/BRAM | 未超器件上限 |
| `cdc.rpt` | CDC 路径 | 全 SAFE |
| `drc.rpt` | DRC 违规 | 0 Error |

---

## 7. 上板调试

### 7.1 调试准备

```
1. 确认硬件连接:
   - JTAG 下载器连接
   - GTY 参考时钟 (322.265625 MHz) 稳定
   - SFP+ 模块插入（如有）
   - 光纤/回环线缆连接

2. 下载 bitstream:
   Hardware Manager → Open Target → Auto Connect
   Program Device → 选择 .bit 文件

3. 确认时钟:
   使用 Vivado ILA 或示波器测量 xgmii_clk = 156.25 MHz
```

### 7.2 调试步骤

```
步骤 1: 读 IP_VERSION (0x000)
  预期: 0x0000_0A01
  失败: 检查 AXI4-Lite 连接和 s_axi_aclk

步骤 2: 读 IP_ID (0x004)
  预期: 0x4D31_3047 ("M10G")
  失败: CSR 寄存器映射错误

步骤 3: 读 PCS_STATUS (0x6A0)
  预期: bit0=1 (block_lock)
  失败: 检查 GTY 参考时钟和 SerDes 配置

步骤 4: 写 MAC_ADDR (0x410/0x414)
  预期: 写后读回一致
  失败: AXI4-Lite 写时序

步骤 5: 使能 MAC (0x400 = 0x3)
  预期: MAC 开始处理帧

步骤 6: 发送测试帧
  预期: STATS tx_frame_cnt 递增
  失败: 检查 AXI-Stream TX 连接

步骤 7: 验证环回
  LOOPBACK_MODE = 1 (内部环回)
  发送帧 → 检查 rx_frame_cnt 递增
```

### 7.3 常用调试寄存器

| 寄存器 | 偏移 | 用途 |
|--------|------|------|
| `SCRATCH` | 0x008 | 读写测试，验证 AXI4-Lite 功能 |
| `PCS_STATUS` | 0x6A0 | 链路状态: block_lock/hi_ber/local_fault/remote_fault |
| `PCS_BER_CNT` | 0x6A4 | BER 错误计数 |
| `STATS_CONTROL` | 0x6E0 | 触发统计快照 |
| `LOOPBACK_MODE` | 0xE04 | 环回控制 |

### 7.4 常见问题排查

| 现象 | 可能原因 | 排查方法 |
|------|---------|---------|
| IP_VERSION 读不到 | AXI4-Lite 未连接或时钟异常 | 示波器测 s_axi_aclk、检查 PS 配置 |
| block_lock=0 | GTY 参考时钟频率错误 | 示波器测 serdes_ref_clk，应为 322.265625 MHz |
| hi_ber=1 | SerDes 信号质量差 | 检查 SFP+/光纤连接、GTY 眼图 |
| tx_frame_cnt 不增长 | AXI-Stream TX 无数据 | ILA 探针抓取 s_axis_tvalid/tready |
| 时序违规 | 约束与实际时钟不匹配 | 检查 create_clock 参数与实际频率一致 |
| MDIO 超时 | MDC 频率过高或上拉缺失 | 示波器测 mdc 频率 (应为 2.5 MHz)，确认上拉电阻 |

---

## 8. 软件驱动集成

### 8.1 PS 端 AXI4-Lite 基地址映射

```
#define MAC_10G_BASEADDR   0xA0000000  // 根据 Vivado Address Editor 调整

// 寄存器偏移 (字节地址)
#define IP_VERSION_OFFSET     0x000
#define MAC_CONTROL_OFFSET    0x400
#define MAC_ADDR0_OFFSET      0x410
#define MAC_ADDR1_OFFSET      0x414
#define PCS_STATUS_OFFSET     0x6A0
#define STATS_CONTROL_OFFSET  0x6E0
#define IRQ_STATUS_OFFSET     0xA08
#define IRQ_CLEAR_OFFSET      0xA04
```

### 8.2 初始化伪代码

```c
// 1. 确认 IP 存在
uint32_t version = REG_READ(MAC_10G_BASEADDR + IP_VERSION_OFFSET);
if (version != 0x00000A01) {
    printf("MAC_10G IP not found! version=0x%08X\n", version);
    return -1;
}

// 2. 配置 MAC 地址
REG_WRITE(MAC_10G_BASEADDR + MAC_ADDR0_OFFSET, mac_addr_low);
REG_WRITE(MAC_10G_BASEADDR + MAC_ADDR1_OFFSET, mac_addr_high);

// 3. 使能中断
REG_WRITE(MAC_10G_BASEADDR + 0xA10, 0x7FF);  // IRQ_MASK
REG_WRITE(MAC_10G_BASEADDR + 0xA00, 0x7FF);  // IRQ_ENABLE

// 4. 使能 MAC (tx_en + rx_en)
REG_WRITE(MAC_10G_BASEADDR + MAC_CONTROL_OFFSET, 0x3);

// 5. 注册中断服务
XScuGic_Connect(&Intc, IRQ_F2P_MAC, MacIrqHandler, &MacInstance);
```

---

## 9. 附录

### 9.1 RTL 文件清单

| 文件 | 模块 | 功能 |
|------|------|------|
| `mac_10g_top.sv` | mac_10g_top | 顶层集成 |
| `tx_engine_10g.sv` | tx_engine_10g | TX MAC 引擎 |
| `rx_engine_10g.sv` | rx_engine_10g | RX MAC 引擎 |
| `addr_filter_10g.sv` | addr_filter_10g | 地址过滤 + CAM |
| `vlan_tag_10g.sv` | vlan_tag_10g | VLAN Tag 处理 |
| `flow_ctrl_10g.sv` | flow_ctrl_10g | 流控 (PAUSE/PFC) |
| `crc32_gen_10g.sv` | crc32_gen_10g | TX CRC32 |
| `crc32_chk_10g.sv` | crc32_chk_10g | RX CRC32 校验 |
| `stats_block_10g.sv` | stats_block_10g | 统计计数器 |
| `csr_reg_map.sv` | csr_reg_map | 寄存器映射 |
| `mdio_master_45.sv` | mdio_master_45 | MDIO Clause 22/45 |
| `intr_ctrl.sv` | intr_ctrl | 中断聚合 |
| `wdt_hb_monitor.sv` | wdt_hb_monitor | WDT 看门狗 |
| `thermal_protect.sv` | thermal_protect | 过温保护 |
| `phy_adapt_10g.sv` | phy_adapt_10g | XGMII 适配 |
| `pcs_pma_wrapper.sv` | pcs_pma_wrapper | PCS/PMA 封装 |
| `pcs_64b66b_enc.sv` | pcs_64b66b_enc | 64B/66B 编码 |
| `pcs_64b66b_dec.sv` | pcs_64b66b_dec | 64B/66B 解码 |
| `pcs_scrambler.sv` | pcs_scrambler | 自同步加扰 |
| `pcs_descrambler.sv` | pcs_descrambler | 自同步解扰 |
| `pcs_gearbox.sv` | pcs_gearbox | 66↔32 位宽转换 |
| `pcs_block_sync.sv` | pcs_block_sync | 块同步 FSM |
| `pcs_ber_monitor.sv` | pcs_ber_monitor | BER 监测 |
| `pcs_rx_elastic_buffer.sv` | pcs_rx_elastic_buffer | 弹性缓冲 |
| `pma_gtys_wrapper.sv` | pma_gtys_wrapper | GTY SerDes 封装 |
| `pma_reset_controller.sv` | pma_reset_controller | PMA 复位控制 |
| `pma_link_monitor.sv` | pma_link_monitor | PMA 链路监测 |
| `cdc_async_fifo.sv` | cdc_async_fifo | CDC 异步 FIFO |
| `cdc_sync_2ff.sv` | cdc_sync_2ff | 2-FF CDC 同步器 |
| `cdc_handshake_sync.sv` | cdc_handshake_sync | 握手 CDC |
| `reset_sync.sv` | reset_sync | 异步复位同步释放 |
| `clk_gen.sv` | clk_gen | 时钟生成 |

### 9.2 约束文件清单

| 文件 | 内容 |
|------|------|
| `constraints/mac_10g.xdc` | 时钟定义/异步时钟组/输入输出延迟 |
| `constraints/cdc_timing.xdc` | CDC 跨时钟域时序约束 |

---

## 10. 变更记录

| 日期 | 版本 | 变更描述 |
|------|------|---------|
| 2026-08-12 | v1.0 | Phase 5 初始集成手册 |
| 2026-08-13 | v1.1 | MI-058-D/P1-037: 资源利用率声明 GTY 存根 + 更新 MI-057 GTHE4 实测值; 时序结果更新为 MI-053 实测 (WHS≥0.2ns); pcs_clk 频率修正 390.625→322.266MHz |


---

## 文档签署（受控签署栏）

| 角色 | 姓名/代号 | 日期 | 结论 |
|------|-----------|------|------|
| 编制 | 待签 | 待签 | 待签 |
| 审核 | 待签 | 待签 | 待签 |
| 批准 | 待签 | 待签 | 待签 |

> **占位说明**：本栏姓名/日期/结论均未填写，由签署责任人本人手工填写；签署责任人（角色代号）由项目经理指派，本栏不预填。
> 本栏 2026-12-21 由文档工程师补建，**未代签**；在签署完成前本文档不构成受控发布。
