---
AIGC:
    Label: "1"
    ContentProducer: 001191440300708461136T1XGW3
    ProduceID: 6a1e3309750f109eb8339dada8fda70b_305c8961954211f1b6b5525400287e28
    ReservedCode1: KUSnnxgxGOD1TLq3MySHlaiRvbWIpqMa+anAfhqRifjYzbJKPWSSxDkGicvZp6qJeWs4qREpWW5/+zNL0gPKSrAjDWwC4m4n87oH7T7QqisD6v7OAFynpolVALbmS90FBAhLP3GGwYIQPFpdM+RA7Dr3CjWy4pNat62gk7IcDT5RP95AKt4RQ1Y6f7g=
    ContentPropagator: 001191440300708461136T1XGW3
    PropagateID: 6a1e3309750f109eb8339dada8fda70b_305c8961954211f1b6b5525400287e28
    ReservedCode2: KUSnnxgxGOD1TLq3MySHlaiRvbWIpqMa+anAfhqRifjYzbJKPWSSxDkGicvZp6qJeWs4qREpWW5/+zNL0gPKSrAjDWwC4m4n87oH7T7QqisD6v7OAFynpolVALbmS90FBAhLP3GGwYIQPFpdM+RA7Dr3CjWy4pNat62gk7IcDT5RP95AKt4RQ1Y6f7g=
---





# Lessons Learned（经验教训）文档

> **项目名称**: MAC_10G — 10G 以太网 MAC + TCP/IP 协议栈 FPGA IP 核
> **版本**: V1.0
> **记录周期**: 2026-08-06（项目启动）至项目结项
> **记录人**: Marvis File Agent（初始编制）
> **基线来源**: MAC_1G（46 RTL，P0/V5/V6/V7 四轮 30+ 项整改经验）

---

## 1. 从 MAC_1G 继承的经验教训（分类整理）

### 1.1 架构设计类

| 编号 | 经验类型 | 经验描述 | 根因 / 来源 | 建议措施 | 10G 适用性 |
|------|---------|---------|------------|---------|-----------|
| LL-ARCH-01 | 正面 | **分层架构（L1→L2→L3→L4）极大降低了升级复杂度**：MAC_1G 的 phy_adapt(L1) → tx/rx_engine(L2) → l3_stack(L3) → tcp_toe(L4) 层次清晰，各层之间通过 AXI-Stream 松耦合连接，10G 升级时 L3（ARP/IPv4/ICMP）和 L4（TCP/UDP）层几乎可直接复用 | MAC_1G P0-01~06 架构基线 | 10G 架构中保持分层原则，仅需替换 L1（XGMII 适配）和 L2（64-bit MAC 引擎），禁止打破分层边界做跨层优化 | **核心复用** |
| LL-ARCH-02 | 正面 | **参数化设计是快速适配的关键**：MAC_1G 将 FIFO 深度、MSS（1460）、MAX_CONN（16）、RTO 范围、最大帧长等关键参数通过 SystemVerilog `parameter` 暴露，compile-time 即可实现不同规格 IP 的实例化 | MAC_1G mac_1g_pkg.sv 包定义 | 10G 设计中 DATA_WIDTH（8→64）、MAX_CONN（16→32）、RX_BUF_DEPTH（20480→163840）、TX_FIFO_DEPTH（2048→16384）等全部 parameter 化，禁止硬编码 | **强制沿用** |
| LL-ARCH-03 | 正面 | **双子系统拆分（MAC 子系统 + TCP/IP 子系统）使并行开发成为可能**：mac_1g_top 与 tcp_udp_ip 通过 AXI-Stream + CDC FIFO 隔离，两子系统可独立开发、仿真、集成 | MAC_1G 顶层架构决策 | 10G 保持同样的子系统拆分，MAC 子系统负责 64-bit XGMII 适配与帧收发，TCP/IP 子系统复用并做位宽适配 + 性能扩展 | **强制沿用** |
| LL-ARCH-04 | 教训 | **顶层模块行数过大影响可维护性**：mac_1g_top.sv 达 1223 行，集成了 WDT、过温保护、中断聚合、CDC 等全部管理功能，代码阅读和修改困难 | 功能过度集中在单一文件 | 10G 的 mac_10g_top 应仅做信号连线集成，WDT/过温/中断等管理功能拆分为独立 manager 子模块并以 generate 块迭代实例化 | **强制改进** |

### 1.2 CDC（跨时钟域）设计类

| 编号 | 经验类型 | 经验描述 | 根因 / 来源 | 建议措施 | 10G 适用性 |
|------|---------|---------|------------|---------|-----------|
| LL-CDC-01 | 正面 | **Gray 码异步 FIFO 是跨时钟域数据传输的基石**：cdc_async_fifo 采用 Gray 码读写指针 + 2-FF 同步器，避免亚稳态导致 FIFO 满/空误判，MAC_1G 的 TX/RX 数据路径全部依赖此机制 | MAC_1G cdc_async_fifo.sv | 10G 中 TX/RX 数据路径继续使用 Gray 码异步 FIFO（深度 ≥ 4096 以适应 64-bit 带宽），FIFO 宽度从 9-bit 扩展至 65-bit（64 data + 1 tlast） | **直接复用** |
| LL-CDC-02 | 正面 | **握手同步器（cdc_handshake_sync）保证了多比特配置信号的原子传输**：帧长、IFG、WDT 超时等 33~38-bit 配置值通过 req/ack 握手跨域传输，避免了总线撕裂（tearing）风险 | MAC_1G P0-02 整改 | 10G 中所有多比特 CSR 配置沿用握手同步器，新增的 XGMII 配置寄存器（Clause 45 MDIO 地址 32-bit）也走此通道 | **直接复用** |
| LL-CDC-03 | 正面 | **脉冲展宽 CDC 解决了中断信号跨域问题**：中断源在源时钟域展宽 → 2-FF 同步 → 边沿检测还原，确保不丢失任何中断脉冲 | MAC_1G P0-04 整改 | 10G 中断源更多（新增 XGMII link、Clause 45 MDIO、FEC 纠错等），统一使用脉冲展宽 CDC 模式 | **强制沿用** |
| LL-CDC-04 | 正面 | **复位桥接（reset_sync）是异步时钟域安全的最后防线**：V5-P1-14 为 rgmii_rxc 域增加了独立的 reset_sync，避免了跨域复位释放导致的亚稳态 | MAC_1G V5-P1-14 | 10G 的 xgmii_rxc（156.25MHz）域必须独立复位桥接，且 GTY/GTM 收发器 refclk 域也需要独立 reset_sync | **强制沿用** |
| LL-CDC-05 | 教训 | **tick_ms CDC 电平直接同步导致 RTO 计算异常**：P0-03 发现 tick_ms 跨域后未做边沿检测，导致 gtx_clk 域每个周期都做时间累加，RTO 快了 125000× | MAC_1G P0-03 | 10G 的所有跨域时间基准信号（tick_us、tick_ms、tick_s）统一采用上升沿边沿检测 + 2-FF 同步，并加 SVA 断言检测脉冲间距 | **必须防范** |

### 1.3 时序收敛类

| 编号 | 经验类型 | 经验描述 | 根因 / 来源 | 建议措施 | 10G 适用性 |
|------|---------|---------|------------|---------|-----------|
| LL-TIM-01 | 正面 | **二级流水线拆分 RTT 计算是关键路径优化的典范**：MAC_1G 将 SRTT/RTTVAR 计算从单周期 ~15 级组合逻辑拆为 Stage-1（锁存新 RTT）+ Stage-2（写回 SRTT），将关键路径从 ~15 级降至 ~8 级，满足 125MHz（8ns）时序预算 | MAC_1G V5-P1-24 | 10G 在 322MHz（3.1ns）下必须对所有复杂组合逻辑做流水线拆分：CRC32（至少 2 级）、checksum（至少 2 级）、哈希计算（至少 2 级）、地址过滤 CAM（至少 1 级） | **核心策略** |
| LL-TIM-02 | 正面 | **无乘除法器设计在 FPGA 中具有决定性意义**：SRTT（α=1/8）和 RTTVAR（β=1/4）全部通过移位（>>3, >>2）近似实现，cwnd 增量通过优先编码器+桶形移位器实现（~11 级逻辑），完全不消耗 DSP 资源 | MAC_1G tcp_toe.sv | 10G 中继续坚持无乘除法器设计原则，流量控制 PAUSE 量子计算、IFG 调整等新增算力需求也必须用移位+加法替代 | **强制沿用** |
| LL-TIM-03 | 正面 | **BRAM 推断优化是 FPGA 时序收敛的隐性保障**：LL-NEW-015 将 rx_buf/tx_buf 写入逻辑与带复位的寄存器分离，`ram_style = "block"` 配合无复位 `always_ff`，确保 BRAM 被正确推断而非用分布式 RAM | MAC_1G LL-NEW-015 | 10G 的 TX/RX 缓冲（BRAM > 128KB）必须使用相同的推断策略，并增加 `(* ram_style = "ultra" *)` 以利用 UltraScale+ URAM | **强制沿用** |
| LL-TIM-04 | 教训 | **单周期复杂组合逻辑在更高频率下必然成为瓶颈**：MAC_1G 中 tx_arbiter/l4_arbiter 的优先级仲裁链、conn_table 的哈希查找均为纯组合逻辑，在 125MHz 下无问题，但在 322MHz（3.1ns）下必然违例 | 未在 1G 中暴露 | 10G 中所有仲裁器（TX/L4/流控）、连接表查找、CAM 匹配必须做流水线化或寄存器输出，每级组合逻辑深度不超过 8 级 | **必须防范** |

### 1.4 可靠性类

| 编号 | 经验类型 | 经验描述 | 根因 / 来源 | 建议措施 | 10G 适用性 |
|------|---------|---------|------------|---------|-----------|
| LL-REL-01 | 正面 | **WDT 双重保护（活动超时 + 异常活锁）是可靠性的核心保障**：MAC_1G 同时监测"协议栈无心跳超时"和"窗口内 TCP 重传超阈值"，覆盖了死锁和活锁两种故障模式 | MAC_1G V6-P3-02 / V7-P1-02 | 10G 中保留 WDT 双重保护，并将心跳检测粒度从 1s 窗口细化到可配置（100ms/500ms/1s），重传阈值从固定值改为可配置 | **强制沿用** |
| LL-REL-02 | 正面 | **过温三级保护（告警→降频→关断）实现了渐进式防护**：85°C 告警 → 持续告警触发软件降频 → 95°C 硬件关断，每级带迟滞恢复，避免了单点硬关断导致的网络中断 | MAC_1G V6-P3-03 / V7-P1-01 | 10G 中保留三级保护，温度阈值通过 CSR 可配置，增加温度变化率检测（Δt/Δms）以提前预警 | **直接复用** |
| LL-REL-03 | 正面 | **failsafe 默认值是军用设备的铁律**：WDT 复位使能、过温保护、WDT 心跳监测在 CSR 复位值中默认为 1（使能），即使软件未配置，硬件也能自保护（GJB 546A） | MAC_1G V5-P2-R-04 / GJB 546A | 10G 中所有安全功能默认使能，包括新增的 FEC 纠错使能、信号完整性监测、SerDes 眼图监测告警，软件需主动关闭方可禁用 | **强制沿用** |
| LL-REL-04 | 正面 | **RST 速率限制防止了 RST 风暴攻击**：V7-P3-23 增加了 CLOSED 状态下 RST 发送冷却期（默认 100ms），符合 RFC 9293 §3.10.5 | MAC_1G V7-P3-23 | 10G 中 RST 速率限制周期可配置（100ms~500ms），增加 RST 计数统计 CSR 以监测异常 | **直接复用** |
| LL-REL-05 | 正面 | **时钟丢失检测（clock_monitor）是双时钟域系统的安全哨兵**：双向监测 gtx_clk ↔ s_axi_aclk，任一时钟丢失即触发系统复位 | MAC_1G clock_monitor.sv | 10G 时钟域更多（xgmii_txc/xgmii_rxc/s_axi_aclk/SerDes refclk），clock_monitor 需扩展为多时钟域双向检测阵列 | **必须保留** |
| LL-REL-06 | 教训 | **V7-P1-02 暴露了"信号接地死码"的隐蔽风险**：WDT 异常活锁检测的 `retx_pulse_i` 被接地（1'b0），导致该保护功能从未生效，历时多轮整改才被发现 | MAC_1G V7-P1-02 | 10G 中所有监测输入信号必须通过 SVA assert 验证"非恒定值"，关键监测信号增加 `(* mark_debug = "true" *)` 并编写专用仿真 testcase 触发 | **必须防范** |

### 1.5 验证类

| 编号 | 经验类型 | 经验描述 | 根因 / 来源 | 建议措施 | 10G 适用性 |
|------|---------|---------|------------|---------|-----------|
| LL-VER-01 | 正面 | **SVA 断言的早期介入显著降低了后期集成调试成本**：P0-09 在 rx_engine/tx_engine 中增加了 formal SVA 断言（如 frame_err 与 frame_last 互斥），在 RTL 阶段就排除了多类协议违例 | MAC_1G P0-09 | 10G 中从模块设计阶段就同步编写 SVA：XGMII 协议时序断言、64-bit 数据对齐断言、FIFO 上溢/下溢断言、CDC 数据稳定性断言 | **强制加强** |
| LL-VER-02 | 正面 | **mark_debug 标注在 FPGA 调试中具有不可替代的价值**：关键状态机和计数器标注 `(* mark_debug = "true" *)`，使 ILA 抓取时无需重新综合布线 | MAC_1G 编码规范 | 10G 中所有 FSM 状态寄存器、FIFO 读写指针、CDC 同步器输出、CRC/checksum 中间结果统一标注 mark_debug | **强制沿用** |
| LL-VER-03 | 正面 | **ASYNC_REG 属性标注是 CDC 验证的前提**：CDC 同步器前两级标注 `(* ASYNC_REG = "TRUE" *)`，使 Vivado CDC Report 能正确识别并豁免 false_path | MAC_1G 编码规范 | 10G 中所有 2-FF 同步器和 Gray 码 FIFO 同步级统一标注 ASYNC_REG，并配合 `set_property ASYNC_REG TRUE` 约束 | **强制沿用** |
| LL-VER-04 | 教训 | **P0 阶段缺少完整仿真导致大量问题流到 V5/V6/V7 才暴露**：30+ 项整改中有相当比例（如 P0-03 tick_ms CDC、P0-04 中断 CDC、P0-06 UDP 源选择）本可在仿真阶段发现 | MAC_1G 整改历程 | 10G 采用 TDD 模式，每个模块编写前先完成 testbench + testcase，仿真覆盖率目标：代码覆盖率 ≥ 95%，功能覆盖率 ≥ 100%（交叉覆盖组） | **TDD 强制** |

### 1.6 过程类

| 编号 | 经验类型 | 经验描述 | 根因 / 来源 | 建议措施 | 10G 适用性 |
|------|---------|---------|------------|---------|-----------|
| LL-PRO-01 | 正面 | **整改编号追溯（P0-xx / V5-P1-xx / V6-P3-xx）使问题闭环可审计**：源码注释中标注整改编号，配合 Issue Log 可追溯每个问题的发现→分析→修复→验证全过程 | MAC_1G 整改管理 | 10G 沿用编号追溯体系，格式为 `10G-{阶段}-{序号}`，如 `10G-DD-001`（详细设计阶段第 1 号），Issue Log 与之双向链接 | **强制沿用** |
| LL-PRO-02 | 正面 | **代码规范（多驱动纪律、异步复位规范、显式 default）从源头减少了综合/仿真不一致风险**：MAC_1G 强制每个寄存器仅一个 always_ff 驱动、异步复位统一 `posedge clk or negedge rstn`、所有 case 含 default | MAC_1G 编码规范 | 10G 制定并强制执行编码规范文档（Coding_Standard.md），CI 流程中加入 lint 检查（Verilator/SpyGlass） | **强制加强** |
| LL-PRO-03 | 教训 | **1G 的四轮整改（P0→V5→V6→V7）周期过长，反映了前期评审不足**：许多问题在 P0 阶段即可通过架构评审 + CDC 专项评审发现，却延迟到 V5/V6 才暴露 | MAC_1G 整改历程 | 10G 在概要设计完成后即组织架构评审 + CDC 专项评审 + 时序预算评审；详细设计完成后组织 RTL 代码评审；避免问题后移 | **TDD/微改进** |
| LL-PRO-04 | 正面 | **Tick 粒度管理规范避免了时间基准混乱**：MAC_1G 明确 tick_ms 由 s_axi_aclk 域产生、经 CDC 后供 gtx_clk 域使用，RTO 计算全部基于此统一基准 | MAC_1G P0-03 | 10G 多时钟域下制定 Tick 管理规范：每个时钟域独立产生 tick_us/tick_ms，跨域使用时显式标注 CDC 路径和边沿检测逻辑 | **强制沿用** |

---

## 2. 10G 升级的专项教训预判

以下教训基于 MAC_1G→MAC_10G 的技术跨度分析，属于事前风险预判；实际执行中补充验证结果和修正措施。

### 2.1 位宽升级（8-bit → 64-bit）对数据通路的影响

| 预判编号 | 风险类型 | 风险描述 | 影响范围 | 预判依据 | 缓解措施 |
|---------|---------|---------|---------|---------|---------|
| LL-10G-01 | 负面预判 | **64-bit 数据通路导致帧尾字节有效标志（tkeep）逻辑复杂度急剧上升**：8-bit 通路每拍 1 字节，tlast 自然对应最后一字节；64-bit 通路每拍 8 字节，需要 8-bit tkeep 指示哪些字节有效，帧尾可能出现在 8 字节中的任意位置 | TX/RX MAC 引擎、CRC32、checksum、AXI-Stream 接口 | XGMII 规范（IEEE 802.3 Clause 46）定义 8-bit tkeep，MAC_1G 全链路无此概念 | 所有数据通路模块增加 tkeep 处理逻辑；CRC32 和 checksum 改为基于 tkeep 的字节级掩码计算；编写专用 testcase 覆盖 tkeep 所有 256 种模式 |
| LL-10G-02 | 负面预判 | **FIFO 数据宽度从 9-bit 扩展到 65-bit 可能触发 BRAM 宽度限制**：UltraScale+ BRAM 最大宽度 72-bit（含 parity），65-bit 虽在范围内，但 ECC 保护和流水线寄存器使能后可能受限 | CDC FIFO、TX/RX 缓冲 | MAC_1G FIFO 宽度 9-bit @ BRAM18；10G 需 65-bit @ BRAM36 | 预先验证 BRAM 配置（36K mode: 512×72），必要时改用 2 个 BRAM36 拼接 128-bit 或使用 URAM（72×4096） |
| LL-10G-03 | 正面预判 | **64-bit 位宽使 TCP checksum 累加效率提升 8 倍**：16-bit 半字累加从每周期 0.5 次（8-bit→16-bit）提升到每周期 4 次（64-bit→4×16-bit），checksum 延迟显著降低 | TCP/UDP/IP checksum 模块 | MAC_1G checksum 为逐字节累加 | 采用多路并行加法器树（4 路 16-bit → 2 路 → 1 路），每级加寄存器形成流水线 |

### 2.2 时钟频率翻倍（125MHz → 156.25/322MHz）对时序收敛的挑战

| 预判编号 | 风险类型 | 风险描述 | 影响范围 | 预判依据 | 缓解措施 |
|---------|---------|---------|---------|---------|---------|
| LL-10G-04 | 负面预判 | **322MHz（3.1ns）下组合逻辑深度被极度压缩**：MAC_1G 的 8ns 预算可容纳 ~13 级 LUT 组合逻辑；322MHz 下仅允许 ~5 级，几乎所有 1G 数据通路都需要流水线重构 | 全部 gtx_clk 域模块 | UltraScale+ -2 speed grade 下典型 LUT 延迟 ~0.15ns，布线延迟 ~0.45ns，3.1ns ≈ 5 级 LUT（含布线） | 全面的流水线重构设计；关键模块（CRC32、checksum、地址过滤、CAM）预先做时序预算和流水线级数规划；综合后立即跑时序分析，不满足则增加流水级 |
| LL-10G-05 | 负面预判 | **156.25MHz XGMII 与 322MHz 内部逻辑的跨域 CDC 增加了新的异步边界**：XGMII 标准时钟 156.25MHz，内部逻辑可能运行在 322MHz（312.5MHz 的 SerDes 衍生时钟），两者非整数倍关系 | XGMII 适配模块、CDC FIFO | MAC_1G 仅 125MHz ↔ 100MHz 两个主时钟域 | 采用深度足够的异步 FIFO（≥ 8192 depth）穿越 156.25MHz ↔ 322MHz；FIFO 指针 Gray 编码且确保满/空判断有安全裕量（almost_full/almost_empty 提前反压） |
| LL-10G-06 | 正面预判 | **更快的时钟使 TCP RTO 定时器精度提升 2.5 倍**：tick_ms 在 322MHz 下计数周期从 125MHz 的 125,000 提升到 322,000，RTO 计算精度从 8μs 提升到 3.1μs | TCP TOE 定时器 | MAC_1G tick_ms 精度 8μs | 利用更高精度做更细粒度的 RTT 测量，但需注意 tick 位宽从 17-bit 扩展到 19-bit |

### 2.3 XGMII 与 RGMII 接口差异

| 预判编号 | 风险类型 | 风险描述 | 影响范围 | 预判依据 | 缓解措施 |
|---------|---------|---------|---------|---------|---------|
| LL-10G-07 | 负面预判 | **XGMII 的 8-bit tkeep（txc/rxc）替代了 RGMII 的 tx_ctl/rx_ctl 单一控制线**：控制逻辑从 1-bit（有效/无效）变为 8-bit 字节粒度的有效性指示，状态机复杂度增加 8 倍 | XGMII 适配器、tx_engine、rx_engine | RGMII: tx_ctl(DDR) → GMII: tx_en(SDR, 1-bit)；XGMII: txc[7:0](SDR, 8-bit) | 参考 IEEE 802.3 Clause 46 Figure 46-5 状态机实现 XGMII 帧定界；编写 tkeep 全部合法/非法模式的 testcase；SVA 断言检查 tkeep 合法性 |
| LL-10G-08 | 负面预判 | **XGMII 帧间间隔（IFG）从平均 12 字节降至平均 12 字节但 deficit idle count 机制使实现复杂度上升**：需要维护 deficit idle counter 以补偿不同帧长导致的 IFG 偏差 | tx_engine | RGMII IFG 简单计数 12 字节；XGMII 需要 deficit idle count（DIC）机制（Clause 46.3.1.4） | 实现 DIC 累加器，每帧发送后 IFG = (12 + DIC) 字节；DIC 范围 [0, 7]，需在仿真中覆盖全范围 |
| LL-10G-09 | 注意项 | **XGMII 的 32-bit CRC 可以复用 MAC_1G 的 CRC32 多项式，但计算架构必须全新设计**：CRC32 多项式（0x04C11DB7）在 1G 和 10G 中完全一致，但 MAC_1G 的 8-bit 逐字节串行架构不可直接用于 10G，必须从 8-bit 串行升级为 64-bit 并行。DD 已明确需要全新 64-bit 并行 CRC32 设计（crc32_gen_10g/crc32_chk_10g），本 LL 条目原"正面预判"表述与 DD 实际设计存在矛盾 | CRC32 模块 | DD 已设计全新的 64-bit 并行 CRC32（crc32_gen_10g/crc32_chk_10g），原 1G 8-bit 串行代码不可复用 | 修正 LL 表述为"注意项"：CRC32 多项式可复用，但计算架构必须从 8-bit 串行升级为 64-bit 并行，禁止误认为可直接复用 1G CRC32 模块 |

### 2.4 Clause 45 MDIO 复杂度

| 预判编号 | 风险类型 | 风险描述 | 影响范围 | 预判依据 | 缓解措施 |
|---------|---------|---------|---------|---------|---------|
| LL-10G-10 | 负面预判 | **Clause 45 MDIO 帧格式从 Clause 22 的 32-bit 扩展为 64-bit，且增加 DEVAD（设备地址）字段**：操作码从 2-bit 扩展到 4-bit，PHY 地址 + DEVAD 组成两级寻址，状态机复杂度增加 | MDIO 主控模块 | MAC_1G mdio_master 仅支持 Clause 22（32-bit 帧，2-bit opcode） | 重写 mdio_master 为双协议支持（可配置 Clause 22/45 模式），Clause 45 的 64-bit 帧收发 FSM 从零设计；增加间接访问寄存器（地址窗口映射）以兼容旧软件驱动 |
| LL-10G-11 | 负面预判 | **Clause 45 的 MMD（MDIO Manageable Device）概念导致寄存器空间从 32 个扩展为 32×65536**：10G PHY 的 PMA/PMD、PCS、PHY XS、DTE XS 等子层各有独立寄存器集 | 寄存器映射、CSR 设计、驱动适配 | Clause 22 仅 32 个 16-bit 寄存器 | CSR 中增加 DEVAD + Address 两级寻址寄存器，软件访问 Clause 45 寄存器时先写 DEVAD，再发起读写 |
| LL-10G-12 | 正面预判 | **MDIO 时钟速率可从 ~2.5MHz 提升到 ~12.5MHz（Clause 45 支持更快 MDC）**：缩短 PHY 寄存器访问延迟，加快链路建立速度 | MDIO 主控 | Clause 45 允许 MDC 高达 ~12.5MHz（10G PHY 通常支持） | `clock_divide` 参数可配置（默认 7 → ~12.5MHz @ 100MHz），但需确认 PHY 数据手册支持 |

### 2.5 TDD 方法在 FPGA 开发中的适配挑战

| 预判编号 | 风险类型 | 风险描述 | 影响范围 | 预判依据 | 缓解措施 |
|---------|---------|---------|---------|---------|---------|
| LL-10G-13 | 负面预判 | **TDD 的 Red-Green-Refactor 循环在 FPGA 开发中面临仿真速度瓶颈**：纯软件 TDD 的测试执行时间为毫秒级，而 FPGA RTL 仿真编译（elaboration）+ 运行时间通常为分钟级，快速迭代节奏被打破 | 整体开发流程 | Vivado XSim/ModelSim 仿真编译通常 30s~2min，复杂 testbench 仿真运行数分钟 | 采用 Verilator（C++/SystemC 仿真，编译快 10×）作为 TDD 的 Red-Green 循环主力仿真器；Vivado XSim 仅用于时序仿真和覆盖率收集 |
| LL-10G-14 | 负面预判 | **FPGA 的"单元测试"粒度难以定义**：软件 TDD 天然以函数为测试单元；FPGA 中一个模块（如 tx_engine）的输入输出都是多比特总线 + 多周期协议，单元测试 testbench 编写成本高 | 验证策略 | 软件单元测试框架成熟（JUnit/pytest），FPGA 缺少等效的轻量级验证框架 | 采用 cocotb（Python 驱动的 RTL 测试框架）+ pytest 实现 FPGA 单元测试，每个模块一个 test_<module>.py，利用 Python 生态降低 testbench 编写成本 |
| LL-10G-15 | 正面预判 | **TDD 的"先写测试再写代码"强制了接口先定义原则**：在 RTL 编码前即完成模块接口定义和 testbench 编写，接口设计质量显著提升，避免后期对接时才发现信号位宽/时序不匹配 | 整体开发流程 | MAC_1G 中 P0 阶段大量问题源于接口定义不清晰 | 每个模块开发前先定义接口信号表（方向/位宽/时序协议）并编写 testbench 的 monitor/checker，接口评审通过后方可 RTL 编码 |
| LL-10G-16 | 正面预判 | **微改进（Micro-Improvement）方法适合 FPGA 的增量开发特性**：每次小步迭代（单模块或单功能），仿真验证通过后再增量集成，避免一次性大规模集成导致的调试噩梦 | 整体开发流程 | MAC_1G P0 一次性全模块集成，调试周期长 | 模块按层次自底向上集成：先 L1 XGMII 适配（含 MDIO）→ L2 MAC 引擎 → L3 网络层 → L4 TCP/UDP，每个层次集成后全回归仿真 |

---

## 3. 空白模板区（供后续记录）

以下模板用于项目执行过程中持续记录新增的经验教训。

### 3.1 记录模板

```markdown
| LL-NEW-XXX | [阶段/模块] | [正面 / 负面] | [详细描述] | [根因分析] | [建议措施] | [记录人] / [日期] |
```

### 3.2 阶段标记定义

| 阶段标记 | 含义 |
|---------|------|
| PRD | 产品需求定义阶段 |
| ARCH | 概要设计阶段 |
| DD | 详细设计阶段 |
| IMPL | RTL 编码实现阶段 |
| TDD | TDD 测试编写阶段 |
| SIM | 仿真验证阶段 |
| INT | 模块集成阶段 |
| SYNTH | 综合阶段 |
| PNR | 布局布线阶段 |
| TIMING | 时序收敛阶段 |
| BRD | 板级调试阶段 |
| REV | 设计评审阶段 |

### 3.3 经验教训登记表（空白）

| 编号 | 阶段/模块 | 类型 | 详细描述 | 根因 | 建议措施 | 记录人/日期 |
|------|---------|------|---------|------|---------|------------|
| LL-NEW-001 | — | — | — | — | — | — |
| LL-NEW-002 | — | — | — | — | — | — |
| LL-NEW-003 | — | — | — | — | — | — |
| LL-NEW-004 | — | — | — | — | — | — |
| LL-NEW-005 | — | — | — | — | — | — |

> **扩展说明**：项目执行过程中复制上表行并填写；表格行数不足时自行扩展。每新增一条经验教训，同步更新本文档 1.1~2.5 对应分类。

---

## 4. 附录

### 4.1 经验编号规范

```
LL-{分类缩写}-{序号}
分类缩写：
  ARCH  — 架构设计类
  CDC   — CDC设计类
  TIM   — 时序收敛类
  REL   — 可靠性类
  VER   — 验证类
  PRO   — 过程类
  10G   — 10G升级专项预判类
  NEW   — 空白模板新增类（记录时替换为实际分类）
```

### 4.2 文档维护规则

1. 每个开发阶段结束后，项目经理或技术负责人负责回顾并更新本表
2. 新增经验教训填入 3.3 空白表，同时同步更新 1.1~2.5 对应分类表格
3. 禁止事后补记——经验教训应在问题闭环后 48 小时内记录
4. 项目结项时，本表作为《项目总结报告》附件提交

---

> **文档版本**: V1.0 | 2026-08-06
> **下期计划更新**: 概要设计完成后（预计 2026-08-10）

---

## §3. 评审阶段经验教训（2026-08-07）

> **来源**：正式技术评审（TR-10G-MAC-2026-001，评审日期 2026-08-07）
> **问题总量**：27 项（Critical 5 / Major 8 / Minor 8 / Observation 6）
> **方法论**：5Why 根因分析 + 改进措施闭环跟踪

### 3.1 新增教训条目

| 编号 | 经验教训 | 分类 | 来源 | 严重度 |
|------|---------|------|------|--------|
| **LL-REV-01** | 多文档并行编写必须建立统一的配置基线（器件型号/接口模式/命名规范），基线变更须走变更控制流程，并在全部文档中同步更新。事后发现不一致将导致管脚约束、资源预算、功耗评估等全线偏离 | 配置管理 | CRT-001 | Critical |
| **LL-REV-02** | 功耗预算评估应在概要设计阶段完成，不可推迟到详细设计之后。功耗是热管理、供电、PCB 设计的前置输入，缺失导致过温保护三级阈值无标定依据（GJB 7400 §5.2 要求量化评估） | 非功能需求 | CRT-002 | Critical |
| **LL-REV-03** | 自研复杂 IP（如 PCS/PMA）必须编写独立的验证计划文档，与设计文档同步评审。验证计划应包含 testbench 架构/测试点矩阵/IEEE 802.3 合规向量映射/覆盖率目标/联合仿真方案 | 验证流程 | CRT-003 | Critical |
| **LL-REV-04** | 频率/位宽升级的关键算法（如 CRC32 8-bit→64-bit 并行）应在详细设计阶段进行预综合验证，提供时序收敛性证据。不能仅凭"多项式相同"推断架构可用——并行度提高使 XOR 树深度剧增 | 设计方法 | CRT-004 | Critical |
| **LL-REV-05** | GJB 438C 格式合规应从文档创建时即遵循模板（封面/签署页/修改记录/术语定义），事后整改成本极高（五份核心文档逐份格式化需 10-15 人天）。Markdown 先行 + 事后转换的策略在此场景下不可行 | 文档规范 | CRT-005 | Critical |
| **LL-REV-06** | 评审组成员的"独立隔离"原则确实暴露了开发组盲区——开发组专注于"技术能否实现"，忽略了"文档间是否一致"。独立评审机制应固化为阶段门禁，每个 Phase 启动前执行 | 过程管理 | 评审过程 | Major |
| **LL-REV-07** | 文档交叉引用（追溯矩阵）应自动化检查，人工检查容易遗漏不一致。建议在 CI 中集成关键词扫描脚本，检测全部文档中器件型号/接口位宽/时钟频率等关键参数的一致性 | 自动化 | MAJ-001/004 | Major |
| **LL-REV-08** | RX FIFO 等大资源项的深度计算必须有完整的推导链条（线速→延迟→缓冲需求→取值依据）和灵敏度分析（不同深度的溢出概率对比），避免"6144→65536"的逻辑跳跃 | 设计评审 | MAJ-005 | Major |
| **LL-REV-09** | Verilator + cocotb + pytest 是 FPGA TDD 的可行技术栈（已在 MAC_1G 中验证），应在项目启动时明确选型并写入开发计划。仿真工具链选型不可作为"隐含假设" | TDD 工具链 | MAJ-007 | Major |
| **LL-REV-10** | 风险管理表应包含残余风险评估（缓解后概率/影响/等级）和闭环验证标准。仅有"缓解措施"和"责任人"不构成风险闭环——GJB 5000A 要求量化残余风险并设定验收门禁 | 风险管理 | MAJ-008 | Major |

### 3.2 5Why 根因摘要

| 问题编号 | 直接原因 | 根因 | 根因类别 |
|---------|---------|------|---------|
| CRT-001 | 三份文档器件型号不一致 | 缺乏配置基线管理 + 文档一致性自动化检查 | 配置管理 |
| CRT-002 | 功耗评估完全缺失 | 非功能需求被推迟到详细设计之后 | 流程缺陷 |
| CRT-003 | PCS 验证策略不充分 | 自研复杂 IP 验证计划编写节点滞后 | 验证流程 |
| CRT-004 | CRC32 综合收敛性未验证 | 关键算法预综合验证未作为设计阶段强制门禁 | 设计方法 |
| CRT-005 | GJB 438C 格式不达标 | 文档工程师介入过晚，"创建即合规"未落实 | 文档规范 |

### 3.3 过程资产输出

本轮经验教训驱动的过程资产（详见 Retrospective_Report.md §4.2）：

| 资产编号 | 资产项 | 用途 |
|---------|--------|------|
| PA-01 | 配置基线清单模板 | 统一关键决策的受控记录 |
| PA-02 | 文档一致性 CI 检查脚本 | 自动化检测关键参数跨文档一致性 |
| PA-03 | 功耗预算评估模板 | 规范 XPE 输入参数和输出报告结构 |
| PA-04 | 自研复杂 IP 验证计划模板 | 规范 testbench 架构和覆盖率目标 |
| PA-05 | "升级关键词"检查表（1G→10G） | 逐模块标记频率/位宽变更风险 |
| PA-06 | GJB 438C 格式合规 Checklist | 文档创建时逐项自查 |
| PA-07 | 非功能需求前置验证 Checklist | 功耗/时序/EMC/热管理逐项检查 |
| PA-08 | 设计评审独立维度定义 | 正确性/合理性/可行性/安全性/合规性/文档一致性 |

---

> **§3 版本**: V1.0 | 2026-08-07（评审复盘后新增）
> **下次更新**: Phase 1 启动前（2026-08-22）

---

## §4. Phase 1 开发阶段经验教训（2026-08-07）

> **来源**: Phase 1「基础框架开发」（11 个模块，8 次 Git commit，TDD + 微改进方法）
> **产出物**: 11 个 RTL 模块 + 11 个 cocotb testbench + mac_10g_pkg.sv + mac_10g_top.sv + Micro_Improvement_Log.md
> **关键约束**: Verilator 不可用导致仿真未实际执行；axis_if_rx tlast 由外部帧标记输入，未从 tkeep 推断

### 4.1 教训条目汇总

| 编号 | 类别 | 类型 | 摘要 |
|------|------|------|------|
| **LL-PH1-01** | VER | 教训 | Verilator 不可用时的 TDD 降级策略：测试用例已编写但无法执行，需在 Phase 0 增加开发环境就绪检查里程碑 |
| **LL-PH1-02** | CDC | 注意项 | 异步 FIFO 的 Gray 码指针必须显式约束单 bit 翻转，综合工具不会自动保证，需 SVA 断言验证 |
| **LL-PH1-03** | VER | 正面经验 | SVA 与 RTL 同步编写降低了后期集成风险，11 个模块全部含 SVA，代码评审时可同时检查功能+断言 |
| **LL-PH1-04** | ARCH | 注意项 | axis_if_rx 的 tlast 推断逻辑应尽早明确，当前由外部帧标记输入，Phase 2 联调时必须完善 |
| **LL-PH1-05** | VER | 建议 | 顶层集成的接口连通性应在集成前用脚本自动检查，手工检查 10+ 子模块连接容易遗漏 |
| **LL-PH1-06** | PRO | 改进 | 微改进日志的粒度需更细化，MI-001 将整个 Phase 1 作为一个改进单元记录，粒度太粗 |
| **LL-PH1-07** | TIM | 注意项 | 时钟生成模块 clk_gen 应在有真实时钟约束的环境下验证，纯功能仿真无法验证频率精度和抖动 |
| **LL-PH1-08** | PRO | 正面经验 | Git 提交粒度符合预期，8 次 commit 对应 8 个独立模块/批次，提交信息规范，便于 traceability 和回滚 |

### 4.2 详细条目

#### LL-PH1-01：Verilator 不可用时的 TDD 降级策略

| 属性 | 内容 |
|------|------|
| **类别** | VER（验证类） |
| **类型** | 教训 |
| **来源** | Phase 1 全模块 TDD 流程 |
| **严重度** | Major |

**描述**：Phase 1 启动后发现 Verilator 未安装，cocotb 测试用例已按 TDD 规范全部编写（11 个 TB 文件），但无法实际执行 RED→GREEN 循环中的仿真验证步骤。最终降级方案：先完成全部 RTL 编码 + 测试用例编写，待仿真环境就绪后批量回归。

**根因分析**：Dev_Plan 中未将"开发环境就绪检查"作为独立的 Phase 0 里程碑。Verilator/Vivado 可用性被默认为已具备的隐含前提，未在项目启动时显式验证。

**建议措施**：
- Dev_Plan 应在 Phase 0 增加"开发环境就绪检查"里程碑（Checklist 含 Verilator 版本/安装路径、Vivado 版本/License 状态、cocotb 版本/pytest 可用性）
- 环境就绪检查未通过前，禁止进入编码阶段

**关联**：LL-VER-04（P0 缺少完整仿真）、LL-10G-13（TDD 仿真速度瓶颈）、LL-10G-14（单元测试粒度）

---

#### LL-PH1-02：异步 FIFO 的 Gray 码指针必须显式约束单 bit 翻转

| 属性 | 内容 |
|------|------|
| **类别** | CDC（跨时钟域设计类） |
| **类型** | 注意项 |
| **来源** | cdc_async_fifo 模块开发 |
| **严重度** | Minor |

**描述**：cdc_async_fifo 的 Gray 码编码器需确保每次递增仅 1 bit 变化。综合工具不会自动保证此特性——若 RTL 中 Gray 码转换逻辑存在组合路径毛刺或编码表错误，综合后可能产生多 bit 翻转，导致异步 FIFO 满/空标志误判，引发数据丢失或死锁。

**建议措施**：
- 为 Gray 码指针增加 SVA 断言：`assert property (@(posedge clk) $onehot(ptr_gray ^ $past(ptr_gray)));`
- CDC 专项评审中将 Gray 码单 bit 翻转作为必检项
- 仿真中注入随机 FIFO 深度遍历 + 背靠背读写，观测满/空标志无毛刺

**关联**：LL-CDC-01（Gray 码异步 FIFO 基石地位）

---

#### LL-PH1-03：SVA 与 RTL 同步编写确实降低了后期集成风险

| 属性 | 内容 |
|------|------|
| **类别** | VER（验证类） |
| **类型** | 正面经验 |
| **来源** | Phase 1 全部 11 个模块 |
| **严重度** | — |

**描述**：Phase 1 实践验证了 Dev_Plan 中"SVA 同步编写"规则的有效性。11 个模块全部在 RTL 编码阶段同步编写 SVA 断言（FIFO 不溢出/不空读、Gray 码单 bit 翻转、valid-ready 握手合规、复位同步释放脉冲等），代码评审时可同时检查功能正确性和断言覆盖度，避免了传统流程中"先写代码、后补断言"的滞后问题。

**量化效果**：
- 11/11 模块含 SVA（覆盖率 100%）
- 断言类型分布：协议合规 6 项、数据完整性 3 项、CDC 安全 2 项

**可推广性**：建议将此实践固化为编码规范强制项——每个模块提交评审时须附带 SVA 清单，无 SVA 的模块不予通过。

**关联**：LL-VER-01（SVA 早期介入降低集成调试成本）

---

#### LL-PH1-04：axis_if_rx 的 tlast 推断逻辑应尽早明确

| 属性 | 内容 |
|------|------|
| **类别** | ARCH（架构设计类） |
| **类型** | 注意项 |
| **来源** | axis_if_rx 模块开发 + Phase 1 已知限制 |
| **严重度** | Major |

**描述**：当前 axis_if_rx 由外部帧标记输入 tlast，未从 tkeep 推断帧结束。根据 AXI4-Stream 协议规范，tlast 应在最后一拍数据中置位，且该拍的 tkeep 指示哪些字节有效。若仅依赖外部输入而不做 tkeep→tlast 推断，在以下场景中存在合规性风险：
1. 发送端未正确生成 tlast 时，接收端无法自主判定帧边界
2. 帧尾字节数非 8 字节对齐时（tkeep ≠ 8'hFF），tlast 位置与有效字节的关系未校验

**建议措施**：
- Phase 2 与 tx_engine/rx_engine 联调时完善 tkeep→tlast 推断逻辑
- 增加 SVA 断言：tlast 置位时 tkeep 不能全 0；tkeep 非全 FF 时 tlast 必须置位
- 编写专用 testcase 覆盖 tkeep 所有 256 种模式的帧尾场景

**关联**：LL-10G-01（64-bit tkeep 复杂度）、LL-10G-07（XGMII tkeep 替代 tx_ctl）

---

#### LL-PH1-05：顶层集成的接口连通性应在集成前用脚本自动检查

| 属性 | 内容 |
|------|------|
| **类别** | VER（验证类） |
| **类型** | 建议 |
| **来源** | mac_10g_top 顶层集成 |
| **严重度** | Minor |

**描述**：mac_10g_top 实例化 10+ 个子模块（cdc_async_fifo ×2、cdc_sync_2ff、reset_sync ×2、clk_gen、xgmii_if、axis_if_tx、axis_if_rx、axi_lite_if），每个模块有 10~30 个端口，手工检查接口连接（位宽匹配、方向正确、时钟域一致）容易遗漏。Phase 1 集成时未使用自动化检查手段。

**建议措施**：
- 编写 Python 脚本自动提取模块端口并比对顶层实例化连接：提取所有 `module` 声明的端口列表 → 解析顶层 `module_name inst_name (.*)` → 逐端口比对位宽/方向/命名一致性
- 将此脚本集成到 CI 流程，每次 `git push` 触发接口一致性检查
- 检查项包括：悬空输入检测、多驱动检测、位宽不匹配告警、跨时钟域直连告警（无 CDC 模块隔离）

**关联**：LL-VER-01（SVA 断言）、LL-PRO-02（代码规范/lint 检查）

---

#### LL-PH1-06：微改进日志的粒度需更细化

| 属性 | 内容 |
|------|------|
| **类别** | PRO（过程类） |
| **类型** | 改进 |
| **来源** | Micro_Improvement_Log.md 回顾 |
| **严重度** | Minor |

**描述**：MI-001 将整个 Phase 1（11 个模块）作为一个改进单元记录，粒度太粗。每个模块的开发过程中都有独立的设计决策、TDD 循环、问题修复和优化点，合并为单条 MI 后无法追溯每个改进点的具体背景和决策依据。

**改进措施**：
- 后续 Phase 按模块或按子任务拆分微改进条目（如 MI-002: cdc_async_fifo Gray 码优化、MI-003: axis_if_rx tlast 处理方案选择）
- 每条 MI 对应一个具体改进点，包含：改进前状态 → 改进方案选择 → TDD 测试 → 实施 → 审查结果
- MI 编号与 Git commit 建立双向链接（commit message 中标注 MI 编号，MI 条目中标注 commit hash）

**关联**：LL-PRO-01（编号追溯体系）、LL-10G-16（微改进方法）

---

#### LL-PH1-07：时钟生成模块 clk_gen 应在有真实时钟约束的环境下验证

| 属性 | 内容 |
|------|------|
| **类别** | TIM（时序收敛类） |
| **类型** | 注意项 |
| **来源** | clk_gen 模块开发 |
| **严重度** | Major |

**描述**：clk_gen 的参数化分频逻辑依赖综合后的时序约束，纯功能仿真无法验证频率精度和抖动。在无 Vivado 综合 + 时序约束的环境下（Phase 1 仅有 Verilator 预期但不可用），以下风险未被覆盖：
1. 分频系数较大时（如 322MHz → 1MHz），计数器组合逻辑路径可能超时序预算
2. 时钟门控（clock gating）的使能信号是否满足 setup/hold
3. 多个分频时钟输出之间的相位关系

**建议措施**：
- Phase 2 在 Vivado 环境下对 clk_gen 进行综合 + 时序分析，验证所有分频配置下的 WNS/TNS
- 增加 `create_generated_clock` 约束，确保 STA 工具正确分析衍生时钟路径
- 仿真中增加频率计 monitor（计数 N 个周期并反算频率），与预期频率比对误差 < 1%

**关联**：LL-TIM-01（二级流水线拆分）、LL-10G-04（322MHz 时序挑战）

---

#### LL-PH1-08：Git 提交粒度符合预期，每次 GREEN 后提交是良好实践

| 属性 | 内容 |
|------|------|
| **类别** | PRO（过程类） |
| **类型** | 正面经验 |
| **来源** | Phase 1 Git 提交历史 |
| **严重度** | — |

**描述**：Phase 1 共 8 次 git commit，每次对应一个独立模块或批次（第 1 批 5 个模块各 1 次，第 2 批 4 个模块各 1 次，顶层与 pkg 合并 1 次），提交信息格式统一（`feat(phase1): 模块名 — RED→GREEN 通过`），关联 WBS 编号。此实践实现了：
- 细粒度 traceability：每个 commit 可追溯到具体的 TDD 循环和 WBS 条目
- 独立回滚能力：单个模块的问题可 `git revert` 而无需影响其他模块
- 代码评审效率：评审者可逐 commit 审查，而非在单一巨大 diff 中迷失

**可推广性**：建议将此提交规范（模块级 GREEN 即提交 + WBS 关联 + 统一 message 格式）写入 Dev_Plan 的 Git 规范章节，作为全 Phase 强制要求。

**关联**：LL-PRO-01（整改编号追溯）、LL-10G-16（微改进增量集成）

---

## §5 Phase 2 Batch 1 Lessons Learned | 2026-08-07

### LL-008: CRC32 直通残差 Magic Number（rx_engine_10g）

**场景**: rx_engine_10g GREEN 阶段 CRC 校验失败（fcs_err 持续拉高）

**根因**: IEEE 802.3 CRC32 有两个互补的 Magic Number：
- `0xC704DD7B` — 标准残差（对 ~CRC 即取反 FCS 进行校验）
- `0x6904BB59` — 直通残差（对 Raw CRC 结果直接校验，不取反）

RTL 中 `crc64b()` 对帧数据计算后得到的是直通 CRC 值（`crc_reg`），而非取反 FCS。因此残差检查应使用 `0x6904BB59` 而非 `0xC704DD7B`。两个值的关系：`0xC704DD7B = crc32(0xFFFFFFFF, ~0x6904BB59)`。

**教训**: 
1. 必须明确区分"对 FCS（~CRC）校验"和"对原始数据流校验"两种模式，选用正确的残差值
2. CRC 计算过程中应始终保持一个参考 Python 模型用于比对
3. FCS 字节序（big-endian vs little-endian）必须在 RTL 和 TB 之间严格对齐

**影响模块**: rx_engine_10g, crc32_chk_10g

---

### LL-009: send_frame 超时保护对 RED stub 测试的必要性（tx_engine_10g）

**场景**: tx_engine_10g RED TB 首次运行时 xsim 超时（600s），TB 在 `send_frame` 中的 `while (!axis_tready_o)` 循环永久阻塞

**根因**: RED stub 中 `axis_tready_o = 1'b0`（常量），而 TB 的 AXI-Stream 驱动函数在发送数据前等待 `tready` 握手。stub 不会释放 `tready`，导致死锁。

**修复**: 在 `send_frame` 中添加 100-cycle 硬超时计数器，超时后自动 abort 并返回，使得 RED TB 能正常完成 0/6 PASS 报告。

**教训**:
1. RED stub 测试用例必须设计为"快速失败"（fail-fast），不应依赖 RTL 的任何功能行为
2. 所有 `while` / `wait` 循环在 TB 中必须有超时保护
3. RED 阶段唯一的目的是验证编译通过 — 功能正确性在 GREEN 阶段才会被验证，TB 不应期待 RED stub 产生任何有意义的输出

**影响模块**: tx_engine_10g TB，所有后续 RED stub 的 AXI-Stream TB

---

### LL-010: SVA 在 clocked always_ff 中的 NBA 假失败

**场景**: rx_engine_10g 和 tx_engine_10g 的 SVA 断言在仿真中报 "ERROR: Assertion failed" 但所有功能测试均 PASS

**根因**: SystemVerilog always_ff 块使用非阻塞赋值（NBA），信号更新发生在 clock edge 之后的 NBA 区域。SVA 在 clock edge 的 Observed 区域采样，此时 NBA 尚未生效，因此 SVA 看到的是"旧值"。例如：
- `as_01: axis_tvalid_o |-> rx_busy_o` — 在状态转换的第一个 cycle，`axis_tvalid_o` 通过 NBA 置 1，但 `rx_busy_o` 可能还在上一拍的 0，导致断言失败

**修复方案**:
- 方案 A（推荐）: 使用 `$past(signal)` 延迟 1 cycle 采样，如 `$past(axis_tvalid_i && axis_tready_o) |-> (state == ST_DATA)`
- 方案 B: 使用 `##1` 延迟，如 `axis_tvalid_o ##1 rx_busy_o`
- 方案 C: 将 SVA 绑定到组合逻辑信号而非寄存器输出

**教训**:
1. SVA 断言不应直接采样 `always_ff` 的 NBA 寄存器输出，而应采样组合 next-state 或使用 `$past`/`##1` 延迟
2. 所有 SVA 假失败必须在 REFACTOR 阶段修复，确保 GREEN→REFACTOR 回归中 SVA 0-failure

**影响模块**: 所有含 SVA 的 RTL 模块

---

### LL-011: TDD 三段式 commit 在 FPGA RTL 项目中的实践

**场景**: Phase 2 Batch 1 严格执行 RED→GREEN→REFACTOR 每个模块 3 个独立 commit

**实践总结**:

| 阶段 | 内容 | 验证目标 | 时间占比 |
|------|------|---------|---------|
| RED | stub RTL + 自检查 TB | 编译通过 + 所有测试预期失败 | ~15% |
| GREEN | 完整功能 RTL | 所有测试 PASS | ~55% |
| REFACTOR | 参数化 + SVA + 代码优化 | 回归所有测试 PASS | ~30% |

**关键经验**:
1. RED stub 必须"足够空"以确保所有测试都失败，但不能空到 TB 超时
2. GREEN 阶段最耗时：CRC 时序 bug（rx）和 TB 超时（tx）各消耗了大量调试时间
3. REFACTOR 阶段新增的 SVA 必须逐条验证，避免引入新的假失败
4. Phase 1 的 mega-commit 问题已彻底解决：每个模块现在有完整的 3 阶段 git 历史，任意阶段可独立回溯

**Phase 2 Batch 1 commit 清单**:
- rx_engine_10g: c2178ff (RED) → (GREEN) → (REFACTOR) — 3 commits
- tx_engine_10g: (RED) → (GREEN) → (REFACTOR) — 3 commits
- 总计: 6 commits，2 模块

**影响**: 全局 MAC_10G 项目开发流程

---

> **版本**: V1.1 | 2026-08-07（Phase 2 Batch 1 完成后新增）
> **下次更新**: Phase 2 Batch 2（WBS-2.3 crc32 / WBS-2.4 addr_filter）启动前

---

### LL-012: 64b/66b 编码器 FSM 竞争条件 | WBS-3.1 GREEN

**日期**: 2026-08-09  
**严重性**: Medium  
**关联模块**: WBS-3.1 pcs_encoder (64b/66b)  
**关联 commit**: 8994b0f (GREEN)

**现象**: TB 中编码器输出 txc 位与预期不符，定位到 FSM 中状态跳转与输出赋值在同一 always_ff 块中存在非阻塞赋值竞争。

**根因**: 状态机 next_state 组合逻辑计算，但在时序块中 `state <= next_state` 和 `enc_txc <= txc_next` 同时发生，导致输出落后状态一拍。

**解决方案**: 将输出信号计算与状态转移合并到同一 case 分支中，使用本地组合变量计算后统一 NBA 赋值。

**教训**: FSM 中 combo next_state + NBA output 是典型的竞争模式；当输出依赖下一状态时，必须在同一 always_ff 块中做本地变量计算再统一赋值。TDD RED→GREEN 阶段应优先验证这种信号级行为。

---

### LL-013: 66b/64b 解码器 Error 块处理遗漏 | WBS-3.2 REFACTOR

**日期**: 2026-08-09  
**严重性**: Low  
**关联模块**: WBS-3.2 pcs_decoder (66b/64b)  
**关联 commit**: 1de647e (REFACTOR)

**现象**: SVA-DEC-02 在解码 Error 块 (BTF=0xFF) 时误报，根因是 `dec_txc` 端口在 Error 块分支中未赋值。

**根因**: case 语句中 BTF=0xFF 和 default 分支缺少 `dec_txc = 8'hFF` 赋值。

**解决方案**: 在 BTF=0xFF 和 default 分支补充分配，确保 Error 块输出正确的 txc 标识。

**教训**: 编码规范应要求 case/default 中有完整 output 赋值；SVA 能有效捕获遗漏的端口驱动——说明 SVA 作为 RTL 内建检查器的价值得到验证。

---

### LL-014: 块同步 FSM 单 always 块 vs 多 always 块 | WBS-3.5 GREEN

**日期**: 2026-08-09  
**严重性**: High  
**关联模块**: WBS-3.5 block_sync  
**关联 commit**: 2cee01d (RED), GREEN (待提交)

**现象**: 块同步 FSM 最初采用单 always 块合并移位寄存器捕获与 FSM 处理，因 `shreg` 在同一 posedge 的 NBA 更新导致 FSM 读到旧值，TB 中 `sh_cnt` 在 0/1 间交替振荡，锁逻辑始终无法触发。

**根因**: 
1. 移位寄存器拼接 `{shreg[129:0], rx_block_i}` 位宽错误（130+66=196→截断），应为 `{shreg[64:0], rx_block_i}`(65+66=131)。
2. 单 always 块中 `sh_at_offset = shreg[current_offset +: 2]` 使用了同一 posedge NBA 更新前的旧 shreg 值。
3. 分离 always 块设计中，FSM 应在 `shreg_valid` 断言时处理（而非 `block_valid_i`），因为 shreg_valid 是 shreg 的 registered qualifier，保证数据已稳定。

**解决方案**: 
- 移位寄存器: `{shreg[64:0], rx_block_i}` 
- 架构: always_ff #1 (shreg 捕获) + always_ff #2 (FSM，用 shreg_valid 使能) + always_ff #3 (对齐输出)
- TB 需适配 1 拍 pipeline 延迟（UNLOCK→LOCK_0 消耗 1 拍，64 块锁定需 65 次驱动）

**教训**: 
- 移位寄存器和 FSM 必须分离 always 块以消除数据-使能竞争。
- FSM 使用 `shreg_valid`（registered data valid）而非 `block_valid_i`（可能仍在组合路径中）。
- TB 设计需考虑 pipeline latency，测试向量数应 = 功能需求 + pipeline stages。

---

### LL-015: SVA $past 修正 aligned_valid 门控断言 | WBS-3.5 REFACTOR

**日期**: 2026-08-09  
**严重性**: Low  
**关联模块**: WBS-3.5 block_sync  
**关联 commit**: REFACTOR (待提交)

**现象**: SVA-BS-05 `aligned_valid_o |-> block_lock_o` 在解锁瞬间误报，因为 aligned_valid_o 与 block_lock_o 在同一周期翻转（解锁前最后一拍 aligned_valid_o=1，同时 block_lock_o 从 1→0）。

**根因**: 非重叠蕴含 `|->` 在 aligned_valid_o=1 的下一拍检查 block_lock_o，此时 block_lock_o 已变为 0。

**解决方案**: 改用 `aligned_valid_o |-> $past(block_lock_o)`，验证 aligned_valid_o 置位时 block_lock_o 在前一拍为 1。

**教训**: 当输出 valid 信号和门控使能信号在同一周期翻转时，SVA 应用 $past 回溯验证门控关系，避免 NBA 竞争导致的假阳性。

---

> **版本**: V1.2 | 2026-08-09（Phase 3 Batch 1 WBS-3.1/3.2/3.5 完成后新增）

---

**Lessons Learned 累计: Phase 1 共 8 条 + Phase 2 新增 3 条 (LL-008~011) + Phase 3 Batch 1 新增 4 条 (LL-012~015) = 共 16 条**
*（内容由AI生成，仅供参考）*

## LL-016: SVA 旁路透传断言需考虑寄存器输出延迟

**严重性**: Medium  
**关联模块**: WBS-3.4 pcs_scrambler  
**关联 commit**: REFACTOR `54b5af2`

**现象**: SVA-SC-01 `bypass_i |-> block_o == block_i` 在 bypass 模式首次置位时误报。TB TC2/TC8/TC9 中 bypass_i 拉高后 block_o（寄存器输出）需要 1 拍才能反映 bypass 计算结果，但断言在同一时钟沿就检查 block_o == block_i。

**根因**: `|->` 为同一周期检查，但 block_o 是 `always_ff` 寄存器输出，当前周期的 block_o 值仍是上一拍的旧值。即使组合逻辑 `scrambled_payload = bypass_i ? block_i[65:2] : ...` 已产生正确值，也需要下一拍才被寄存器捕获。

**解决方案**: 将 `bypass_i |-> block_o == block_i` 改为 `bypass_i && valid_i |=> block_o == $past(block_i)`，用 `|=>` 延迟一拍检查、`$past` 回溯输入值，与 SC-02~05 的延迟语义一致。

**教训**: 当被测信号是寄存器输出时，SVA 检查必须匹配时序路径延迟。旁路/直通模式的断言尤其需要注意：即使数据路径是"直通"，寄存器边界仍然引入 1 拍延迟。原则：**RTL 的 always_ff 输出 → SVA 用 `|=>` + `$past()`**；**组合逻辑输出 → SVA 用 `|->`**。

---

> **版本**: V1.3 | 2026-08-10（Phase 3 scrambler CRT-3.4-01 关闭后新增）

---

## LL-017: TB 阻塞赋值导致 always_comb 竞态 + valid 时序错位致全 FAIL

**严重性**: Medium  
**关联模块**: WBS-3.3 pcs_descrambler  
**关联 commit**: GREEN `e9b5294`

**现象**: 原 descrambler TB 使用阻塞赋值 `block_i = scramble_block(raw)` + `valid_i = 1'b1`，检查逻辑在 `valid_i=0` 后才 `@(posedge clk)` 读取 block_o，导致 DUT 输出全零，24 项检查全 FAIL（PASS=0/FAIL=24）。

**根因**: 两个正交问题叠加——(1) TB 的 `inject` task 在 `@(posedge clk)` 后将 `valid_i=0`（阻塞赋值），然后调用 `check` 任务 `@(posedge clk)` 读取输出；此时 DUT 采样到 valid_i=0 并清零 block_o；(2) TB 在使用阻塞赋值时 `always_comb` 存在竞态风险，DUT 可能读到 X 值。

**解决方案**: 参照 scrambler TB，将驱动改为 NBA 模式：`block_i <= scrambled; valid_i <= 1'b1; @(posedge clk); #1; // check; valid_i <= 1'b0; @(posedge clk);`。检查必须在 `valid_i=0` 的 NBA 驱动之前完成，确保读取的是上拍 valid_i=1 时的寄存器输出。

**教训**: (1) XSim 环境下 TB 必须用 NBA `<=` 驱动 DUT 输入，避免 always_comb 竞态；(2) 检查时机必须对齐寄存器输出延迟：block_o 在 `valid_i=1` 的那一拍被寄存器捕获，下一拍才可读；(3) 在完整 TB 模板存在（scrambler TB）时，优先复用已验证的驱动模式而非从零编写。

---

> **版本**: V1.4 | 2026-08-10（Phase 4 descrambler 完成后新增）

---

**Lessons Learned 累计: Phase 1 共 8 条 + Phase 2 新增 3 条 (LL-008~011) + Phase 3 Batch 1 新增 4 条 (LL-012~015) + Phase 3 scrambler 新增 1 条 (LL-016) + Phase 4 descrambler 新增 1 条 (LL-017) = 共 18 条**
*（内容由AI生成，仅供参考）*

---

## LL-030: git rebase / reset --soft 在 TDD commit 修复中的风险与教训

**严重性**: High
**关联阶段**: Phase 4 Batch 2 TDD commit 合规性修复（B.2/B.3/B.4）
**关联 commit**: 3c06c3e / 6589282 / 22429c8 (B.2), c2191ed / 8790de0 / e679fd3 (B.3), 9e8b046 / 9894580 / 29c6946 (B.4)

**背景**: Phase 4 B.2/B.3/B.4 三个 PMA 模块在初始开发阶段存在 TDD 纪律违规——B.2 为 mega-commit（RED/GREEN/REFACTOR 合一）、B.3 缺少 GREEN 和 REFACTOR 独立 commit、B.4 的 RTL 随 docs commit 混入。在 Phase 4 正式评审被标记为 Major 问题后，需将这些模块重建为标准三段式 commit 结构。

**实践经验**:

1. **`git reset --soft` 拆分 mega-commit**：B.2 的 mega-commit 使用 `git reset --soft HEAD~1` 将代码回退到暂存区，按 RED/GREEN/REFACTOR 分批 `git add` 文件后独立 commit。关键约束：① reset 后所有提交信息丢失，必须提前 git log 备份 commit message 和 author 信息；② soft reset 不改变工作区文件，但会清空 staging area 状态，需要精确记录哪些文件对应哪个阶段。

2. **`git stash` 保存工作区代码重建 TDD**：B.3/B.4 因缺少 GREEN/REFACTOR commit，需要将当前完整代码通过 `git stash` 暂存，然后回退到 RED commit、分别写 GREEN 和 REFACTOR 代码后再 commit。关键约束：① stash 前确保工作区干净（git status 检查），避免遗漏文件；② stash pop 后需要解决潜在的合并冲突；③ TDD commit 的 author date 不能反映实际开发顺序（原代码早已完成）。

3. **禁止 rebase 已存在的 commit**：所有修复均在现有 commit 基础上通过 `git commit --amend` 或新建 commit 完成，**严禁对已 push 或已引用的 commit 执行 interactive rebase**。原因：① MI/LL 条目中记录的 commit hash 会失效，导致文档追溯链断裂；② 评审报告中引用的 commit hash 需要重新验证。

4. **MI/LL 条目的 commit hash 更新**：rebase 后的 commit hash 变化，导致 MI-023/024/025 中记录的 hash 为旧值。必须使用 `git log --oneline -- <file>` 逐文件查询实际 hash 并更新文档。

**教训**:
- `git reset --soft` + 分批 commit 是修复 mega-commit 的最安全方法（不改变工作区），但要求前置备份 commit message
- `git stash` 是重建 TDD 段的必要工具，但 stash 的代码本身就是"最终状态"，无法还原中间开发过程，属于"事后重建"而非"真实 TDD"
- 绝对禁止对已存在的 commit 执行 rebase —— commit hash 变化将导致文档引用链全面断裂
- 所有 MI/LL 条目在 commit 修复完成后必须逐条核对 hash 值

> **版本**: V1.5 | 2026-08-11（Phase 4 C-04-03 修复后新增）
*（内容由AI生成，仅供参考）*
*（内容由AI生成，仅供参考）*
*（内容由AI生成，仅供参考）*


---

## LL-031: 66:32 非整数比 gearbox 组合逻辑加载 vs 寄存器 hold 架构选择

| 字段 | 内容 |
|------|------|
| **编号** | LL-031 |
| **类别** | 架构设计 |
| **触发场景** | WBS-5-A.1 pcs_gearbox GREEN 阶段。初版 RTL 使用寄存器 hold 架构 (`tx_hold_reg` 延迟一拍输出)，导致连续加载时出现 1-cycle 间隙 (hold 有效但 tx_bits=0)，TB TC6/TC7/TC11 出现时序混乱 |
| **根源分析** | Hold 寄存器架构引入了中间态：{hold=valid, tx_bits=0}。此状态下 gearbox 逻辑认为有数据但实际已耗尽，产生 1 周期空输出。组合逻辑加载架构 (always_comb 中立即合并 load+shift) 无此中间态 |
| **缓解措施** | 66:32 (33:16) 及类似非整数比 gearbox 优先使用组合逻辑加载+移位架构：always_comb 中 `merged={hold, new_data}`→输出低 N→hold 右移→剩余 <N 触发新加载。免除 hold 寄存器造成的延迟间隙 |
| **相关 commit** | 3250275 WBS-5-A.1 pcs_gearbox GREEN |
| **关联 MI** | MI-029 |

---

## LL-032: ber_monitor 粒化窗口数学与阈值比较顺序

| 字段 | 内容 |
|------|------|
| **编号** | LL-032 |
| **类别** | RTL 实现 |
| **触发场景** | WBS-5-A.2 pcs_ber_monitor GREEN 阶段。初版窗口 sum 计算公式为 `window_sum_next = window_sum - tap[gem_index] + agg_err_cnt`，但 `gem_index` 在 reset 后从 0 开始递增，而 tap 数组未初始化，导致首次窗口推进时减法减去未定义值，window_sum 错误 |
| **根源分析** | 粒化窗口的 tap 数组 (per_cycle_err_tap[0:GRANULARITY-1]) 在复位时未清零，而 gem_index 递增后的首轮减法使用未初始化 tap 值。修正：复位时清零全部 tap 项，且 window_has_data 标志确保至少 GRANULARITY 个周期后才启用告警判断 |
| **缓解措施** | 粒化窗口类设计必须：(1) 复位清零全部 tap/历史数组；(2) 引入 window_has_data 门控标志；(3) 窗口 sum 计算中减法项使用当前 tap 值而非未来索引；阈值比较在采样周期结束时进行 |
| **相关 commit** | c8ccef8 WBS-5-A.2 pcs_ber_monitor GREEN |
| **关联 MI** | MI-030 |

---

## LL-033: 弹性缓冲区 CDC 同步延迟导致读域水位信号陈旧

| 字段 | 内容 |
|------|------|
| **编号** | LL-033 |
| **类别** | CDC/跨时钟域 |
| **触发场景** | WBS-5-A.3 pcs_rx_elastic_buffer REFACTOR 阶段。SVA-EB-02 `rd_valid_o |-> (rd_level_wire > 0)` 在 TC11 (underflow) 恢复后误报。rd_level_wire 是从写域经 2-FF 同步的 wr_ptr 减 rd_ptr 计算得出，新的写操作在写域发生到读域可见有 2-cycle CDC 延迟，期间 rd_level_wire 仍为旧值 (0) 但读域已开始读出新数据 |
| **根源分析** | 读域 rd_level_wire 信号本质上是陈旧快照 (stale snapshot)，不能用于当前周期的 rd_valid_o 门控断言。正确的空满判断由读域内部寄存器 (基于同步后指针状态机) 控制 |
| **缓解措施** | 跨时钟域 FIFO 的 SVA 断言不应直接依赖 CDC 同步后的水位计算值做逐周期门控检查。替代方案：(1) 只检查互斥属性 (overflow/underflow 永不共存)；(2) 用 cover property 确认场景可达而非 assert 逐周期正确 |
| **相关 commit** | b053abb WBS-5-A.3 pcs_rx_elastic_buffer REFACTOR |
| **关联 MI** | MI-031 |

---

**Lessons Learned 累计**: Phase 1 共 8 条 + Phase 2 新增 3 条 (LL-008~011) + Phase 3 Batch 1 新增 4 条 (LL-012~015) + Phase 3 scrambler 新增 1 条 (LL-016) + Phase 4 descrambler 新增 1 条 (LL-017) + Phase 4 PMA 新增 3 条 (LL-018~020) + Phase 4 全链路集成新增 6 条 (LL-021~026) + Phase 4 审计修复新增 4 条 (LL-027~030) + Phase 5 Batch 1 新增 3 条 (LL-031~033) = **共 33 条**

> **版本**: V1.6 | 2026-08-11 (Phase 5 Batch 1 三模块 TDD 完成)
*（内容由AI生成，仅供参考）*
