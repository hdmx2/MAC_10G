# MAC_10G IP 概要设计文档（High-Level Design）

> **项目名称**: MAC_10G — 10G 以太网 MAC FPGA IP 核
> **文档编号**: MAC_10G-HLD-001
> **版本**: V0.2 (Draft)
> **日期**: 2026-08-06（初稿）/ 2026-12-21（V0.2 修订）
> **作者**: MAC_10G 开发团队
> **审核状态**: 待评审
> **保密等级**: 内部

> **关联文档**:
> - PRD: [PRD_10G_MAC_IP.md](PRD_10G_MAC_IP.md)
> - 变更申请: [CR-2026-001-L3L4-Scope.md](CR-2026-001-L3L4-Scope.md)（`L3/L4`/`0x8000` 范围处置，**待用户批准**）
> - 1G 分析报告: [Mac_1G_Analysis_Report.md](C:\Users\neu20\AppData\Roaming\Tencent\Marvis\User\oAN1i2ZzdoKeymSrLDB-Z5A4WPBA\workspace\conv_19fd4f517af_4bf5b4837004\output\Mac_1G_Analysis_Report.md)
> - 1G 源代码基线: `C:\work\Mac_1G\Mac_1G\rtl\`
> - 开发计划: `C:\work\MAC_10G\docs\Dev_Plan.md`
> - Issue Log: `C:\work\MAC_10G\docs\Issue_Log.md`
> - 风险管理表: `C:\work\MAC_10G\docs\Risk_Register.md`

> **遵循标准**:
> - GJB 2786A-2009 军用软件开发通用要求
> - IEEE 802.3-2018 Clause 4/46 (XGMII), Clause 49 (10GBASE-R PCS)
> - AMBA AXI4-Stream Protocol Specification V1.0
> - AMBA AXI4-Lite Protocol Specification V2.0
> - IEEE 802.3 Clause 22/45 (MDIO)
> - IEEE 802.1Q-2018 (VLAN)
> - IEEE 802.1Qbb-2011 (PFC)

---

## 文档修订历史

| 版本 | 日期 | 作者 | 变更说明 |
|------|------|------|---------|
| V0.1 | 2026-08-06 | MAC_10G 开发团队 | 初稿，完成全部 10 章概要设计 |
| V0.2 | 2026-12-21 | 文档工程师（待签） | TR-2026-009 文档侧整改：① §1.2.1 / §2.1 架构图 / §6.4.1 / §6.4.2 增加 4 条"范围/地址待决注记"，指向 CR-2026-001（**待用户批准**，未改写任何范围声明）；② P2-08 修正 §4.3 CDC 矩阵 C01/C02 位宽括注算术错误（"64 data + 8 meta"=72 与 73 位矛盾 → "64 data + 8-bit keep + 1-bit tlast"，与 RTL `FIFO_WIDTH=73` 一致） |

---

## 目录

1. [设计概述](#第-1-章设计概述)
2. [系统架构](#第-2-章系统架构)
3. [模块层次关系](#第-3-章模块层次关系)
4. [时钟域设计](#第-4-章时钟域设计)
5. [数据通路设计](#第-5-章数据通路设计)
6. [接口设计](#第-6-章接口设计)
7. [关键模块概要设计](#第-7-章关键模块概要设计)
8. [复用分析](#第-8-章复用分析)
9. [资源预估](#第-9-章资源预估)
10. [技术风险与缓解措施](#第-10-章技术风险与缓解措施)

---

# 第 1 章：设计概述

## 1.1 设计目标

MAC_10G 概要设计的核心目标是在继承 MAC_1G（V7 基线，2026-08-05）成熟架构的基础上，通过数据通路位宽扩展（8-bit→64-bit）、时钟域升级（125MHz→156.25MHz）、物理层接口替代（RGMII→XGMII/USXGMII）、模块化复用策略，实现满足国军标 GJB 2786A 要求的 10Gbps 线速以太网 MAC+TCP/IP 协议栈 FPGA IP 核。

**关键设计决策**：

| 决策项 | 方案 | 依据 |
|--------|------|------|
| 数据位宽 | 64-bit（XGMII 标准位宽） | IEEE 802.3 Clause 46，156.25MHz 下匹配 10Gbps 线速 |
| PHY 接口 | 10GBASE-R 为主、USXGMII 可选 | 10GBASE-R 为 FPGA 主流 10G 方案，USXGMII 支持多速率 |
| 协议栈复用 | TCP TOE 核心状态机直接复用 | RFC 9293 状态机与速率无关，连接数从 16→64 |
| CDC 策略 | 继承 1G 的 Gray 码 FIFO + Handshake + 2-FF 体系 | 经过 P0/V5/V6/V7 多轮整改验证 |
| 开发方法 | TDD + 微改进 | 逐模块升级，每步仿真验证后进入下一模块 |

**量化设计目标**：

| 指标 | 目标值 | 对应 PRD |
|------|--------|---------|
| 线速 | 10 Gbps 全双工 | AC-101 |
| MAC 时钟 | 156.25 MHz (6.4ns) | 性能需求 §4.2 |
| 最小帧转发率 | 14.88 Mpps (64B) | AC-102 |
| TCP 吞吐 | ≥ 9.4 Gbps（单连接） | AC-103 |
| 资源利用率 | ≤ 70%（xczu15eg） | AC-106 |
| 时序收敛 | WNS ≥ 0 ns（156.25MHz + 100MHz） | AC-105 |

## 1.2 设计范围

### 1.2.1 包含范围

| 层次 | 模块/功能 | 设计深度 |
|------|----------|---------|
| **L1 PHY 适配** | XGMII MAC 接口、10GBASE-R PCS/PMA wrapper、USXGMII 可选适配 | 概要设计（接口+架构），PCS IP 例化方案 |
| **L2 MAC 层** | TX/RX MAC 引擎（64-bit）、CRC32 并行校验、流控（PAUSE+PFC）、VLAN 处理、地址过滤（32 CAM）、统计计数器（RMON/MIB-II） | 概要设计（状态机+数据通路） |
| **L3/L4 协议栈** | ARP/ICMP/IPv4 引擎、TCP TOE（64 连接）、UDP 引擎 | 概要设计（复用策略+扩展方案） |
| **管理子系统** | AXI4-Lite CSR（64KB 地址空间）、MDIO Clause 22+45、中断（8+源）、WDT、过温保护、时钟监控 | 概要设计（寄存器规划+接口） |
| **CDC 子系统** | 异步 FIFO（Gray 码）、Handshake 同步器、2-FF 同步器、脉冲展宽 CDC | 概要设计（通道规划+FIFO 深度计算） |
| **可测试性** | MAC 环回、PRBS 生成/校验、统计快照 | 概要设计（架构集成点） |

> **范围待决注记（2026-12-21，TR-2026-009 / P0-01）**：本表 **L3/L4 协议栈**行（ARP/ICMP/IPv4、L3/L4 卸载 64 连接、UDP 引擎）在 `rtl/` 中无对应实现（`rtl/` 49 个 `.sv`，七个子域均无卸载/协议栈相关模块）。该范围行的去留见 [CR-2026-001-L3L4-Scope.md](CR-2026-001-L3L4-Scope.md)，**待用户批准**。本注记不修改、不删除本表任何行；同时注意 §1.2.2"不包含范围"表中"10GBASE-R PCS/PMA 完全自主 RTL 设计实现"一行与本表 L1 行语义互斥，属既有表述问题，本次不改写、随 CR 一并复核。

### 1.2.2 不包含范围

| 项目 | 说明 |
|------|------|
| GTH/GTY SerDes 配置 | 依赖 Xilinx Transceiver Wizard IP，本设计仅定义 wrapper 接口 |
| 10GBASE-R PCS/PMA | 完全自主RTL设计实现 |
| IPv6 协议栈 | 不在本期范围，预留扩展接口 |
| TCP Window Scaling 硬件实现 | 本期维持 8KB 固定窗口 |
| 驱动程序（Linux DPDK/裸机） | 仅定义寄存器映射，驱动由软件团队开发 |
| 板级设计（PCB/Power） | 仅约束 IO 引脚和功耗预算 |

## 1.3 与 PRD 的追溯关系矩阵

下表建立 HLD 各设计项与 PRD（MAC10G-PRD-001）功能需求编号的追溯关系：

| HLD 章节 | HLD 设计项 | 关联 PRD 需求 | 追溯说明 |
|----------|-----------|-------------|---------|
| §2 系统架构 | 双子系统架构（MAC+TCP/IP） | F-001 | 继承 1G 分层架构 |
| §2 系统架构 | PCS/PMA 适配层集成 | F-003 | 10GBASE-R 新增层 |
| §3 模块层次 | mac_10g_top 顶层集成 | F-001, F-003, F-004 | 统一顶层集成 XGMII+PCS |
| §3 模块层次 | tx_engine_10g / rx_engine_10g | F-001 | 64-bit MAC 帧收发 |
| §3 模块层次 | xgmii_if | F-002 | XGMII 64-bit 接口 |
| §3 模块层次 | vlan_processor | F-009 | 802.1Q VLAN Tag |
| §3 模块层次 | flow_ctrl_pfc | F-005, F-006 | PAUSE + PFC 流控 |
| §3 模块层次 | addr_filter_10g | F-007 | 32 条目 CAM 过滤 |
| §3 模块层次 | crc32_gen_64b / crc32_chk_64b | F-008 | 64-bit 并行 CRC32 |
| §3 模块层次 | stats_block_10g | F-011 | 40-bit RMON 计数器 |
| §3 模块层次 | pcs_pma_wrapper | F-003, F-004 | 10GBASE-R/USXGMII 适配 |
| §3 模块层次 | tcp_toe (扩展) | PRD §3 TCP 协议栈 | 连接数 16→64 |
| §4 时钟域设计 | 4 时钟域 CDC 矩阵 | R-004 | 多域 CDC 策略 |
| §4 时钟域设计 | 弹性缓冲 (Elastic Buffer) | F-003.4 | ±100ppm 补偿 |
| §5 数据通路 | TX 数据路径（AXI-S→XGMII→PCS→SerDes） | F-001, F-002, F-003 | 端到端数据流 |
| §5 数据通路 | RX 数据路径 | F-001, F-002, F-003 | 反向数据流 |
| §5 数据通路 | FIFO 深度计算 | F-010, R-004 | 巨帧+CDC 缓冲需求 |
| §6 接口设计 | XGMII 信号+时序 | F-002 | IEEE 802.3 Clause 46 |
| §6 接口设计 | USXGMII 信号定义 | F-004 | IEEE 802.3 Clause 81 |
| §6 接口设计 | AXI4-Stream 64-bit（含 tkeep） | PRD §5.2 | 用户侧数据接口 |
| §6 接口设计 | AXI4-Lite 地址空间 | F-012, C-001 | 16-bit 地址空间 |
| §6 接口设计 | MDIO Clause 22+45 | F-015 | 双协议共存 |
| §7 关键模块 | tx_engine_10g 状态机 | F-001.1 | 64-bit 帧组装 |
| §7 关键模块 | rx_engine_10g 状态机 | F-001.2 | 64-bit 帧解析 |
| §7 关键模块 | phy_adapt_10g | F-002, F-004 | XGMII/USXGMII 适配 |
| §7 关键模块 | pcs_pma_wrapper | F-003 | PCS/PMA 集成 |
| §7 关键模块 | CSR 寄存器规划 | F-012, C-001 | 地址空间+兼容性 |
| §7 关键模块 | 中断设计 | F-014 | 8+ 中断源聚合 |
| §8 复用分析 | 直接复用模块清单 | C-001 | CDC/可靠性模块 |
| §8 复用分析 | 修改模块清单 | 全 F-xxx | 位宽/容量扩展 |
| §8 复用分析 | 新设计模块清单 | F-002/003/004/006/009 | 10G 新增功能 |
| §9 资源预估 | LUT/FF/BRAM/DSP 预算 | AC-106 | 器件选型依据 |
| §9 资源预估 | 时序预算 | AC-105 | 156.25MHz 闭合 |
| §10 风险 | 风险矩阵 (≥12 项) | 全 F-xxx, R-xxx | 技术风险识别 |

## 1.4 设计约束

| 约束项 | 约束值 | 来源 |
|--------|--------|------|
| 目标器件 | Xilinx UltraScale+ xczu15eg-ffvb1156-2-i | PRD §10.2 |
| 开发语言 | SystemVerilog IEEE 1800-2017 | 继承 1G 规范 |
| 综合工具 | Vivado 2023.2+ | PRD §10.4 |
| 仿真工具 | QuestaSim / XSim（支持 SVA） | PRD §10.4 |
| MAC 时钟频率 | 156.25 MHz（±100ppm） | IEEE 802.3 Clause 46 |
| 管理时钟频率 | 100 MHz | 继承 1G 设计 |
| 编码规范 | 多驱动纪律、异步复位规范、BRAM 推断优化、SVA 断言 | 继承 1G V7 基线 |
| 标准遵循 | IEEE 802.3, RFC 9293/6298/5681, GJB 546A/7400 | PRD §2.1/2.2 |
| 开发方法 | TDD 驱动，每模块升级需仿真验证 | PRD §1.4 |

## 1.5 术语与缩略语

沿用 PRD 附录 B 中的术语定义，本章仅补充 HLD 专用术语：

| 缩略语 | 全称 | 说明 |
|--------|------|------|
| **CDC** | Clock Domain Crossing | 跨时钟域 |
| **CSR** | Control and Status Register | 控制和状态寄存器 |
| **FWFT** | First-Word Fall-Through | 异步 FIFO 首字直通模式 |
| **HLD** | High-Level Design | 概要设计（本文档） |
| **PCS** | Physical Coding Sublayer | 物理编码子层（64B/66B） |
| **PMA** | Physical Medium Attachment | 物理介质连接（SerDes） |
| **TOE** | TCP Offload Engine | TCP 硬件卸载引擎 |
| **XGMII** | 10 Gigabit Media Independent Interface | 64-bit SDR MAC-PHY 接口 |


# 第 2 章：系统架构

## 2.1 完整顶层架构图

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│  Software / PS (Processing System)                                                │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐                                        │
│  │ AXI-Lite │  │AXI-Stream│  │   MDIO   │    ← s_axi_aclk (100MHz)              │
│  │ 管理接口 │  │ DMA接口  │  │ PHY管理  │                                        │
│  └────┬─────┘  └────┬─────┘  └────┬─────┘                                        │
└───────┼──────────────┼─────────────┼─────────────────────────────────────────────┘
        │              │             │
┌───────┴──────────────┴─────────────┴─────────────────────────────────────────────┐
│                        mac_10g_top.sv (顶层集成)                                   │
│                                                                                    │
│  ┌──────────────────┐ ┌──────────────────────────┐ ┌──────────────────┐          │
│  │ AXI-Lite I/F     │ │ AXI-Stream TX/RX I/F     │ │ MDIO I/F         │          │
│  │ axi_lite_if.sv   │ │ axis_if_tx/rx.sv (64-bit)│ │ mdio_master.sv   │          │
│  │ (addr: 16-bit)   │ │ tkeep[7:0] + tlast       │ │ C22 + C45        │          │
│  └───────┬──────────┘ └──────────┬───────────────┘ └───────┬──────────┘          │
│          │                       │                          │                     │
│  ┌───────┴──────────┐ ┌──────────┴───────────────┐          │                     │
│  │ CSR Registers    │ │  TX/RX Async FIFO        │          │                     │
│  │ csr_reg.sv       │ │  (CDC: s_axi ↔ xgmii)    │          │                     │
│  │ (0x0000-0xFFFF)  │ │  TX: 73-bit × 8192       │          │                     │
│  └───────┬──────────┘ │  RX: 74-bit × 16384      │          │                     │
│          │            └──────────┬───────────────┘          │                     │
│  ┌───────┴───────────────────────┴─────────────────────────┴──────┐               │
│  │              CDC 配置同步层 (Handshake / 2-FF / Pulse)           │               │
│  └───────┬───────────────────────┬────────────────────────────────┘               │
│          │              xgmii_clk (156.25MHz)                                       │
│  ┌───────┴───────────────────────┴────────────────────────────────┐                │
│  │                    MAC Core Layer (64-bit)                       │                │
│  │  ┌───────────┐ ┌───────────┐ ┌───────────┐ ┌─────────────┐    │                │
│  │  │tx_engine  │ │rx_engine  │ │addr_filter│ │vlan_processor│   │                │
│  │  │  _10g     │ │  _10g     │ │  (32 CAM)│ │ (802.1Q/QinQ)│   │                │
│  │  └─────┬─────┘ └─────┬─────┘ └───────────┘ └─────────────┘    │                │
│  │        │              │                                         │                │
│  │  ┌─────┴──────┐ ┌─────┴──────┐ ┌───────────┐ ┌─────────────┐  │                │
│  │  │crc32_gen   │ │crc32_chk   │ │stats_block│ │flow_ctrl    │  │                │
│  │  │  _64b      │ │  _64b      │ │  _10g     │ │  _pfc       │  │                │
│  │  └─────┬──────┘ └─────┬──────┘ └───────────┘ └─────────────┘  │                │
│  └────────┼──────────────┼──────────────────────────────────────┘                │
│           │              │                                                        │
│  ┌────────┴──────────────┴──────────────────────────────────────┐                │
│  │              XGMII Interface (64-bit SDR)                      │                │
│  │  xgmii_if.sv: txd[63:0]/txc[7:0], rxd[63:0]/rxc[7:0]        │                │
│  └────────┬──────────────┬──────────────────────────────────────┘                │
│           │              │                                                        │
│  ┌────────┴──────────────┴──────────────────────────────────────┐                │
│  │           phy_adapt_10g.sv (PHY Mode Adapter)                  │                │
│  │  ┌───────────────────┐  ┌────────────────────┐               │                │
│  │  │ XGMII Mode        │  │ USXGMII Mode        │               │                │
│  │  │ (ctrl char codec) │  │ (GTH wrapper I/F)   │               │                │
│  │  └────────┬──────────┘  └─────────┬──────────┘               │                │
│  └───────────┼───────────────────────┼──────────────────────────┘                │
│              │                       │                                            │
│  ┌───────────┴───────────────────────┴──────────────────────────┐                │
│  │           pcs_pma_wrapper.sv (PCS/PMA Integration)            │                │
│  │  ┌─────────────────────────────────────────────────────┐     │                │
│  │  │  10GBASE-R PCS 自研RTL模块                             │     │                │
│  │  │  ┌─────────────┐ ┌────────────┐ ┌──────────────┐       │     │                │
│  │  │  │pcs_64b66b   │ │pcs_scramb- │ │pcs_gearbox   │       │     │                │
│  │  │  │_enc (Encoder)│→│ler (x⁵⁸+   │→│66→32/40      │       │     │                │
│  │  │  │             │ │x³⁹+1 LFSR) │ │              │       │     │                │
│  │  │  └─────────────┘ └────────────┘ └──────┬───────┘       │     │                │
│  │  │  ┌─────────────┐ ┌────────────┐ ┌──────┴───────┐       │     │                │
│  │  │  │pcs_64b66b   │ │pcs_descr-  │ │pcs_gearbox   │       │     │                │
│  │  │  │_dec (Decoder)│←│ambler      │←│32/40→66      │       │     │                │
│  │  │  │             │ │            │ │              │       │     │                │
│  │  │  └─────────────┘ └────────────┘ └──────────────┘       │     │                │
│  │  │  ┌─────────────┐ ┌────────────┐                        │     │                │
│  │  │  │pcs_block_   │ │pcs_ber_mon-│                        │     │                │
│  │  │  │sync (Clause │ │itor (Slide │                        │     │                │
│  │  │  │49 Fig49-12) │ │Window BER) │                        │     │                │
│  │  │  └─────────────┘ └────────────┘                        │     │                │
│  │  │  Elastic Buffer (clock compensation, ±100ppm)          │     │                │
│  │  └──────────────────────────┬──────────────────────────┘     │                │
│  └─────────────────────────────┼────────────────────────────────┘                │
│                                │ pcs_clk (322.265625MHz)                          │
│                         ┌──────┴──────┐                                           │
│                         │ GTH/GTY     │                                           │
│                         │ Transceiver │                                           │
│                         │ 10.3125Gbps │                                           │
│                         └──────┬──────┘                                           │
└────────────────────────────────┼──────────────────────────────────────────────────┘
                                 │ SFP+/光模块
                          ┌──────┴──────┐
                          │  10G Network │
                          └─────────────┘

┌─────────────────────────────────────────────────────────────────────────────────┐
│                     TCP/IP Subsystem (AXI-Stream 连接)                            │
│  ┌──────────────────────────────────────────────────────────────┐                │
│  │ tcp_udp_ip.sv / l3_stack.sv (复用 1G 协议栈核心)              │                │
│  │  ┌─────────┐ ┌─────────┐ ┌─────────┐ ┌─────────┐           │                │
│  │  │arp_eng  │ │icmp_eng │ │ipv4_rx  │ │ipv4_tx  │           │                │
│  │  │(直接复用)│ │(直接复用)│ │(直接复用)│ │(直接复用)│           │                │
│  │  └─────────┘ └─────────┘ └─────────┘ └─────────┘           │                │
│  │  ┌──────────────────────────────────────────┐               │                │
│  │  │ tcp_toe.sv (核心状态机复用, 连接数 16→64) │               │                │
│  │  │ tcp_rx.sv / tcp_tx.sv (位宽适配)         │               │                │
│  │  └──────────────────────────────────────────┘               │                │
│  │  ┌─────────┐ ┌─────────┐                                    │                │
│  │  │udp_rx   │ │udp_tx   │  (直接复用, 位宽适配)              │                │
│  │  └─────────┘ └─────────┘                                    │                │
│  └──────────────────────────────────────────────────────────────┘                │
└─────────────────────────────────────────────────────────────────────────────────┘
```

> **架构图待决注记（2026-12-21，TR-2026-009 / P0-01）**：上图中独立"协议栈子系统"块（协议栈相关模块，文件清单见文末 CR）在本期 RTL 中不存在，顶层 `mac_10g_top.sv` 无该子系统端口。图示范围的处置见 [CR-2026-001-L3L4-Scope.md](CR-2026-001-L3L4-Scope.md)，**待用户批准**；本次不修改图示。

## 2.2 与 1G 架构的差异分析

| 架构层面 | MAC_1G | MAC_10G | 差异性质 | 影响范围 |
|---------|--------|---------|---------|---------|
| **物理层接口** | RGMII DDR (4-bit × 125MHz DDR) | XGMII SDR (64-bit × 156.25MHz) / USXGMII | **替代** | phy_adapt 重写、新增 xgmii_if |
| **PCS/PMA 层** | PHY 片外实现（如 DP83867） | 片内 10GBASE-R PCS（64B/66B+Scrambler+Gearbox） | **新增** | 新增 pcs_pma_wrapper |
| **MAC 数据位宽** | 8-bit @ 125MHz | 64-bit @ 156.25MHz | **升级** | tx/rx_engine、CRC32、FIFO 全部重写 |
| **MAC 时钟域** | gtx_clk (125MHz) | xgmii_clk (156.25MHz) + pcs_clk (322.265625MHz) | **新增域** | CDC 矩阵扩大 |
| **AXI-Stream 位宽** | 8-bit @ 125MHz | 64-bit @ 156.25MHz | **升级** | axis_if 重写、DMA 适配 |
| **CAM 条目** | 4 条目 | 32 条目 | **扩展** | addr_filter 并行匹配逻辑 |
| **VLAN** | 不支持 | 802.1Q C-VLAN + Q-in-Q | **新增** | 新增 vlan_processor |
| **流控** | PAUSE 基本流控 | PAUSE + PFC 优先级流控（8 Class） | **升级** | flow_ctrl 重写 |
| **MDIO** | Clause 22 | Clause 22 + Clause 45 | **扩展** | mdio_master 协议扩展 |
| **中断源** | 4 个 | 8+ 个 | **扩展** | irq_gen 扩展 |
| **TCP 连接数** | 16 | 64 | **扩展** | tcp_toe per-conn 数组化 |
| **统计计数器** | 32-bit | 40-bit+，含快照 | **扩展** | stats_block 重写 |
| **PRBS/环回** | 不支持 | PRBS-7/15/31 + 三级环回 | **新增** | 新增 prbs_gen_chk、loopback_ctrl |
| **AXI-Lite 地址空间** | 12-bit (4KB) | 16-bit (64KB) | **扩展** | csr_reg 地址译码 |
| **FIFO 深度** | TX: 2048 / RX: 20480 | TX: 8192 / RX: 16384 | **扩大** | BRAM 资源增加 |
| **CDC 模块** | 直接复用（代码不变） | 直接复用（仅参数调整） | **复用** | — |
| **可靠性模块** | WDT/过温/时钟监控 | 直接复用 | **复用** | — |

## 2.3 子系统划分与职责

| 子系统 | 顶层/接口模块 | 核心职责 | 时钟域 | 关键设计约束 |
|--------|-------------|---------|--------|-------------|
| **MAC 核心子系统** | mac_10g_top.sv | L2 MAC 帧收发、流控、地址过滤、VLAN、CRC32、统计 | xgmii_clk (156.25MHz) | 64-bit 数据通路，6.4ns 周期 |
| **PHY 适配子系统** | phy_adapt_10g.sv + xgmii_if.sv | XGMII 控制字符编解码、USXGMII GTH 接口适配、PHY 模式切换 | xgmii_clk | 模式切换通过 `PHY_MODE` 参数 |
| **PCS/PMA 子系统** | pcs_pma_wrapper.sv | 64B/66B 编码、Scrambler、Gearbox、弹性缓冲、块同步监控 | pcs_clk (322.265625MHz) | 集成自研64B/66B编解码器、加扰器/解扰器、Gearbox、块同步FSM、BER监测器、弹性缓冲，通过GTY收发器对接SerDes |
| **TCP/IP 协议栈子系统** | tcp_udp_ip.sv / l3_stack.sv | L3 ARP/ICMP/IPv4 + L4 TCP/UDP 协议处理 | s_axi_aclk (数据路径经 CDC 后由 xgmii_clk 域处理) | 复用 1G 核心状态机，连接数 16→64 |
| **管理子系统** | csr_reg.sv + axi_lite_if.sv + mdio_master.sv + irq_gen.sv | AXI4-Lite CSR 访问、MDIO PHY 管理、中断聚合 | s_axi_aclk (100MHz) | 寄存器空间 64KB，含 1G 兼容区 |
| **可靠性子系统** | thermal_protect.sv + wdt_heartbeat_monitor.sv + clock_monitor.sv + reset_sync.sv | 过温保护、WDT、时钟监控、复位管理 | 混合域（各模块独立时钟域） | 直接复用 1G 代码，failsafe 默认值 |
| **CDC 桥接子系统** | cdc_async_fifo.sv + cdc_sync_2ff.sv + cdc_handshake_sync.sv | 所有跨时钟域数据和控制信号同步 | 所有域间 | Gray 码 FIFO + Handshake + 2-FF 三级体系 |

### 2.3.1 子系统间接口关系

```
┌──────────┐  AXI-Lite (32-bit)  ┌──────────┐
│ 管理子系统 │◄───────────────────►│ MAC 核心  │
│  (100MHz) │  CSR r/w            │ (156.25) │
└─────┬─────┘                     └────┬─────┘
      │ MDIO (C22/C45)                 │ AXI-Stream (64-bit)
      ▼                                ▼
┌──────────┐                     ┌──────────┐
│ PHY/SerDes│                     │ TCP/IP   │
│ 管理      │                     │ 协议栈   │
└──────────┘                     └──────────┘
                                        ▲
                                        │ AXI-Stream (64-bit)
                                        │
┌──────────┐  XGMII (64-bit)   ┌──────────┐
│ PHY 适配 │◄─────────────────►│ MAC 核心  │
│ 子系统   │                    │ 子系统    │
└────┬─────┘                    └──────────┘
     │ PCS I/F (66-bit)
     ▼
┌──────────┐
│ PCS/PMA  │
│ 子系统   │
└────┬─────┘
     │ Serial
     ▼
┌──────────┐
│ GTH/GTY  │
│ SerDes   │
└──────────┘
```


# 第 3 章：模块层次关系

## 3.1 完整模块层次树

> 标识：`[复用]`=直接复用 1G 代码；`[修改]`=基于 1G 修改；`[新增]`=全新设计

```
mac_10g_top                                        [修改] 扩展自 mac_1g_top
│
├── [CDC + 复位层]
│   ├── reset_sync (×4)                            [复用] 扩展为 4 实例
│   │   └── xgmii_clk / pcs_clk / s_axi_aclk / ref_clk 域
│   ├── clock_monitor                              [复用] 双向时钟丢失检测
│   │   └── xgmii_clk ↔ s_axi_aclk 互检
│   ├── cdc_async_fifo (×5)                        [复用] 参数化 FIFO
│   │   ├── tx_fifo：s_axi_aclk → xgmii_clk       73-bit × 8192
│   │   ├── rx_fifo：xgmii_clk → s_axi_aclk       74-bit × 16384
│   │   ├── tx_fifo_10g：xgmii → pcs              66-bit × 512 [新增]
│   │   ├── rx_fifo_10g：pcs → xgmii              66-bit × 512 [新增]
│   │   └── mdio_cdc_fifo：s_axi → mdio_clk       32-bit × 16
│   ├── cdc_sync_2ff (×20+)                        [复用] 单比特配置 CDC
│   └── cdc_handshake_sync (×6)                     [复用] 多比特原子传输
│       ├── cfg_sync（帧长/IFG/etc.）
│       ├── wdt_cfg_sync
│       ├── stats_sync
│       ├── pcs_cfg_sync [新增]
│       ├── vlan_cfg_sync [新增]
│       └── pfc_cfg_sync [新增]
│
├── [管理子系统]
│   ├── axi_lite_if                                [修改] 地址扩展到 16-bit
│   ├── csr_reg                                    [修改] 新增寄存器区域
│   ├── mdio_master                                [修改] +Clause 45 支持
│   ├── irq_gen                                    [修改] 4→8+ 中断源
│   ├── thermal_protect                            [复用] 三级过温保护
│   ├── wdt_heartbeat_monitor                      [复用] 双重 WDT
│   └── iss_lfsr                                   [修改] 扩展到 32-bit 种子
│
├── [MAC 核心层 — 发送路径]
│   ├── axis_if_tx                                 [修改] 8-bit→64-bit
│   │   └── tkeep[7:0] + tlast 处理
│   ├── tx_engine_10g                              [修改] 64-bit 帧组装
│   │   ├── crc32_gen_64b                          [新增] 64-bit 并行 CRC32
│   │   ├── preamble_gen                           [新增] 8 字节对齐前导码
│   │   └── FSM：IDLE→PREAMBLE→DATA→STALL→PADDING→FCS→IFG
│   ├── vlan_processor (tx 路径)                   [新增] VLAN Tag 插入
│   └── flow_ctrl_pfc (tx 路径)                    [新增] PAUSE/PFC 帧生成
│
├── [MAC 核心层 — 接收路径]
│   ├── axis_if_rx                                 [修改] 8-bit→64-bit
│   │   └── tkeep + frame_err 标记
│   ├── rx_engine_10g                              [修改] 64-bit 帧解析
│   │   ├── crc32_chk_64b                          [新增] 64-bit 并行 CRC32
│   │   ├── sfd_detect_64b                         [新增] 任意 byte-lane SFD
│   │   └── FSM：WAIT_SFD→CAPTURE→CHECK_FCS→GOOD/DROP
│   ├── vlan_processor (rx 路径)                   [新增] VLAN Tag 剥离+统计
│   ├── addr_filter_10g                            [修改] 4→32 CAM 并行
│   └── stats_block_10g                            [修改] 32→40 bit + 快照
│
├── [MAC 核心层 — 共用]
│   ├── loopback_ctrl                              [新增] 三级环回控制
│   └── prbs_gen_chk                               [新增] PRBS-7/15/31
│
├── [PHY 接口层]
│   ├── xgmii_if                                   [新增] XGMII 64-bit 接口
│   │   ├── txd[63:0] / txc[7:0] 收发
│   │   ├── 控制字符编码 (START/TERMINATE/ERROR/IDLE)
│   │   └── 帧间隙 IDLE 插入
│   ├── phy_adapt_10g                              [新增] PHY 模式适配
│   │   ├── XGMII 模式（直通+控制字符编解码）
│   │   └── USXGMII 模式（GTH wrapper）
│   └── pcs_pma_wrapper                            [新增] PCS/PMA 集成（全部自研）
│       ├── pcs_64b66b_enc                          64B/66B 编码器（Sync Header生成）
│       ├── pcs_64b66b_dec                          64B/66B 解码器（控制字符恢复）
│       ├── pcs_scrambler                           自同步加扰器（x^58+x^39+1 LFSR）
│       ├── pcs_descrambler                         自同步解扰器
│       ├── pcs_gearbox                             Gearbox 位宽转换（66↔32/40）
│       ├── pcs_block_sync                          块同步FSM（Clause 49 Fig 49-12）
│       ├── pcs_ber_monitor                         BER 滑动窗口监测器
│       ├── elastic_buffer_mgmt                     弹性缓冲管理
│       ├── pcs_status                              状态寄存器接口
│       └── reset_controller                        PCS 域复位控制
│
└── [TCP/IP 协议栈 — AXI-Stream 连接]
    ├── tcp_udp_ip (顶层)                          [修改] 位宽适配+连接数
    │   └── l3_stack                                [修改] 位宽适配
    │       ├── rx_parser                           [修改] EtherType 64-bit 解帧
    │       ├── rx_demux                            [复用] EtherType 解复用
    │       ├── arp_engine                          [复用] 4 条目 ARP Cache
    │       ├── ipv4_rx                             [复用] IPv4 头校验
    │       ├── ipv4_tx                             [复用] IPv4 组包
    │       ├── icmp_engine                         [复用] ICMP Echo Reply
    │       ├── eth_tx                              [修改] 64-bit 组帧
    │       ├── tx_arbiter                          [复用] ARP/IP 仲裁
    │       ├── l4_arbiter                          [复用] L4 仲裁
    │       ├── conn_table                          [修改] 连接数 16→64
    │       ├── tcp_toe                             [修改] 连接扩展+位宽适配
    │       │   ├── 核心状态机（直接复用 1G）
    │       │   ├── per-conn 上下文 16→64
    │       │   ├── RTT 计算（复用）
    │       │   └── 拥塞控制（复用）
    │       ├── tcp_rx / tcp_tx                     [修改] 位宽适配
    │       ├── udp_rx / udp_tx                     [修改] 位宽适配
    │       └── tcpudp_csr / tcpudp_irq / tcpudp_stats [修改]
    └── tcpudp_axi_lite                            [修改] 地址扩展
```

## 3.2 各模块简要功能描述

### 3.2.1 CDC + 复位层

| 模块 | 类型 | 功能摘要 |
|------|------|---------|
| `reset_sync` | [复用] | 异步复位同步释放，支持 4 个独立时钟域（xgmii_clk / pcs_clk / s_axi_aclk / ref_clk） |
| `clock_monitor` | [复用] | 双向时钟丢失检测：xgmii_clk 和 s_axi_aclk 互检，任意丢失触发告警 IRQ |
| `cdc_async_fifo` | [复用] | Gray 码异步 FIFO，参数化深度/位宽，FWFT show-ahead 读模式。10G 新增 xgmii↔pcs 通道 |
| `cdc_sync_2ff` | [复用] | 2-FF 同步器，用于单比特配置信号跨域（如 enable 信号），标注 `(* ASYNC_REG = "TRUE" *)` |
| `cdc_handshake_sync` | [复用] | req/ack 握手多比特原子传输，用于 CSR 配置（帧长/IFG/WDT/PCS/VLAN/PFC 等）跨 s_axi → xgmii 域 |

### 3.2.2 管理子系统

| 模块 | 类型 | 功能摘要 |
|------|------|---------|
| `axi_lite_if` | [修改] | AXI4-Lite 从接口协议转换。地址从 12-bit 扩展到 16-bit（64KB 空间），支持 AW/W/AR/B/R 五通道 |
| `csr_reg` | [修改] | 寄存器译码与多路复用。保持 1G 寄存器 0x404-0x638 兼容，新增从 0x640 开始的 10G 寄存器区 |
| `mdio_master` | [修改] | MDIO 主控。在 C22 基础上新增 C45 帧格式支持，操作码 `00`=C45 Address、`01`=C45 Write、`10`=C22、`11`=C45 Read+Addr |
| `irq_gen` | [修改] | 中断聚合。从 4 个中断源扩展到 8+ 个（TX/RX 错误、链路变化、WDT、过温、PCS 状态、PFC、PRBS 错误等），可选向量化输出 |
| `thermal_protect` | [复用] | 三级过温保护（告警@85℃/降频/关断@95℃），带 10℃ 迟滞，阈值 CSR 可配置 |
| `wdt_heartbeat_monitor` | [复用] | WDT 活动超时（1s 无心跳→复位）+ 异常活锁检测（窗口内重传超阈值→告警），心跳源接入 TCP 重传脉冲 |
| `iss_lfsr` | [修改] | 32-bit Fibonacci LFSR（多项式 x³²+x²²+x²+x+1），种子 CSR 可配置，用于 ISN 随机化 |

### 3.2.3 MAC 核心层 — 发送路径

| 模块 | 类型 | 功能摘要 |
|------|------|---------|
| `axis_if_tx` | [修改] | AXI-Stream 64-bit 发送接口。解析 tdata[63:0]/tkeep[7:0]/tlast/tuser，按 byte-lane 有效标志入 TX FIFO |
| `tx_engine_10g` | [修改] | 64-bit 帧组装引擎。8 态状态机继承 1G，升级为 8 字节对齐 preamble（`0xFB_55_55_55_55_55_55_D5`）、64-bit CRC32 并行生成、tkeep 驱动帧尾 |
| `crc32_gen_64b` | [新增] | 64-bit 并行 CRC32 生成器。两个周期处理 8 字节，多项式 `0xEDB88320`，用于 TX FCS 计算 |
| `preamble_gen` | [新增] | XGMII 前导码生成。首个 64-bit = `0xFB5555555555D5`（Start+6×55+SFD），后续 IDLE 为 `0x0707070707070707` |
| `vlan_processor(tx)` | [新增] | VLAN Tag 插入。在源 MAC 后插入 802.1Q Tag（TPID 0x8100 + TCI），支持 Q-in-Q（0x88A8 + 0x8100） |
| `flow_ctrl_pfc(tx)` | [新增] | PFC 帧生成。8 Class 独立流控，按 priority_enable 向量自动生成 PFC PAUSE 帧 |

### 3.2.4 MAC 核心层 — 接收路径

| 模块 | 类型 | 功能摘要 |
|------|------|---------|
| `axis_if_rx` | [修改] | AXI-Stream 64-bit 接收接口。从 RX FIFO 读取，生成 tdata/tkeep/tlast/tuser（frame_err）输出 |
| `rx_engine_10g` | [修改] | 64-bit 帧解析引擎。5 态状态机继承 1G，64-bit SFD 检测支持 0xD5 在任意 byte-lane（lane 0~7），CRC32 并行校验 |
| `crc32_chk_64b` | [新增] | 64-bit 并行 CRC32 校验器。含 FCS 4 字节累加，残余=0xDEBB20E3 为校验通过 |
| `sfd_detect_64b` | [新增] | 64-bit SFD 检测模块。扫描 `xc[7:0]` 控制位找到 START（`0xFB`）后定位紧随的 0xD5，输出帧起始 byte-lane 偏移 |
| `vlan_processor(rx)` | [新增] | VLAN Tag 剥离。检测 TPID 0x8100/0x88A8，提取 TCI 并统计（每 VLAN 包数+字节数），剥离后回写平滑帧 |
| `addr_filter_10g` | [修改] | MAC 地址过滤器。32 条目 CAM 并行匹配（从 4 扩展），支持通配符掩码，匹配结果编码为 5-bit match_id |
| `stats_block_10g` | [修改] | 统计计数器。每个计数器从 32-bit 扩展到 40-bit（避免 10G 下短时间溢出），支持快照（snapshot）瞬时冻结读取 |

### 3.2.5 MAC 核心层 — 共用

| 模块 | 类型 | 功能摘要 |
|------|------|---------|
| `loopback_ctrl` | [新增] | 三级环回控制。Level-1（PCS 近端环回）、Level-2（XGMII TX→RX 环回）、Level-3（AXI-Stream TX→RX 远端环回），CSR 选择模式 |
| `prbs_gen_chk` | [新增] | PRBS 生成器和校验器。支持 PRBS-7/15/31 三种多项式，用于 PHY 链路 BER 测试，带错误计数器和锁定指示 |

### 3.2.6 PHY 接口层

| 模块 | 类型 | 功能摘要 |
|------|------|---------|
| `xgmii_if` | [新增] | XGMII 64-bit 接口。将 MAC 数据流编码为 XGMII 64-bit data+8-bit control 通道，插入 IDLE 字符（0x07）填充帧间隙 |
| `phy_adapt_10g` | [新增] | PHY 模式适配。通过 `PHY_MODE` 参数在 XGMII 直通模式和 USXGMII GTH wrapper 模式间切换 |
| `pcs_pma_wrapper` | [新增] | PCS/PMA 集成 wrapper。全部自研，无外部IP依赖。集成自研64B/66B编解码器、自同步加扰器/解扰器、Gearbox位宽转换、块同步FSM、BER监测器、弹性缓冲管理，通过GTY SerDes对接光纤接口 |

### 3.2.7 TCP/IP 协议栈

| 模块 | 类型 | 功能摘要 |
|------|------|---------|
| `tcp_udp_ip` / `l3_stack` | [修改] | 协议栈顶层。数据位宽从 8-bit 适配为 64-bit，内部协议引擎保持 8-bit 处理后再打包 |
| `rx_parser` | [修改] | RX 帧解析。适配 64-bit 输入解析 EtherType/IP 头，内部维持字节流处理 |
| `arp_engine` / `icmp_engine` / `ipv4_rx` / `ipv4_tx` | [复用] | L3 协议引擎。与速率无关，直接复用 1G 代码 |
| `tcp_toe` | [修改] | TCP 卸载引擎。核心状态机及 RTT/拥塞算法直接复用 1G，per-conn 数组从 16 扩展到 64，TX/RX 缓冲从 8KB 扩展到 32KB |
| `conn_table` | [修改] | 连接查找表。4 元组哈希查找，条目数 16→64，哈希算法复用（ADD 折叠防止端口对称抵消） |
| `tcp_rx` / `tcp_tx` / `udp_rx` / `udp_tx` | [修改] | 协议收发模块。位宽从 8-bit 适配为 64-bit，checksum 计算适配 |
| `eth_tx` | [修改] | 以太网帧组包。适配 64-bit MAC 头/Preamble 生成 |
| `tx_arbiter` / `l4_arbiter` / `rx_demux` | [复用] | 仲裁和解复用模块。逻辑与位宽和速率无关，直接复用 |

## 3.3 模块间接口关系图

### 3.3.1 数据流接口（TX 方向）

```
axis_if_tx ──(73-bit FIFO写)──► cdc_async_fifo(tx) ──(73-bit FIFO读)──► tx_engine_10g
                                                        xgmii_clk 域
                                                                         │
                                                                         │ 64-bit data + tkeep + tlast
                                                                         ▼
                                              ┌──────────────────────────┴────────┐
                                              │                                     │
                                    vlan_processor(tx)                    flow_ctrl_pfc(tx)
                                    (VLAN Tag 插入)                      (PFC PAUSE 帧插入)
                                              │                                     │
                                              └──────────────────────────┬────────┘
                                                                         │
                                                                         ▼
                                                                    xgmii_if
                                                              (控制字符编码)
                                                                         │
                                                                         │ txd[63:0] + txc[7:0]
                                                                         ▼
                                                                  phy_adapt_10g
                                                              (模式选择直通/GTH)
                                                                         │
                                                                         ▼
                                                                 pcs_pma_wrapper
                                                              (64B/66B→Scrambler→Gearbox)
                                                                         │
                                                                         ▼
                                                                   GTH SerDes
```

### 3.3.2 数据流接口（RX 方向）

```
GTH SerDes
      │
      ▼
pcs_pma_wrapper
(Block Sync→Descrambler→64B/66B Decode→Elastic Buffer)
      │
      │ rxd[63:0] + rxc[7:0]
      ▼
phy_adapt_10g
(模式选择)
      │
      ▼
xgmii_if
(控制字符解码, SFD 定位)
      │
      ▼
rx_engine_10g ◄── sfd_detect_64b (byte-lane 偏移)
      │            crc32_chk_64b (并行校验)
      │
      ├──► vlan_processor(rx) (Tag 剥离)
      ├──► addr_filter_10g (CAM 匹配)
      ├──► stats_block_10g (统计更新)
      └──► flow_ctrl_pfc(rx) (PFC 帧识别)
      │
      │ 73-bit (data + frame_err + tkeep)
      ▼
cdc_async_fifo(rx) ──(xgmii_clk→s_axi_aclk)──► axis_if_rx ──► TCP/IP 协议栈
```

### 3.3.3 控制流接口

```
                ┌──────────────────────────────────────┐
                │         s_axi_aclk (100MHz)           │
                │                                      │
                │  axi_lite_if ◄─► csr_reg             │
                │       │              │                │
                │       │     ┌────────┼────────┐       │
                │       │     │        │        │       │
                │       ▼     ▼        ▼        ▼       │
                │   mdio_master  irq_gen  thermal  wdt  │
                │       │         │       protect  hb   │
                │       │         │        │        │   │
                └───────┼─────────┼────────┼────────┼───┘
                        │         │        │        │
          ┌─────────────┼─────────┼────────┼────────┼───────────┐
          │             │         │        │        │           │
          │    ┌────────┴─────────┴────────┴────────┴──┐        │
          │    │       cdc_handshake_sync (×6)          │        │
          │    └────────────────┬──────────────────────┘        │
          │                     │                               │
          │         xgmii_clk (156.25MHz)                       │
          │                     │                               │
          │    ┌────────────────┴────────────────────┐         │
          │    │       cdc_sync_2ff (×20+)            │         │
          │    └────────────────┬────────────────────┘         │
          │                     │                               │
          │    ┌────────────────┴────────────────────┐         │
          │    │    tx_engine / rx_engine / 各模块    │         │
          │    └─────────────────────────────────────┘         │
          │                                                     │
          │  pcs_clk (322.265625MHz)                            │
          │    ┌─────────────────────────────────────┐         │
          │    │    pcs_pma_wrapper                   │         │
          │    │    (PCS 状态寄存器经 CDC 回传管理域) │         │
          │    └─────────────────────────────────────┘         │
          └─────────────────────────────────────────────────────┘
```


# 第 4 章：时钟域设计

## 4.1 10G 时钟域规划

MAC_10G 相比 MAC_1G 新增多个时钟域，用户逻辑可见时钟合计 6 个（不含 GTY 内部 CDR 恢复时钟）：

| 时钟域 | 频率 | 周期 | 来源 | 用途 | 说明 |
|--------|------|------|------|------|------|
| **s_axi_aclk** | 100 MHz | 10.0 ns | PS/板载振荡器 | 管理接口（AXI-Lite CSR 读写、MDIO、中断） | 继承 1G 设计，频率不变 |
| **xgmii_clk** | 156.25 MHz | 6.4 ns | 板载振荡器或 PLL | MAC 核心数据通路（TX/RX Engine、XGMII、VLAN、流控） | 1G 的 gtx_clk (125MHz) 升级，频率 = 10G ÷ 64-bit |
| **pcs_clk** | 322.265625 MHz | 3.103 ns | GT TXOUTCLK 经 BUFG_GT（DIV=1）派生 | PCS/PMA 内部处理（64B/66B、Scrambler、Gearbox） | 10G 新增域，频率 = 10.3125G ÷ 32（Gearbox 32-bit 接口） |
| **rxusrclk2** | 322.265625 MHz | 3.103 ns | GT RXOUTCLK 经 BUFG_GT（DIV=1）派生 | GT RX 用户时钟（已引出，当前未作 PCS 工作时钟） | MI-065-CR 新增；RX 侧 ppm 差由 GT 内部 RX buffer 吸收 |
| **ref_clk** | 156.25 MHz | 6.4 ns | 专用晶振 | GTH Quad 参考时钟输入 | 用于 SerDes PLL 锁定，±100ppm 精度要求 |
| **gty_cdr_clk** | — | — | GTY CDR 恢复 | GTY RX CDR 从串行数据恢复的时钟 | 内部使用，用户逻辑不可见但 CDC 策略应关注 |

> **注意**：xgmii_clk 和 ref_clk 虽然频率相同（156.25MHz），但来自不同时钟源（xgmii_clk 来自 PLL/振荡器，ref_clk 来自专用晶振），必须视为独立时钟域。此外，GTY CDR 恢复时钟（gty_cdr_clk）虽由 GTY 内部管理，但在 CDC 策略评估中应予以关注。
>
> **块率（0012）**：10.3125 Gbps ÷ 66 bit ≈ 156.25 M blocks/s，与 xgmii_clk 156.25 MHz **一字一块**严格对应；TX 编码器只输出单块（不再隔拍注入零块），PCS 侧 66×156.25M 与 Gearbox 32×322.265625M 收支平衡，正常速率下不得出现 gearbox TX 溢出。
>
> **MI-065-CR 实际域数**：PCS 域时钟不再取板级 `pcs_clk`，而由 GT `TXOUTCLK`（TXOUTCLKSEL=TXOUTCLKPMA）经 `BUFG_GT`（DIV=1）产生 `txusrclk2` = 322.265625 MHz，并同时作为 PCS 工作时钟；`RXOUTCLK` 经第二个 `BUFG_GT` 产生 `rxusrclk2`（已引出，本批未作为工作时钟）。因此综合/实现阶段真实时钟为：`s_axi_aclk` / `xgmii_clk` / `txusrclk2`(=pcs 域) / `rxusrclk2` / `gt_refclk` / `gty_cdr_clk`（内部）共 6 个；`pcs_clk` 端口仅用于 XSIM 仿真分支。

## 4.2 时钟域架构图

```
                    ┌──────────────────────┐
                    │  板载 156.25MHz 晶振  │
                    │  (SerDes 参考时钟)     │
                    └──────────┬───────────┘
                               │ ref_clk
                               ▼
                    ┌──────────────────────┐
                    │  GTH Quad PLL (CPLL) │
                    │  锁定到 ref_clk       │
                    │  输出: pcs_clk       │
                    │  322.265625 MHz      │
                    └──────────┬───────────┘
                               │ pcs_clk (3.103ns)
                               ▼
          ┌────────────────────────────────────────────┐
          │          PCS/PMA 时钟域                      │
          │  ┌──────────────────────────────────────┐  │
          │  │ pcs_pma_wrapper                       │  │
          │  │  ┌─────────┐  ┌─────────┐            │  │
          │  │  │64B/66B  │  │Gearbox  │            │  │
          │  │  │Codec    │  │66↔32/40│            │  │
          │  │  └─────────┘  └─────────┘            │  │
          │  │       │             │                 │  │
          │  │  ┌────┴─────────────┴────┐           │  │
          │  │  │ Elastic Buffer        │           │  │
          │  │  │ (xgmii_clk ↔ pcs_clk)│           │  │
          │  │  └───────────┬───────────┘           │  │
          │  └──────────────┼───────────────────────┘  │
          └─────────────────┼──────────────────────────┘
                            │ CDC: xgmii ↔ pcs (弹性缓冲)
                            │
          ┌─────────────────┼──────────────────────────┐
          │                 │ pcs_clk_domain_if         │
          │     xgmii_clk   │ (66-bit data)             │
          │     (6.4ns)     ▼                           │
          │  ┌──────────────────────────────────────┐  │
          │  │          MAC 核心时钟域                │  │
          │  │  ┌───────┐  ┌───────┐  ┌─────────┐  │  │
          │  │  │tx_eng │  │rx_eng │  │xgmii_if │  │  │
          │  │  │_10g   │  │_10g   │  │         │  │  │
          │  │  └───┬───┘  └───┬───┘  └─────────┘  │  │
          │  │      │          │                     │  │
          │  │  ┌───┴──────────┴────────────┐       │  │
          │  │  │   TX Async FIFO            │       │  │
          │  │  │   RX Async FIFO            │       │  │
          │  │  │   (s_axi_aclk ↔ xgmii_clk)│       │  │
          │  │  └────────────┬───────────────┘       │  │
          │  └───────────────┼───────────────────────┘  │
          └──────────────────┼──────────────────────────┘
                             │ CDC: s_axi ↔ xgmii
                             │ (异步 FIFO + 同步器)
                             │
          ┌──────────────────┼──────────────────────────┐
          │  s_axi_aclk      │                           │
          │  (10.0ns)        ▼                           │
          │  ┌──────────────────────────────────────┐  │
          │  │        管理时钟域                      │  │
          │  │  ┌───────┐ ┌───────┐ ┌───────────┐  │  │
          │  │  │axi_lite│ │csr_reg│ │mdio_master│  │  │
          │  │  │  _if   │ │       │ │           │  │  │
          │  │  └───────┘ └───────┘ └───────────┘  │  │
          │  │  ┌───────┐ ┌───────┐                │  │
          │  │  │irq_gen│ │thermal│                │  │
          │  │  │       │ │protect│                │  │
          │  │  └───────┘ └───────┘                │  │
          │  └──────────────────────────────────────┘  │
          └─────────────────────────────────────────────┘
```

> **频率关系**：xgmii_clk (156.25) : s_axi_aclk (100) = 1.5625 : 1，即每 100 个 s_axi_aclk 周期对应 156.25 个 xgmii_clk 周期。

## 4.3 CDC 策略矩阵

| 编号 | CDC 路径 | 方向 | 信号类型 | 位宽 | CDC 方法 | FIFO/同步器参数 | 设计依据 |
|------|---------|------|---------|------|---------|---------------|---------|
| C01 | s_axi_aclk → xgmii_clk | TX 数据流 | AXI-Stream 数据 + tkeep + tlast | 73-bit (64 data + 8-bit keep + 1-bit tlast) | `cdc_async_fifo` (FWFT) | 深度 8192 (distributed RAM) | 最坏背压 + 时钟比 + margin（见 §5.4） |
| C02 | xgmii_clk → s_axi_aclk | RX 数据流 | MAC 帧数据 + tkeep + tlast + tuser | 74-bit (64 data + 8 keep + 1 tlast + 1 tuser) | `cdc_async_fifo` (BRAM) | 深度 16384 (BRAM) | 线速 + 100µs 背压窗口（见 §5.4.2，MI-067 收敛） |
| C03 | xgmii_clk ↔ pcs_clk | PCS 数据流 | 66-bit 编码数据块 | 66-bit | `cdc_async_fifo` + Elastic Buffer | 深度 512 FIFO + EB ±16 字 | ±100ppm 补偿、Xilinx IP 弹性缓冲 |
| C04 | s_axi_aclk → xgmii_clk | 多比特配置 | CSR 配置数据 | 38/33/64-bit | `cdc_handshake_sync` | req/ack 握手，3 级流水 | P0-02 经验：多比特必须原子传输，防总线撕裂 |
| C05 | s_axi_aclk → ref_clk | PLL 锁定状态 | lock 指示 | 1-bit | `cdc_sync_2ff` | 2-FF (ASYNC_REG) | 电平信号，2-FF 防亚稳态 |
| C06 | 各域 → s_axi_aclk | 中断源 | irq 脉冲信号 | 1-bit | 脉冲展宽 + `cdc_sync_2ff` + 边沿检测 | 源域展宽 ≥3 周期 → 2-FF → 边沿还原 | P0-04 经验：防脉冲丢失 |
| C07 | s_axi_aclk → 各域 | 复位释放 | rstn 电平 | 1-bit | `reset_sync` (异步复位同步释放) | 每个独立时钟域 1 个实例 | UG949 推荐，V5-P1-14 经验 |
| C08 | xgmii_clk → s_axi_aclk | PCS 状态 | 块同步/错误状态 | 8-bit | `cdc_handshake_sync` | 单条握手通道 | 状态字更新频率低（ms 级） |
| C09 | pcs_clk → s_axi_aclk | PCS 统计 | 错误计数器 | 32-bit | `cdc_handshake_sync` | 定期快照握手 | 低频率统计读取 |
| C10 | s_axi_aclk → pcs_clk | PCS 复位控制 | 复位请求 | 1-bit | `cdc_sync_2ff` (展宽) | 源域展宽至 ≥10 周期 | 保证目的域采到 |
| C11 | s_axi_aclk → xgmii_clk | 单比特使能 | tx_enable/rx_enable/jumbo_en | 1-bit | `cdc_sync_2ff` | 2-FF | 继承 1G 方案 |
| C12 | s_axi_aclk → xgmii_clk | PRBS 控制 | prbs_mode/prbs_en | 3-bit | `cdc_sync_2ff` | 2-FF | 新增 10G 功能 |
| C13 | s_axi_aclk → xgmii_clk | 环回控制 | loopback_mode | 2-bit | `cdc_sync_2ff` | 2-FF | 新增 10G 功能 |
| C14 | s_axi_aclk → pcs_clk | PCS 配置 | PCS CSR 写 | 32-bit | `cdc_handshake_sync` | 握手通道 | 通过 MDIO 间接访问为主 |
| C15 | xgmii_clk → s_axi_aclk | WDT 心跳 | 活动/重传脉冲 | 2-bit | 脉冲展宽 + 2-FF | 源域 16 周期脉冲 → 2-FF | V7-P1-02 经验 |

> 说明：TX 条目 = 64-bit data + 8-bit keep + 1-bit tlast = 73 bit；RX 条目在 P1-05 后增加 1-bit `tuser` 整帧丢弃标志，为 64 data + 8 keep + 1 tlast + 1 tuser = 74 bit。对应 RTL `rtl/interface/axis_if_tx.sv:12`（73）与 `rtl/interface/axis_if_rx.sv:12`（74）。**修正（2026-12-21，TR-2026-009 / P2-08）**：原文 C01/C02 行括注写作"64 data + 8 meta"（64+8=72，与 73 位自相矛盾），此处按 RTL 改为 keep/tlast/tuser 明示；TX 总位宽 73、RX 总位宽 74。

### 4.3.1 与 1G CDC 矩阵的差异

| 差异项 | 1G (3 域) | 10G (4 域) | 变化 |
|--------|----------|-----------|------|
| 时钟域数量 | 3（gtx_clk / s_axi_aclk / rgmii_rxc） | 4（xgmii_clk / s_axi_aclk / pcs_clk / ref_clk） | +1 |
| CDC 通道总数 | 9 | 15 | +6 |
| 异步 FIFO 实例 | 2（TX / RX） | 5（TX / RX / PCS-TX / PCS-RX / MDIO） | +3 |
| Handshake 同步器 | 3 | 6 | +3 |
| 2-FF 同步器 | ~10 | ~20 | +10 |
| PCS 域 CDC | 无（RGMII 在 gtx 域内） | FIFO+弹性缓冲+2-FF | 新增 |
| ref_clk 域 CDC | 无 | 2-FF 锁状态 | 新增 |

## 4.4 CDC 通道的 FIFO 深度/同步器选型依据

### 4.4.1 TX 异步 FIFO（C01：s_axi_aclk → xgmii_clk）

**场景**：软件通过 DMA 以 100MHz 域发送 AX-I Stream 数据，经 FIFO 进入 156.25MHz 域进行 MAC 封装和发送。

**深度计算**（详见图 5.4 节）：

取决于写时钟（100MHz × 64-bit = 6.4Gbps）和读时钟（156.25MHz × 64-bit = 10Gbps）的速率差：
- 写入速率 6.4 Gbps < 读取速率 10 Gbps → FIFO 趋向空
- FIFO 深度 = 读写抖动缓冲 + 最大帧缓冲
- 估算值：8192 条目（73-bit），使用 distributed RAM（匹配 FWFT show-ahead 模式）

### 4.4.2 RX 异步 FIFO（C02：xgmii_clk → s_axi_aclk）

**场景**：MAC 以 156.25MHz × 64-bit（10Gbps）接收数据，通过 FIFO 缓冲后以 100MHz × 64-bit（6.4Gbps）读出。这是**快速写入、慢速读出**场景，需要大容量缓冲防止溢出。

**深度计算**（详见图 5.4 节）：
- 线速 10Gbps 持续写 → 读只有 6.4Gbps
- 需求深度 = 最大帧 × (1 - 读速率/写速率) × 安全因子
- = 16384 字节 ÷ 8 字节/拍 × (1 - 6.4/10) × 1.5
- ≈ 2048 × 0.36 × 1.5 ≈ 1106 条目 → 取 2048 条目
- 但考虑到背压延迟响应（100µs 窗口）和最大帧，实际取 **16384 条目（BRAM）**（MI-067 由 65536 收敛，核算见 §5.4.2）

### 4.4.3 PCS 异步 FIFO（C03：xgmii_clk ↔ pcs_clk）

**场景**：XGMII 域（156.25MHz，64-bit）与 PCS 域（322.265625MHz，32-bit 或 66-bit）的跨时钟域数据交换。

- xgmii_clk 侧：156.25MHz × 64-bit = 10Gbps
- pcs_clk 侧：322.265625MHz × 32-bit = 10.3125Gbps（含 64B/66B 开销）
- FIFO 深度：512 条目（66-bit），配合 Xilinx IP 弹性缓冲（±16 字 idle insert/delete）

### 4.4.4 Handshake 同步器选型

继承 1G 的 `cdc_handshake_sync` 设计（P0-02 整改成果），用于多比特配置信号原子传输：
- req/ack 握手协议
- 数据在 req 拉高时锁存到跨域寄存器
- 目的域采样 req 后锁存数据、拉高 ack
- 源域见 ack 后拉低 req，完成一次传输
- 每次传输延迟 = 2 × (源域周期 + 目的域周期) ≈ 最大 33ns

### 4.4.5 脉冲展宽 CDC 选型

中断源信号（C06）使用脉冲展宽 + 2-FF + 边沿检测三段式 CDC（P0-04 经验）：
1. 源域：将单周期脉冲展宽为 ≥ 3 个目的域周期（如 s_axi_aclk 目的域 → 展宽 ≥ 30ns = 3 × 10ns，但实际展宽至 ≥ 16 个源域周期以确保）
2. 2-FF 同步到目的域
3. 目的域：边沿检测还原单周期脉冲


# 第 5 章：数据通路设计

## 5.1 TX 数据路径（发送方向）

### 5.1.1 逐级数据流

```
s_axi_aclk (100MHz)                     xgmii_clk (156.25MHz)               pcs_clk (322.265625MHz)
═══════════════════                     ═════════════════════               ═══════════════════════

AXI-Stream DMA                                                                                
  │                                                                                            
  │ 64-bit data + tkeep[7:0] + tlast + tuser                                                   
  ▼                                                                                            
┌──────────┐                                                                                   
│axis_if_tx │──┐                                                                                
│(拼接成73-bit)│ 写入 (100MHz)                                                                  
└──────────┘  │                                                                                
              ▼                                                                                
     ┌────────────────┐                                                                        
     │ TX Async FIFO  │                                                                        
     │ (73-bit × 8192)│──► 读出 (156.25MHz)     ┌──────────────────┐                           
     │ s_axi→xgmii CDC│                         │ process at        │                           
     └────────────────┘                         │ 156.25MHz        │                           
              │                                  │ 8-byte/cycle      │                           
              ▼                                  │ throughput:10Gbps │                           
     ┌────────────────┐                         └──────────────────┘                           
     │  tx_engine_10g  │                                                                        
     │  ┌────────────┐ │                                                                        
     │  │preamble_gen│ │→ 插入 8B Preamble (FB_55_55_55_55_55_D5)                             
     │  ├────────────┤ │                                                                        
     │  │crc32_gen   │ │→ 64-bit 并行 CRC32 生成, 追加 4B FCS                                  
     │  │   _64b     │ │                                                                        
     │  ├────────────┤ │                                                                        
     │  │padding     │ │→ 帧 < 60B 补零到 60B (min_frame_len 可配置)                           
     │  ├────────────┤ │                                                                        
     │  │STALL logic │ │→ FIFO 短暂空时等待重填 (默认 64 周期超时降级)                         
     │  └────────────┘ │                                                                        
     └────────┬────────┘                                                                        
              │ 64-bit data + 8-bit byte_valid (tkeep)                                          
              ▼                                                                                
     ┌────────────────┐                                                                        
     │  vlan_processor │→ 条件性插入 802.1Q Tag (在源 MAC 后 12B 位置)                         
     │     (tx)       │                                                                        
     └────────┬────────┘                                                                        
              │                                                                                
     ┌────────┴────────┐                                                                        
     │ flow_ctrl_pfc   │→ 当 PFC 触发时替代正常数据流，插入 PFC PAUSE 帧                       
     │    (tx)         │                                                                        
     └────────┬────────┘                                                                        
              │                                                                                
     ┌────────┴────────┐                                                                        
     │   xgmii_if      │→ 编码为 txd[63:0] + txc[7:0]                                          
     │                 │  txc=0xFF: START, txc=0xFE: TERM (含 tkeep)                           
     │                 │  IDLE 填充 txc=0xFF, txd=0x07070707_07070707                          
     └────────┬────────┘                                                                        
              │ XGMII 64-bit data + 8-bit control                                               
              ▼                                                                                
     ┌────────────────┐                                                                        
     │ phy_adapt_10g   │→ PHY_MODE 参数选择:                                                    
     │                 │  XGMII: 直通到 PCS wrapper                                            
     │                 │  USXGMII: 通过 GTH wrapper 接口                                       
     └────────┬────────┘                                                                        
              │ 66-bit block                                                      
              ▼                                                                                
              ┌──────────────────────────────┐                                               
              │       pcs_pma_wrapper         │                                               
              │  ┌──────────┐                 │                                               
              │  │64B/66B   │→ 64-bit→66-bit  │  322.265625MHz                                
              │  │Encoder   │  加同步头 01/10  │                                               
              │  ├──────────┤                 │                                               
              │  │Scrambler │→ 多项式扰码      │                                               
              │  │x^58+x^39+1│                 │                                               
              │  ├──────────┤                 │                                               
              │  │ Gearbox  │→ 66→32/40-bit   │                                               
              │  │ 66→32/40 │  调节到 SerDes  │                                               
              │  └──────────┘                 │                                               
              └──────────────┬───────────────┘                                               
                             │ 32/40-bit parallel                                            
                             ▼                                                               
                    ┌────────────────┐                                                        
                    │  GTH/GTY TX     │→ 串行 10.3125 Gbps                                    
                    │  Transceiver    │                                                       
                    └────────────────┘                                                        
```

### 5.1.2 数据位宽转换节点（TX）

| 节点 | 输入格式 | 输出格式 | 转换逻辑 | 位置 |
|------|---------|---------|---------|------|
| **N1: AXI-S → FIFO** | 64-bit data + tkeep[7:0] + tlast | 73-bit FIFO 条目 (64 data + 8 keep + 1 tlast) | axis_if_tx 将 tkeep/tlast 打包到高位 | s_axi_aclk 域 |
| **N2: FIFO → Engine** | 73-bit FIFO 条目 | 64-bit data + 8-bit byte_valid | tx_engine_10g 解包，byte_valid[tkeep] 驱动 padding/FCS | xgmii_clk 域 |
| **N3: Engine → XGMII** | 64-bit data + 8-bit byte_valid / tkeep | txd[63:0] + txc[7:0] | xgmii_if 编码：byte_valid[7:0] → txc 控制位 (1=data, 0=ctrl) + START/TERM/IDLE 控制字符 | xgmii_clk 域 |
| **N4: XGMII → PCS** | txd[63:0] + txc[7:0] | 66-bit 编码块 | pcs_pma_wrapper 64B/66B 编码：加 2-bit sync header (01=Data, 10=Control) | xgmii→pcs CDC |

## 5.2 RX 数据路径（接收方向）

### 5.2.1 逐级数据流

```
           pcs_clk (322.265625MHz)          xgmii_clk (156.25MHz)             s_axi_aclk (100MHz)
           ═══════════════════════          ═════════════════════             ════════════════════

  GTH/GTY RX                                                                                    
  Transceiver                                                                                    

串行 10.3125 Gbps                                                                                
     │                                                                                          
     ▼                                                                                          
┌──────────────────────────────────┐                                                            
│        pcs_pma_wrapper            │                                                            
│  ┌──────────┐                     │                                                            
│  │ Gearbox  │← 32/40→66-bit      │                                                            
│  │ 32/40→66 │                     │                                                            
│  ├──────────┤                     │                                                            
│  │Descramb- │← 多项式解扰         │                                                            
│  │ler       │                     │                                                            
│  ├──────────┤                     │                                                            
│  │64B/66B   │← 块同步→66→64-bit  │                                                            
│  │Decoder   │  校验 sync header   │                                                            
│  ├──────────┤                     │                                                            
│  │ Elastic  │← 插入/删除 IDLE     │                                                            
│  │ Buffer   │  ±100ppm 补偿       │                                                            
│  └────┬─────┘                     │                                                            
└───────┼───────────────────────────┘                                                            
        │ 66-bit block                                                                          
        ▼                                                                                      
┌───────────────────┐                                                                           
│  phy_adapt_10g     │→ 模式选择 (XGMII 直通 / USXGMII GTH I/F)                                
└────────┬──────────┘                                                                           
         │ XGMII 64-bit data + 8-bit control                                                    
         ▼                                                                                      
┌───────────────────┐                                                                           
│  xgmii_if (RX)     │→ 解码 txc[7:0] 控制字符:                                                
│                    │  txc=0xFF: START/IDLE, txc=0xFE: TERM,                                  
│                    │  txc[i]=1: data byte, txc[i]=0: ctrl byte                               
│                    │  从 txc 生成 byte_valid (tkeep)                                          
└────────┬──────────┘                                                                           
         │ 64-bit data + 8-bit byte_valid                                                       
         ▼                                                                                      
┌───────────────────┐                                                                           
│  sfd_detect_64b    │→ 扫描控制字符找 START (0xFB) → 定位紧随的 SFD (0xD5)                    
│                    │  输出 byte-lane 偏移 [2:0]                                               
└────────┬──────────┘                                                                           
         │                                                                                      
┌────────┴──────────┐                                                                           
│  rx_engine_10g     │→ 状态机: WAIT_SFD → CAPTURE → CHECK_FCS → GOOD/DROP                    
│  ┌──────────────┐  │  从 sfd_detect 获取起始 lane，从 CAPTURE 收集完整帧                      
│  │crc32_chk_64b │  │  含 FCS 4B 累加校验                                                     
│  └──────────────┘  │                                                                          
└────────┬──────────┘                                                                           
         │ 64-bit data + byte_valid + frame_err                                                 
         ├─────────────────────┬─────────────────────┬──────────────────┐                      
         ▼                     ▼                     ▼                  ▼                      
┌──────────────┐  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐                       
│vlan_processor│  │addr_filter   │  │stats_block   │  │flow_ctrl_pfc │                       
│   (rx)       │  │   _10g       │  │   _10g       │  │    (rx)      │                       
│Tag剥离+统计  │  │32 CAM 并行   │  │40-bit计数器   │  │PFC帧识别     │                       
└──────┬───────┘  └──────────────┘  └──────────────┘  └──────────────┘                       
       │                                                                                        
       ▼                                                                                        
┌──────────────────┐                                   ┌──────────────────┐                   
│ 74-bit 数据包     │──► 写入 (156.25MHz)               │   RX Async FIFO  │
│ (64 data +        │                                   │ (74-bit × 16384) │
│  tkeep + frm_err) │                                   │ xgmii→s_axi CDC  │──► 读出 (100MHz)  
└──────────────────┘                                   └──────────────────┘                   
                                                                          │                    
                                                                          ▼                    
                                                                   ┌──────────────────┐       
                                                                   │   axis_if_rx      │       
                                                                   │ (解包→AXI-Stream)  │       
                                                                   │ tdata[63:0]        │       
                                                                   │ tkeep[7:0]         │       
                                                                   │ tlast              │       
                                                                   │ tuser (frame_err)  │       
                                                                   └────────┬───────────┘       
                                                                            │                    
                                                                            ▼                    
                                                                   ┌──────────────────┐       
                                                                   │ TCP/IP 协议栈     │       
                                                                   │ (AXI-Stream 输入) │       
                                                                   └──────────────────┘       
```

### 5.2.2 数据位宽转换节点（RX）

| 节点 | 输入格式 | 输出格式 | 转换逻辑 | 位置 |
|------|---------|---------|---------|------|
| **N5: SerDes → PCS** | 串行 10.3125Gbps | 32/40-bit parallel | GTH RX PMA，CDR 时钟恢复 | pcs_clk 域 |
| **N6: PCS → XGMII** | 66-bit 编码块 | rxd[63:0] + rxc[7:0] | pcs_pma_wrapper：64B/66B 解码后弹性缓冲恢复 64-bit 对齐 | pcs→xgmii CDC |
| **N7: XGMII → Engine** | rxd[63:0] + rxc[7:0] | 64-bit data + 8-bit byte_valid | xgmii_if 解码 txc 控制位为 byte_valid，sfd_detect 定位起始 | xgmii_clk 域 |
| **N8: Engine → FIFO** | 64-bit data + byte_valid + frame_err | 74-bit FIFO 条目 | rx_engine_10g 打包元信息到高位 (tlast + tuser) | xgmii_clk 域 |
| **N9: FIFO → AXI-S** | 74-bit FIFO 条目 | 64-bit data + tkeep[7:0] + tlast + tuser | axis_if_rx 解包，tuser 编码整帧丢弃 | s_axi_aclk 域 |

## 5.3 位宽转换总结表

| 阶段 | 数据格式 | 位宽 | 有效吞吐 | 时钟 | 备注 |
|------|---------|------|---------|------|------|
| AXI-Stream DMA 侧 | data + tkeep + tlast | 64-bit + 8-bit + 1-bit | 6.4 Gbps | s_axi_aclk (100MHz) | 理论满载，实际受 DMA 限制 |
| MAC Engine 处理 | data + byte_valid | 64-bit + 8-bit | 10 Gbps | xgmii_clk (156.25MHz) | 8 byte/cycle |
| XGMII 接口 | txd/rxd + txc/rxc | 64-bit + 8-bit | 10 Gbps | xgmii_clk (156.25MHz) | IEEE 802.3 Clause 46 |
| PCS 编码块 | 66-bit block | 66-bit | 10.3125 Gbps | pcs_clk (322.265625MHz) | 64B/66B 编码开销 3.125% |
| Gearbox 输出 | parallel data | 32/40-bit | 10.3125 Gbps | pcs_clk | 取决于 SerDes 内部位宽 |
| SerDes 串行 | serial bitstream | 1-bit | 10.3125 Gbps | — | NRZ/PAM4 |

## 5.4 FIFO 深度计算

### 5.4.1 TX FIFO（C01：s_axi_aclk → xgmii_clk）

**参数**：
- 写时钟：s_axi_aclk = 100 MHz，写位宽 = 64-bit（经 axis_if_tx 打包为 73-bit 写 FIFO）
- 读时钟：xgmii_clk = 156.25 MHz，读位宽 = 64-bit
- 写速率：100M × 64b = 6.4 Gbps
- 读速率：156.25M × 64b = 10 Gbps

**分析**：读速率 (10G) > 写速率 (6.4G)，FIFO 趋向空。瓶颈在写侧，深度需求主要来自：
1. **读写跨域抖动**：异步 FIFO 在 rdempty 判断到实际数据到达有 ~4 个读周期延迟
2. **最大帧缓冲**：为减少 STALL，至少缓冲 1 个完整帧。但写速率只有 6.4Gbps，不会出现写满情况
3. **FIFO 协议开销**：73-bit 写（含 tkeep/tlast），对应 64-bit 读

**计算公式**：
```
FIFO_min = max(
    latency_jitter × rd_clk / wr_clk_ratio,   # 跨域延迟 ~16
    backpressure_recovery × cycles,             # 背压恢复 ~128
    min_frame_buffer                             # 最小帧 ~8 (64B ÷ 8B)
)
FIFO_min = max(16, 128, 8) = 128
FIFO_final = FIFO_min × safety_factor(2) = 256
→ 取 8192（与 1G TX FIFO 2048 保持比例：10G 位宽 64b / 1G 位宽 8b × 1.25 频率比 ≈ 12.8× = 26K，但实际不需，因为读快于写）
→ 8192 为充足裕量，匹配 distributed RAM 设计
```

### 5.4.2 RX FIFO（C02：xgmii_clk → s_axi_aclk）

**参数**：
- 写时钟：xgmii_clk = 156.25 MHz，写位宽 = 64-bit（73-bit 含 meta）
- 读时钟：s_axi_aclk = 100 MHz，读位宽 = 64-bit
- 写速率：156.25M × 64b = 10 Gbps
- 读速率：100M × 64b = 6.4 Gbps

**分析**：写速率 (10G) > 读速率 (6.4G)，FIFO 趋向满。这是关键瓶颈。

**持续线速场景 Buffer 需求**：
```
每微秒净增量 = (10Gbps - 6.4Gbps) × 1μs = 3.6 Kb/μs = 450 Bytes/μs
若软件最大响应延迟 = 50μs（中断响应 + DMA 启动）
累积 = 450 × 50 = 22,500 Bytes ≈ 2813 × 64-bit 条目
```

**背压延迟场景（最坏情况）**：
- 假设软件轮询周期 = 1ms（在重负载 CPU 下）
- 累积 = 450 × 1000 = 450,000 Bytes ≈ 56250 × 64-bit 条目
- 但通过 AXI-Stream tready 反压可在 FIFO 接近阈值时触发

**FIFO 深度计算（完整推导 — MAJ-005 修复）**：

以下从三个独立场景逐级推导 RX FIFO 的设计深度：

**场景 1：最大帧缓冲**

在最坏情况下，RX FIFO 需要容纳一帧完整的 Jumbo Frame（最大帧长 16384 字节）：

```
深度需求 = 16384 Bytes / 8 Bytes/word = 2048 个 64-bit 字
```

**场景 2：背压响应**

在 CDC 跨时钟域场景下，写速率（xgmii_clk = 156.25MHz × 64b = 10Gbps）大于读速率（s_axi_aclk = 100MHz × 64b = 6.4Gbps）。每微秒净增量 = (10 - 6.4) Gbps × 1μs = 450 Bytes/μs。

假设软件在重负载 CPU 下的最大背压响应延迟为 100μs（含中断响应 + DMA 启动 + 上下文切换）：

```
累积数据量 = 10 Gbps × 100 μs = 1,250,000 bits = 125 KB
深度需求 = 125 KB / 8 Bytes = 15625 个 64-bit 字
```

（注：此处使用 10Gbps 线速写入而非 3.6Gbps 净增量，因为 FIFO 满之前 tready 反压尚未生效，数据仍以线速持续到达。反压链路延迟 = PHY 链路延迟 + MAC 处理延迟 + FIFO 反压传播，最坏约 100μs。）

**场景 3：CDC 速率失配缓冲**

两个时钟域的 ppm 偏差（±100ppm）会导致写/读速率微小差异，需要额外的弹性缓冲：

```
最坏偏差 = 200 ppm × 10 Gbps × 缓冲窗口 1ms ≈ 250 Bytes
深度需求 ≈ 250 / 8 ≈ 32，取安全值 2000 个 64-bit 字（覆盖最差 ppm 组合下的长时间运行累积）
```

**综合推导**：

| 场景 | 需求（64-bit 字） | 说明 |
|------|------------------|------|
| 场景 1：最大帧缓冲 | 2,048 | 容纳完整 16KB Jumbo Frame |
| 场景 2：背压响应 | 15,625 | 100μs 延迟下的线速数据累积 |
| 场景 3：CDC 速率失配 | 2,000 | 时钟 ppm 偏差引起的长期漂移 |
| 场景 1+2 合并 | 15,625 | 帧缓冲已包含在 100µs 窗口内，不重复累加 |
| 场景 3：CDC 速率失配 | 32 | 200ppm × 100µs ≈ 20ns 量级，可忽略 |
| **向上取 2 的幂次** | **16,384** | MI-067 实际取值 |

**结论（MI-067 收敛）**：原 65536 取值把"最大帧"与"100µs 背压窗口"重复累加，并再乘 2.0 安全系数，属 4× 过度设计（约 131 个 RAMB36）。按 100µs 背压窗口重新核算：

```
16384 条目 × 8 B/条目 = 131,072 B
131,072 B ÷ (10 Gb/s ÷ 8) = 104.9 µs  @ 线速
```

即 16384 条目在 10 Gb/s 线速下正好提供 104.9 µs 的背压容忍窗口，仍覆盖原设计假设的 100µs 软件响应延迟；标准帧（1518 B = 190 条目）占比 1.2%，余量充足（jumbo 已关闭）。**背压响应时间要求随之收紧为 ≤100µs**，超时后由 RX_DROP_CNT 计数并按整帧丢弃界标上报。

```

**实际取值**：16384 × 73-bit ≈ 1.20 Mbit（约 33 个 36Kb BRAM 理论下限；按 73-bit 位宽 = 2×36 + 1 排布，实际约 48 个 RAMB36，待综合报告确认），较原 65536 减少约 74%。

### 5.4.3 PCS FIFO（C03：xgmii_clk ↔ pcs_clk）

**跨域弹性缓冲**：
- xgmii_clk：156.25MHz，±100ppm → 156.234MHz ~ 156.266MHz
- pcs_clk：322.265625MHz，±100ppm → 322.233MHz ~ 322.298MHz
- 最大频率偏差耦合影响：±200ppm
- 每 10,000 周期产生 2 周期偏差
- 弹性缓冲深度 = 16×2 方向缓冲区（idle insert 和 idle delete 各 16 字）
- Xilinx IP 内置 Elastic Buffer，本设计仅配置

## 5.5 背压处理策略

| 场景 | 检测位置 | 处理机制 | 影响 |
|------|---------|---------|------|
| RX FIFO 接近满（水位 > 75%） | cdc_async_fifo prog_full 标志 | 拉低 axis_if_rx tready → 反向传播到 MAC → 可能触发 PAUSE 帧 | 链路级流控 |
| RX FIFO 满 | cdc_async_fifo full 标志 | rx_engine_10g 触发 drop_frame，整帧丢弃（V5-P1-26 经验） | 丢帧 + 统计 |
| TX FIFO 短暂空 | tx_engine_10g 检测 fifo_empty | STALL 状态等待重填（默认 64 周期超时 → underrun） | 帧间延迟 |
| PCS Elastic Buffer 溢出 | pcs_pma_wrapper | 删除/插入 IDLE 字符（IEEE 802.3 Clause 49） | 透明补偿 |


# 第 6 章：接口设计

## 6.1 XGMII 接口

### 6.1.1 信号定义

XGMII（10 Gigabit Media Independent Interface）遵循 IEEE 802.3 Clause 46，采用 32-bit DDR 或 64-bit SDR 实现。本设计选择 **64-bit SDR @ 156.25MHz**（推荐），简化 CDC 并匹配 64-bit MAC 数据通路。

| 信号名称 | 方向 | 位宽 | 时钟域 | 描述 |
|---------|------|------|--------|------|
| `xgmii_txd` | 输出 | 64 | xgmii_clk | XGMII 发送数据。字节序：txd[7:0]=Lane 0, ..., txd[63:56]=Lane 7 |
| `xgmii_txc` | 输出 | 8 | xgmii_clk | XGMII 发送控制。txc[i]=1 表示 txd[8i+7:8i] 为数据，=0 为控制字符 |
| `xgmii_rxd` | 输入 | 64 | xgmii_clk | XGMII 接收数据（源同步，需 IDELAY 或 DPA 补偿）。rxd[7:0]=Lane 0, ... |
| `xgmii_rxc` | 输入 | 8 | xgmii_clk | XGMII 接收控制。rxc[i]=1=数据，=0=控制 |

### 6.1.2 控制字符编码

| Lane 控制值 | 含义 | 数据值 | 用途 |
|------------|------|--------|------|
| `txc/all = 0xFF` | START | `txd = 0xFB_55_55_55_55_55_55_D5` | 帧起始定界。Lane 0=0xFB (START), Lane 1-6=0x55 (Preamble), Lane 7=0xD5 (SFD) |
| `txc/all = 0xFF` | IDLE | `txd = 0x07_07_07_07_07_07_07_07` | 帧间隙空闲填充 |
| `txc = 0xFE` | TERMINATE | `txd = 0xFD_xxxxxx_xxxxxx_xx` (Lane 0=0xFD TERM) | 帧结束。Lane 1-7 可为末字节数据或 0x07 IDLE |
| `txc = 0x01` | ERROR | `txd[7:0] = 0xFE` | 错误传播。本设计用于 PHY 层错误指示 |

### 6.1.3 XGMII 帧格式时序

```
xgmii_clk:  _/‾‾\_/‾‾\_/‾‾\_/‾‾\_/‾‾\_/‾‾\_/‾‾\_/‾‾\_/‾‾\_/‾‾\_/‾‾\_/‾‾\_

Cycle:       T0     T1     T2     T3     T4   ...   Tn     Tn+1   Tn+2   Tn+3

txc:         0xFF   0xFF   0xFF   0xFF   0xFF  ...   0xFE   0xFF   0xFF   0xFF
txd[7:0]:    0x07   0xFB   0x55   0x55   0x00  ...   0xFD   0x07   0x07   0x07
txd[15:8]:   0x07   0x55   0x55   0x55   0x01  ...   data  0x07   0x07   0x07
txd[23:16]:  0x07   0x55   0x55   0x55   0x02  ...   data  0x07   0x07   0x07
txd[31:24]:  0x07   0x55   0x55   0x55   0x03  ...   data  0x07   0x07   0x07
txd[39:32]:  0x07   0x55   0x55   0x55   0x04  ...   data  0x07   0x07   0x07
txd[47:40]:  0x07   0x55   0x55   0x55   0x05  ...   data  0x07   0x07   0x07
txd[55:48]:  0x07   0x55   0x55   0x55   0x06  ...   data  0x07   0x07   0x07
txd[63:56]:  0x07   0xD5   0x55   DA[0]  DA[6] ...   data  0x07   0x07   0x07

              ↑      ↑      ↑      ↑      ↑             ↑      ↑      ↑      ↑
             IDLE   START  PREM   PREM    DA           TERM   IDLE   IDLE   IDLE
                    (Lane0)(Lane7)(Lane1)              (Lane0)
```

**说明**：
- T0：IDLE 填充
- T1：START 控制字（Lane 0=0xFB），Lane 7=0xD5 (SFD)
- T2：Preamble 结束 + 目标 MAC 地址开始（Lane 7=DA[0]，实际数据从 Lane 1 开始）
- Tn+1：TERMINATE（Lane 0=0xFD），末字节数据在 Tn 的对应 Lane，TERM 除 Lane 0 外 IDLE 填充
- Tn+2~：IFG IDLE 填充（至少 5 字节 = 1 个 XGMII 周期，实践取 12 字节 = 2 周期）

### 6.1.4 与 RGMII (1G) 的差异对比

| 特性 | RGMII (1G) | XGMII (10G) | 影响 |
|------|-----------|------------|------|
| **数据位宽** | 4-bit DDR（等效 8-bit SDR） | 64-bit SDR | 时钟频率 125→156.25MHz，位宽 ×8 |
| **时钟方式** | TXC 和 RXC 独立源同步时钟 | 单 156.25MHz 参考 + lane 去偏斜 | CDC 策略变化，需 IDELAY |
| **控制信号** | TX_CTL (DV) / RX_CTL (DV+ERR) | txc[7:0] / rxc[7:0] 8-bit 控制 | 控制信息细粒度更高 |
| **帧定界** | 数据流中 0xD5 (SFD) | 显式 START (0xFB) + TERM (0xFD) 控制字符 | 帧定位更可靠 |
| **前导码** | 7×0x55 + SFD=0xD5 | START(0xFB) + 6×0x55 + SFD(0xD5) | 首个控制字不同 |
| **IDLE 编码** | 无显式 IDLE（仅 GMII dv=0）| 显式 IDLE 字符 0x07 | 帧间隙填 IDLE |
| **错误传播** | rx_ctl=1 且 rxd=0x0E（仅 RGMII 有错误态） | rxc=0x01 显式 ERROR 控制字符 | 错误信息层级提升 |
| **速度协商** | 硬件速度模式 (00/01/10) | PCS 自动协商 (AN) 或固定 | 管理流程变化 |
| **信号数量** | 12 个信号（4×2 data + 2×2 ctrl + 2 clk） | 144 个信号（64×2 data + 8×2 ctrl，不含 clk） | IO 数量增加，需 SerDes |

## 6.2 USXGMII 接口（可选）

USXGMII（Universal Serial 10G MII）是通过单个高速 SerDes Lane 承载 XGMII 数据和控制，减少 IO 引脚数（从 144 → 4 个差分对）。采用 GTH/GTY 收发器实现，适用于 PCB 布线受限的场景。

### 6.2.1 信号定义

| 信号名称 | 方向 | 位宽 | 描述 |
|---------|------|------|------|
| `usxgmii_txp/txn` | 输出 | 1+1 | USXGMII 发送差分对 |
| `usxgmii_rxp/rxn` | 输入 | 1+1 | USXGMII 接收差分对 |
| `usxgmii_refclk_p/n` | 输入 | 1+1 | 参考时钟差分对 (156.25MHz) |

**内部 GTH wrapper 接口**：

| 信号名称 | 方向 | 位宽 | 描述 |
|---------|------|------|------|
| `usr_tx_data` | 输出 | 64 | 8B/10B 或 64B/66B 编码后的并行发送数据 |
| `usr_rx_data` | 输入 | 64 | 解码后的并行接收数据 |
| `usr_tx_charisk` | 输出 | 8 | 发送 K 字符指示（对应 data byte） |
| `usr_rx_charisk` | 输入 | 8 | 接收 K 字符指示 |
| `usr_rx_byteisaligned` | 输入 | 1 | 接收字节对齐指示 |
| `usr_rx_commadet` | 输入 | 1 | 接收逗号检测（对齐标记） |

### 6.2.2 模式选择

通过 `PHY_MODE` 参数选择：
- `PHY_MODE = 0`：XGMII 模式（并行 64-bit + 8-bit 控制）
- `PHY_MODE = 1`：USXGMII 模式（GTH 串行收发器 wrapper）

## 6.3 AXI4-Stream 64-bit 接口

### 6.3.1 信号定义

#### TX AXI-Stream（从 PS/DMA → MAC）

| 信号名称 | 方向 | 位宽 | 描述 |
|---------|------|------|------|
| `s_axis_tx_tdata` | 输入 | 64 | TX 发送数据。字节序：tdata[7:0]=Byte 0, tdata[63:56]=Byte 7 |
| `s_axis_tx_tkeep` | 输入 | 8 | 字节有效指示。tkeep[i]=1 表示 tdata[8i+7:8i] 有效。末拍必须反映真实有效字节数 |
| `s_axis_tx_tlast` | 输入 | 1 | 帧结束标记。tlast=1 表示当前拍为帧的最后一拍 |
| `s_axis_tx_tvalid` | 输入 | 1 | 发送数据有效 |
| `s_axis_tx_tready` | 输出 | 1 | MAC 就绪接收。tvalid & tready 握手 |
| `s_axis_tx_tuser` | 输入 | 1 | 发送用户侧带。tuser=1 表示错误（underrun），强制帧错误 |

#### RX AXI-Stream（从 MAC → PS/DMA）

| 信号名称 | 方向 | 位宽 | 描述 |
|---------|------|------|------|
| `m_axis_rx_tdata` | 输出 | 64 | RX 接收数据 |
| `m_axis_rx_tkeep` | 输出 | 8 | 字节有效指示。末拍 tkeep 反映帧末有效字节数 |
| `m_axis_rx_tlast` | 输出 | 1 | 帧结束标记 |
| `m_axis_rx_tvalid` | 输出 | 1 | 接收数据有效 |
| `m_axis_rx_tready` | 输入 | 1 | 下游就绪接收。tready=0 时背压 |
| `m_axis_rx_tuser` | 输出 | 1 | 接收帧错误。tuser=1 表示本帧在 MAC RX 边界被整帧丢弃（FIFO 将满），下游须丢弃该帧；FCS 错误经 CSR 统计上报，当前不在 tuser 上传播 |

### 6.3.2 tkeep/tlast 规则

**TX 侧（帧示例：123 字节）**：

| 拍次 | tdata | tkeep | tlast |
|------|-------|-------|-------|
| 拍 0 (8B) | 64'h DA_SA_Type_Payload[0:3] | 0xFF | 0 |
| 拍 1 (8B) | 64'h Payload[4:11] | 0xFF | 0 |
| ...  | ... | 0xFF | 0 |
| 拍 14 (8B) | 64'h Payload[108:115] | 0xFF | 0 |
| 拍 15 (3B) | {5B don't care, 3B Payload[116:118]} | 0x07 | 1 |

**RX 侧**：`tuser=1` 与 `tlast=1` 同拍置位，表示该帧被整帧丢弃（MAC RX CDC 写级丢拍）；
正常帧（含 tkeep=0 的空帧尾拍）`tuser=0`，下游据此区分"0 字节正常帧"与丢帧。

**约束条件**：
- `tkeep` 必须是 8'hFF 直到 `tlast=1` 的拍次（无间隙有效字节）
- `tlast=1` 时 `tkeep` 可为 0x01/0x03/0x07/0x0F/0x1F/0x3F/0x7F/0xFF（最后一拍 1~8 字节有效）
- `tvalid=1` 时 `tkeep ≠ 0x00`（禁止空拍）
- `tlast` 只能与 `tvalid=1` 同时出现

## 6.4 AXI4-Lite 管理接口

### 6.4.1 信号定义

与 1G MAC 完全兼容（信号列表同 §7.2 of Mac_1G_Analysis_Report），地址位宽从 12-bit 扩展到 16-bit：

| 信号 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| `s_axi_awaddr` | 输入 | 16 | 写地址（扩展为 16-bit，64KB 空间） |
| `s_axi_araddr` | 输入 | 16 | 读地址 |
| 其余信号 | — | — | 与 1G 完全一致（32-bit data / 4-bit wstrb / 标准握手） |

> **地址位宽待决注记（2026-12-21，TR-2026-009 / P0-01）**：本节声明的 16-bit 地址在 RTL 中为 12-bit（`rtl/top/mac_10g_top.sv:63,73`、`rtl/interface/axi_lite_if.sv:13`），CSR 实际译码止于 `0x6FF`（`rtl/mgmt/csr_reg_map.sv:91-98`）。取舍见 [CR-2026-001-L3L4-Scope.md](CR-2026-001-L3L4-Scope.md) 的 Q-02，**待用户批准**；本次不改写位宽声明。

### 6.4.2 地址空间规划

| 地址范围 | 大小 | 区域 | 说明 |
|---------|------|------|------|
| 0x0000-0x03FF | 1 KB | Reserved | 保留给未来扩展 |
| 0x0400-0x063F | 576 B | **1G 兼容区** | 与 MAC_1G 寄存器映射完全兼容（地址 0x404-0x638） |
| 0x0640-0x0FFF | 2.5 KB | **10G 扩展区** | 10G 新增寄存器（PCS 状态/环回/PRBS/PFC/VLAN/统计快照等） |
| 0x1000-0x1FFF | 4 KB | 统计快照区 | RMON/MIB-II 统计计数器快照缓冲区 |
| 0x2000-0x3FFF | 8 KB | CAM 配置区 | 32 条目 × 256B 地址过滤器配置（每个条目 16B） |
| 0x4000-0x7FFF | 16 KB | 保留扩展区 | 未来功能扩展（TSN 802.1Qav/Qbv 等） |
| 0x8000-0xFFFF | 32 KB | 厂商自定义区 | 调试/测试/性能监控 |

> **`0x8000` 分区待决注记（2026-12-21，TR-2026-009 / P0-01）**：本分区当初承载 PRD C-001.1 的"协议栈子系统"地址段，但 RTL 无该子系统（CSR 止于 `0x6FF`），DD 附录 A.2 也把协议栈寄存器记为 `0x800-0x9FF`"PS 侧预留"，三处口径不一致。处置见 [CR-2026-001-L3L4-Scope.md](CR-2026-001-L3L4-Scope.md) 的 Q-03，**待用户批准**；本次不改写分区表。

> **1G 兼容性**：0x0400-0x063F 区域与 MAC_1G 寄存器映射完全兼容，确保现有驱动无需修改即可访问核心 MAC 功能寄存器。10G 新增功能通过扩展区域访问。

## 6.5 MDIO 接口（Clause 22 + Clause 45 双协议共存）

### 6.5.1 物理信号

与 1G 一致，4 管脚：

| 信号 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| `mdc` | 输出 | 1 | MDIO 管理时钟（~2.5MHz，可配置分频比） |
| `mdio_o` | 输出 | 1 | MDIO 串行数据输出 |
| `mdio_t` | 输出 | 1 | MDIO 三态控制（1 = IO 为输出，0 = 高阻） |
| `mdio_i` | 输入 | 1 | MDIO 串行数据输入 |

### 6.5.2 双协议共存方案

**操作码扩展**（相对于 C22）：

| 操作码 [1:0] | 协议 | 帧类型 | 帧格式 |
|-------------|------|--------|--------|
| 00 | C45 | Address Frame | PREAMBLE(32×1) + ST(00) + OP(00) + PRTAD[4:0] + DEVAD[4:0] + TA(10) + ADDR[15:0] (见 IEEE 802.3 Clause 45.3) |
| 01 | C45 | Write Frame | PREAMBLE(32×1) + ST(00) + OP(01) + PRTAD[4:0] + DEVAD[4:0] + TA(10) + DATA[15:0] |
| 10 | C22 | Clause 22 Frame | PREAMBLE(32×1) + ST(01) + OP(10) + PHYAD[4:0] + REGAD[4:0] + TA(10) + DATA[15:0] |
| 11 | C45 | Post-Read Inc. | PREAMBLE(32×1) + ST(00) + OP(11) + PRTAD[4:0] + DEVAD[4:0] + TA(10) + DATA[15:0] |

**mdio_master 工作流程**：
1. CSR 写入 OPCODE/PHYAD/REGAD/DATA → 置位 MDIO_INITIATE
2. mdio_master 根据 OPCODE 选择 C22 或 C45 帧格式
3. 生成 mdc 时钟，逐 bit 移位输出 mdio_o，TA 阶段切换为高阻读
4. 完成时置位 MDIO_DONE，读数据写入 CSR MDIO_RDATA
5. OPCODE=11 (C45 Post-Read Inc.)：自动递增 REGAD 并发起后续读，用于连续寄存器读取

**实现要点**：
- 复用 1G mdio_master 核心移位逻辑（P0-07 整改：操作码/地址全部来自 CSR）
- 扩展 C45 帧生成器（独立 module 或 if-else 控制）
- C45 需要两阶段（Address Frame + Data Frame），模块内部维护地址上下文

### 6.5.3 CSR MDIO 寄存器扩展

在 1G CSR (0x500-0x51C) 基础上扩展 C45 字段：

| 地址 | 寄存器 | 新增/修改字段 |
|------|--------|-------------|
| 0x500 | MDIO_OPCODE | [1:0]：C22/C45 操作码；[2]：C45 DEVAD valid |
| 0x504 | MDIO_PHYAD | [4:0]：C22 PHYAD 或 C45 PRTAD |
| 0x508 | MDIO_REGAD | [15:0]：C22 REGAD 或 C45 ADDR/DATA |
| 0x50C | MDIO_WDATA | [15:0]：16-bit 写数据 |
| 0x510 | MDIO_RDATA | [15:0]：16-bit 读数据 |
| **0x514** | **MDIO_DEVAD** | **[新增]** [4:0]：C45 设备地址 DEVAD |
| **0x518** | **MDIO_CTRL2** | **[新增]** [0]：C45 post-read inc 自动递增使能；[3:1]：分频比 |
| **0x51C** | **MDIO_STATUS** | **[新增]** [0]：busy；[1]：done；[2]：timeout；[8]：C45 addr_frame_done |


# 第 7 章：关键模块概要设计

## 7.1 tx_engine_10g — 10G TX 帧组装引擎

### 7.1.1 设计概述

`tx_engine_10g` 继承 1G `tx_engine` 的 8 态状态机架构，核心变化在于数据宽度从 8-bit 升级到 64-bit，以及帧格式适配 XGMII 控制字符编码。

### 7.1.2 状态机（相对于 1G 的变化）

```
                     ┌────────────────────────────────┐
                     │            IDLE                │◄──────────── 帧发送完成 / IFG 结束
                     └──────────────┬─────────────────┘
                                    │ FIFO 非空且启用
                                    ▼
                     ┌────────────────────────────────┐
                     │         PREAMBLE               │   [变化] 1 个周期发出 START + 6×0x55 + SFD
                     │   (FB_55_55_55_55_55_55_D5)    │   (1G 需要 8 个周期)
                     └──────────────┬─────────────────┘
                                    │
                                    ▼
                     ┌────────────────────────────────┐
                     │            DATA                │   [变化] 每周期 8 字节
                     │   从 FIFO 读 8 字节+byte_en    │   (1G 每周期 1 字节)
                     └────┬─────────┬────────────────┘
                          │         │ FIFO 短暂空
                          │         ▼
                          │ ┌────────────────┐
                          │ │     STALL      │  [继承] 等待 FIFO 重填，64 周期超时 → underrun
                          │ └───────┬────────┘
                          │         │ 超时
                          │         ▼
                          │ ┌────────────────┐
                          │ │    PADDING     │  [变化] 64-bit 0x0000... 补零
                          │ └───────┬────────┘
                          │         │
                          ▼         │
                     ┌────────────────────────────────┐
                     │             FCS                 │   [变化] 1 个周期发出 4 字节 FCS
                     │    追加 CRC32 (4 字节)          │   (1G 需要 4 个周期)
                     └──────────────┬─────────────────┘
                                    │
                                    ▼
                     ┌────────────────────────────────┐
                     │             IFG                 │   [变化] XGMII IDLE 填充，默认 1 周期
                     │  (至少 5B = 1 周期 XGMII IDLE)  │   (1G 需要 12 个周期 GMII dv=0)
                     └────────────────────────────────┘
```

### 7.1.3 关键变化汇总

| 设计元素 | 1G tx_engine | 10G tx_engine_10g | 变化 |
|---------|-------------|-------------------|------|
| 数据位宽 | 8-bit @ 125MHz | 64-bit @ 156.25MHz | **核心升级** |
| Preamble | 8 周期 (1B/周期) | 1 周期 (8B/周期) | 时序压缩 |
| FCS | 4 周期追加 CRC32 | 1 周期（32-bit CRC 追加到末字节后） | 需 CRC32_gen_64b 1 周期完成 |
| Padding | 逐字节补零 | 按 tkeep 掩码补零 | 利用 64-bit 位宽 |
| STALL 超时 | 64 周期 (125MHz) | 64 周期 (156.25MHz) | 不变，等效时间=64×6.4ns=410ns |
| IFG | 12 周期 (96ns) | 1 周期 (6.4ns) + 5B IDLE | 等效 12B IFG |
| 帧边界检测 | 仅 FIFO 第 9 位 tlast | FIFO tkeep + tlast | 粒度更细（末拍 1~8 有效字节） |
| 错误处理 | underrun → FCS 错误 | underrun → txc[0]=0x01 ERROR，显式传播 | 错误传播增强 |

## 7.2 rx_engine_10g — 10G RX 帧解析引擎

### 7.2.1 设计概述

`rx_engine_10g` 继承 1G `rx_engine` 的 5 态状态机，核心升级为 64-bit SFD 检测和并行 CRC32 校验。

### 7.2.2 状态机（相对于 1G 的变化）

```
                     ┌────────────────────────────────┐
                     │          WAIT_SFD              │◄──────────────┐
                     │  等待 XGMII START 控制字        │               │
                     └──────────────┬─────────────────┘               │
                                    │ txc=0xFF + txd[7:0]=0xFB (START)│
                                    │ + 内嵌 SFD=0xD5                 │
                                    ▼                                 │
                     ┌────────────────────────────────┐               │
                     │          CAPTURE               │               │
                     │  [变化] 每周期 8 字节             │               │
                     │  sfd_detect_64b 定位起始 lane    │               │
                     │  wr_data 拼接到 64-bit 输出      │               │
                     │  检测 txc=0xFE (TERM) → 结束     │               │
                     └──────────────┬─────────────────┘               │
                                    │ TERM 检测到                      │
                                    ▼                                 │
                     ┌────────────────────────────────┐               │
                     │        CHECK_FCS               │               │
                     │  [变化] CRC32_chk_64b 并行校验   │               │
                     │  含 FCS 4B 累加，残余检查        │               │
                     └────┬─────────┬─────────────────┘               │
                          │         │ CRC 失败/错误                    │
                          ▼         ▼                                 │
          ┌──────────────────┐  ┌──────────────────┐                  │
          │      GOOD        │  │      DROP        │                  │
          │ 标记帧有效         │  │ 标记帧无效         │                  │
          │ 写 frame_err=0    │  │ 写 frame_err=1    │                  │
          │ + frame_last=1    │  │ + 丢弃已写入数据    │                  │
          └────────┬─────────┘  └────────┬─────────┘                  │
                   │                     │                             │
                   └─────────────────────┴─────────────────────────────┘
```

### 7.2.3 64-bit SFD 检测（sfd_detect_64b）

**问题**：XGMII 的 START 控制字中，SFD (0xD5) 位于 Lane 7 (byte 7)，但实际帧数据可能从 Lane 1 开始（取决于 Preamble 压缩长度）。接收端需要准确定位 SFD 在 64-bit 字中的位置。

**实现方案**：

```
sfd_detect_64b 模块逻辑：
1. 监控 rxc[7:0]，检测 rxc = 0xFF（全数据）
2. 在 rxc=0xFF 时检查 rxd 的 8 个字节，寻找序列: START(0xFB) → (6个0x55) → SFD(0xD5)
   → START 在 Lane 0 (rxd[7:0]=0xFB) → SFD 在 Lane 7 (rxd[63:56]=0xD5)
3. 输出 sfd_lane_offset = 0（SFD 在 Lane 7，下一个 64-bit 字从 Lane 0 开始是数据）
4. 若发现简化的 Preamble（起始于非 Lane 0 的 START），计算对应的 Lane 偏移
5. 状态：IDLE → SEEN_START → SEEN_SFD → DETECTED
6. 输出 sfd_valid 脉冲，触发 rx_engine_10g 进入 CAPTURE 状态
```

### 7.2.4 关键变化汇总

| 设计元素 | 1G rx_engine | 10G rx_engine_10g | 变化 |
|---------|-------------|-------------------|------|
| 数据位宽 | 8-bit @ 125MHz | 64-bit @ 156.25MHz | **核心升级** |
| SFD 检测 | 逐字节匹配 0xD5 | 64-bit 并行扫描 + Lane 偏移 | 从数据流→从控制字 |
| 帧定界 | 检测 0xD5 后一个字节 = 数据 | 显式 START (0xFB) + TERM (0xFD) | 更可靠 |
| CRC32 | 8-bit 串行 | 64-bit 并行（crc32_chk_64b） | 需 1 周期出结果 |
| 帧删除 | FIFO 满 → drop_frame 复位状态机 | FIFO 满 → CAPTURE 中检测，整帧丢弃（继承 V5-P1-26） | 逻辑迁移 |
| 字节对齐 | 自然对齐（8-bit） | Lane 偏移补偿（sfd_detect → barrel shift） | 新增 |
| 超短帧检测 | < 64B（含 preamble） | < 64B（含 preamble+CRC） | 不变 |
| 超长帧检测 | > max_frame_len | > max_frame_len | 不变 |

## 7.3 phy_adapt_10g — XGMII/USXGMII 适配器

### 7.3.1 设计概述

`phy_adapt_10g` 替代 1G `phy_adapt`（RGMII↔GMII），实现两种 PHY 接口模式的适配：XGMII 直通模式（处理控制字符编解码）和 USXGMII GTH wrapper 模式（串行收发器接口）。

### 7.3.2 架构

```
phy_adapt_10g
├── PHY_MODE 参数 (0=XGMII, 1=USXGMII)
│
├── [XGMII Mode]
│   ├── xgmii_encoder:   64-bit DATA → txd[63:0] + txc[7:0]
│   │   ├── byte_valid → txc bit encoding
│   │   ├── frame_start → START control character (Lane 0=0xFB)
│   │   ├── frame_end → TERMINATE control character (Lane 0=0xFD)
│   │   └── ifg → IDLE character (0x07)
│   └── xgmii_decoder:   rxd[63:0] + rxc[7:0] → 64-bit DATA + byte_valid
│       ├── txc decode → byte_valid
│       ├── START detect (0xFB in Lane 0)
│       └── TERM detect (0xFD in Lane 0)
│
└── [USXGMII Mode]
    ├── gth_wrapper:
    │   ├── TX: 64-bit data → usr_tx_data + usr_tx_charisk
    │   │        8B/10B or 64B/66B encoding (via GTH IP)
    │   └── RX: usr_rx_data + usr_rx_charisk → 64-bit data + byte_valid
    │        descramble / decode (via GTH IP)
    ├── comma_detect: 字节对齐检测
    └── rx_alignment: 字对齐补偿
```

### 7.3.3 XGMII 控制字符编解码规则

**编码（MAC → PHY）**：

| MAC 侧状态 | MAC 输出 | XGMII 编码 |
|-----------|---------|-----------|
| 帧开始（tx_start） | data=64'hFB_55_55_55_55_55_55_D5 | txc=8'hFF, txd=上述值 |
| 数据传输（tx_valid） | data[63:0] + byte_en[7:0] | txc[i]=byte_en[i], txd[i*8+7:i*8]=data |
| 帧结束（tx_last） | data[63:0] + byte_en[7:0]（末字节） | txc=TERM编码（末字节Lane=1，其余未用Lane=1填充IDLE） |
| 帧间隙（IFG） | IDLE | txc=8'hFF, txd=64'h07_07_07_07_07_07_07_07 |

**解码（PHY → MAC）**：

| XGMII 输入 | MAC 侧输出 |
|------------|-----------|
| `rxc[i]=1` | `byte_valid[i]=1`, `data[i*8+7:i*8]=rxd` |
| `rxc[i]=0` | 控制字符处理：0xFB→START, 0xFD→TERM, 0xFE→ERROR, 0x07→IDLE |

## 7.4 pcs_pma_wrapper — 10GBASE-R PCS/PMA 自研RTL设计

### 7.4.1 设计概述

`pcs_pma_wrapper` 是 10G MAC IP 的核心新增模块，**完全自主RTL设计实现** 10GBASE-R PCS（物理编码子层）和 PMA（物理介质连接）的全部功能。包括 64B/66B 编解码、自同步加扰/解扰、Gearbox 位宽转换、块同步 FSM、BER 监测器及弹性缓冲管理，通过 GTY 收发器硬核对接到 SerDes 物理层。所有子模块均符合 IEEE 802.3 Clause 49 标准，不依赖任何 Xilinx PCS/PMA IP 核。

### 7.4.2 模块层次图

```
pcs_pma_wrapper.sv
│
├── [TX 数据路径 — XGMII → SerDes]
│   ├── pcs_64b66b_enc     64B/66B 编码器
│   │   ├── Sync Header 生成（01=Data, 10=Control）
│   │   ├── 控制字符映射（Table 49-1）
│   │   └── 块类型判定（D块/C块/S块/T块）
│   ├── pcs_scrambler       自同步加扰器
│   │   ├── 多项式: G(x) = x^58 + x^39 + 1
│   │   ├── 58-bit LFSR，64-bit 并行 XOR
│   │   └── 同步头（bit[1:0]）不加扰
│   └── pcs_gearbox_tx      TX Gearbox
│       ├── 66-bit @ 322.265625MHz → 32-bit SerDes 接口
│       └── 异步 FIFO 缓冲（深度 16×66-bit）
│
├── [RX 数据路径 — SerDes → XGMII]
│   ├── pcs_gearbox_rx      RX Gearbox
│   │   └── 32-bit SerDes 接口 → 66-bit @ 322.265625MHz
│   ├── pcs_block_sync      块同步 FSM
│   │   ├── Clause 49 Fig 49-12 六态状态机
│   │   ├── 2-bit 移位寄存器滑动窗口
│   │   └── 锁定/失锁指示输出
│   ├── pcs_ber_monitor     BER 监测器
│   │   ├── 滑动窗口误码计数
│   │   ├── 同步头错误检测 + 无效控制字符检测
│   │   └── hi_ber 告警阈值可配置
│   ├── pcs_descrambler     自同步解扰器
│   │   ├── 多项式: G(x) = x^58 + x^39 + 1（与TX相同）
│   │   └── 接收数据直接驱动 LFSR 反馈（自同步）
│   └── pcs_64b66b_dec      64B/66B 解码器
│       ├── Sync Header 解析 + 控制字符恢复
│       └── XGMII 64-bit data + 8-bit control 输出
│
├── [公共模块]
│   ├── elastic_buffer_mgmt 弹性缓冲管理
│   │   ├── IDLE 列插入/删除（±100ppm 时钟补偿）
│   │   ├── 半满/溢出/欠载检测
│   │   └── FIFO 深度: 256×66-bit
│   ├── pcs_reset_controller PCS 复位控制器
│   │   ├── GTY PLL 锁定等待（最长 1ms）
│   │   ├── PMA 复位序列（TX/RX reset 脉冲）
│   │   ├── PCS 复位序列（user_rdy 脉冲）
│   │   └── 块锁定就绪检测 + 超时告警
│   └── pcs_csr_if           PCS 配置与状态寄存器接口
│       ├── block_lock / hi_ber / rx_lol 状态
│       ├── BER 窗口/阈值配置
│       └── 环回模式控制
│
└── [GTY SerDes 接口]
    ├── gty_wrapper         GTY Transceiver 例化 wrapper
    │   ├── TX: 32-bit @ 322.265625MHz → 10.3125Gbps 串行
    │   ├── RX: 10.3125Gbps 串行 → 32-bit @ 322.265625MHz
    │   ├── TX Pre-emphasis（可配置）
    │   ├── RX Equalization（CTLE + DFE，自适应）
    │   └── CDR（Clock Data Recovery）
    └── 1 Quad GTH/GTY（仅使用 1 lane）

时钟域:
  ┌──────────────────┐     ┌───────────────────┐     ┌────────────────┐
  │ xgmii_clk        │     │ pcs_clk            │     │ GTY RefClk     │
  │ 156.25MHz        │────→│ 322.265625MHz      │────→│ 322.265625MHz  │
  │ (MAC Core)       │ CDC │ (PCS RTL)          │     │ (SerDes PMA)   │
  └──────────────────┘     └───────────────────┘     └────────────────┘
```

### 7.4.3 64B/66B 编码表（IEEE 802.3 Clause 49 Table 49-1）

64B/66B 编码将 XGMII 64-bit 数据（txd[63:0]）+ 8-bit 控制（txc[7:0]）编码为 66-bit 块（bit[65:0]）。同步头 bit[1:0] 标识块类型。

#### 7.4.3.1 同步头（Sync Header）

| bit[1:0] | 含义 | 说明 |
|----------|------|------|
| `01` | 纯数据块（D块） | 全部 8 字节均为数据，无控制字符 |
| `10` | 控制块（C块/S块/T块） | 至少包含一个控制字符 |
| `00` / `11` | 无效/错误 | 接收时视为同步头错误（BER 计数） |

#### 7.4.3.2 XGMII 控制字符映射

| XGMII txc | XGMII txd[7:0] | 控制字符 | 编码值 (8-bit) | 说明 |
|-----------|-----------------|---------|---------------|------|
| `1` | `0xFB` | **/S/** (Start) | `0xFB` | 帧起始定界符，位于字节 Lane 0（仅第一字节可为/S/） |
| `1` | `0xFD` | **/T/** (Terminate) | `0xFD` | 帧结束定界符，位于最后一个数据字节之后 |
| `1` | `0xFE` | **/E/** (Error) | `0xFE` | 错误传播字符 |
| `1` | `0x07` | **/I/** (Idle) | `0x07` | 帧间隙填充，可连续出现在任意 Lane |
| `1` | `0x9C` | **/O/** (Ordered Set) | `0x9C` | 有序集（用于序列指示） |
| `0` | `0x00-0xFF` | 数据字节 | 原始值 | 普通数据，txc 对应位为 0 |

#### 7.4.3.3 块格式（Block Type Field）

64B/66B 控制块（Sync Header = 10）的第一个字节为 **Block Type Field**（0x1E, 0x2D, 0x33, 0x66, 0x55, 0x78, 0x4B, 0x87, 0x99, 0xAA, 0xB4, 0xCC, 0xD2, 0xE1, 0xFF），指示控制字符在块中的位置。数据块（SH=01）没有 BTF。

> **P0-02（64B/66B 码表）整改（2026-12-21）**：原表把 0x4B 写成 4C+4D、0x55 写成 3C+5D、0x66 写成 2C+6D，并把 0xFF 当作错误块，均不符合 Table 49-1；本节按 IEEE 802.3 Table 49-1 / Figure 49-7 重写。标准有效 C/D 格式仅 **8C / 7C1D / 6C2D / 4C4D / 2C6D / 1C7D**，没有 5C+3D / 3C+5D。

| Block Type | 块格式 | 说明 |
|-----------|--------|------|
| `0x1E` | C₀C₁C₂C₃C₄C₅C₆C₇ | 8 个控制字符（全控制块） |
| `0x2D` | C₀C₁C₂C₃C₄C₅C₆D₇ | 7C + 1D |
| `0x33` | C₀C₁C₂C₃C₄C₅D₆D₇ | 6C + 2D |
| `0x66` | C₀C₁C₂C₃D₄D₅D₆D₇ | 4C + 4D |
| `0x55` | C₀C₁D₂D₃D₄D₅D₆D₇ | 2C + 6D |
| `0x78` | S₀D₁D₂D₃D₄D₅D₆D₇ | /S/ + 7D |
| `0x4B` | O₀D₁D₂D₃D₄D₅D₆D₇ | /O/ + 7D（标准有序集块） |
| `0x87` | T₀C₁C₂C₃C₄C₅C₆C₇ | /T/ 在 Lane 0 |
| `0x99` | D₀T₁C₂C₃C₄C₅C₆C₇ | /T/ 在 Lane 1 |
| `0xAA` | D₀D₁T₂C₃C₄C₅C₆C₇ | /T/ 在 Lane 2 |
| `0xB4` | D₀D₁D₂T₃C₄C₅C₆C₇ | /T/ 在 Lane 3 |
| `0xCC` | D₀D₁D₂D₃T₄C₅C₆C₇ | /T/ 在 Lane 4 |
| `0xD2` | D₀D₁D₂D₃D₄T₅C₆C₇ | /T/ 在 Lane 5 |
| `0xE1` | D₀D₁D₂D₃D₄D₅T₆C₇ | /T/ 在 Lane 6 |
| `0xFF` | D₀D₁D₂D₃D₄D₅D₆T₇ | /T/ 在 Lane 7（合法终止块） |

> **S块**：Block Type = `0x78`，控制字符 /S/（`0xFB`）在 byte 0，其余 7 字节为数据。
> **T块**：Block Type = `0x87`/`0x99`/`0xAA`/`0xB4`/`0xCC`/`0xD2`/`0xE1`/`0xFF`，控制字符 /T/（`0xFD`）依次位于 lane0-7。
> **O块**：`0x4B` 为标准有序集 BTF；本设计 XGMII 入口用 `txc=0x01 + /O/` 简化，标准入口为 lane0=/Q/、lane1-3=O code、lane4-7=/I/（txc=0xF1）。
> 未定义 BTF（如 `0x00`）按错误块处理。

#### 7.4.3.4 编码器 RTL 实现要点

```systemverilog
// pcs_64b66b_enc 核心逻辑框架
module pcs_64b66b_enc (
    input  logic        clk,           // 322.265625 MHz
    input  logic        rst_n,
    input  logic [63:0] xgmii_txd_i,   // XGMII 数据
    input  logic [7:0]  xgmii_txc_i,   // XGMII 控制 (1=控制字符)
    output logic [65:0] tx_block_o,    // 66-bit 编码块
    output logic        tx_valid_o
);
    // 判定块类型：
    //   txc == 8'h00 → D块 (sync_header = 2'b01)
    //   txc != 8'h00 → C块 (sync_header = 2'b10, 编码 Block Type Field)
    // 控制字符扫描: 从 xgmii_txc_i[7:0] 中定位 /S/ /T/ /I/ /E/ /O/
    // Block Type Field 编码: 根据控制字符位置选择对应的 Block Type
    // 输出: {sync_header[1:0], block_payload[63:0]}
endmodule
```

### 7.4.4 自同步加扰器/解扰器设计

#### 7.4.4.1 多项式

```
G(x) = x^58 + x^39 + 1
```

符合 IEEE 802.3 Clause 49.2.6。58-bit LFSR 自同步架构，TX 和 RX 使用相同多项式。

#### 7.4.4.2 LFSR 结构

```
┌─────────────────────────────────────────────────────────────┐
│  Serial Input (bit by bit)                                    │
│      │                                                        │
│      ▼                                                        │
│  ┌───┴───┐   ┌───┐   ┌───┐       ┌───┐   ┌───┐   ┌───┐     │
│  │  S₀   │→  │S₁ │→  │S₂ │→ ... →│S₃₈│→  │S₃₉│→  │S₅₇│     │
│  └───────┘   └───┘   └───┘       └───┘   └───┘   └───┘     │
│      ↑                                    │         │        │
│      │         ┌─────────────────────────┘         │        │
│      └─────────┤ XOR ←────────────────────────────┘        │
│                └───────────────────────────────────────────┘ │
│  输出 = S₅₇（最后一级）                                       │
│  反馈 = S₃₈ ⊕ S₅₇ （符合 x^58 + x^39 + 1）                  │
└─────────────────────────────────────────────────────────────┘
```

#### 7.4.4.3 加扰/解扰时序

- **加扰器（TX）**：每周期对 64-bit payload 进行并行 XOR 加扰。同步头 bit[1:0] **不加扰**（直接透传），仅 bit[65:2] 的 64-bit 参与加扰。
- **解扰器（RX）**：自同步特性——接收的已加扰数据直接移入 LFSR 作为反馈，无需发送端提供初始种子。锁定时间 ≤ 64 比特（LFSR 寄存器位宽远小于）。

#### 7.4.4.4 64-bit 并行 XOR 逻辑

```systemverilog
// 加扰：scrambled[i] = data[i] ^ lfsr_out[i]
// lfsr_out[i] 由当前 58-bit LFSR 状态计算第 i 位的预期输出
// 58-bit LFSR 并行预测: 使用矩阵幂预计算 64 个时刻的 LFSR 状态
module pcs_scrambler (...);
    logic [57:0] lfsr_state;
    logic [63:0] lfsr_out_parallel;
    
    // LFSR 并行输出预测（组合逻辑，6.4ns 内完成）
    // 基于 G(x) = x^58 + x^39 + 1 的生成矩阵
    // 58×64 的 XOR 网络，LUT 开销 ≤ 400
    assign lfsr_out_parallel = lfsr_parallel_predict(lfsr_state);
    assign tx_scrambled_o = tx_data_i ^ lfsr_out_parallel;
    
    // 更新 LFSR 状态（下一周期）
    // lfsr_state_next = lfsr_state_advance_64(lfsr_state)
endmodule
```

### 7.4.5 Gearbox 位宽转换

#### 7.4.5.1 功能概述

Gearbox 实现 66-bit PCS 内部位宽与 32-bit SerDes 接口位宽之间的双向转换。

| 方向 | 输入 | 输出 | 频率 | 说明 |
|------|------|------|------|------|
| TX | 66-bit | 32-bit | 322.265625 MHz | 66→32：每 33 个 66-bit 块产生 66 个 32-bit 字（33×66 = 66×32，每 33 周期对齐一次） |
| RX | 32-bit | 66-bit | 322.265625 MHz | 32→66：RX SerDes 32-bit 字拼接还原为 66-bit 块 |

#### 7.4.5.2 TX Gearbox 时序（66→32）

```
Cycle:  0           1           2           3           ...
        ┌───────────┬───────────┬───────────┬───────────┐
66b in  │  Block 0  │  Block 1  │  Block 2  │  Block 3  │  ...
        │  (66-bit) │  (66-bit) │  (66-bit) │  (66-bit) │
        └─────┬─────┴─────┬─────┴─────┬─────┴─────┬─────┘
              │           │           │           │
              ▼           ▼           ▼           ▼
        ┌───────────┬───────────┬───────────┬───────────┐
32b out │ B0[31:0]  │ B0[65:32] │ B1[29:0]  │ B1[63:32] │ ...
        │           │ +B1[1:0]  │ +B1[31:30]│ +B2[3:0]  │
        └───────────┴───────────┴───────────┴───────────┘

对齐周期: 33 × 66-bit = 2178 bit = 68.0625 × 32-bit → 每 33 个输入周期对齐一次
```

#### 7.4.5.3 RX Gearbox 时序（32→66）

```
Cycle:  0           1           2           3           ...
        ┌───────────┬───────────┬───────────┬───────────┐
32b in  │  Word 0   │  Word 1   │  Word 2   │  Word 3   │  ...
        │  (32-bit) │  (32-bit) │  (32-bit) │  (32-bit) │
        └─────┬─────┴─────┬─────┴─────┬─────┴─────┬─────┘
              │           │           │           │
              ▼           ▼           ▼           ▼
        ┌───────────┬───────────┬───────────┬───────────┐
66b out │ W0[31:0]  │ W1[1:0]   │ W2[31:0]  │ W3[3:0]   │ ...
        │+W1[31:2]  │+W2[31:2]  │+W3[31:4]  │+W4[31:4]  │
        └───────────┴───────────┴───────────┴───────────┘

块边界恢复由 pcs_block_sync 提供同步头锁定指示。
```

### 7.4.6 块同步 FSM（IEEE 802.3 Clause 49 Fig 49-12）

#### 7.4.6.1 状态机定义

```
                              ┌─────────┐
                    ┌────────►│ LOCK_0  │◄────────────────────────┐
                    │         └────┬────┘                          │
                    │              │ SH_valid=1 (正确同步头)        │
                    │              ▼                               │
                    │         ┌─────────┐                          │
                    │  ┌─────►│ LOCK_1  │◄─────┐                   │
                    │  │      └────┬────┘       │                   │
                    │  │           │ SH_valid=1  │ SH_invalid        │
                    │  │           ▼            │                   │
                    │  │      ┌─────────┐       │                   │
                    │  │ ┌───►│ LOCK_2  │◄──┐   │                   │
                    │  │ │    └────┬────┘    │   │                   │
                    │  │ │         │ SH_v=1  │ SH_inv               │
                    │  │ │         ▼         │   │                   │
                    │  │ │    ┌─────────┐    │   │                   │
                    │  │ │ ┌─►│ LOCK_3  │◄─┐ │   │                   │
                    │  │ │ │  └────┬────┘   │ │   │                   │
                    │  │ │ │       │ SH_v=1  │SH_inv                 │
                    │  │ │ │       ▼        │ │   │                   │
                    │  │ │ │  ┌──────────┐  │ │   │                   │
                    │  │ │ │  │64_GOOD   │──┘ │   │                   │
                    │  │ │ │  │(LOCKED)  │    │   │                   │
                    │  │ │ │  └────┬─────┘    │   │                   │
                    │  │ │ │       │64_consecutive_good              │
                    │  │ │ │       │(连续64个正确同步头)              │
                    │  │ │ │       ▼         │   │                   │
                    │  │ │ │  ┌──────────┐   │   │                   │
                    │  │ │ └──│64_BAD    │◄──┘   │                   │
                    │  │ │    │(RESYNC)  │       │                   │
                    │  │ │    └──────────┘       │                   │
                    │  │ │   65_consecutive_bad  │                   │
                    │  │ │   (连续65个错误同步头) │                   │
                    │  │ └──────────────────────┘                   │
                    │  │                                            │
                    │  └──── SH_invalid ────────────────────────────┘
                    │
                    └──── SH_invalid ───────────────────────────────┘
```

#### 7.4.6.2 状态转移规则

| 当前状态 | 事件 | 下一状态 | 说明 |
|---------|------|---------|------|
| **LOCK_0** | SH_valid（同步头 = 01 或 10） | LOCK_1 | 初始搜索，检测到有效同步头进入初步锁定 |
| **LOCK_0** | SH_invalid（同步头 = 00 或 11） | LOCK_0 | 继续搜索（滑窗前进 1 bit） |
| **LOCK_1** | SH_valid | LOCK_2 | 连续确认 |
| **LOCK_1** | SH_invalid | LOCK_0 | 误检测，回到搜索 |
| **LOCK_2** | SH_valid | LOCK_3 | 继续确认 |
| **LOCK_2** | SH_invalid | LOCK_0 | 误检测，回到搜索 |
| **LOCK_3** | SH_valid | LOCK_3 | 保持确认态 |
| **LOCK_3** | SH_invalid | LOCK_0 | 误检测，回到搜索 |
| **LOCK_3** | 64 连续正确 SH | **64_GOOD** | **锁定建立（LOCKED）** |
| **64_GOOD** | SH_valid | 64_GOOD | 锁定保持 |
| **64_GOOD** | 65 连续错误 SH | **64_BAD** | **锁定丢失（RESYNC）** |
| **64_BAD** | — | LOCK_0 | 重新搜索同步头 |

#### 7.4.6.3 2-bit 滑动窗口实现

```systemverilog
module pcs_block_sync (
    input  logic        clk,           // 322.265625 MHz
    input  logic        rst_n,
    input  logic [65:0] rx_block_i,    // 66-bit 接收块（未对齐）
    output logic        block_lock_o,  // 块锁定指示
    output logic        hi_ber_o,      // 高误码率告警
    output logic [65:0] aligned_block_o // 对齐后的 66-bit 块
);
    // 2-bit 移位寄存器滑动窗口: 共 66 个候选对齐位置
    // 每个周期检查 66 个候选位置的 2-bit（同步头位置）
    // 搜索: 找到 SH ∈ {2'b01, 2'b10} 的位置，锁定后维持该偏移
    // 锁定后: 按锁定偏移提取 66-bit 块，验证同步头
    
    typedef enum logic [2:0] {
        LOCK_0, LOCK_1, LOCK_2, LOCK_3, S64_GOOD, S64_BAD
    } sync_state_t;
    
    sync_state_t state;
    logic [5:0]  offset;           // 锁定偏移 (0-65)
    logic [6:0]  good_cnt;         // 连续正确计数 (0-64)
    logic [6:0]  bad_cnt;          // 连续错误计数 (0-65)
endmodule
```

### 7.4.7 BER 监测器设计

#### 7.4.7.1 滑动窗口算法

BER 监测器基于滑动窗口统计算法，持续评估链路误码率。

```
┌──────────────────────────────────────────────────────────┐
│  BER Monitor — Sliding Window Algorithm                   │
│                                                           │
│  窗口大小: W = 10^12 bits（默认，CSR 可配置）              │
│  误码阈值: TH_hi_ber = 10^-4（默认，CSR 可配置）          │
│                                                           │
│  数据结构:                                                │
│  ┌──────────────────────────────────────────┐            │
│  │ 滑动窗口 FIFO（深度 N，每条目 = 1周期误码数）│            │
│  │ entry[0] entry[1] ... entry[N-1]         │            │
│  └──────────────────────────────────────────┘            │
│     ↑ head                            ↑ tail              │
│                                                           │
│  算法:                                                    │
│     window_err_cnt += entry[head]  // 新周期误码加入      │
│     window_err_cnt -= entry[tail]  // 旧周期误码移出      │
│     hi_ber = (window_err_cnt > W × TH_hi_ber)             │
│                                                           │
│  每周期误码检测:                                           │
│     - 同步头错误: SH ∉ {01, 10}                           │
│     - 无效控制字符: Block Type Field 解码失败              │
│     - 非法块格式: 控制字符位置与 Block Type 不匹配         │
└──────────────────────────────────────────────────────────┘
```

#### 7.4.7.2 BER 监测器 RTL 参数

| 参数 | 默认值 | CSR 可配 | 说明 |
|------|--------|---------|------|
| 窗口大小（bits） | 10^12 | 是 | 约 100 秒 @ 10Gbps |
| hi_ber 阈值 | 10^-4 | 是 | BER > 10^-4 触发告警 |
| 窗口粒度（cycles） | 2^20 | 否 | 每个窗口条目 = 2^20 × 66 bits ≈ 69 Mbps |
| FIFO 深度 | 2^14 | 否 | 16384 条目 (≈1.20 Mbit)，按 100µs 背压窗口核算（MI-067） |

### 7.4.8 PCS 复位序列

PCS/PMA 层有严格的复位顺序要求（参考 IEEE 802.3 Clause 49.2.12 和 GTY Transceiver User Guide）：

1. **全局复位**：释放 `gt_reset_n`，等待 GTH/GTY PLL 锁定（`gt_pll_locked`，最长 1ms）
2. **PMA 复位**：脉冲 `txreset` / `rxreset`（≥ 1 个 pcs_clk 周期），等待 `tx_resetdone` / `rx_resetdone`
3. **PCS 复位**：脉冲 `txuserrdy` / `rxuserrdy`（`tx_resetdone` && `rx_resetdone` 后），等待 `tx_rdy` / `rx_rdy`
4. **块同步建立**：`rx_rdy` 后启动 `pcs_block_sync` FSM，监控 `block_lock` 信号
5. **BER 监测就绪**：`block_lock` 建立后 1ms 启动 BER 监测（排除锁定建立期间的初始误码）
6. **系统就绪**：`tx_rdy && rx_rdy && block_lock && !hi_ber` → `pcs_ready = 1`

```systemverilog
module pcs_reset_controller (
    input  logic clk, rst_n,
    // GTY 接口
    input  logic gt_pll_locked,
    output logic txreset, rxreset,
    input  logic tx_resetdone, rx_resetdone,
    output logic txuserrdy, rxuserrdy,
    // PCS 状态
    input  logic block_lock, hi_ber,
    // 输出
    output logic pcs_ready
);
    // FSM 状态: IDLE → WAIT_PLL → PMA_RESET → PCS_RESET → WAIT_BLOCK_LOCK → READY
endmodule
```

## 7.5 管理子系统 — CSR 寄存器规划

### 7.5.1 1G 兼容区（0x0400-0x063F）

完全兼容 MAC_1G 的寄存器映射（见 Mac_1G_Analysis_Report §9.1），包括：

| 地址 | 寄存器 | 说明 |
|------|--------|------|
| 0x404 | RX_CONFIG | bit28=rx_enable, bit30=jumbo_enable |
| 0x408 | TX_CONFIG | bit28=tx_enable |
| 0x40C | TX_IFG_DELAY | IFG 延迟 |
| 0x414 | RX_MAX_FRAME_LEN | RX 最大帧长 |
| 0x418 | TX_MAX_FRAME_LEN | TX 最大帧长 |
| 0x500-0x51C | MDIO_* | MDIO 控制 |
| 0x520-0x54C | CAM_ENTRY[0-3] | 前 4 个 CAM 表项（兼容 1G） |
| 0x600 | IRQ_ENABLE | bit[7:0] 中断使能 |
| 0x604 | IRQ_CLEAR | 中断清除 |
| 0x608 | IRQ_STATUS | 中断状态 |
| 0x60C | IRQ_PENDING | 中断挂起 |
| 0x610 | WDT_TIMEOUT_CYCLES | WDT 超时 |
| 0x614 | WDT_CTRL | WDT 控制 |
| 0x618-0x624 | TEMP_* | 过温保护阈值 |
| 0x628-0x62C | WDT_RETX_*/MONITOR_* | WDT 心跳 |
| 0x630 | UDP_CSUM_CTRL | UDP checksum |
| 0x634-0x638 | ISS_SEED/* | LFSR 种子 |

### 7.5.2 10G 扩展区（0x0640-0x0FFF）

| 地址 | 寄存器 | 位宽 | 访问 | 默认值 | 说明 |
|------|--------|------|------|--------|------|
| **0x0640** | **PCS_STATUS** | 32 | R | — | bit0=block_lock, bit1=hi_ber, bit2=rx_lol, bit3=elastic_buf_err |
| **0x0644** | **PCS_CTRL** | 32 | R/W | 0x0 | bit0=pcs_reset, bit1=prbs_en, [5:4]=prbs_sel (00=PRBS7,01=15,10=31) |
| **0x0648** | **LOOPBACK_CTRL** | 32 | R/W | 0x0 | [1:0]=loop_mode (00=NORMAL,01=PCS_LB,10=XGMII_LB,11=AXIS_LB) |
| **0x064C** | **PFC_CTRL** | 32 | R/W | 0x0 | [7:0]=pfc_enable_per_class, [15:8]=auto_pfc_en |
| **0x0650** | **PFC_QUANTA** | 32 | R/W | 0xFFFF_FFFF | PFC 暂停时间 (quanta, 512-bit time) |
| **0x0654** | **VLAN_CTRL** | 32 | R/W | 0x0 | bit0=rx_strip, bit1=tx_insert, bit2=stag_en (Q-in-Q) |
| **0x0658** | **VLAN_TCI** | 32 | R/W | 0x0 | [15:0]=TCI (PCP+DEI+VID)，用于 TX 插入 |
| **0x065C** | **MAX_FRAME_EXT** | 32 | R/W | 16384 | 扩展最大帧长（上限 16384） |
| **0x0660** | **STATS_CTRL** | 32 | R/W | 0x0 | bit0=snapshot（脉冲捕获快照）, bit1=clear |
| **0x0664** | **PRBS_ERR_CNT** | 32 | R | — | PRBS 错误计数器 |
| **0x0668** | **PRBS_LOCK** | 32 | R | — | bit0=prbs_locked |
| **0x066C** | **PHY_MODE** | 32 | R | — | bit0=current_mode (0=XGMII, 1=USXGMII) |
| 0x1000+ | 统计快照区 | — | R | — | 40-bit 计数器快照（RMON/MIB-II） |
| 0x2000+ | CAM 扩展区 | — | R/W | — | CAM 条目 4-31（每个 16 字节） |

### 7.5.3 中断设计（扩展）

| 中断位 | 中断源 | 类型 | 说明 |
|--------|--------|------|------|
| 0 | tx_underrun | 脉冲 | TX 引擎 underrun，帧尾部截断 |
| 1 | rx_frame_err | 脉冲 | RX CRC 错误或帧格式错误（每错误帧 1 次） |
| 2 | link_status_change | 电平 | 链路状态变化（link up → down 或 down → up） |
| 3 | wdt_timeout | 电平 | WDT 超时触发的复位告警 |
| **4** | **pcs_block_lock_loss** | **电平** | **[新增]** PCS 64B/66B 块失锁 |
| **5** | **hi_ber** | **电平** | **[新增]** PCS 高误码率告警 |
| **6** | **over_temp_alarm** | **电平** | 过温告警 (85℃) |
| **7** | **over_temp_shutdown** | **电平** | 过温关断 (95℃) |
| **8** | **wdt_hb_alarm** | **电平** | **[扩展]** WDT 心跳异常活锁告警 |
| **9** | **prbs_error** | **脉冲** | **[新增]** PRBS 测试错误检测到 |
| **10** | **pfc_pause_rxd** | **脉冲** | **[新增]** PFC PAUSE 帧接收 |


# 第 8 章：复用分析

## 8.1 复用策略概述

MAC_10G 以 MAC_1G 为基线，采用"最大化复用 + 最小化修改 + 精准新增"策略：

- **直接复用**：模块逻辑与时序与速率/位宽无关，代码零修改
- **需要修改**：模块逻辑与位宽/速率相关，保留架构但适配 64-bit 和 156.25MHz
- **全新设计**：1G 中不存在的新功能或接口（PCS/PMA、XGMII、VLAN 等）

## 8.2 从 1G 直接复用的模块清单

| 模块 | 1G 路径 | 复用理由 | 复用方式 |
|------|--------|---------|---------|
| `cdc_sync_2ff` | `rtl/cdc/cdc_sync_2ff.sv` | 单比特同步逻辑与时序无关，无关频率和位宽 | 直接复用（源码引用或复制） |
| `cdc_handshake_sync` | `rtl/cdc/cdc_handshake_sync.sv` | 握手协议无关数据位宽，仅需参数化 max_data_width | 直接复用（参数化 `MAX_WIDTH=128`） |
| `cdc_async_fifo` | `rtl/cdc/cdc_async_fifo.sv` | Gray 码 FIFO 逻辑通用，仅深度/位宽参数不同 | 直接复用（参数化 DEPTH/WIDTH），多实例 |
| `reset_sync` | `rtl/management/reset_sync.sv` | 异步复位同步释放，完全不用修改 | 直接复用 |
| `clock_monitor` | `rtl/management/clock_monitor.sv` | 时钟互检逻辑不变，互检时钟名参数化 | 直接复用 |
| `thermal_protect` | `rtl/management/thermal_protect.sv` | 纯阈值比较+FSM，与时钟域无关 | 直接复用 |
| `wdt_heartbeat_monitor` | `rtl/management/wdt_heartbeat_monitor.sv` | WDT 逻辑完全不变（V7-P1-02 已接入 retx_pulse） | 直接复用 |
| `arp_engine` | `rtl/tcpudp/l3/arp_engine.sv` | ARP 协议处理不依赖 MAC 速率 | 直接复用 |
| `icmp_engine` | `rtl/tcpudp/l3/icmp_engine.sv` | ICMP Echo 逻辑不依赖 MAC 速率 | 直接复用 |
| `ipv4_rx` | `rtl/tcpudp/l3/ipv4_rx.sv` | IPv4 头校验不依赖 MAC 速率 | 直接复用 |
| `ipv4_tx` | `rtl/tcpudp/l3/ipv4_tx.sv` | IPv4 组包不依赖 MAC 速率 | 直接复用 |
| `tx_arbiter` | `rtl/tcpudp/l3/tx_arbiter.sv` | 仲裁逻辑（ARP 优先）与速率无关 | 直接复用 |
| `l4_arbiter` | `rtl/tcpudp/l3/l4_arbiter.sv` | L4 仲裁（ICMP>TCP>UDP）与速率无关 | 直接复用 |
| `rx_demux` | `rtl/tcpudp/l3/rx_demux.sv` | EtherType 解复用逻辑不变 | 直接复用 |
| `tcp_toe` 核心状态机 | `rtl/tcpudp/tcp/tcp_toe.sv`（状态机+RTT+拥塞部分） | TCP 状态机和 RTT/拥塞算法与 MAC 速率完全解耦 | 直接复用核心逻辑块 |

> **复用统计**：15 个模块直接复用，约占 1G 代码量的 40%。

## 8.3 需要修改的模块清单

| 模块 | 1G 路径 | 修改范围 | 修改量估算 | 风险等级 |
|------|--------|---------|-----------|---------|
| `mac_1g_top` → `mac_10g_top` | `rtl/top/mac_1g_top.sv` | 新增 PCS/PMA 及 XGMII 接口例化；新增 VLAN/PFC 模块例化；时钟域从 3→4；CDC 实例数扩展 | 中度（~30% 新增） | 中 |
| `tx_engine` → `tx_engine_10g` | `rtl/mac_core/tx_engine.sv` | 数据位宽 8→64-bit；Preamble/FCS/Padding/IFG 均适配 64-bit；新增 tkeep 处理 | 重度（~50% 重写） | 中 |
| `rx_engine` → `rx_engine_10g` | `rtl/mac_core/rx_engine.sv` | 数据位宽 8→64-bit；SFD 检测从逐字节→64-bit 并行扫描+Lane 偏移；CRC32 并行 | 重度（~50% 重写） | 中 |
| `addr_filter` → `addr_filter_10g` | `rtl/mac_core/addr_filter.sv` | CAM 条目 4→32；并行匹配逻辑扩展（8× 并行比较器资源） | 中度（~20% 新增） | 低 |
| `stats_block` → `stats_block_10g` | `rtl/mac_core/stats_block.sv` | 计数器 32→40-bit；新增快照机制；新增 PFC 统计 | 中度（~25% 修改） | 低 |
| `csr_reg` | `rtl/management/csr_reg.sv` | 寄存器空间 4KB→64KB；新增 10G 扩展区域寄存器；新增地址译码逻辑 | 中度（~30% 新增） | 低 |
| `mdio_master` | `rtl/management/mdio_master.sv` | 新增 C45 帧格式支持；新增 C45 Address Frame + Data Frame 两阶段协议 | 中度（~20% 新增） | 中 |
| `irq_gen` | `rtl/management/irq_gen.sv` | 中断源 4→11；新增中断向量化输出；新增 IRQ_ENABLE/STATUS/PENDING 字段扩展 | 轻微（~15% 修改） | 低 |
| `axi_lite_if` | `rtl/interface/axi_lite_if.sv` | 地址位宽 12→16-bit（信号宽度影响译码） | 轻微（~10% 修改） | 低 |
| `axis_if_tx` | `rtl/interface/axis_if_tx.sv` | 数据位宽 8→64-bit；tkeep[7:0] 处理；73-bit FIFO 打包逻辑 | 中度（~40% 修改） | 中 |
| `axis_if_rx` | `rtl/interface/axis_if_rx.sv` | 数据位宽 8→64-bit；tkeep/tlast 生成 | 中度（~35% 修改） | 中 |
| `rx_parser` | `rtl/tcpudp/l3/rx_parser.sv` | 从 8-bit AXI-Stream 改为 64-bit AXI-Stream 输入，内部解析器适配 | 中度（~25% 修改） | 中 |
| `eth_tx` | `rtl/tcpudp/l3/eth_tx.sv` | 从 8-bit 输出改为 64-bit 输出 | 中度（~20% 修改） | 低 |
| `conn_table` | `rtl/tcpudp/rx/conn_table.sv` | 查找表条目 16→64；哈希函数复用，存储结构扩展 | 中度（~30% 修改） | 低 |
| `tcp_toe` per-conn 数组 | `rtl/tcpudp/tcp/tcp_toe.sv` | 连接数 16→64；per-conn 上下文数组大小 ×4；BRAM 存储扩展 | 中度（~25% 修改） | 中 |
| `tcp_rx` / `tcp_tx` | `rtl/tcpudp/tcp/tcp_rx.sv`, `tcp_tx.sv` | 数据接口 8→64-bit 适配；checksum 计算适配 | 轻微（~15% 修改） | 低 |
| `udp_rx` / `udp_tx` | `rtl/tcpudp/udp/*.sv` | 数据接口 8→64-bit 适配 | 轻微（~10% 修改） | 低 |
| `tcpudp_csr` / `tcpudp_stats` / `tcpudp_axi_lite` | `rtl/tcpudp/mgmt/*.sv` | 地址扩展 12→16-bit；新增统计快照接口 | 轻微 | 低 |

> **修改统计**：18 个模块需要修改，约占 1G 代码量的 50%。

## 8.4 需要全新设计的模块清单

| 模块 | 设计原因 | 复杂度 | 工作量(人天) |
|------|---------|--------|-------------|
| `pcs_pma_wrapper` | 1G 中 PCS/PMA 由片外 PHY 实现，10G 需片内集成 10GBASE-R PCS | **高** | 15-20 |
| `xgmii_if` | 1G 使用 RGMII/GMII，10G 需全新 XGMII 64-bit 控制字符编解码 | 中高 | 8-10 |
| `phy_adapt_10g` | 替代 1G 的 phy_adapt (RGMII)，实现 XGMII/USXGMII 双模式适配 | 中高 | 8-12 |
| `crc32_gen_64b` | 8-bit 串行 CRC32 无法满足 64-bit 周期处理需求，需 64-bit 并行 CRC32 | 中 | 3-5 |
| `crc32_chk_64b` | 同上，接收侧 64-bit 并行 CRC32 校验器 | 中 | 3-5 |
| `sfd_detect_64b` | 1G 逐字节 SFD 检测不适用 64-bit 字，需 Lane 偏移扫描检测 | 中 | 3-4 |
| `preamble_gen` | XGMII 前导码格式（START + 6×55 + SFD）与 GMII（7×55 + D5）不同 | 低 | 1-2 |
| `vlan_processor` | 1G 无 VLAN 支持，10G 需 802.1Q Tag 插入/剥离/统计 | 中 | 5-7 |
| `flow_ctrl_pfc` | 1G 只有基本 PAUSE，10G 需 PFC 8-Class 优先级流控 | 中高 | 6-8 |
| `loopback_ctrl` | 1G 无环回功能，10G 需三级环回（PCS/XGMII/AXI-S） | 中 | 3-5 |
| `prbs_gen_chk` | 1G 无 PRBS，10G 需 PRBS-7/15/31 生成器和校验器 | 中 | 4-5 |
| `elastic_buffer_mgmt` | PCS 弹性缓冲管理，监控溢出/欠载/补偿状态 | 中 | 3-4 |
| `block_lock_monitor` | 64B/66B 块同步状态机监控 | 低 | 2-3 |
| `pcs_reset_controller` | PCS/PMA 复杂复位序列控制（满足 PG157） | 中 | 3-4 |
| `gth_wrapper` (USXGMII 模式下) | GTH SerDes 配置与用户接口封装 | 中 | 5-7 |

> **新增统计**：15 个模块全新设计，预估总工作量约 65-95 人天。

## 8.5 复用比例总结

```
┌──────────────────────────────────────────────────────────┐
│  MAC_10G 模块来源分布（共约 48 个模块）                     │
│                                                          │
│  ████████████████████████████████░░░░░░░░░░░░░░░░░░░░   │
│  │   直接复用 15 个 (31%)    │      │      │             │
│                                                          │
│  ██████████████████████████████████████████████████░░   │
│  │          修改 18 个 (38%)            │      │         │
│                                                          │
│  ████████████████████████████████░░░░░░░░░░░░░░░░░░░░   │
│  │    全新设计 15 个 (31%)     │                         │
└──────────────────────────────────────────────────────────┘

代码量分布（估算）：
  复用代码：~3,500 行（40%）
  修改代码：~4,500 行（50%，含增量修改约 ~1,500 行新代码）
  新增代码：~6,000 行（100% 新代码）
  ─────────────────────────
  总计：    ~14,000 行
```

## 8.6 复用风险与缓解

| 风险 | 描述 | 缓解措施 |
|------|------|---------|
| **位宽适配遗漏** | 修改模式时未识别所有 8-bit 相关的硬编码宽度信号 | 代码审查 checklists：搜索 `[7:0]` 和 `8` 等硬编码；使用 `parameter DATA_WIDTH` 替换 |
| **CDC 验证盲区** | 新增 pcs_clk 域可能引入未覆盖的 CDC 路径 | 借助 clock domain crossing analysis（EDA 工具）；SVA 断言标注所有跨域路径 |
| **TCP 协议状态一致性** | 连接数 16→64 扩展时 per-conn 数组索引可能越界 | 形式验证 per-conn 数组访问（范围检查）；仿真 64 连接并行测试 |
| **1G 整改遗漏** | 1G P0/V5/V6/V7 整改中某些 Bug 修复可能未完全迁移到 10G 修改模块 | 整改遍历对照表跟踪每条 P0/V5/V6/V7 整改的 10G 落实状态 |


# 第 9 章：资源预估

## 9.1 各模块 LUT/FF/BRAM/DSP 预算

以下预算是基于 1G MAC 实际资源使用数据外推，结合 64-bit 位宽升级和新增模块的估算。

### 9.1.1 MAC 核心子系统

| 模块 | LUT | FF | BRAM (36Kb) | DSP | 估算依据 |
|------|-----|----|-----------|-----|---------|
| `tx_engine_10g` | 800 | 600 | 0 | 0 | 1G tx_engine ~200 LUT × 4 (64-bit 并行+状态机扩展) |
| `rx_engine_10g` | 1,200 | 900 | 0 | 0 | 1G rx_engine ~250 LUT × 4 + sfd_detect_64b (200 LUT) |
| `addr_filter_10g` | 1,500 | 800 | 0 | 0 | 1G addr_filter 4 条目 ~200 LUT; 32 条目 × 8 ≈ 1,500 |
| `crc32_gen_64b` | 400 | 200 | 0 | 0 | 64-bit 并行 CRC32，组合逻辑 LUT-heavy |
| `crc32_chk_64b` | 400 | 200 | 0 | 0 | 同上（独立实例） |
| `vlan_processor` (TX+RX) | 500 | 350 | 0 | 0 | Tag 插入/剥离 + 统计 |
| `flow_ctrl_pfc` | 1,200 | 600 | 2 | 0 | 8-Class PFC + 定时器 + PAUSE 帧生成/识别 |
| `stats_block_10g` | 600 | 1,200 | 4 | 0 | 40-bit 计数器 × ~30 + 快照缓冲 |
| `loopback_ctrl` | 200 | 150 | 0 | 0 | 三级 MUX + FSM |
| `prbs_gen_chk` | 300 | 250 | 0 | 0 | LFSR 生成器+校验器+错误计数器 |
| **MAC 核心小计** | **7,100** | **5,250** | **6** | **0** | — |

### 9.1.2 PHY 接口子系统

| 模块 | LUT | FF | BRAM (36Kb) | DSP | 估算依据 |
|------|-----|----|-----------|-----|---------|
| `xgmii_if` | 500 | 400 | 0 | 0 | 64-bit 控制字符编解码 |
| `phy_adapt_10g` | 800 | 600 | 0 | 0 | XGMII+USXGMII 双模式 MUX |
| `pcs_pma_wrapper` | 3,500 | 4,500 | 12 | 0 | 自研PCS全模块RTL：编码器+解码器+加扰器+解扰器+Gearbox+块同步+BER监测+弹性缓冲 |
| `sfd_detect_64b` | 200 | 100 | 0 | 0 | Lane 扫描逻辑（已计入 rx_engine） |
| `preamble_gen` | 100 | 80 | 0 | 0 | 简单的常数生成 |
| `elastic_buffer_mgmt` | 150 | 100 | 0 | 0 | 状态监控 |
| `block_lock_monitor` | 100 | 80 | 0 | 0 | 状态机 |
| `pcs_reset_controller` | 150 | 120 | 0 | 0 | 复位序列 FSM |
| **PHY 接口小计** | **5,500** | **5,980** | **16** | **0** | — |

### 9.1.3 自研 PCS/PMA 子系统资源

| 子模块 | LUT | FF | BRAM (36Kb) | 说明 |
|--------|-----|----|-----------|------|
| `pcs_64b66b_enc` | 800 | 400 | 0 | 64B/66B 编码器：同步头生成 + 控制字符映射表（ROM推断） |
| `pcs_64b66b_dec` | 600 | 350 | 0 | 64B/66B 解码器：同步头解析 + 反向控制字符映射 |
| `pcs_scrambler` | 400 | 200 | 0 | 自同步加扰器：58-bit LFSR（x^58+x^39+1），64-bit 并行 XOR |
| `pcs_descrambler` | 400 | 200 | 0 | 自同步解扰器：同上结构，RX 方向逆向 |
| `pcs_gearbox` | 1,200 | 900 | 4 | Gearbox：66→32/40 位宽转换 + 异步 FIFO，含读写指针管理 |
| `pcs_block_sync` | 500 | 300 | 0 | 块同步 FSM：Clause 49 Fig 49-12 六态状态机 + 2-bit 滑动窗口匹配 |
| `pcs_ber_monitor` | 300 | 250 | 0 | BER 监测器：滑动窗口计数器（可配置窗口/阈值），同步头错误+无效控制字符检测 |
| `elastic_buffer_mgmt` | 200 | 150 | 0 | 弹性缓冲管理：IDLE 插入/删除控制、半满/溢出/欠载检测 |
| GTY Transceiver wrapper | 300 | 200 | 0 | GTY 例化 wrapper + 复位序列控制 |
| **合计** | **4,700** | **2,950** | **4** | 全部自研 RTL（不含 GTY 硬核） |

### 9.1.4 管理子系统

| 模块 | LUT | FF | BRAM (36Kb) | DSP | 估算依据 |
|------|-----|----|-----------|-----|---------|
| `csr_reg` | 600 | 500 | 0 | 0 | 1G csr_reg ~400 LUT + 50% 扩展（新增 10G 区域） |
| `axi_lite_if` | 200 | 250 | 0 | 0 | 1G 直接复用，轻微地址扩展 |
| `mdio_master` | 300 | 200 | 0 | 0 | 1G ~200 LUT + C45 协议扩展 |
| `irq_gen` | 200 | 250 | 0 | 0 | 1G ~150 LUT + 中断源扩展 |
| `thermal_protect` | 150 | 100 | 0 | 0 | 直接复用 1G |
| `wdt_heartbeat_monitor` | 300 | 400 | 0 | 0 | 直接复用 1G |
| `clock_monitor` | 100 | 80 | 0 | 0 | 直接复用 1G |
| `reset_sync` (×4) | 50 | 150 | 0 | 0 | 每实例 ~15 LUT / ~40 FF |
| `iss_lfsr` | 100 | 100 | 0 | 0 | 直接复用 1G |
| **管理小计** | **2,000** | **2,030** | **0** | **0** | — |

### 9.1.5 CDC 桥接子系统

| 模块 | LUT | FF | BRAM (36Kb) | DSP | 估算依据 |
|------|-----|----|-----------|-----|---------|
| `cdc_async_fifo` (×5) | 500 | 500 | 0 (distributed RAM) | 0 | 异步 FIFO 控制逻辑（数据存储用 distributed RAM） |
| TX FIFO (8192×73) | 0 | 0 | 0 | 0 | distributed RAM ~598Kbit |
| RX FIFO (16384×73) | 0 | 0 | 48 | 0 | BRAM 存储：16384×73 ≈ 1.20Mbit ≈ 33 个 36Kb BRAM 理论下限，73-bit 位宽排布实际约 48 个（MI-067 由 131 收敛，待综合确认） |
| PCS TX FIFO (512×66) | 0 | 0 | 0 | 0 | distributed RAM ~34Kbit |
| PCS RX FIFO (512×66) | 0 | 0 | 0 | 0 | distributed RAM ~34Kbit |
| `cdc_sync_2ff` (×20) | 100 | 300 | 0 | 0 | 每实例 ~5 FF |
| `cdc_handshake_sync` (×6) | 300 | 400 | 0 | 0 | 每实例 ~50 LUT / ~70 FF |
| **CDC 小计** | **900** | **1,200** | **48** | **0** | — |

### 9.1.6 TCP/IP 协议栈子系统

| 模块 | LUT | FF | BRAM (36Kb) | DSP | 估算依据 |
|------|-----|----|-----------|-----|---------|
| `l3_stack`（复用/修改的综合） | 8,000 | 10,000 | 50 | 0 | 1G l3_stack ~6,000 LUT + 连接数扩展 ~+30% |
| `tcp_toe`（核心复用 + per-conn 扩展） | 6,000 | 7,500 | 40 | 0 | 1G tcp_toe ~4,500 LUT + 连接数 16→64 (~+30%) + TX/RX 缓冲 8KB→32KB (~+4 个 BRAM) |
| `tcp_rx` / `tcp_tx`（位宽适配后） | 1,000 | 800 | 4 | 0 | 1G ~700 LUT + checksum 64-bit 适配 |
| `udp_rx` / `udp_tx`（位宽适配后） | 400 | 300 | 2 | 0 | 1G ~300 LUT |
| 其余复用模块 | 1,000 | 1,200 | 0 | 0 | arp/icmp/ipv4/arbiter/demux 等不变 |
| **协议栈小计** | **16,400** | **19,800** | **96** | **0** | — |

## 9.2 总计资源汇总

| 资源类型 | MAC 核心 | PHY 接口 | 管理 | CDC | 协议栈 | **用户逻辑小计** | Xilinx IP | **总计** |
|---------|---------|---------|------|-----|--------|----------------|-----------|---------|
| **LUT** | 7,100 | 3,500 | 2,000 | 900 | 16,400 | **29,900** | 5,000 | **34,900** |
| **FF** | 5,250 | 3,480 | 2,030 | 1,200 | 19,800 | **31,760** | 7,000 | **38,760** |
| **BRAM (36Kb)** | 6 | 8 | 0 | 131 | 96 | **241** | 12 | **253** |
| **DSP** | 0 | 0 | 0 | 0 | 0 | **0** | 0 | **0** |
| **GTH Transceiver** | 0 | 0 | 0 | 0 | 0 | 0 | 1 | **1 Quad** |

> **注**：distributed RAM（TX FIFO ~590Kb + PCS FIFO ~68Kb ≈ 相当于 ~18 个 36Kb BRAM 等效 LUT-RAM）不计入 BRAM 列，但会计入 LUT 消耗（约 ~7,000 LUT）。

## 9.3 与目标器件对比

| 器件 | 总 LUT | 总 FF | 总 BRAM (36Kb) | 总 DSP | GTH |
|------|--------|-------|---------------|--------|-----|
| **MAC_10G 预估** | **34,900** | **38,760** | **253** | **0** | **1 Quad** |
| Xilinx UltraScale+ **xczu15eg**-ffvb1156-2-i | 341,280 | 682,560 | 744 | 3,528 | 16 |
| 利用率 | **10.2%** | **5.7%** | **34.0%** | **0%** | **6.3%** |

### 9.3.1 器件选型建议

| 器件 | 可行性 | 说明 |
|------|--------|------|
| **xczu15eg** | ✅ 充足 | 所有资源利用率低，BRAM 仅 34%，LUT/FF 均 < 15%，有大量余量用于未来 TSN 扩展。开发验证平台与目标交付平台统一为此器件（CRT-001） |
| **xczu3eg** (1G 器件) | ❌ 不够 | BRAM 仅 216 个，不足以容纳 RX FIFO (131 个 BRAM) + 协议栈 (96 个) |

> **器件选型结论（CRT-001）**：统一采用 **Xilinx Zynq UltraScale+ xczu15eg-ffvb1156-2-i**，开发验证平台与目标交付平台不区分。封装 ffvb1156，速度等级 -2，工业级（-i）。

## 9.4 功耗预算评估（CRT-002 新增）

> **说明**：GJB 7400 §5.2 要求网络设备进行功耗分析和热设计。本章节基于 §9.2 资源预估表进行初步功耗估算，精确值需在综合后使用 Xilinx Power Estimator (XPE) 进一步精细化。

### 9.4.1 功耗估算方法

使用 Xilinx UltraScale+ 架构典型功耗系数进行自底向上估算。动态功耗 = Σ(资源数量 × 单资源功耗 × 翻转率)，静态功耗基于器件规格书典型值。

### 9.4.2 分模块功耗估算

| 功耗项 | 资源数量 | 单资源功耗 (mW) | 翻转率因子 | 功耗 (W) | 估算依据 |
|--------|---------|---------------|-----------|---------|---------|
| **Logic 功耗** | 34,900 LUT | 0.5 mW/LUT | 30% toggle rate | **17.5** | 每 LUT 约 0.5mW @ 156.25MHz，30% 平均翻转率 |
| **BRAM 功耗** | 253 × 36Kb | 8 mW/BRAM | — | **2.0** | 读写使能率约 50%，典型 8mW/个 |
| **DSP 功耗** | ~50 | 5 mW/DSP | — | **0.25** | 基本算术运算，非高强度 MAC |
| **GTY 收发器** | 4 ch | 250 mW/ch | — | **1.0** | 10.3125Gbps 线速率，含 CDR + PLL |
| **时钟网络** | — | — | — | **1.5** | 全芯片时钟树典型值（BUFG + MMCM + 分布网络） |
| **静态功耗** | — | — | — | **3.0** | xczu15eg 规格书典型值（25°C nominal） |
| **总计 (Typical)** | — | — | — | **~25** | |
| **总计 (Max)** | — | — | — | **~35** | Worst-case PVT (Slow corner, 85°C, Vccmin) |

### 9.4.3 功耗分布

```
                    功耗分布（Typical ~25W）

    Logic ████████████████████████████████████████  70%
    BRAM  ████████                                  8%
    DSP   █                                          1%
    GTY   ████                                      4%
    Clock ██████                                    6%
    Static ████████████                             12%
          └─────────────────────────────────────────┘
```

### 9.4.4 散热方案推荐

| 散热方式 | 散热能力 | 适用性 | 评估 |
|---------|---------|--------|------|
| 自然散热 | ≤ 10W | ❌ 不适用 | 25W 远超自然散热极限 |
| **风冷（散热片 + 风扇）** | **15-50W** | **✅ 推荐** | **裕量 > 40%（35W Max vs 50W 散热能力），满足 GJB 7400 热设计裕量 ≥ 20% 要求** |
| 传导散热（冷板） | > 50W | 可选 | 适用于密闭环境/航空电子 |

**推荐方案**：风冷（散热片 + 风扇），散热能力 ≥ 50W，裕量 > 40%。PCB 布局需保证 GTY Quad、电源模块与散热片良好热耦合。

### 9.4.5 过温保护阈值（基于功耗估算）

| 等级 | 阈值 | 措施 | 恢复条件 |
|------|------|------|---------|
| 告警 | 85°C | 中断上报，日志记录 | 温度降至 80°C 以下 |
| 降频 | 95°C | 关闭 TX 通路，仅维持 RX 和 CSR 可访问 | 温度降至 90°C 以下 |
| 关断 | 105°C | 所有通路关闭（含 GTY），仅保留管理接口 | 手动复位 |

> **注**：本章节为基于资源预估的初步功耗估算。XPE 精确功耗分析需在综合完成后执行，届时更新功耗数据至本表。

### 9.4.6 时钟门控（预留、未实现）

| 项 | 状态 | 说明 |
|----|------|------|
| `clk_gate_ctrl` 模块 | 预留（RTL 保留、未例化） | `rtl/mgmt/clk_gate_ctrl.sv` 仅作参考实现保留，顶层自 MI-067 起不再例化 |
| 顶层 BUFGCE 接入 | **未实现** | 原实例的 `mac_core_clk_en` / `stats_clk_en` / `mdio_clk_en` / `intr_clk_en` / `gate_status` 全部悬空，未驱动任何时钟缓冲 |
| 动态功耗收益 | **0（不得计入功耗预算）** | 本章 §9.4.2 的功耗估算不含任何时钟门控收益 |

> **未接入原因（MI-067 评估结论）**：`mac_core_clk_en` 对应 xgmii_clk（MAC 数据面 + RX CDC 写侧 + WDT 共用）、`stats_clk_en` 对应 pcs_clk（统计与 PCS 数据面共用）、`mdio_clk_en` / `intr_clk_en` 对应 s_axi_aclk（AXI-Lite / CSR 自身时钟）。在不拆分时钟域的前提下接入 BUFGCE 会冻结看门狗与跨域写指针、或关断管理总线自身，必须先在架构上为各域拆出独立时钟并补齐对应 CDC，属架构级改造。因此本批删除顶层死逻辑，不保留悬空输出，也不宣称任何功耗收益。

## 9.5 资源优化策略

| 优化项 | 当前预算 | 优化方案 | 潜在节省 | 代价 |
|--------|---------|---------|---------|------|
| RX FIFO BRAM | 131 个 BRAM (36Kb) | **已实施 (MI-067)**：深度 65536 → 16384（100µs 背压窗口核算），并提前 64 条目拉背压 | ~83 BRAM（131→48） | 背压响应要求收紧至 ≤100µs，超时整帧丢弃计入 RX_DROP_CNT |
| 协议栈 BRAM | 96 个 BRAM | TCP TX/RX 缓冲 8KB→4KB（1G 水平），per-conn 共享缓冲池 | ~40 BRAM | 吞吐量下降（小窗口） |
| Distributed RAM 优化 | ~7,000 LUT | TX FIFO 改用 BRAM（2 个 BRAM vs distributed RAM） | ~6,000 LUT，但 +2 BRAM | 时序路径略长 |


# 第 10 章：技术风险与缓解措施

## 10.1 风险登记表

下表编号遵循 MAC_10G 项目风险管理规范（RISK-xxx），与 Issue Log 和开发计划关联。

| 风险编号 | 风险描述 | 类别 | 概率 | 影响 | 风险等级 | 缓解措施 | 责任人 | 触发条件 | 关联 Issue |
|---------|---------|------|------|------|---------|---------|--------|---------|-----------|
| **RISK-001** | XGMII 接口 64-bit @ 156.25MHz 时序收敛困难：控制字符编解码 + Lane 偏移补偿组合逻辑过长，可能超出 6.4ns 时序预算 | 时序/物理 | 中 | 高 | **高** | ① 加 1 级流水线寄存（start/term detect → next cycle output）；② 使用 Retiming 综合优化；③ XDC 追加 max_delay 约束；④ 备选：降级到 32-bit DDR 模式（时序预算翻倍） | 前端工程师 | 综合后最差负裕量 > 0.5ns | ISS-10G-010 |
| **RISK-002** | PCS/PMA自研RTL实现复杂度高：64B/66B编解码状态机+加扰器+Gearbox+块同步+BER监测全自研，无Xilinx IP辅助。块同步FSM（Clause 49 Fig 49-12）六态状态机正确性难以保证，自同步加扰器LFSR多项式（x^58+x^39+1）与Gearbox位宽转换配合可能存在时序与功能缺陷 | 集成/IP | 高 | 高 | **高** | ① 严格遵循 IEEE 802.3 Clause 49 标准逐条实现，建立 Clause 49 合规检查表；② 建立独立 pcs_reset_controller 模块管理复位序列；③ 仿真中注入同步头错误/失锁异常激励（Clause 49 Annex 49A 测试向量）；④ 预留 pcs_clk 域独立 debug port 用于 SignalTap/ILA；⑤ 先独立验证每个子模块（编码器/加扰器/Gearbox/块同步），再集成验证 | 集成工程师 | 块同步FSM仿真中64_GOOD状态无法稳定进入 | ISS-10G-002, ISS-10G-011 |
| **RISK-003** | RX FIFO BRAM 消耗过大：当前估算 131 个 36Kb BRAM，在 xczu7ev 上占比 42%，进度冗余不足，可能阻碍后续 TSN 扩展 | 资源/面积 | 中 | 中 | **中** | ① **已实施 (MI-067)**：浅 FIFO + 主动背压，深度 65536→16384，估算 131→~48 个 RAMB36；② 使用 UltraRAM (288Kb) 替代 Block RAM 减少 BRAM 消耗（若器件支持）；③ 优化统计共享 BRAM | 前端工程师 | 综合后 BRAM > 100（仅 MAC 侧） | ISS-10G-008 |
| **RISK-004** | 64-bit CRC32 并行校验器延迟过大：组合逻辑 N× 扇入过大，无法在 6.4ns 下单周期完成 64-bit CRC32 | 时序/关键路径 | 低 | 高 | **中** | ① 使用 Xilinx CRC32 IP 或在线生成器（支持 64-bit 并行）；② 若仍有时序压力，加 1 周期 pipeline（accept 2-cycle FCS latency）；③ 检查 LUT 扇出限制 | 前端工程师 | 综合后 crc_path 负裕量 | ISS-10G-009 |
| **RISK-005** | CDC 多域验证遗漏：10G 引入 pcs_clk (322.265625MHz) 域后，CDC 路径从 1G 的 10+ 条增加到 20+ 条，可能遗漏跨域同步 | CDC/验证 | 中 | 高 | **高** | ① 使用 Vivado CDC Report 自动检测所有 CDC 路径；② 强制所有跨域信号显式标注（`cdc_sync_2ff` 且 `ASYNC_REG=true`）；③ CDC 设计审查 checklists；④ SVA 断言标注所有跨域边界 | 验证工程师 | CDC Report 发现 Unconstrained CDC path | ISS-10G-003, ISS-10G-016 |
| **RISK-006** | TCP 连接数扩展 16→64 后性能退化：per-conn 管理数组越界、查找表冲突率增加、BRAM 访问冲突导致吞吐下降 | 性能/协议 | 中 | 中 | **中** | ① 形式验证 per-conn 数组索引边界；② 哈希函数从单一哈希改为双哈希 + 溢出链；③ 仿真 64 连接并发测试；④ RTL 中显式 parameter 化 MAX_CONN | 协议栈工程师 | 合成后 TCP 吞吐低于 8Gbps | ISS-10G-004, ISS-10G-015 |
| **RISK-007** | 1G 整改经验未完全迁移：1G 经过 P0/V5/V6/V7 多轮整改，部分 Bug 修复可能未在 10G 修改模块中落实 | 质量/继承 | 中 | 中 | **中** | ① 建立 1G→10G 整改溯源矩阵（每条 P0/V5/V6/V7 整改 → 检查对应的 10G 修改模块是否落实）；② 代码审查强制检查；③ Verilator lint 自动检查已知模式 | 质量工程师 | 代码审查 checklist 缺失 | ISS-10G-001 |
| **RISK-008** | AXI4-Stream 64-bit tkeep/tlast 协议不兼容：PS 侧 DMA 驱动期望的 tkeep/tlast 行为与 MAC_10G 实现的微妙时序差异导致数据错位 | 接口/集成 | 中 | 高 | **高** | ① 编写详细的 tkeep/tlast 协议验证 TB（约束随机化）；② 与 DMA 驱动开发者联合确认时序规范；③ 提供 1G→10G 驱动迁移指南（文档）；④ 硬件提供可配置的 tkeep/tlast 生成策略 | 集成工程师 | 集成测试帧错位 | ISS-10G-005, ISS-10G-013 |
| **RISK-009** | PFC 8-Class 流控与标准 PAUSE 兼容性冲突：软件在 PFC 使能后误发标准 PAUSE，或两协议同时激活导致帧格式冲突 | 协议/兼容性 | 低 | 中 | **低** | ① 硬件级互斥：PFC_EN & PAUSE_EN 不能同时为 1；② CSR 寄存器硬件互锁；③ 软件驱动层 PFC/PAUSE 使能函数加互斥锁 | 软件工程师 | 集成测试 PFC+PAUSE 同时使能 | ISS-10G-012 |
| **RISK-010** | USXGMII GTH 通道信号完整性不足：高速 SerDes 通道（10.3125Gbps）在 PCB 上信号衰减导致 RX 眼图闭合 | 硬件/物理 | 低 | 高 | **中** | ① 使用 GTH RX Equalization (CTLE+DFE) 自适应补偿；② PCB 设计遵循 10G 差分走线规范（100Ω 差分阻抗，等长 <5mil）；③ 提供 GTH 眼图扫描脚本 | 硬件工程师 | 眼图高度 < 100mV (diff) | ISS-10G-017 |
| **RISK-011** | PRD 功能需求过多导致范围蔓延：VLAN、PFC、PRBS、C45 MDIO 等新增功能同时开发，资源分散导致关键路径阻塞 | 项目管理 | 高 | 中 | **高** | ① 采用 TDD 微改进模式，分阶段交付：M1（核心 MAC+PCS）→M2（VLAN+PFC）→M3（C45+扩展）；② 每阶段独立验证，M1 完成后锁定接口再进入 M2；③ 开发计划中明确各阶段的可交付物 | PM | M1 阶段超过 6 周 | ISS-10G-006 |
| **RISK-012** | UltraScale+ BRAM 数量不足阻碍 xczu7ev 部署：预估 253 BRAM 已接近 xczu7ev 的极限（312），未来 TSN/QoS 扩展需要更多 BRAM | 器件选型 | 中 | 中 | **中** | ① 优先确认目标器件（建议 xczu15eg）；② 若必须 xczu7ev，执行 BRAM 优化（见 §9.4）；③ 预留 UltraRAM 选项（xczu7ev 有 96 个 URAM 288Kb） | 架构师 | 客户明确要求 xczu7ev | ISS-10G-007 |

## 10.2 风险等级定义

| 等级 | 标记 | 定义 | 响应策略 |
|------|------|------|---------|
| **高** | 🔴 | 概率中及以上 + 影响高；或概率高 + 影响中及以上 | 必须在开发第一阶段解决，否则项目不可行 |
| **中** | 🟡 | 概率低/中 + 影响中/高；或概率高 + 影响低 | 有缓解计划，持续监控，必要时升级 |
| **低** | 🟢 | 概率低 + 影响低 | 记录但接受，定期检查触发条件 |

## 10.3 高等级风险聚焦

当前 12 个已识别风险中，**高等级风险 4 项**（RISK-001, RISK-002, RISK-005, RISK-008），集中在以下领域：

| 聚焦领域 | 高风险数 | 关键瓶颈 |
|---------|---------|---------|
| **时序收敛** | 2 (RISK-001, RISK-004 中高) | XGMII 156.25MHz 64-bit 路径 + CRC32 |
| **IP 集成** | 1 (RISK-002) | PCS/PMA 复位序列 |
| **CDC 验证** | 1 (RISK-005) | 多域 CDC 完整性 |
| **接口兼容性** | 1 (RISK-008) | AXI-Stream 协议字节对齐 |

## 10.4 风险监控机制

1. **周度风险评审**：每周开发计划 review 中更新风险状态（概率/影响/触发条件）
2. **Issue Log 联动**：每个风险项关联一个或多个 Issue Log 条目，Issue 状态驱动风险降级
3. **门禁条件**：
   - M1 阶段结束时：RISK-001/002/004/005 必须降为中或低
   - M2 阶段结束时：RISK-008/009/006 必须降为中或低
   - 正式发布前：所有高风险必须关闭或降级
4. **升级路径**：触发条件满足后 48 小时内升级至技术负责人，72 小时内提供缓解计划更新


---

## 文档签署（受控签署栏）

| 角色 | 姓名/代号 | 日期 | 结论 |
|------|-----------|------|------|
| 编制 | 待签 | 待签 | 待签 |
| 审核 | 待签 | 待签 | 待签 |
| 批准 | 待签 | 待签 | 待签 |

> **占位说明**：本栏姓名/日期/结论均未填写，由签署责任人本人手工填写；签署责任人（角色代号）由项目经理指派，本栏不预填。
> 本栏 2026-12-21 由文档工程师补建，**未代签**；在签署完成前本文档不构成受控发布。
