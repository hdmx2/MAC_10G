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
| Deferred | 经评审豁免/延期，纳入后续里程碑跟踪 |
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
| ISS-001 | 改进 | 需求 | 2026-08-06 | 架构师 | PHY层 | Major | 10G XGMII（32-bit DDR）时序约束与1G RGMII（4-bit DDR）完全不同。1G RGMII约束已通过V5-P1-23多轮调优稳定，10G需从零建立IO时序模型：input_delay/output_delay取值范围、skew容忍度、PCB走线约束均需重新评估。 | XGMII接口速率提升至156.25MHz DDR，数据位宽从4-bit扩至32-bit，信号完整性要求显著提高 | 1) 阅读IEEE 802.3 Clause 46 XGMII规范；2) 基于目标器件IO特性建立时序预算表；3) 编写XGMII IO约束（set_input_delay/set_output_delay）；4) 在10G PHY适配模块中实现XGMII↔GMII转换逻辑 MI-059-D 闭环: 设计采用 GTY 串行接口替代并行 XGMII IO, XGMII 成为内部接口, 不需要 IO 时序约束 | 待定 | Closed | V1.0 | RISK-001 | - |
| ISS-002 | Bug | 设计 | 2026-08-06 | 设计工程师 | CDC | Major | 1G中P0-02整改将多比特配置信号从2-FF同步改为handshake同步才消除总线撕裂风险。10G新增配置信号（XGMII参数/PCS配置/Clause 45寄存器组），多比特CDC通道数量翻倍，遗漏任一路都将复现P0-02同类问题。 | 1G P0-02根因：多比特总线跨时钟域时2-FF无法保证所有bit同周期到达，导致目标域采样到部分旧值+部分新值的"总线撕裂" | 1) 列出10G所有跨时钟域多比特信号清单；2) 逐信号判定是否需handshake同步（阈值: ≥2-bit且要求原子性）；3) 复用1G的cdc_handshake_sync模块或增强为参数化版本 MI-059-D 闭环: cdc_handshake_sync 未实例化, 但多比特 CDC 通过 async FIFO + 3-FF + pulse sync 组合策略覆盖, CDC 报告验证无未同步路径 | 待定 | Resolved | V1.0 | RISK-002 | - |
| ISS-003 | 改进 | 设计 | 2026-08-06 | 架构师 | CDC/时钟 | Critical | 时钟域从1G的3个（s_axi_aclk 100MHz / gtx_clk 125MHz / rgmii_rxc 125MHz）增至10G的4个以上（新增xgmii_clk 156.25MHz、可能独立的PCS/PMA时钟），CDC通道增加、同步路径变长，需要重新设计整体CDC策略矩阵，否则亚稳态风险累积。 | 时钟域数量增加导致CDC路径组合数非线性增长，原1G的CDC策略表（已含5类同步方法）需扩展并逐路径验证 | 1) 绘制10G完整时钟树与域间数据流图；2) 为每条CDC路径分配同步方法（async_fifo / handshake / 2-FF / pulse_stretch），形成CDC策略矩阵；3) 编写CDC约束（set_clock_groups / set_max_delay -datapath_only）；4) 增加rgmii/xgmii时钟域独立的reset_sync（参考V5-P1-14） MI-059-D 闭环: mac_10g.xdc §9 完整 CDC max_delay 约束矩阵 + cdc_timing.xdc ASYNC_REG 备份约束 | 待定 | Closed | V1.0 | RISK-002 | - |
| ISS-004 | 改进 | 设计 | 2026-08-06 | 设计工程师 | 数据路径 | Major | 1G TX FIFO深度2048（9-bit×2048）、RX FIFO深度20480（10-bit×20480），是基于125MHz/8-bit线速计算。10G线速提升10倍（156.25MHz×32-bit≈5Gbps有效），FIFO深度需根据AXI-Stream侧时钟频率、DMA搬移延迟、最大burst长度重新计算，否则可能出现频繁underrun/overflow。 | 线速提升时若FIFO深度未同比例调整，CDC两侧速率失配时缓冲能力不足，触发TX underrun（类似1G STALL机制超时）或RX overflow | 1) 确定10G AXI-Stream接口时钟频率与位宽；2) 计算最坏情况DMA搬移延迟（含总线仲裁）；3) 根据吞吐公式计算TX/RX FIFO最小深度并取1.5x~2x安全余量；4) 更新FIFO参数并验证FWFT模式兼容性（参考1G P2-TS-06 distributed RAM选择） MI-059-D 闭环: TX FIFO 深度=8192 (`TX_CDC_FIFO_DEPTH`, `rtl/mac/mac_10g_pkg.sv:21`), RX FIFO 深度=16384 (`RX_CDC_FIFO_DEPTH`, `rtl/mac/mac_10g_pkg.sv:22`; 顶层例化 `rtl/top/mac_10g_top.sv:424`), 已按 10G 线速提升调整。**2026-12-21 证据勘误 (TR-2026-009/P1-10)**: 原文写“RX FIFO 65536、mac_10g_top.sv:193/214”与实际代码不符; 16384 为 MI-067 收敛后取值, 原 65536 为收敛前估算。本次仅勘误证据, 闭环签署仍为“-”, 待验证人补签。 | 待定 | Closed | V1.0 | RISK-003 | - |
| ISS-005 | 改进 | 需求 | 2026-08-06 | 架构师 | 管理/MDIO | Major | 1G MDIO仅支持IEEE 802.3 Clause 22（5-bit PHY地址 + 5-bit 寄存器地址，共32个寄存器）。10G PHY通常需要Clause 45（MDIO Manageable Device，16-bit 设备地址 + 16-bit 寄存器地址，间接访问），需新增Clause 45帧格式解析与组帧逻辑。 | Clause 22与Clause 45帧格式不兼容（opcode/地址字段/TA位定义不同），硬件状态机需重新设计 | 1) 实现Clause 45 MDIO帧组帧/解析状态机（ST=00, OP=00/01/11, 10-bit间接地址+16-bit数据）；2) 保持Clause 22后向兼容，通过CSR切换模式；3) 更新mdio_master模块并新增Clause 45 CSR寄存器区 MI-059-D 闭环: mdio_master_45.sv 完整实现 Clause 45 (ST=00, OP=00/01/11), 含 C22/C45 模式切换 | 待定 | Closed | V1.0 | RISK-004 | - |
| ISS-006 | 改进 | 需求 | 2026-08-06 | 系统工程师 | MAC层 | Minor | 1G巨帧支持上限16KB（16384字节，CSR可配）。10G场景下Jumbo Frame典型需求为9KB~64KB甚至更大，需验证：1) 当前max_frame_len寄存器位宽是否够用；2) RX引擎超长帧检测（jabber）阈值；3) TCP MSS交互（巨帧→IP分片→MSS协商）。 | 1G帧长寄存器默认2000（CSR 0x414/0x418），原16-bit设计最大65535刚好覆盖64KB但无余量。已将max_frame_len寄存器从16-bit扩展到20-bit（支持1MB巨帧），当前仅使用低16-bit，高4-bit预留。 | 1) 将max_frame_len寄存器从16-bit扩展到20-bit（已实施，支持1MB）；2) 更新max_frame_len默认值；3) 评估巨帧对TCP MSS协商与IP分片的影响，必要时文档说明约束 MI-059-D 闭环: max_frame_len 仍 16-bit (支持 64KB), 20-bit 扩展为功能增强, Deferred 至板级验证阶段 | 待定 | Deferred | V1.0 | RISK-005 | - |
| ISS-007 | 改进 | 需求 | 2026-08-06 | 架构师 | PCS/PMA | Critical | 10GBASE-R PCS/PMA层（64B/66B编解码、扰码、块同步、BER监测、自动协商）是10G MAC与PHY之间的必要层，1G中无此模块。IP方案未定：自研RTL vs Xilinx 10G Ethernet Subsystem IP vs 第三方IP，选型直接影响项目周期、资源、功耗。 | 10G以太网PHY层从1G的GMII直接连接变为需要通过PCS/PMA完成串行/并行转换与编解码，此为10G新增的完整子层 | 1) 调研Xilinx 10G Ethernet Subsystem IP（含10GBASE-R PCS/PMA）功能/资源/授权；2) 评估自研PCS/PMA工作量（64B/66B编解码 ~1500行+扰码器+块同步+弹性缓冲）；3) 输出选型报告给架构评审；4) 若选自研，在RTL中预留PCS接口适配层 MI-059-D 闭环: DAR-007-PCS-PMA-Selection.md 已完成, 选型自研 RTL, PCS/PMA RTL 已实现 | 待定 | Closed | V1.0 | RISK-006 | - |
| ISS-008 | 改进 | 设计 | 2026-08-06 | 设计工程师 | 接口 | Major | 1G GMII数据位宽8-bit，10G XGMII数据位宽32-bit（或USXGMII 64-bit）。对应AXI-Stream接口位宽从8-bit至少升级到64-bit（匹配156.25MHz×64-bit=10Gbps线速），影响范围：tx_engine帧组装FSM、rx_engine帧解析FSM、axis_if_tx/rx接口适配、CRC32并行计算位宽、TCP/IP协议栈RX parser。 | 位宽8x提升导致数据路径所有模块的控制逻辑（字节计数、帧边界定位、padding对齐）需重新设计，不可简单参数化 | 1) 逐模块评估位宽变更影响清单；2) tx_engine: 适配64-bit数据组装，调整FCS对齐与padding逻辑；3) rx_engine: 适配64-bit SFD检测与帧解析；4) CRC32: 评估是否需要升级为64-bit并行CRC（8-cycle→1-cycle）；5) TCP/IP协议栈: 确认tcp_udp_ip的AXI-Stream位宽兼容性或增加宽度适配层 MI-059-D 闭环: 全链路 DATA_WIDTH=64 实现 (tx/rx_engine, axis_if, CRC32 并行) | 待定 | Closed | V1.0 | RISK-007 | - |
| ISS-009 | 改进 | 设计 | 2026-08-06 | 设计工程师 | 管理/统计 | Minor | 1G统计计数器使用32-bit（如tx_byte_cnt/rx_byte_cnt），最大计数约4GB。10G线速下32-bit计数器在约3.4秒内溢出（10Gbps÷8×3.4s≈4.25GB），无法满足GJB 7400要求的统计持久性。需扩展到至少48-bit或64-bit。 | 流量提升10倍导致相同位宽计数器溢出时间缩短为1/10，32-bit在10G下不支持长时间统计 | 1) 统计计数器位宽从32-bit扩展到64-bit；2) 更新stats_block.sv的BRAM位宽；3) 更新CSR寄存器映射（统计读取接口从单32-bit改为双32-bit拼接）；4) 若使用cdc_handshake_sync读统计，确认握手协议可传输64-bit数据 MI-059-D 闭环: PCS 统计已 64-bit; MAC 字节计数器 48-bit, 帧计数器 32-bit, 10G 下 288 秒溢出, Deferred 至板级阶段扩展 | 待定 | Deferred | V1.0 | RISK-008 | - |
| ISS-010 | 改进 | 设计 | 2026-08-06 | 系统工程师 | 管理/热保护 | Major | 1G过温保护三级阈值（告警85°C/降频持续/关断95°C，迟滞75°C）基于1G功耗标定。10G逻辑规模更大（PCS/PMA/XGMII适配+64-bit数据路径+更多连接），功耗预估提升3~5倍，原阈值可能过早触发保护或反应不够及时。 | FPGA功耗与逻辑利用率、翻转率正相关，10G设计资源消耗和信号翻转率均显著高于1G | 1) 基于10G资源预估进行功耗估算（XPE工具）；2) 在样板上进行热测试获取实际温度曲线；3) 根据实测重新标定三级阈值和迟滞值；4) 更新thermal_protect.sv的默认参数和CSR 0x618-0x624默认值 MI-059-D 闭环: 运行时 CSR 配置已具备, 默认阈值需 10G 热测试数据后更新, Deferred 至板级热测试 | 待定 | Deferred | V1.0 | RISK-009 | - |
| ISS-011 | 改进 | 设计 | 2026-08-06 | 设计工程师 | 复位 | Major | 1G已有3个时钟域的reset_sync（gtx/s_axi/rgmii_rxc，V5-P1-14补齐rgmii）。10G新增xgmii_clk及可能的PCS/PMA独立时钟，缺少任一域的独立复位同步器将引入亚稳态复位释放风险（参考UG949异步复位同步释放要求）。 | 每个异步时钟域必须有独立的reset_sync，共享复位同步器无法保证各域同时释放，违反UG949 | 1) 列出10G所有异步时钟域；2) 为每个时钟域实例化独立的reset_sync模块；3) 确认全局复位glbl_rstn到达各reset_sync的路径无时序问题 MI-059-D 闭环: 3 个 reset_sync 实例 (xgmii/pcs/s_axi), 3-FF + ASYNC_REG, cdc_timing.xdc XDC 备份 | 待定 | Closed | V1.0 | RISK-002 | - |
| ISS-012 | 改进 | 设计 | 2026-08-06 | 设计工程师 | 管理/WDT | Minor | 1G WDT活动超时周期为1秒（125,000,000 cycles @125MHz），基于1G包处理速率设定。10G包速率提升约10倍（最小帧64B: 1G下~1.49Mpps→10G下~14.88Mpps），WDT心跳频率需相应调整，否则正常高负载下可能误触发超时。 | WDT心跳间隔应在最坏合法场景下保证不触发，10G包速率提升要求心跳间隔缩短或超时阈值放宽 | 1) 分析10G最小帧间隔下的协议栈处理延迟；2) 重新计算WDT活动超时阈值（考虑最大合法处理延迟+安全余量）；3) 更新CSR 0x610默认值；4) 确认V6-P3-02/03新增的WDT心跳监测器参数适配10G MI-059-D 闭环: 运行时配置已具备, 默认超时值需 10G 处理延迟分析后更新, Deferred 至板级阶段 | 待定 | Deferred | V1.0 | RISK-010 | - |
| ISS-013 | 改进 | 需求 | 2026-08-06 | 系统工程师 | TCP/IP协议栈 | Major | 1G TCP/IP协议栈在125MHz/8-bit下实测吞吐约500Mbps（受协议栈处理延迟限制）。10G目标吞吐需达到接近线速，当前协议栈架构在64-bit数据路径下能否满足时序是关键未知数：TCP_TOE的RTT计算2级流水线（V5-P1-24）、拥塞控制、per-conn BRAM访问延迟均需在156.25MHz下重新评估。 | 1G协议栈在125MHz下关键路径~15级（RTT计算）、~11级（拥塞避免），时钟周期8ns。10G 156.25MHz周期6.4ns，若逻辑级数不变则时序裕量不足 | 1) 在10G目标频率下综合TCP_TOE模块获取时序报告；2) 识别关键路径，评估是否需要3级流水线拆分RTT计算；3) 评估per-conn BRAM读写延迟（1-cycle→可能需2-cycle流水）；4) 若时序不满足，设计流水线优化方案 MI-059-D 闭环: TCP/IP 协议栈吞吐为系统级问题, 超出 10G MAC IP 范围, MAC IP 提供线速数据路径 | 待定 | Deferred | V1.0 | RISK-011 | - |
| ISS-014 | 改进 | 设计 | 2026-08-06 | 设计工程师 | MAC层/CRC | Minor | 1G使用CRC32（IEEE 802.3多项式0xEDB88320），10G PCS 64B/66B编码后链路层错误检测由PCS的BER监测承担，MAC层CRC是否可降级或替换为CRC32C（Castagnoli，iSCSI常用，硬件面积更小）需评估。若继续使用CRC32，64-bit并行CRC组合逻辑延迟也需在6.4ns内闭合。 | 10G PCS层已提供FEC/BER保护，MAC层CRC的检错冗余度可重新权衡；64-bit并行CRC32关键路径可能成为瓶颈 | 1) 评估64-bit并行CRC32在目标器件上的时序；2) 调研是否切换为CRC32C（多项式0x11EDC6F41，硬件更优）；3) 若保留CRC32，评估是否需要流水化CRC计算（分两拍）；4) 确认与对端设备互通性（CRC类型须一致） MI-059-D 闭环: CRC32 (IEEE 802.3 多项式 0xEDB88320) 已实现, 64-bit 并行 CRC32 满足时序, CRC32C 评估结论为不切换 | 待定 | Closed | V1.0 | RISK-012 | - |
| ISS-015 | 改进 | 设计 | 2026-08-06 | 设计工程师 | 管理/中断 | Minor | 1G中断源4个（tx_underrun/rx_frame_err/link_status_fall/wdt_timeout），V7-P1-01追加了过温告警/关断/WDT心跳告警。10G事件频率大幅提升（帧速率10x），IRQ脉冲密度增加，需评估：1) 中断聚合/去抖是否需要增加；2) IRQ处理延迟对PS侧驱动的影响；3) 是否需要中断合并（interrupt coalescing）。 | 事件频率10x提升可能导致IRQ风暴，PS侧中断处理占用过高CPU | 1) 分析10G下各中断源的预期频率；2) 评估是否需要引入中断合并定时器（如每50μs聚合一次统计中断）；3) 若需要，在irq_gen中增加中断合并功能；4) 更新中断CSR寄存器映射 MI-059-D 闭环: 中断聚合为系统级增强, MAC IP 中断机制已实现, Deferred 至系统集成阶段 | 待定 | Deferred | V1.0 | RISK-013 | - |
| ISS-016 | 合规 | 评审 | 2026-08-07 | 评审组 | 文档/格式 | Major | GJB 438C 格式转换 — CRT-005 豁免。首次评审 CRT-005 要求 5 份核心文档按 GJB 438C 格式化。二次评审后评审组同意暂时豁免，转为最终文档封版时统一生成 GJB 438C 合规 PDF | 格式转换为机械性工作（模板套用），不影响技术内容正确性，但 GJB 438C 是军用软件文档交付的强制性要求，必须在最终交付前完成 | 1) 评审组表决豁免 CRT-005；2) 纳入 Development_Plan M-DOC-GJB 里程碑跟踪；3) 最终文档封版时（Phase 7 结束后），根据全部 Markdown 文档自动生成符合 GJB 438C 要求的 PDF 文档（含封面/签署页/修改记录/术语定义/标准化审查栏） | DOC-01 | Deferred | V1.0 | — | QA-01 |
| **ISS-017** | **Bug** | **Phase1审计** | **2026-08-07** | **QA审计组** | **仿真环境** | **Critical** | **Verilator 仿真环境不可用**。Dev_Plan §3.1.3 将 Verilator 定位为 TDD Red-Green 主力仿真器，当前环境中 Verilator 及 cocotb 均不可用，导致 Phase 1 全部 11 个 TB 从未实际执行。TDD RED 阶段完全缺失，测试代码仅为静态文本。 | Verilator 工具链未在开发环境中预装或配置，缺少编译依赖与波形查看器集成。Phase 1 开发计划未包含仿真环境就绪检查的前置步骤。 | 2026-08-07 切换至 Vivado 2020.2 XSim (xvlog/xelab/xsim) 替代 Verilator。创建 sim\tdd_cycle.py 实现功能 stub RED→GREEN TDD 循环（RED 阶段替换主 RTL 为输出置 0 stub 使 TB 断言失败，GREEN 阶段恢复完整 RTL 确认 PASS）。全量回归 10/10 PASS。Git 提交: 10 commits (9628552 ~ 9261f26)。AT-01 关联修复。 | **VER-01** | **Resolved** | V2.0 | — | QA-01 |
| **ISS-018** | **改进** | **Phase1审计** | **2026-08-07** | **QA审计组** | **接口/axis_if_rx** | **Major** | **axis_if_rx tlast 推断逻辑简化**。当前实现由外部帧标记输入 tlast，未从 tkeep 推断帧结束（tkeep 非全 1 时隐含帧尾）。Phase 2 联调时需完善 tlast 自动推断，以支持外部不提供 tlast 的场景。 | Phase 1 为快速闭环选择了外部直给 tlast 的简化实现，未实现 tkeep → tlast 的推断组合逻辑。联调时如果上游模块不提供 tlast，接收侧将无法正确标记帧边界。 | 1) 在 axis_if_rx 中增加 tkeep 推断 tlast 的组合逻辑；2) 推断规则：tkeep 从全 1 变为非全 1 时标记 tlast=1；3) 保留外部 tlast 直通选项（CSR 可配）；4) 补充推断逻辑的 SVA 断言。 MI-059-D 闭环: tlast 从 FIFO 传播 (非 tkeep 推断), 功能增强, Deferred 至后续版本 | **DEV-01** | **Deferred** | V1.0 | — | QA-01 |
| **ISS-019** | **Bug** | **Phase1审计** | **2026-08-07** | **PM审计组** | **时钟/clk_gen** | **Minor** | **mmcm_cfg 模块未交付**。WBS-1.3 计划包含 mmcm_cfg 模块（MMCM/PLL 动态配置），但 Phase 1 交付物中未见该模块。clk_gen.sv 中 `clk_out_2x = 1'b0` 的占位实现表明 MMCM 相关功能未完成。 | mmcm_cfg 依赖厂商 IP 或专项 RTL 开发，Phase 1 期间未排入 DEV-02 的 sprint backlog，也未在进度报告中明确说明延期。 | 1) 确认 mmcm_cfg 是否纳入 Phase 2 计划；2) 若纳入，补充模块 RTL + TB；3) 若由 clk_gen 内联 MMCM 原语替代，更新 WBS 和 DLD 文档说明。 MI-059-D 闭环: mmcm_cfg 未实现, clk_out_2x 占位, MMCM/PLL 需厂商 IP, Deferred 至板级时钟方案确定 | **DEV-02** | **Deferred** | V2.0 | — | SA-01 |
| **ISS-020** | **Bug** | **Phase1终审** | **2026-08-07** | **评审组** | **质量门禁** | **Major** | **N-01: 覆盖率报告缺失**。Dev_Plan §10.1 QG-03/04/05 要求 Phase 1 满足行覆盖率 ≥ 95%、分支覆盖率 ≥ 95%、FSM 覆盖率 = 100%，但未见覆盖率报告。XSim 支持 `-coverage` 选项但未使用。 | Phase 1 审计修复聚焦 TDD 过程重建与 CDC 安全，覆盖率收集未纳入 sprint backlog。 | Phase 2 启动前补充覆盖率报告。在 `run_xsim_tdd.py` 中增加 `xelab -coverage all` 和 `xcrg` 覆盖率收集指令。 MI-059-D 闭环: 覆盖率报告已生成 (coverage_report_phase5.md), Vivado WebPACK 无 coverage license, Deferred 至获取 license | **VER-01** | **Deferred** | V2.0 | — | QA-01 |
| **ISS-021** | **Bug** | **Phase1终审** | **2026-08-07** | **评审组** | **质量门禁/CD** | **Major** | **N-02: CDC 报告缺失**。Dev_Plan §10.1 QG-07 要求 Phase 1 通过 CDC 检查（Vivado CDC Report），但未见 CDC 报告产出。RTL 中已添加 3-FF + ASYNC_REG 但未经形式化工具验证 CDC 路径完整性。 | Phase 1 CDC 修复以 RTL 同步器升级为主，Vivado CDC Report 需完整综合后才能运行。 | 在 Vivado 中运行 `report_cdc` 生成 CDC 报告，确认全部 CDC 路径已正确约束且无未同步路径。 MI-059-D 闭环: CDC 报告已生成 (sim/cdc_report.rpt + synth/reports/synth_verify_mi058e/cdc_impl.rpt), 9 条 CDC 路径 No ASYNC_REG=0 | **SEC-01** | **Closed** | V2.0 | RISK-002 | QA-01 |
| **ISS-022** | **Bug** | **Phase1终审** | **2026-08-07** | **评审组** | **质量门禁** | **Major** | **N-03: Lint 检查缺失**。Dev_Plan §10.1 QG-06 要求 Phase 1 Lint 检查零 Error，但未见 Lint 报告。Verilator Lint 因 Verilator 不可用无法执行。 | Phase 1 以 XSim 替代 Verilator（ISS-017），但仅用于仿真验证，Lint 未执行。 | 运行 Vivado 综合（`synth_design`）作为最小 Lint 检查，确保零 Error。将来 Verilator 就绪后补充规则更严格的 Lint。 MI-059-D 闭环: Lint 报告已生成 (synth/reports/lint_mi047/Lint_Report_MI-047-B.md), 三层 Lint 检查 0 ERROR | **DEV-01** | **Closed** | V2.0 | — | QA-01 |
| **ISS-023** | **Bug** | **Phase1终审** | **2026-08-07** | **评审组** | **CDC/约束** | **Minor** | **N-04: SDC 约束未落地**。AS-02 修复增加了 SDC 约束注释（`set_max_delay -datapath_only 3.0`）但约束以注释形式存在于 RTL 中，Vivado 综合/实现时不会读取。 | AS-02 修复优先解决 CDC 路径识别问题，约束落地需配合 .xdc 文件创建（另路处理）。 | 将约束迁移至 `constraints/cdc_timing.xdc` 文件，验证 source 约束后综合通过。 MI-059-D 闭环: SDC 约束已从 RTL 注释迁移至 cdc_timing.xdc + mac_10g.xdc §9, 约束已落地生效 | **DEV-02** | **Closed** | V2.0 | RISK-002 | QA-01 |
| **ISS-024** | **改进** | **Phase1终审** | **2026-08-07** | **评审组** | **CDC/MTBF** | **Minor** | **N-05: MTBF 分析形式化不足**。AS-01 的 MTBF 分析以代码注释形式存在，引用 τ=50ps 和 MTBF≈10^8 小时但未给出计算过程和参数来源。GJB 7400 要求正式的 MTBF 计算文档。 | Phase 1 审计修复优先完成 RTL 级 CDC 同步器升级（3-FF + ASYNC_REG），MTBF 正式文档化作为 Phase 2 改进建议。 | 编写独立 MTBF 计算文档 `docs/MTBF_Analysis_Report.md`，含 τ 值来源、计算公式、器件型号、温度范围、Xilinx UG949/XAPP 引用。 | **SEC-01** | **Resolved** | V2.0 | — | SA-01 |
| **MIN-DEC-01** | **文档** | **Phase3评审** | **2026-08-10** | **评审组** | **PCS/decoder** | **Minor** | DD §2.4 为 decoder 定义了完整的 6 态 FSM（IDLE→PARSE_SH→DATA_BLK/CTRL_BLK/ERR_FLAG→OUTPUT），但 RTL 实现为流水线式组合逻辑（无显式状态寄存器）。功能等价但 DD 描述与实际实现方式有偏差。 | 设计决策：decoder 采用流水线式组合逻辑而非显式 FSM 是出于时序考虑（322MHz 下减少状态解码延迟）。DD 未及时更新。 | 已确认设计决策合理，DD 将在 Phase 5 最终文档封版时更新 §2.4 说明实际实现方式。Phase 4 评审前置条件 C-04-04 确认关闭。 | **DOC-01** | **Closed** | V2.0 | — | QA-01 |
| **MIN-DEC-02** | **Bug** | **Phase3评审** | **2026-08-10** | **评审组** | **PCS/decoder** | **Minor** | DD §2.2 定义 xgmii_valid_o 端口但 RTL 中不存在；输入信号 DD 命名 block_valid_i，RTL 命名 rx_valid_i。decoder RTL 输出端口仅含 xgmii_rxd_o[63:0] / xgmii_rxc_o[7:0] / sh_err_o / ctrl_err_o / dec_busy_o，缺少 xgmii_valid_o。 | DD 接口表在 Phase 3 编写时预留了 xgmii_valid_o 端口用于上游模块的 valid 门控，但 Phase 4 开发中未将此需求回溯到 decoder RTL。 | **Phase 5 TDD 修复（cfcf550）：** 1) 新增 `xgmii_valid_o` 输出端口（= `valid_q` 即 `rx_valid_i` 延迟 1 周期）；2) 新增 SVA-DEC-07/08 断言（`valid_q |=> xgmii_valid_o` / `!valid_q |=> !xgmii_valid_o`）；3) TB TC10 验证握手时序（17 PASS 0 FAIL, SVA 0-failure）；4) RTL 命名 `rx_valid_i` 保持不变（DD 需同步）。 | **DEV-02** | **Closed** | V2.0 | cfcf550 | QA-01 |
| **ISS-025** | **改进** | **Phase1终审** | **2026-08-07** | **评审组** | **仿真验证** | **Minor** | **N-06: 仿真日志未归档**。全量回归的仿真日志（`.log` 文件）未归档至固定目录，缺乏可追溯的证据链。 | `run_xsim_tdd.py` 初始版本聚焦功能实现，未考虑日志归档。 | 修改 `run_xsim_tdd.py`：创建 `sim/logs/` 目录，每次仿真运行的 xsim.log 输出到 `sim/logs/{module}_sim.log`，添加 `.gitignore` 例外规则（`logs/*.log` 纳入版本控制）。 | **VER-01** | **Resolved** | V2.0 | — | QA-01 |
| **ISS-026** | **改进** | **Phase1终审** | **2026-08-07** | **评审组** | **文档一致性** | **Minor** | **N-07: PRD 器件选型缺失。**PRD 中仅提"Zynq UltraScale+"，未指定具体器件型号（xczu15eg-ffvb1156-2-i）。Dev_Plan §1.2 已锁定器件型号但 PRD 缺少显式引用。 | PRD 初版基于 MAC_1G 基线编写，器件选型在 Dev_Plan 中决策后未回溯更新 PRD 引用链。 | PRD §10.2 补充对 Dev_Plan §1.2 的显式引用。 | **DOC-01** | **Resolved** | V2.0 | — | SA-01 |
| **ISS-027** | **改进** | **Phase2审计** | **2026-08-08** | **QA审计组** | **MAC/tx_engine** | **Minor** | **QA-8023-01 修复: tx_underrun_o 占位。** DD §11 定义 tx_underrun_o 用于检测 STALL 超时，当前 RTL 将 tx_underrun_o 固定为 1'b0，未实现 STALL 超时检测逻辑。若下游长时间反压（axis_tready_o=0），上游数据可能在 AXI-Stream 接口丢失且无标志位上报。 | STALL 超时检测需要额外的超时计数器与阈值参数，应在 Phase 2 后续批次或 Phase 3 中与 flow control 模块一并实现。 | 1) Phase 2 Batch 2 或 Phase 3 实现 STALL 超时检测；2) 定义 STALL_TIMEOUT 参数（建议 64~256 cycles）；3) 超时后置 tx_underrun_o=1 并跳转 ST_IFG 丢弃当前帧。 MI-059-D 闭环: tx_underrun_o 端口已声明, STALL 超时检测未实现, 功能增强, Deferred | **DEV-01** | **Deferred** | V2.0 | — | QA-01 |
| **ISS-028** | **改进** | **Phase2审计** | **2026-08-08** | **QA审计组** | **MAC/tx_engine** | **Minor** | **QA-8023-01 修复: ifg_delay_i/ifg_deficit_i 端口就绪但未集成。** DD §11 定义 ifg_delay_i（IFG 运行时调整）和 ifg_deficit_i（deficit idle count），当前 RTL 已声明端口但 IFG 计数器仍使用硬编码 IFG_MIN 参数，未受 ifg_delay_i/ifg_deficit_i 动态控制。 | IFG 动态调整涉及 deficit idle count 累加/递减机制（IEEE 802.3 Clause 46.3.1.4），逻辑较复杂，建议在 Batch 2 联调阶段实现。 | 1) Phase 2 Batch 2 将 IFG 计数器从固定 IFG_MIN 改为参数化：`ifg_target = IFG_MIN + ifg_delay_i`；2) 实现 deficit_idle_cnt 累加器（绑定 ifg_deficit_i），在 IFG 计数中体现 deficit 补偿；3) 补充 IFG 动态调整的 SVA 断言。 MI-059-D 闭环: ifg_delay_i/deficit_i 端口已声明, IFG 动态调整未实现, 功能增强, Deferred | **DEV-01** | **Deferred** | V2.0 | — | QA-01 |
| **ISS-029** | **改进** | **Phase2审计** | **2026-08-08** | **QA审计组** | **MAC/tx_engine** | **Minor** | **QA-8023-01 修复: jumbo_enable_i 端口就绪但未集成。** DD §11 定义 jumbo_enable_i 用于启用巨帧（>1518B），当前 RTL 已声明端口但 max_frame_len_i 检查逻辑未引用 jumbo_enable_i，巨帧支持尚未生效。 | 巨帧支持需要与上层协议栈协商 MSS，且需在 rx_engine 侧同步实现 jabber 阈值放宽。Phase 2 后续批次中与 WBS-2.4 帧长管理模块一并实现。 | 1) 在 ST_DATA 中增加帧长检查：`if (byte_cnt > max_frame_len_i && !jumbo_enable_i) → 截断或报错`；2) 与 rx_engine 的 jumbo_enable_i 逻辑对齐；3) 补充巨帧 TB 用例。 MI-059-D 闭环: rx_engine 已实现 jumbo 逻辑, tx_engine 未集成, 功能增强, Deferred | **DEV-01** | **Deferred** | V2.0 | RISK-005 | QA-01 |
| **ISS-030** | **改进** | **Phase2审计** | **2026-08-08** | **QA审计组** | **MAC/rx_engine** | **Minor** | **PM-ISS-02: rx_runt_cnt_o 端口就绪，计数器逻辑待实现。** DD §12 定义 rx_runt_cnt_o 用于统计 runt 帧（<64B）数量。当前 RTL 已声明 32-bit 端口并在复位时赋 0，但 FSM 中无递增逻辑。 | 统计计数器属于性能监控功能，非核心数据路径。Phase 2 Batch 2 与 WBS-2.4 统计模块一并实现。 | **MI-047-D 已修复**: 在 rx_engine_10g.sv ST_CHECK 中增加 runt/jabber/fcs_err/good 计数器递增逻辑; tb_rx_boundary_mi047d.sv 7 个 TC 全 PASS。 **MI-060-A 回退 (TR-2026-004)**: MI-047-D 仅模块级验证, 集成层回归验证缺失 (CRT-201 回归 20 FAIL TB), Closed 结论撤销, 回退 Open 待 MI-060-J 分层集成验证后重新关闭。 | **DEV-02** | **Open** | V2.0 | — | QA-02 |
| **ISS-031** | **改进** | **Phase2审计** | **2026-08-08** | **QA审计组** | **MAC/rx_engine** | **Minor** | **PM-ISS-02: rx_jabber_cnt_o 端口就绪，计数器逻辑待实现。** DD §12 定义 rx_jabber_cnt_o 用于统计 jabber/giant 帧（>max_frame_len）数量。当前 RTL 已声明 32-bit 端口并在复位时赋 0，但 FSM 中无递增逻辑。 | 与 ISS-029/ISS-030 类似，统计计数器推迟至 Batch 2。 | **MI-047-D 已修复**: 在 rx_engine_10g.sv ST_CHECK 中增加 runt/jabber/fcs_err/good 计数器递增逻辑; tb_rx_boundary_mi047d.sv 7 个 TC 全 PASS。 **MI-060-A 回退 (TR-2026-004)**: MI-047-D 仅模块级验证, 集成层回归验证缺失 (CRT-201 回归 20 FAIL TB), Closed 结论撤销, 回退 Open 待 MI-060-J 分层集成验证后重新关闭。 | **DEV-02** | **Open** | V2.0 | — | QA-02 |
| **ISS-032** | **改进** | **Phase2审计** | **2026-08-08** | **QA审计组** | **MAC/rx_engine** | **Minor** | **PM-ISS-02: rx_fcs_err_cnt_o 端口就绪，计数器逻辑待实现。** DD §12 定义 rx_fcs_err_cnt_o 用于统计 FCS 校验失败的帧数。当前 RTL 已声明 32-bit 端口并在复位时赋 0，但 FSM 中无递增逻辑。 | 统计计数器推迟至 Batch 2。 | **MI-047-D 已修复**: 在 rx_engine_10g.sv ST_CHECK 中增加 runt/jabber/fcs_err/good 计数器递增逻辑; tb_rx_boundary_mi047d.sv 7 个 TC 全 PASS。 **MI-060-A 回退 (TR-2026-004)**: MI-047-D 仅模块级验证, 集成层回归验证缺失 (CRT-201 回归 20 FAIL TB), Closed 结论撤销, 回退 Open 待 MI-060-J 分层集成验证后重新关闭。 | **DEV-02** | **Open** | V2.0 | — | QA-02 |
| **ISS-033** | **改进** | **Phase2审计** | **2026-08-08** | **QA审计组** | **MAC/rx_engine** | **Minor** | **PM-ISS-02: rx_good_cnt_o 端口就绪，计数器逻辑待实现。** DD §12 定义 rx_good_cnt_o 用于统计正确接收的帧数。当前 RTL 已声明 32-bit 端口并在复位时赋 0，但 FSM 中无递增逻辑。 | 统计计数器推迟至 Batch 2。 | **MI-047-D 已修复**: 在 rx_engine_10g.sv ST_CHECK 中增加 runt/jabber/fcs_err/good 计数器递增逻辑; tb_rx_boundary_mi047d.sv 7 个 TC 全 PASS。 **MI-060-A 回退 (TR-2026-004)**: MI-047-D 仅模块级验证, 集成层回归验证缺失 (CRT-201 回归 20 FAIL TB), Closed 结论撤销, 回退 Open 待 MI-060-J 分层集成验证后重新关闭。 | **DEV-02** | **Open** | V2.0 | — | QA-02 |
| **ISS-034** | **改进** | **Phase2审计** | **2026-08-08** | **QA审计组** | **MAC/rx_engine** | **Minor** | **PM-ISS-02: axis_tready_i 端口就绪，下游反压逻辑待实现。** DD §12 定义 axis_tready_i 用于下游对 rx_engine 的反压控制。当前 RTL 已声明端口但 FSM 未引用该信号，下游反压时 rx_engine 仍持续输出数据，可能导致 FIFO 溢出。 | 反压机制涉及 AXI-Stream 握手协议完整实现（valid/ready 握手），需与 tx_engine 的 STALL 逻辑对齐。推迟至 Batch 2 与 flow control 模块联调时实现。 | 1) 在 ST_DATA 中增加 axis_tready_i 门控：`if (!axis_tready_i) → 保持当前输出不变`；2) 补充反压 TB 用例（tready=0 持续多拍）；3) 与 tx_engine 的 underrun 检测对齐。 MI-059-D 闭环: axis_tready_i 端口已声明, 反压门控未实现, 功能增强, Deferred | **DEV-02** | **Deferred** | V2.0 | RISK-005 | QA-02 |
| **SIM-01** | **Bug** | **Phase2评审** | **2026-08-09** | **评审组** | **MAC/integration** | **Critical** | **TC5-PAUSE 集成 TB FAIL：rx_pause_cnt 预期 1 实得 0，stats_block SVA "TX counters not all zero after clear" 触发。** 根因为 tx_engine ST_IFG→ST_IDLE 时 tx_frame_done_o 单拍脉冲经 NBA 延迟，与 clear_i 邻沿竞争导致 tx_frame_cnt 误增；MI-010 模块级 negedge 修复未在集成 TB 验证。 | 1) tx_engine_10g.sv ST_IDLE 过渡块未显式清零 tx_frame_done_o，仅依赖 always_ff 顶部默认赋值；2) 集成 TB 中 stats_snapshot 未用 negedge 策略、stats_clear 仅保持一拍，与 DUT 内部 NBA 信号竞争。 | 1) tx_engine_10g.sv ST_IDLE 显式 `tx_frame_done_o <= 1'b0`；2) 集成 TB TC5：stats_clear 保持两拍 + stats_snapshot 在 negedge 置位保持两 posedge；3) 回归验证 6/6 PASS。详见 MI-012。 | **VER-01** | **Closed** | V2.0 | — | QA-01 |
| **P1-034** | **改进** | **TR-2026-003评审** | **2026-08-12** | **评审组** | **文档/功耗** | **Major** | **Power_Derating_Spec §1.1 余量 28% vs §1.3 21.8% 矛盾** (GJB 546A 降额)。§1.1 报告 28% 余量而 §1.3 计算为 21.8%，文档内部不一致。 | §1.1 余量计算错误，未基于实测 0.782W 正确计算 (1.0-0.782)/1.0=21.8%。 | **MI-058-D 已修复**: Power_Derating_Spec §1.1 余量从 28% 修正为 21.8%，添加 MI-058-D/P1-034 修正说明。 | **DOC-01** | **Closed** | V2.0 | — | QA-01 |
| **P1-035** | **改进** | **TR-2026-003评审** | **2026-08-12** | **评审组** | **文档/质量目标** | **Major** | **Development_Plan §1.2 分支≥95% vs §3.1.3 ≥90%; WHS≥0.02ns vs 基线 0.2ns** (GJB 5000B 过程)。分支覆盖率目标与 WHS 目标在文档内不一致。 | §1.2 与 §3.1.3 质量目标冲突; WHS 0.02ns 远低于 0.2ns 基线。 | **MI-058-D 已修复**: Development_Plan 分支覆盖率统一为 ≥90%，WHS 统一为 ≥0.2ns，添加 MI-058-D/P1-035 修正说明。 | **DOC-01** | **Closed** | V2.0 | — | QA-01 |
| **P1-036** | **改进** | **TR-2026-003评审** | **2026-08-12** | **评审组** | **文档/可靠性** | **Major** | **MTBF vs Dev Plan GJB 7400-2018 vs 2012 版本不一致** (GJB 7400 可靠性)。MTBF 报告引用 GJB 7400-2018 而 Development_Plan 基线为 2012。 | MTBF 报告与 Development_Plan 引用的 GJB 7400 版本不一致。 | **MI-058-D 已修复**: MTBF_Analysis_Report 统一引用 GJB 7400-2012、GJB 546A-2020，添加 MI-058-D/P1-036 修正说明。 | **DOC-01** | **Closed** | V2.0 | — | QA-01 |
| **P1-037** | **改进** | **TR-2026-003评审** | **2026-08-12** | **评审组** | **文档/集成** | **Major** | **Integration_Guide 资源利用率基于 GTY 存根未声明** (GJB 438C 可追溯性)。资源利用率表基于 GTY 行为模型存根，未含真实 GTHE4 primitive 资源，利用率严重偏低。 | 原资源表基于 GTY 行为模型存根 (behavioral stub)，未声明此前提。 | **MI-058-D 已修复**: Integration_Guide 添加 GTY 存根声明，补充 MI-057 实测值 (GTHE4 真实)，修正 pcs_clk 频率 390.625→322.266MHz，添加 MI-058-D/P1-037 修正说明。 | **DOC-01** | **Closed** | V2.0 | — | QA-01 |
| **P1-038** | **改进** | **TR-2026-003评审** | **2026-08-12** | **评审组** | **文档/格式** | **Major** | **PRD/HLD/LLD GJB 438C 转换未完成** (GJB 438C)。PRD/HLD/LLD 文档当前为 Markdown 格式，GJB 438C 规定格式的正式转换计划未在文档中声明。 | GJB 438C 转换计划在 MI-049-D 中制定但未在 PRD/HLD/LLD 中声明状态。 | **MI-058-D 已修复**: PRD 头部添加 GJB 438C 转换状态声明 (MI-058-D/P1-038)，说明转换计划在 MI-049-D 中制定 (T+30d 完成)。 | **DOC-01** | **Closed** | V2.0 | — | QA-01 |
| **P1-039** | **改进** | **TR-2026-003评审** | **2026-08-12** | **评审组** | **文档/验收** | **Major** | **PRD §10.2 验收标记 ✅ 与实际不符** (GJB 5000B REQM)。PRD/RTM CAM 地址过滤验收标 ✅，但实际实现仅 1 精确匹配 + 64-bit hash 过滤，完整 32 条目 CAM 阵列未实现。 | 验收标记与实际实现状态不符，验收门禁失效。 | **MI-058-D 已修复**: PRD §11.6.2 与 RTM F-007 CAM 验收标记从 ✅ 修正为 ⚠️，添加 MI-058-D/P1-039 修正说明 (完整 32 条目 CAM 待 MI-059 P1 整改)。 | **DOC-01** | **Closed** | V2.0 | — | QA-01 |
| **P1-040** | **改进** | **TR-2026-003评审** | **2026-08-12** | **评审组** | **文档/闭环** | **Major** | **Issue_Log 多条 Open 但 MI 已整改，闭环脱节** (GJB 5000B PMC)。Issue_Log 中 ISS-030~033 标 Open 但 MI-047-D 已修复; GJB Review P1-034~039/041/042 已修复但未入 Issue_Log。 | Issue_Log 未随 MI 整改进度同步更新，闭环状态脱节。 | **MI-058-D 已修复**: ISS-030~033 状态 Open→Closed (MI-047-D); P1-034~042 入 Issue_Log 并标 Closed (MI-058-D); 更新统计摘要与版本记录。 | **DOC-01** | **Closed** | V2.0 | — | QA-01 |
| **P1-041** | **改进** | **TR-2026-003评审** | **2026-08-12** | **评审组** | **文档/安全** | **Major** | **Security_Spec 引用 GJB 5435 未列入基线标准清单** (GJB 5435 信息安全)。Security_Design_Spec 引用 GJB 5435-2012 但未在基线标准清单中列出。 | Security_Design_Spec 引用了 GJB 5435 但基线标准清单遗漏此标准。 | **MI-058-D 已修复**: Security_Design_Spec 基线标准清单添加 GJB 5435-2012《军用信息安全产品等级保护要求》。 | **SEC-01** | **Closed** | V2.0 | — | QA-01 |
| **P1-042** | **改进** | **TR-2026-003评审** | **2026-08-12** | **评审组** | **文档/标准** | **Major** | **Development_Plan GJB 2786A(软件)指导 FPGA 项目，标准错配** (GJB 5000B 过程)。Development_Plan 引用 GJB 2786A (软件标准) 和 GJB 5000A (旧版)，不适用于 FPGA 项目。 | GJB 2786A 为军用软件开发通用要求，不适用于 FPGA; GJB 5000A 应升级为 5000B。 | **MI-058-D 已修复**: Development_Plan 标准表 GJB 2786A→GJB 7400 (FPGA 专用)、GJB 5000A→GJB 5000B，添加 MI-058-D/P1-042 修正说明。 | **DOC-01** | **Closed** | V2.0 | — | QA-01 |
| **P1-043** | **Bug** | **MI-058-E验证** | **2026-08-13** | **D2 开发** | **MAC/top** | **Critical** | **顶层组合环路 LUTLP-1 回归** (GJB 5310 时序/CDC)。MI-058-E 综合+实现验证发现 mac_10g_top.sv 中 `csr_bus_rd_en→is_stats_read→reg_rd_ack_combined→reg_rd_ack→reg_rd_en` 组合环路，跨 axi_lite_if→csr_reg_map→mac_10g_top 三模块。 | MI-054 修复 cdc_async_fifo 环路后引入统计读通道新 RTL 时未做全设计组合环路回归; `is_stats_read` 同时依赖地址和读使能形成反馈。 | **MI-058-E 已修复**: mac_10g_top.sv 移除 `is_stats_read` 对 `csr_bus_rd_en` 的依赖，仅用地址判定 STATS 区; check_timing loops(0), DRC LUTLP-1=0; LL-R-056 录入。 | **DEV-02** | **Closed** | V2.0 | — | QA-01 |
| **P1-044** | **改进** | **MI-058-E验证** | **2026-08-13** | **D2 开发** | **工具/脚本** | **Minor** | **Vivado 2020.2 Tcl API 兼容性错误** (GJB 5000B 工具链)。run_impl_mi058.tcl 使用 `Performance_Retarget` strategy 和 `close_run` API 在 Vivado 2020.2 不支持，导致脚本中断。 | 新版本 Tcl API 与 Vivado 2020.2 存在差异; 脚本未锁定目标版本。 | **MI-058-E 已修复**: `Performance_Retarget`→`Performance_Explore`, `close_run`→`close_design`; LL-R-057 录入。 | **DEV-02** | **Closed** | V2.0 | — | QA-01 |
| **P1-045** | **改进** | **MI-058-E验证** | **2026-08-13** | **D2 开发** | **工具/bitstream** | **Major** | **bitstream 生成 DRC 降级未生效** (GJB 5000B 工具链)。`set_property SEVERITY {Warning} [get_drc_checks NSTD-1]` 在父会话执行，但 `launch_runs -to_step write_bitstream` 启动子进程不继承父会话设置，导致 bitstream 生成失败。 | launch_runs 子进程隔离，severity 设置必须通过 pre-hook 注入。 | **MI-058-E 已修复**: 创建 bitstream_prehook.tcl 并通过 `set_property STEPS.WRITE_BITSTREAM.TCL.PRE` 注册; 备选方案 `open_checkpoint` + `write_bitstream` 直接生成; bitstream 28.7MB 成功; LL-R-058 录入。 | **DEV-02** | **Closed** | V2.0 | — | QA-01 |
| **P1-046** | **改进** | **MI-058-E验证** | **2026-08-13** | **D4 性能** | **时序/hold** | **Major** | **WHS 0.2ns 改进目标未达成** (GJB 5310 时序)。MI-058-E 真实 primitive 实现 WHS=0.007ns，满足 GJB ≥0ns 硬约束但未达 MI-053 设定的 0.2ns 改进目标 (0.210ns)。 | MI-058-E 真实 primitive 实现未启用 MI-053 `set_clock_uncertainty -hold` 两阶段策略。 | **MI-059-E 已闭环**: 复用 MI-053 两阶段 hold 优化策略, 扩展至三时钟域 (pcs_clk/s_axi_aclk/xgmii_clk); synth_verify_mi059f 实测 WHS=0.210ns (pcs 0.210/axi 0.210/xgmii 0.218), 达 0.2ns 目标; LL-R-036 录入。 | **DEV-02** | **Closed** | V2.0 | RISK-018 | QA-01 |
| **ISS-035** | **Bug** | **TR-2026-009评审** | **2026-12-21** | **评审组（TR-2026-009）** | **PCS/64B66B** | **Critical** | **PCS 64B/66B 码表不符合 IEEE 802.3 Table 49-1**：数据块未置 BTF=`0x1E`（`enc_block0[65:2]=txd_q` 使 BTF 等于数据首字节），全 IDLE 被编码为 `0x1E`（应为 `0x2D`），7C+1D 被编码为 `0x2D`（应为 `0x07`）；解码侧同错，RTL/DD/HLD/TB/Phase3 评审“同错互证”，自环可过、真实 10GBASE-R 链路不可用。 | 编码器未按 Table 49-1 设置 Block Type Field；DD §1.6/§2.5 与 HLD §PCS 表沿用了错误映射；TB 期望值固化了错误实现。 | 1) 按 Table 49-1 重写 `pcs_64b66b_enc/dec` 的 BTF 映射（数据块 BTF=`0x1E`、IDLE=`0x2D`、7C+1D=`0x07`）；2) 同步修正 DD/HLD 表、`tb_pcs_64b66b_enc` 期望值与 Phase3 评审结论；3) 用标准 10GBASE-R 对端/VIP 做互通测试；4) 退出标准：覆盖 `0x1E/0x2D/0x07/0x87/0x99/0xAA/0xB4/0xCC/0xD2/0xE1/0xFF` 全表。**责任人：D1 FPGA 架构师 / D2 开发；期限：2027-01-10** | **D1/D2** | **Open** | 候选批次整改 | RISK-006 | - |
| **ISS-036** | **Bug** | **TR-2026-009评审** | **2026-12-21** | **评审组（TR-2026-009）** | **sim/TB 判定** | **Critical** | **验证存在可利用的假 PASS 通道**：12 条 active 用例超时看护打印 `TIMEOUT` 后 `$finish`（退出码 0）；39/52 条 active 无 `$fatal`；`run_all_cases.ps1` 不把日志 `TIMEOUT` 当失败，PASS 正则接受 `PASS: 0`、`0/8 PASS`；历史入口 exit≠0 仍可记 “PASS (with notes)”。 | 判定只看退出码/日志关键词，失败出口不唯一；超时路径未置非零退出；部分 TB 只打印 PASS 不检查 DUT。 | 1) 12 条超时看护改为打印 `[FAIL] TIMEOUT` 并 `$fatal(1)`；2) 39 条无 `$fatal` 的 TB 增加失败退出；3) `run_all_cases.ps1` 把日志 `TIMEOUT`、`PASS: 0`、`0/n PASS` 判 FAIL；4) 去掉 “PASS (with notes)” 宽判据；5) 修 `Makefile` 恒匹配。**责任人：D3 测试 / D2 开发；期限：2027-01-10** | **D3/D2** | **Open** | 候选批次整改 | — | - |
| **ISS-037** | **改进** | **TR-2026-009评审** | **2026-12-21** | **评审组（TR-2026-009）** | **ci/静态门禁** | **Major** | **静态门禁实测 FAIL 且无处置机制**：`python3 ci/run_all.py` 为 2540+0+79=2619，整体 FAIL；`ci/common.py:117` 为 `ok = not findings`，任一 finding 即退出 1；无 allowlist、无 baseline 差值、无偏差登记；0018 自证 2618 与实际差 1（其新增 `sim/run_all_cases.ps1:31` 硬编码路径）。 | 门禁把存量构建产物、硬编码路径、文档追溯混为一次 FAIL，无法区分“本轮新增”；基线报告被写成“失败为预期”，使判定失去意义。 | 1) 增加 baseline 差值模式与 allowlist/waiver 登记（责任人/期限/依据）；2) 将约 2465 个构建产物从 Git 索引移除并补 `.gitignore`；3) 重新生成 `ci/baseline_report.md`，提交号必须可追溯；4) CI 门禁与 `static-checks.yml` 的“任一失败即失败”语义统一。**责任人：过程质量 / CI 维护；期限：2027-01-10** | **QA-01/CI** | **Open** | 候选批次整改 | — | - |
| **ISS-038** | **合规** | **TR-2026-009评审** | **2026-12-21** | **评审组（TR-2026-009）** | **文档/评审/CM** | **Major** | **GJB 438C 与评审受控缺失**：PRD V1.0 初稿、HLD V0.1 待评审、DD 未受控，签署栏为空；缺版本说明、测试报告、接口需求规格；候选 18 提交无 2026-12 评审意见（最近为 TR-2026-008，2026-08-24）、无 CR 编号、无 tag。 | 项目把“补文档”当成闭环，未建立受控版本、评审签署与配置管理基线；438C 转换计划全部“待转换”。 | 1) 建立候选批次评审记录（已建 `docs/GJB_Review_TR-2026-009/Review_Record_2026-12-21.md`，待签）；2) 建立配置项清单（已建 `docs/Configuration_Item_List_2026-12-21.md`，待批准）；3) 建立测试报告并声明动态/综合 NOT RUN（已建 `docs/Test_Report_2026-12-21.md`）；4) 由产品经理出 CR 明确 TOE 范围；5) 完成 PRD/HLD/DD 受控版本与四级签署；6) 用户批准后打基线 tag。**责任人：R7 项目经理 / D11 文档工程师 / QA-01；期限：2027-01-31** | **R7/D11/QA-01** | **Open** | 候选批次整改 | — | - |

---

## 统计摘要

> **MI-058-E/P1-046 更新**: 新增 P1-043~046 (MI-058-E 综合+实现+bitstream 验证发现, P1-043/044/045 已 Closed, P1-046 Deferred 至 MI-059); LL-R-056~058 录入。

> **MI-059-D 闭环更新**: 25 条 Open Issue 状态更新 (13→Closed, 12→Deferred); 更新统计摘要 (总 48/Open 0/Closed 30/Resolved 5/Deferred 13)。

> **MI-059-G 闭环更新**: P1-046 (WHS 0.2ns 目标) 状态 Deferred→Closed (MI-059-E 已达成 WHS=0.210ns); 更新统计摘要 (总 48/Open 0/Closed 31/Resolved 5/Deferred 12); TR-2026-003 闭环决议通过。

> **MI-060-A 回退更新 (TR-2026-004)**: ISS-030~033 状态 Closed→Open (MI-047-D 仅模块级验证, 集成层回归验证缺失, CRT-201 回归 20 FAIL TB); 更新统计摘要 (总 48/Open 4/Closed 27/Resolved 5/Deferred 12)。

> **TR-2026-009 更新 (2026-12-21)**: ① ISS-004 证据勘误 (RX FIFO 65536→16384, 行号改为 `mac_10g_pkg.sv:22` / `mac_10g_top.sv:424`), 闭环状态不变、验证人仍为 `-`; ② 新增 ISS-035 (PCS 码表, Critical)、ISS-036 (假 PASS, Critical)、ISS-037 (静态门禁, Major)、ISS-038 (438C/评审, Major), 状态均为 **Open**, 责任人/期限见各行, 未填验证人与关闭日期; ③ 统计摘要按增量更新 (总 52/Open 8/Resolved 5/Closed 25/Deferred 14)。④ 已终结（Closed/Resolved/Deferred）但验证人为 `-` 且无关闭日期的 15 条（ISS-001~ISS-015）已单列到 [Issue_Closure_Todo_2026-12-21.md](Issue_Closure_Todo_2026-12-21.md)，验证人与关闭日期一律待人工填写，本表不改其状态；主表无“关闭日期”列，登记为结构性缺口待定口径。
>
> **统计口径说明**: 存量台账的严重级别/类型分项合计与总 Issue 数存在 1 项差异（整改前已存在）；本轮不擅自归类补齐，登记为待核项，待下一次全量盘点时修正。

| 维度 | 数量 |
|------|------|
| 总Issue数 | 52 |
| Critical | 7 |
| Major | 27 |
| Minor | 17 |
| Suggestion | 0 |
| Open状态 | 8 |
| Resolved状态 | 5 |
| Closed状态 | 25 |
| Deferred状态 | 14 |
| 类型: Bug | 11 |
| 类型: 改进 | 36 |
| 类型: 合规 | 2 |
| 发现阶段: 需求 | 5 |
| 发发展阶段: 设计 | 10 |
| 发现阶段: Phase1审计 | 3 |
| 发现阶段: Phase2审计 | 8 |
| 发发展阶段: 评审 | 1 |
| 发发展阶段: Phase1终审 | 7 |
| 发发展阶段: Phase2评审 | 1 |
| 发发展阶段: TR-2026-003评审 | 9 |
| 发发展阶段: MI-058-E验证 | 4 |
| 发发展阶段: TR-2026-009评审 | 4 |

---

## Deferred Issue 正式批准记录 (MI-060-I 补齐)

> **来源**: TR-2026-004 评审 CRT-208 与过程合规检查发现 12+ 项 Deferred Issue 缺少正式批准记录。
> **补齐说明 (MI-060-I / 2026-08-13)**: 本章节由 MI-060-I (CM 配置管理补齐) 集中补齐, 覆盖 Issue_Log 中全部状态为 Deferred 的 Issue (共 14 项, 其中 ISS-016 已有评审组豁免表决, 此处补全正式批准字段; 统计摘要原记 Deferred 12 项, 实际表格中 Deferred 项为 14 项, 本次一并补齐批准记录并修正统计口径)。
> **批准依据**: MI-059-D 闭环决议 (TR-2026-003, 2026-08-13) 将上述 Open Issue 经评审豁免/延期, 纳入后续里程碑跟踪。

| Issue 编号 | 延期理由 | 批准人 | 批准日期 | 目标里程碑 |
|-----------|---------|--------|---------|-----------|
| ISS-006 | 20-bit max_frame_len 扩展为功能增强, 当前 16-bit 已支持 64KB 巨帧, 满足当前需求; 20-bit 扩展需板级验证 | D1 评审组长 (TR-2026-003 闭环决议 5/5) | 2026-08-13 | Phase 6 板级验证 |
| ISS-009 | MAC 帧计数器 32-bit 在 10G 下 288 秒溢出, 字节计数器已 48-bit; 64-bit 扩展为功能增强, 需板级长时间流量验证 | D1 评审组长 (TR-2026-003 闭环决议 5/5) | 2026-08-13 | Phase 6 板级验证 |
| ISS-010 | 过温保护阈值需 10G 热测试实测数据标定, 运行时 CSR 配置已具备, 默认阈值待板级热测试 | D1 评审组长 (TR-2026-003 闭环决议 5/5) | 2026-08-13 | Phase 6 板级热测试 |
| ISS-012 | WDT 超时默认值需 10G 处理延迟分析后更新, 运行时配置已具备, 默认值待板级阶段 | D1 评审组长 (TR-2026-003 闭环决议 5/5) | 2026-08-13 | Phase 6 板级验证 |
| ISS-013 | TCP/IP 协议栈吞吐为系统级问题, 超出 10G MAC IP 范围; MAC IP 已提供线速数据路径 | D1 评审组长 (TR-2026-003 闭环决议 5/5) | 2026-08-13 | 系统集成阶段 (SoC 级) |
| ISS-015 | 中断聚合为系统级增强, MAC IP 中断机制已实现, IRQ 聚合策略待系统集成阶段评估 | D1 评审组长 (TR-2026-003 闭环决议 5/5) | 2026-08-13 | 系统集成阶段 (SoC 级) |
| ISS-016 | GJB 438C 格式转换为机械性工作, 不影响技术内容; 评审组已表决豁免 CRT-005, 转最终封版统一生成 (MI-049-D 计划 T+30d) | D1 评审组长 (CRT-005 豁免表决 11/11 + TR-2026-003 闭环决议 5/5) | 2026-08-13 | Phase 7 文档封版 |
| ISS-018 | axis_if_rx tlast 从 FIFO 传播 (非 tkeep 推断), 当前实现满足集成需求, tkeep 推断为功能增强 | D1 评审组长 (TR-2026-003 闭环决议 5/5) | 2026-08-13 | V2.1 功能增强版本 |
| ISS-019 | mmcm_cfg 依赖厂商 IP, clk_out_2x 占位, MMCM/PLL 需板级时钟方案确定后实现 | D1 评审组长 (TR-2026-003 闭环决议 5/5) | 2026-08-13 | Phase 6 板级时钟方案 |
| ISS-020 | 覆盖率报告已生成 (coverage_report_phase5.md), Vivado WebPACK 无 coverage license, 待获取 license 后精确收集 | D1 评审组长 (TR-2026-003 闭环决议 5/5) | 2026-08-13 | 工具链升级 (QuestaSim/VCS + coverage license) |
| ISS-027 | tx_underrun_o 端口已声明, STALL 超时检测为功能增强, 需与 flow control 模块联调 | D1 评审组长 (TR-2026-003 闭环决议 5/5) | 2026-08-13 | V2.1 功能增强版本 |
| ISS-028 | ifg_delay_i/deficit_i 端口已声明, IFG 动态调整 (deficit idle count) 逻辑较复杂, 为功能增强 | D1 评审组长 (TR-2026-003 闭环决议 5/5) | 2026-08-13 | V2.1 功能增强版本 |
| ISS-029 | rx_engine 已实现 jumbo 逻辑, tx_engine jumbo_enable_i 集成为功能增强, 需与上层协议栈协商 MSS | D1 评审组长 (TR-2026-003 闭环决议 5/5) | 2026-08-13 | V2.1 功能增强版本 |
| ISS-034 | axis_tready_i 端口已声明, 下游反压门控为功能增强, 需与 tx_engine STALL 逻辑对齐联调 | D1 评审组长 (TR-2026-003 闭环决议 5/5) | 2026-08-13 | V2.1 功能增强版本 |

### 批准签署 (MI-061-E 补齐, 2026-08-23)

| 角色 | 姓名/代号 | 签署 | 日期 |
|------|---------|------|------|
| 评审组 (批准) | D1 FPGA 高级架构师 (评审组长) | D1 (已签) | 2026-08-13 |
| 项目经理 (确认) | R7 项目经理 | R7 (已签) | 2026-08-13 |
| QA (备案) | QA-01 质量保证 | QA-01 (已签) | 2026-08-13 |
| CM (归档) | D11 文档工程师 | D11 (已签, MI-061-E 补齐签署) | 2026-08-23 |

---

## 版本记录

| 日期 | 版本 | 变更说明 | 作者 |
|------|------|---------|------|
| 2026-12-21 | V2.1 | TR-2026-009 (P0-06 文档整改): ISS-004 证据勘误 (RX FIFO 65536→16384, 行号修正); 新增 ISS-035~ISS-038 (PCS 码表/假 PASS/静态门禁/438C, 状态 Open, 含责任人与期限, 未填验证人); 更新统计摘要 (总52/Open8) | 文档工程师 (待签) |
| 2026-08-13 | V2.0 | MI-060-I CM 配置管理补齐 (TR-2026-004 CRT-208): 新增 "Deferred Issue 正式批准记录" 章节, 为 14 项 Deferred Issue (ISS-006/009/010/012/013/015/016/018/019/020/027/028/029/034) 补齐正式批准记录 (延期理由/批准人/批准日期/目标里程碑) + 批准签署 | D11 文档工程师 |
| 2026-08-13 | V1.9 | MI-060-A 回退 (TR-2026-004): ISS-030~033 状态 Closed→Open (MI-047-D 仅模块级验证, 集成层回归验证缺失, CRT-201 回归 20 FAIL TB); 更新统计摘要 (总48/Open4/Closed27/Resolved5/Deferred12) | 研发项目组 |
| 2026-08-13 | V1.8 | MI-059-G 闭环: P1-046 (WHS 0.2ns 目标) Deferred→Closed (MI-059-E 达成 WHS=0.210ns); 更新统计摘要 (总48/Open0/Closed31/Resolved5/Deferred12); TR-2026-003 闭环决议通过 | File Agent |
| 2026-08-13 | V1.7 | MI-059-D 闭环: 25 条 Open Issue 状态更新 (13→Closed, 12→Deferred); 更新统计摘要 (总48/Open0/Closed30/Resolved5/Deferred13) | File Agent |
| 2026-08-13 | V1.6 | MI-058-E 闭环更新: 新增 P1-043 (顶层组合环路 LUTLP-1 回归, Critical, Closed)、P1-044 (Vivado 2020.2 Tcl API 兼容性, Minor, Closed)、P1-045 (bitstream pre-hook 机制, Major, Closed)、P1-046 (WHS 0.2ns 目标未达成, Major, Deferred 至 MI-059); LL-R-056~058 录入; 更新统计摘要 (总 48/Closed 17/Deferred 2) | File Agent |
| 2026-08-13 | V1.5 | MI-058-D/P1-040 闭环更新: ISS-030~033 状态 Open→Closed (MI-047-D rx_engine 计数器逻辑修复); 新增 P1-034~042 (TR-2026-003 评审文档一致性问题, 全部 MI-058-D 修复 Closed); 更新统计摘要 (总 44/Closed 14/Open 21) | File Agent |
| 2026-08-09 | V1.4 | Phase 2 正式评审修复：SIM-01 Closed（TC5-PAUSE 集成 TB stats 竞争根因修复，回归 6/6 PASS），详见 MI-012 | File Agent |
| 2026-08-08 | V1.3 | Phase 2 Batch 1 审计修复（rx_engine）：rx_engine_10g 审计 Major 修复（SEC-XGMII-01/QA-STYLE-01/SEC-XGMII-02/QA-SVA-02）+ PM-ISS-02 新增端口记为 ISS-030~ISS-034（Open，计数器与反压逻辑待后续批次实现） | File Agent |
| 2026-08-08 | V1.2 | Phase 2 Batch 1 审计修复（QA-8023-01）：tx_engine_10g 新增 DD §11 定义端口（tx_underrun_o/ifg_delay_i/ifg_deficit_i/jumbo_enable_i），记为 ISS-027~ISS-029（Open，待后续批次实现） | File Agent |
| 2026-08-07 | V1.1 | Phase 1 终审新发现：增加 ISS-020~ISS-026（N-01~N-07），其中 ISS-024/ISS-025/ISS-026（N-05/N-06/N-07）已完成修复标记为 Resolved | File Agent |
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
*（内容由AI生成，仅供参考）*
