# 10G MAC IP 项目 — Issue Log（问题跟踪日志）

> **项目**: 10G MAC IP  
> **基线参考**: MAC_1G V7 (2026-08-05, 含P0/V5/V6/V7共30+项整改)  
> **创建日期**: 2026-08-06  
> **文档版本**: V1.0  

---

## Issue 状态说明

| 状态 | 含义 |
|------|------|
| Open | 已识别，待分配/处理 |
| In Progress | 处理中 |
| Resolved | 已修复，待验证 |
| Closed | 已验证关闭 |
| Won't Fix | 经评估不修复 |

## 严重级别说明

| 级别 | 含义 |
|------|------|
| Critical | 阻断性，影响核心功能或安全 |
| Major | 严重影响，需在里程碑内修复 |
| Minor | 非阻塞，可后续修复 |
| Suggestion | 改进建议，优先级最低 |

---

## Issue 清单

| 编号 | 类型 | 发现阶段 | 发现日期 | 发现人/角色 | 所属模块 | 严重级别 | 问题描述 | 根因分析 | 解决方案 | 责任人 | 状态 | 目标版本 | 关联风险编号 | 验证人 |
|------|------|---------|----------|------------|---------|---------|---------|---------|---------|--------|------|---------|-------------|--------|
| ISS-001 | 改进 | 需求 | 2026-08-06 | 架构师 | PHY层 | Major | 10G XGMII（32-bit DDR）时序约束与1G RGMII（4-bit DDR）完全不同。1G RGMII约束已通过V5-P1-23多轮调优稳定，10G需从零建立IO时序模型：input_delay/output_delay取值范围、skew容忍度、PCB走线约束均需重新评估。 | XGMII接口速率提升至156.25MHz DDR，数据位宽从4-bit扩至32-bit，信号完整性要求显著提高 | 1) 阅读IEEE 802.3 Clause 46 XGMII规范；2) 基于目标器件IO特性建立时序预算表；3) 编写XGMII IO约束（set_input_delay/set_output_delay）；4) 在10G PHY适配模块中实现XGMII↔GMII转换逻辑 | 待定 | Open | V1.0 | RISK-001 | - |
| ISS-002 | Bug | 设计 | 2026-08-06 | 设计工程师 | CDC | Major | 1G中P0-02整改将多比特配置信号从2-FF同步改为handshake同步才消除总线撕裂风险。10G新增配置信号（XGMII参数/PCS配置/Clause 45寄存器组），多比特CDC通道数量翻倍，遗漏任一路都将复现P0-02同类问题。 | 1G P0-02根因：多比特总线跨时钟域时2-FF无法保证所有bit同周期到达，导致目标域采样到部分旧值+部分新值的"总线撕裂" | 1) 列出10G所有跨时钟域多比特信号清单；2) 逐信号判定是否需handshake同步（阈值: ≥2-bit且要求原子性）；3) 复用1G的cdc_handshake_sync模块或增强为参数化版本 | 待定 | Open | V1.0 | RISK-002 | - |
| ISS-003 | 改进 | 设计 | 2026-08-06 | 架构师 | CDC/时钟 | Critical | 时钟域从1G的3个（s_axi_aclk 100MHz / gtx_clk 125MHz / rgmii_rxc 125MHz）增至10G的4个以上（新增xgmii_clk 156.25MHz、可能独立的PCS/PMA时钟），CDC通道增加、同步路径变长，需要重新设计整体CDC策略矩阵，否则亚稳态风险累积。 | 时钟域数量增加导致CDC路径组合数非线性增长，原1G的CDC策略表（已含5类同步方法）需扩展并逐路径验证 | 1) 绘制10G完整时钟树与域间数据流图；2) 为每条CDC路径分配同步方法（async_fifo / handshake / 2-FF / pulse_stretch），形成CDC策略矩阵；3) 编写CDC约束（set_clock_groups / set_max_delay -datapath_only）；4) 增加rgmii/xgmii时钟域独立的reset_sync（参考V5-P1-14） | 待定 | Open | V1.0 | RISK-002 | - |
| ISS-004 | 改进 | 设计 | 2026-08-06 | 设计工程师 | 数据路径 | Major | 1G TX FIFO深度2048（9-bit×2048）、RX FIFO深度20480（10-bit×20480），是基于125MHz/8-bit线速计算。10G线速提升10倍（156.25MHz×32-bit≈5Gbps有效），FIFO深度需根据AXI-Stream侧时钟频率、DMA搬移延迟、最大burst长度重新计算，否则可能出现频繁underrun/overflow。 | 线速提升时若FIFO深度未同比例调整，CDC两侧速率失配时缓冲能力不足，触发TX underrun（类似1G STALL机制超时）或RX overflow | 1) 确定10G AXI-Stream接口时钟频率与位宽；2) 计算最坏情况DMA搬移延迟（含总线仲裁）；3) 根据吞吐公式计算TX/RX FIFO最小深度并取1.5x~2x安全余量；4) 更新FIFO参数并验证FWFT模式兼容性（参考1G P2-TS-06 distributed RAM选择） | 待定 | Open | V1.0 | RISK-003 | - |
| ISS-005 | 改进 | 需求 | 2026-08-06 | 架构师 | 管理/MDIO | Major | 1G MDIO仅支持IEEE 802.3 Clause 22（5-bit PHY地址 + 5-bit 寄存器地址，共32个寄存器）。10G PHY通常需要Clause 45（MDIO Manageable Device，16-bit 设备地址 + 16-bit 寄存器地址，间接访问），需新增Clause 45帧格式解析与组帧逻辑。 | Clause 22与Clause 45帧格式不兼容（opcode/地址字段/TA位定义不同），硬件状态机需重新设计 | 1) 实现Clause 45 MDIO帧组帧/解析状态机（ST=00, OP=00/01/11, 10-bit间接地址+16-bit数据）；2) 保持Clause 22后向兼容，通过CSR切换模式；3) 更新mdio_master模块并新增Clause 45 CSR寄存器区 | 待定 | Open | V1.0 | RISK-004 | - |
| ISS-006 | 改进 | 需求 | 2026-08-06 | 系统工程师 | MAC层 | Minor | 1G巨帧支持上限16KB（16384字节，CSR可配）。10G场景下Jumbo Frame典型需求为9KB~64KB甚至更大，需验证：1) 当前max_frame_len寄存器位宽是否够用；2) RX引擎超长帧检测（jabber）阈值；3) TCP MSS交互（巨帧→IP分片→MSS协商）。 | 1G帧长寄存器默认2000（CSR 0x414/0x418），需确认计数器/比较器位宽能否覆盖64KB（16-bit最大65535刚好覆盖） | 1) 确认帧长计数器位宽≥16-bit；2) 更新max_frame_len默认值；3) 评估巨帧对TCP MSS协商与IP分片的影响，必要时文档说明约束 | 待定 | Open | V1.0 | RISK-005 | - |
| ISS-007 | 改进 | 需求 | 2026-08-06 | 架构师 | PCS/PMA | Critical | 10GBASE-R PCS/PMA层（64B/66B编解码、扰码、块同步、BER监测、自动协商）是10G MAC与PHY之间的必要层，1G中无此模块。IP方案未定：自研RTL vs Xilinx 10G Ethernet Subsystem IP vs 第三方IP，选型直接影响项目周期、资源、功耗。 | 10G以太网PHY层从1G的GMII直接连接变为需要通过PCS/PMA完成串行/并行转换与编解码，此为10G新增的完整子层 | 1) 调研Xilinx 10G Ethernet Subsystem IP（含10GBASE-R PCS/PMA）功能/资源/授权；2) 评估自研PCS/PMA工作量（64B/66B编解码 ~1500行+扰码器+块同步+弹性缓冲）；3) 输出选型报告给架构评审；4) 若选自研，在RTL中预留PCS接口适配层 | 待定 | Open | V1.0 | RISK-006 | - |
| ISS-008 | 改进 | 设计 | 2026-08-06 | 设计工程师 | 接口 | Major | 1G GMII数据位宽8-bit，10G XGMII数据位宽32-bit（或USXGMII 64-bit）。对应AXI-Stream接口位宽从8-bit至少升级到64-bit（匹配156.25MHz×64-bit=10Gbps线速），影响范围：tx_engine帧组装FSM、rx_engine帧解析FSM、axis_if_tx/rx接口适配、CRC32并行计算位宽、TCP/IP协议栈RX parser。 | 位宽8x提升导致数据路径所有模块的控制逻辑（字节计数、帧边界定位、padding对齐）需重新设计，不可简单参数化 | 1) 逐模块评估位宽变更影响清单；2) tx_engine: 适配64-bit数据组装，调整FCS对齐与padding逻辑；3) rx_engine: 适配64-bit SFD检测与帧解析；4) CRC32: 评估是否需要升级为64-bit并行CRC（8-cycle→1-cycle）；5) TCP/IP协议栈: 确认tcp_udp_ip的AXI-Stream位宽兼容性或增加宽度适配层 | 待定 | Open | V1.0 | RISK-007 | - |
| ISS-009 | 改进 | 设计 | 2026-08-06 | 设计工程师 | 管理/统计 | Minor | 1G统计计数器使用32-bit（如tx_byte_cnt/rx_byte_cnt），最大计数约4GB。10G线速下32-bit计数器在约3.4秒内溢出（10Gbps÷8×3.4s≈4.25GB），无法满足GJB 7400要求的统计持久性。需扩展到至少48-bit或64-bit。 | 流量提升10倍导致相同位宽计数器溢出时间缩短为1/10，32-bit在10G下不支持长时间统计 | 1) 统计计数器位宽从32-bit扩展到64-bit；2) 更新stats_block.sv的BRAM位宽；3) 更新CSR寄存器映射（统计读取接口从单32-bit改为双32-bit拼接）；4) 若使用cdc_handshake_sync读统计，确认握手协议可传输64-bit数据 | 待定 | Open | V1.0 | RISK-008 | - |
| ISS-010 | 改进 | 设计 | 2026-08-06 | 系统工程师 | 管理/热保护 | Major | 1G过温保护三级阈值（告警85°C/降频持续/关断95°C，迟滞75°C）基于1G功耗标定。10G逻辑规模更大（PCS/PMA/XGMII适配+64-bit数据路径+更多连接），功耗预估提升3~5倍，原阈值可能过早触发保护或反应不够及时。 | FPGA功耗与逻辑利用率、翻转率正相关，10G设计资源消耗和信号翻转率均显著高于1G | 1) 基于10G资源预估进行功耗估算（XPE工具）；2) 在样板上进行热测试获取实际温度曲线；3) 根据实测重新标定三级阈值和迟滞值；4) 更新thermal_protect.sv的默认参数和CSR 0x618-0x624默认值 | 待定 | Open | V1.0 | RISK-009 | - |
| ISS-011 | 改进 | 设计 | 2026-08-06 | 设计工程师 | 复位 | Major | 1G已有3个时钟域的reset_sync（gtx/s_axi/rgmii_rxc，V5-P1-14补齐rgmii）。10G新增xgmii_clk及可能的PCS/PMA独立时钟，缺少任一域的独立复位同步器将引入亚稳态复位释放风险（参考UG949异步复位同步释放要求）。 | 每个异步时钟域必须有独立的reset_sync，共享复位同步器无法保证各域同时释放，违反UG949 | 1) 列出10G所有异步时钟域；2) 为每个时钟域实例化独立的reset_sync模块；3) 确认全局复位glbl_rstn到达各reset_sync的路径无时序问题 | 待定 | Open | V1.0 | RISK-002 | - |
| ISS-012 | 改进 | 设计 | 2026-08-06 | 设计工程师 | 管理/WDT | Minor | 1G WDT活动超时周期为1秒（125,000,000 cycles @125MHz），基于1G包处理速率设定。10G包速率提升约10倍（最小帧64B: 1G下~1.49Mpps→10G下~14.88Mpps），WDT心跳频率需相应调整，否则正常高负载下可能误触发超时。 | WDT心跳间隔应在最坏合法场景下保证不触发，10G包速率提升要求心跳间隔缩短或超时阈值放宽 | 1) 分析10G最小帧间隔下的协议栈处理延迟；2) 重新计算WDT活动超时阈值（考虑最大合法处理延迟+安全余量）；3) 更新CSR 0x610默认值；4) 确认V6-P3-02/03新增的WDT心跳监测器参数适配10G | 待定 | Open | V1.0 | RISK-010 | - |
| ISS-013 | 改进 | 需求 | 2026-08-06 | 系统工程师 | TCP/IP协议栈 | Major | 1G TCP/IP协议栈在125MHz/8-bit下实测吞吐约500Mbps（受协议栈处理延迟限制）。10G目标吞吐需达到接近线速，当前协议栈架构在64-bit数据路径下能否满足时序是关键未知数：TCP_TOE的RTT计算2级流水线（V5-P1-24）、拥塞控制、per-conn BRAM访问延迟均需在156.25MHz下重新评估。 | 1G协议栈在125MHz下关键路径~15级（RTT计算）、~11级（拥塞避免），时钟周期8ns。10G 156.25MHz周期6.4ns，若逻辑级数不变则时序裕量不足 | 1) 在10G目标频率下综合TCP_TOE模块获取时序报告；2) 识别关键路径，评估是否需要3级流水线拆分RTT计算；3) 评估per-conn BRAM读写延迟（1-cycle→可能需2-cycle流水）；4) 若时序不满足，设计流水线优化方案 | 待定 | Open | V1.0 | RISK-011 | - |
| ISS-014 | 改进 | 设计 | 2026-08-06 | 设计工程师 | MAC层/CRC | Minor | 1G使用CRC32（IEEE 802.3多项式0xEDB88320），10G PCS 64B/66B编码后链路层错误检测由PCS的BER监测承担，MAC层CRC是否可降级或替换为CRC32C（Castagnoli，iSCSI常用，硬件面积更小）需评估。若继续使用CRC32，64-bit并行CRC组合逻辑延迟也需在6.4ns内闭合。 | 10G PCS层已提供FEC/BER保护，MAC层CRC的检错冗余度可重新权衡；64-bit并行CRC32关键路径可能成为瓶颈 | 1) 评估64-bit并行CRC32在目标器件上的时序；2) 调研是否切换为CRC32C（多项式0x11EDC6F41，硬件更优）；3) 若保留CRC32，评估是否需要流水化CRC计算（分两拍）；4) 确认与对端设备互通性（CRC类型须一致） | 待定 | Open | V1.0 | RISK-012 | - |
| ISS-015 | 改进 | 设计 | 2026-08-06 | 设计工程师 | 管理/中断 | Minor | 1G中断源4个（tx_underrun/rx_frame_err/link_status_fall/wdt_timeout），V7-P1-01追加了过温告警/关断/WDT心跳告警。10G事件频率大幅提升（帧速率10x），IRQ脉冲密度增加，需评估：1) 中断聚合/去抖是否需要增加；2) IRQ处理延迟对PS侧驱动的影响；3) 是否需要中断合并（interrupt coalescing）。 | 事件频率10x提升可能导致IRQ风暴，PS侧中断处理占用过高CPU | 1) 分析10G下各中断源的预期频率；2) 评估是否需要引入中断合并定时器（如每50μs聚合一次统计中断）；3) 若需要，在irq_gen中增加中断合并功能；4) 更新中断CSR寄存器映射 | 待定 | Open | V1.0 | RISK-013 | - |

---

## 统计摘要

| 维度 | 数量 |
|------|------|
| 总Issue数 | 15 |
| Critical | 2 |
| Major | 8 |
| Minor | 5 |
| Suggestion | 0 |
| Open状态 | 15 |
| 类型: Bug | 1 |
| 类型: 改进 | 14 |
| 发现阶段: 需求 | 5 |
| 发现阶段: 设计 | 10 |

---

## 版本记录

| 日期 | 版本 | 变更说明 | 作者 |
|------|------|---------|------|
| 2026-08-06 | V1.0 | 初始版本，预填15条Issue（基于MAC_1G V7整改经验推导），覆盖CDC/时序/FIFO/MDIO/PCS-PMA/位宽/统计/热保护/复位/WDT/协议栈/CRC/中断等模块 | 架构师 |

---

> **关联文档**:  
> - [PRD](C:\work\MAC_10G\docs\PRD.md)  
> - [概要设计](C:\work\MAC_10G\docs\HLD.md)  
> - [详细设计](C:\work\MAC_10G\docs\DLD.md)  
> - [开发计划](C:\work\MAC_10G\docs\Dev_Plan.md)  
> - [风险管理表](C:\work\MAC_10G\docs\Risk_Register.md)  
> - [MAC_1G分析报告](C:\Users\neu20\AppData\Roaming\Tencent\Marvis\User\oAN1i2ZzdoKeymSrLDB-Z5A4WPBA\workspace\conv_19fd4f517af_4bf5b4837004\output\Mac_1G_Analysis_Report.md)

---

*（Issue Log 是动态文档，随项目迭代持续更新。建议每周评审一次Open/In Progress条目。）*
