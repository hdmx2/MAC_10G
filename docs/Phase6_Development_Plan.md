# MAC_10G Phase 6 开发计划 — 硬件验证 + 时序收敛 + 最终验收

> 版本：V1.0 | 编制日期：2026-08-12 | 编制人：File Agent | 状态：待评审
>
> 依据文档：Phase5_Development_Plan.md V1.0, Issue_Log.md V1.4, coverage_report_phase5.md V1.0, Integration_Guide_10G_MAC_IP.md V1.0, User_Manual_10G_MAC_IP.md V1.0, Development_Plan.md V1.1

---

## 1. Phase 6 范围与边界

### 1.1 范围界定

Phase 6 作为 MAC_10G 项目的最终验收阶段，将 RTL 设计从仿真验证推向硬件实现与功能确认。Phase 5 已完成全部 RTL 模块开发（39 模块、56/56 TC PASS）、Vivado 综合（WNS=+1.233ns 时序 MET）、CDC 验证（5 路径全 SAFE）、覆盖率评估（估测 ~85%）及用户/集成手册。Phase 6 在此基础上执行以下五个组成部分：

| 组成部分 | 来源 | 说明 |
|----------|------|------|
| **Part A: 硬件上板验证** | RISK-4-01, 集成手册 §7 | GTY SerDes 实际板级验证、IBERT 眼图扫描、bitstream 下载与功能测试 |
| **Part B: 时序收敛与约束完善** | coverage_report §2.3, RISK-4-02 | IO 时序约束实标、引脚约束绑定、实现后 STA 签核 |
| **Part C: 功能验证（板级）** | 集成手册 §7.2 | 内部环回、外部对端互通、吞吐性能测试、异常注入测试 |
| **Part D: 覆盖率补全** | coverage_report §4, QG-01~03 | QuestaSim/VCS 迁移、全链路覆盖率收集、目标 95%+ |
| **Part E: 最终文档与验收** | Issue_Log, ISS-016 (GJB 438C) | 验证报告、验收报告、API 参考、遗留 Issue 关闭、GJB 438C 格式化、验收评审 |

### 1.2 Phase 5 完成状态基线

| 指标 | Phase 5 最终值 | Phase 6 目标 |
|------|---------------|-------------|
| RTL 模块 | 39 模块全部完成 | —（不再新增） |
| 模块级仿真通过率 | 56/56 (100%) | — |
| 综合 WNS/WHS | +1.233ns / +0.104ns | ≥0ns（实现后） |
| CDC 路径 | 5 条全 SAFE | 保持 0 Unsafe |
| 覆盖率（行/分支/FSM） | ~85% / ~82% / ~90% | ≥95% / ≥95% / 100% |
| 文档 | 用户手册 V1.0 + 集成手册 V1.0 | 验证报告 + 验收报告 + API 参考 + GJB 438C |
| Issue Open | 25 | → ≤5（关闭 20+） |

### 1.3 输入

| 输入项 | 路径 | 用途 |
|--------|------|------|
| Phase 5 开发计划 | `docs/Phase5_Development_Plan.md` | 架构/批次划分延续、WBS 编号体系 |
| 覆盖率报告 | `docs/coverage_report_phase5.md` | 覆盖缺口清单（GAP-01~05）、覆盖率基线 |
| 集成手册 | `docs/Integration_Guide_10G_MAC_IP.md` | 硬件集成步骤、引脚分配、上板调试流程 |
| 用户手册 | `docs/User_Manual_10G_MAC_IP.md` | IP 架构、寄存器映射、配置流程 |
| Issue Log | `docs/Issue_Log.md` | 25 Open Issues 需逐条关闭 |
| 经验教训库 | `docs/Lessons_Learned.md` | LL-030~031 缓解依据 |
| 微改进日志 | `docs/Micro_Improvement_Log.md` | MI-036~038 流程参考 |
| 综合报告 | `synth/reports/timing_summary.rpt` | 时序基线（WNS=+1.233ns） |
| 约束文件 | `constraints/mac_10g.xdc`, `cdc_timing.xdc` | 时序约束基线 |

### 1.4 输出

| 输出项 | 路径 | WBS |
|--------|------|-----|
| 硬件验证报告 | `docs/Hardware_Validation_Report.md` | 6-A.1 |
| GTY IBERT 报告 | `docs/IBERT_Report.md` | 6-A.2 |
| 引脚约束文件（实标） | `constraints/mac_10g.xdc`（更新） | 6-B.1 |
| 实现后 STA 签核报告 | `synth/reports/timing_summary_post_route.rpt` | 6-B.2 |
| 板级功能测试报告 | `docs/Board_Functional_Test_Report.md` | 6-C.1 |
| 吞吐性能测试报告 | `docs/Throughput_Performance_Report.md` | 6-C.2 |
| 覆盖率报告（精确） | `docs/coverage_report_phase6.md` | 6-D.1 |
| 全链路覆盖率 UCDB | `sim/coverage/merged.ucdb` | 6-D.1 |
| 验证报告 | `docs/Verification_Report.md` | 6-E.1 |
| 验收报告 | `docs/Acceptance_Report.md` | 6-E.2 |
| API 参考手册 | `docs/API_Reference.md` | 6-E.3 |
| 遗留 Issue 关闭记录 | `docs/Issue_Log.md`（更新） | 6-E.4 |
| GJB 438C 格式化文档 | `docs/GJB438C/` | 6-E.5 |
| Phase 6 审查报告 | `docs/Phase6_Review_Report.md` | 阶段末 |

---

## 2. WBS 完整分解

### 2.1 WBS 结构与编号体系

```
Phase 6: 硬件验证 + 时序收敛 + 最终验收 (计划 6 周, 30 工作日)
├── Part A: 硬件上板验证 (Week 1-2)
│   ├── 6-A.1  WBS-6.1 Bitstream 生成 + 板级下载验证
│   ├── 6-A.2  WBS-6.2 GTY IBERT 眼图扫描 + SerDes 调优
│   └── 6-A.3  WBS-6.3 硬件调试流程与检查清单
├── Part B: 时序收敛与约束完善 (Week 2-3)
│   ├── 6-B.1  WBS-6.4 引脚约束实标与 IO 时序标定
│   ├── 6-B.2  WBS-6.5 实现后 STA 签核与优化
│   └── 6-B.3  WBS-6.6 DRC 组合逻辑环路修复
├── Part C: 板级功能验证 (Week 3-4)
│   ├── 6-C.1  WBS-6.7 内部环回功能验证
│   ├── 6-C.2  WBS-6.8 对端互通验证
│   └── 6-C.3  WBS-6.9 吞吐性能压力测试
├── Part D: 覆盖率补全 (Week 4-5)
│   ├── 6-D.1  WBS-6.10 QuestaSim/VCS 迁移 + 精确覆盖率收集
│   ├── 6-D.2  WBS-6.11 全链路仿真回归
│   └── 6-D.3  WBS-6.12 覆盖缺口定向补充
├── Part E: 最终文档与验收 (Week 5-6)
│   ├── 6-E.1  WBS-6.13 验证报告
│   ├── 6-E.2  WBS-6.14 验收报告
│   ├── 6-E.3  WBS-6.15 API 参考手册
│   ├── 6-E.4  WBS-6.16 遗留 Issue 关闭 + 风险收敛
│   └── 6-E.5  WBS-6.17 GJB 438C 格式转换 + 最终文档封版
```

### 2.2 总工量

| 项目 | 内容 |
|------|------|
| **总工期** | 6 周 / 30 工作日 |
| **WBS 条目** | 17 个 |
| **硬件依赖** | xczu15eg 开发板 ×1、SFP+ 模块 ×1 或光纤回环线缆、JTAG 下载器、322.265625 MHz 参考时钟源 |
| **工具依赖** | Vivado 2020.2（IBERT + ILA）、QuestaSim/VCS（覆盖率）、Python（性能测试脚本） |
| **预期 Commit** | 15+（约束更新/文档/修复） |
| **预期 TC** | 50+（板级测试 + 全链路仿真补充） |

---

## 3. Part A: 硬件上板验证详细 WBS

### 3.1 WBS-6.1 Bitstream 生成与板级下载 (6-A.1)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-A.1 |
| **任务名称** | Bitstream 生成 + 板级下载验证 |
| **任务描述** | 在 Vivado 2020.2 中完成 mac_10g_top 的完整实现流程（synth→opt→place→route→bitgen），生成 .bit 文件并下载到 xczu15eg 开发板。验证 JTAG 链、时钟锁定、基本寄存器访问 |
| **子任务** | (1) 更新 `constraints/mac_10g.xdc`：绑定实际引脚（GTY Quad 位置/IO 位置参考 PCB 原理图）；(2) 运行完整实现流程；(3) 审查实现后 DRC/时序报告（无 Error/无负 slack）；(4) 连接 JTAG，Program Device 下载 bitstream；(5) 通过 Vivado Tcl Console 读取 IP_VERSION (0x000) 确认 AXI4-Lite 通路 |
| **关键挑战** | GTY Quad 引脚绑定需与 PCB 原理图严格对应；Vivado 2020.2 对 xczu15eg 的 GTYE4 原生支持可能需 IP Catalog 配置 |
| **验收标准** | bitstream 生成成功（0 Error / 0 Critical Warning）；JTAG 下载成功；IP_VERSION 读回 = 0x0000_0A01 |
| **依赖** | 约束文件（mac_10g.xdc 已有基线）、开发板硬件就绪 |
| **估计工时** | 3 天 |
| **责任人** | HW-01 |

### 3.2 WBS-6.2 GTY IBERT 眼图扫描 (6-A.2)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-A.2 |
| **任务名称** | GTY IBERT 眼图扫描 + SerDes 调优 |
| **任务描述** | 使用 Vivado IBERT IP 对 GTY Quad 四条 lane 进行眼图扫描和误码率测试。验证 SerDes 链路在 10.3125 Gbps 下的信号完整性，调整 GTY TX Pre-emphasis/RX Equalization 参数 |
| **子任务** | (1) 创建 IBERT 工程（GTY Quad X0Y0, Line Rate 10.3125 Gbps, Refclk 322.265625 MHz）；(2) 配置 Near-End/Far-End PMA Loopback；(3) 运行眼图扫描（Horizontal/Vertical bathtub）；(4) 优化 TX_DIFFCTRL / TX_PRE_CURSOR / TX_POST_CURSOR 参数；(5) 输出 IBERT 报告 |
| **关键挑战** | 322.265625 MHz 参考时钟需外部提供（Si5341 或板载时钟芯片）；GTY 参数调优需要多次迭代扫描 |
| **验收标准** | 所有 lane 眼图水平张开度 ≥ 0.5 UI @ BER 10^-12；无 Bit Error（≥10^12 bits 0 误码） |
| **依赖** | 硬件开发板 + 参考时钟源 + WBS-6.1（bitstream 可下载） |
| **估计工时** | 3 天 |
| **责任人** | HW-01 |

### 3.3 WBS-6.3 硬件调试流程与检查清单 (6-A.3)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-A.3 |
| **任务名称** | 硬件调试流程与检查清单 |
| **任务描述** | 制定标准化的硬件上板调试步骤，含上电顺序检查、时钟频率验证、复位序列确认、ILA 探针插入点 |
| **子任务** | (1) 编写电源/时钟/复位检查清单（参考集成手册 §7.2）；(2) 在关键信号插入 ILA 核：AXI-Stream TX/RX valid/ready、block_lock、pcs_ready、link_up；(3) 编写自动化调试脚本（Tcl）；(4) 验证调试流程可复现 |
| **验收标准** | 调试清单覆盖全部关键信号；ILA 触发后波形正常；调试脚本可一键运行 |
| **依赖** | WBS-6.1 |
| **估计工时** | 2 天 |
| **责任人** | HW-01 / VER-01 |

---

## 4. Part B: 时序收敛与约束完善详细 WBS

### 4.1 WBS-6.4 引脚约束实标与 IO 时序标定 (6-B.1)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-B.1 |
| **任务名称** | 引脚约束实标 + IO 时序标定 |
| **任务描述** | 将集成手册中的占位 `<PIN>` 替换为实际 PCB 引脚编号，基于 IEEE 802.3 Clause 46 XGMII 时序参数更新 input_delay/output_delay |
| **子任务** | (1) 对照原理图映射 GTY Quad 引脚到实际 PACKAGE_PIN；(2) 根据 Clause 46 Table 46-5 计算 XGMII input/output delay (setup/hold)；(3) 更新 constraints/mac_10g.xdc 全部 set_input_delay/set_output_delay；(4) 添加 SFP+ 控制信号约束（tx_disable/mod_abs/rx_los） |
| **验收标准** | 约束文件 0 处 `<PIN>` 占位；所有 IOSTANDARD 正确；IO 时序分析通过 (report_timing -from [get_ports]) |
| **依赖** | PCB 原理图或引脚分配表（硬件团队提供） |
| **估计工时** | 2 天 |
| **责任人** | PE-01 |

### 4.2 WBS-6.5 实现后 STA 签核 (6-B.2)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-B.2 |
| **任务名称** | 实现后 STA 签核与优化 |
| **任务描述** | 在引脚约束实标后重新运行 place_design + route_design + report_timing_summary，确保无 Setup/Hold 违规。识别关键路径执行时序优化 |
| **子任务** | (1) 实现后 WNS/WHS/TPWS 全维度检查；(2) 对负 slack 路径执行 phys_opt_design / 手动 floorplan；(3) 对 pcs_clk 域关键路径（gearbox/elastic_buffer 跨域逻辑）评估是否需插入 pipeline；(4) report_clock_interaction 确认异步时钟组约束生效 |
| **验收标准** | WNS ≥ 0ns, WHS ≥ 0ns, TPWS ≥ 0ns；report_clock_interaction 仅显示异步组间 "No Path" 或 "Inter-Clock Paths" 已约束 |
| **依赖** | WBS-6.4（引脚约束） |
| **估计工时** | 3 天 |
| **责任人** | PE-01 |

### 4.3 WBS-6.6 DRC 组合逻辑环路修复 (6-B.3)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-B.3 |
| **任务名称** | DRC 组合逻辑环路修复 |
| **任务描述** | Phase 5 综合 DRC 报告发现 2 项 LUTLP-1 组合逻辑环路 Critical Warning。需在实现前定位并修复 |
| **子任务** | (1) 从 DRC 报告提取环路涉及模块与信号名；(2) 分析环路是否为 CDC 跨域路径误报或真实组合环路；(3) 真实环路：插入寄存器切断组合路径；(4) 误报：添加 DRC 豁免约束并文档记录；(5) 重新综合确认 DRC Clean |
| **验收标准** | report_drc 0 Critical Warning；环路修复后回归 TB PASS |
| **依赖** | 无 |
| **估计工时** | 1.5 天 |
| **责任人** | DEV-01 |

---

## 5. Part C: 板级功能验证详细 WBS

### 5.1 WBS-6.7 内部环回功能验证 (6-C.1)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-C.1 |
| **任务名称** | 内部环回功能验证 |
| **任务描述** | 配置 LOOPBACK_MODE CSR 进行 PMA Near-End / PCS Far-End 内部环回测试。通过 PS 端发送测试帧并验证接收帧一致性 |
| **子任务** | (1) 编写 PS 端环回测试脚本（C/Python，通过 AXI4-Lite 配置 MAC + 通过 AXI-Stream DMA 发送接收）；(2) PMA Near-End 环回测试（CSR 0xE04=1）；(3) PCS Far-End 环回测试（CSR 0xE04=2）；(4) 验证 64B/1518B/9000B 帧往返一致性；(5) 验证 CRC 正确、统计计数器递增 |
| **验收标准** | 3 种帧尺寸各 ≥1000 帧 0 丢帧/0 CRC 错误；STATS tx_frame_cnt == rx_good_cnt；环回延迟 < 10μs |
| **依赖** | WBS-6.1（bitstream）+ PS 端 DMA 驱动 |
| **估计工时** | 2 天 |
| **责任人** | VER-01 |

### 5.2 WBS-6.8 对端互通验证 (6-C.2)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-C.2 |
| **任务名称** | 对端互通验证 |
| **任务描述** | 通过 SFP+ 光模块或 DAC 直连与标准 10G 设备（如交换机/网卡/另一块开发板）进行对端互通。验证自协商（如有）、链路建立、双向帧收发 |
| **子任务** | (1) 连接到 10G SFP+ 交换机或对端 PC 网卡；(2) 确认 link_up=1 且 block_lock=1（PCS_STATUS）；(3) 发送 ARP/ICMP 帧验证 L2 连通性；(4) 双向 iperf3 UDP 测试（验证 line-rate 或最大吞吐）；(5) 长时间稳定性测试（≥1 小时连续收发，监控 hi_ber/丢帧） |
| **验收标准** | 链路建立成功（link_up=1）；ARP/ICMP 双向通；UDP 吞吐 ≥ 9.0 Gbps；1 小时稳定运行 0 链路断开 |
| **依赖** | SFP+ 模块/光缆 + 对端 10G 设备 + WBS-6.1 + WBS-6.2（SerDes 调优完成） |
| **估计工时** | 3 天 |
| **责任人** | VER-01 / HW-01 |

### 5.3 WBS-6.9 吞吐性能压力测试 (6-C.3)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-C.3 |
| **任务名称** | 吞吐性能压力测试 |
| **任务描述** | 在环回和对端互通场景下进行系统的性能测试，验证不同帧尺寸/速率/流控条件下的吞吐、延迟、抖动 |
| **子任务** | (1) RFC 2544 吞吐测试（64/128/256/512/1024/1280/1518B 七种帧长）；(2) RFC 2544 延迟测试（同上七种帧长）；(3) 背靠背帧突发测试（burst=32/64/128）；(4) PAUSE 流控有效性测试（发送 PAUSE 帧后 TX 暂停/恢复）；(5) 巨帧 9000B 吞吐测试；(6) 多流混合测试（VLAN tagged + untagged 混合） |
| **验收标准** | 64B 帧吞吐 ≥ 60% line rate（~8.9 Mpps）；512B+ 帧吞吐 ≥ 98% line rate；延迟 < 10μs @ 1518B；PAUSE 流控正常响应 |
| **依赖** | WBS-6.7 或 WBS-6.8（取决于环回或对端测试环境） |
| **估计工时** | 2 天 |
| **责任人** | VER-01 |

---

## 6. Part D: 覆盖率补全详细 WBS

### 6.1 WBS-6.10 QuestaSim/VCS 迁移 + 精确覆盖率 (6-D.1)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-D.1 |
| **任务名称** | QuestaSim/VCS 迁移 + 精确覆盖率收集 |
| **任务描述** | Phase 5 覆盖率报告（LL-030）明确指出 XSim 2020.2 不支持代码覆盖率 UCDB。Phase 6 引入 QuestaSim 或 VCS 完成精确的行/分支/FSM 覆盖率收集 |
| **子任务** | (1) 评估 QuestaSim vs VCS 可用性与 License 状态；(2) 编写 Makefile 或仿真脚本替代 xvlog/xelab/xsim 流程；(3) 运行 `vlog/vcom -cover bcst` + `vsim -coverage` + `vcover merge/report`；(4) 生成 HTML 覆盖率报告；(5) 对比估测覆盖率 vs 精确覆盖率 |
| **关键挑战** | QuestaSim/VCS 的 License 可能不可用；若无法引入，需明确记录为 RISK-6-03 并提供替代方案（Vivado Simulator 仍为唯一可用仿真器） |
| **替代方案** | 若 QuestaSim/VCS 不可用：(a) 用 Python 解析 RTL 做结构化覆盖率估算（增强版 Phase 5 方法）；(b) 在验收报告中如实记录工具限制 |
| **验收标准** | 精确行覆盖 ≥ 95%, 分支覆盖 ≥ 95%, FSM 覆盖 = 100%；或替代方案报告完成并获评审组确认 |
| **依赖** | 仿真器 License |
| **估计工时** | 4 天 |
| **责任人** | VER-01 |

### 6.2 WBS-6.11 全链路仿真回归 (6-D.2)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-D.2 |
| **任务名称** | 全链路仿真回归 |
| **任务描述** | 在 XSim（或 QuestaSim）下运行全链路集成仿真，覆盖 20+ 模块互联路径、跨时钟域数据通路、管理子系统 |
| **子任务** | (1) 运行 tb_mac_10g_fullchain 全链路仿真；(2) 运行 tb_mgmt 管理接口集成仿真；(3) 补充覆盖率缺口定向 TC（GAP-01~05）；(4) 将全链路仿真日志归档并纳入 git |
| **验收标准** | 全链路 TB ≥6 TC PASS；管理集成 TB ≥8 TC PASS；无 SVA 误报 |
| **依赖** | 无（XSim 立即可运行） |
| **估计工时** | 2 天 |
| **责任人** | VER-01 |

### 6.3 WBS-6.12 覆盖缺口定向补充 (6-D.3)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-D.3 |
| **任务名称** | 覆盖缺口定向补充 |
| **任务描述** | 针对 coverage_report_phase5.md 中识别的 5 个 GAP（全链路集成/管理子系统/异常路径/边界条件/CDC 路径），定向补充 TB 用例 |
| **子任务** | (1) GAP-01: 补充全链路异常路径 TC（CRC 错误注入/帧过长 jabber/帧过短 runt）；(2) GAP-02: 补充 tb_mgmt 中断/过温/WDT/时钟丢失场景；(3) GAP-03: 补充 error injection TC（随机 FCS 翻转/同步头错误）；(4) GAP-04: 补充 IFG 最小/最大帧/零长度帧边界 TC；(5) GAP-05: 补充 CDC handshake/FIFO 满空条件压力 TC |
| **验收标准** | 5 个 GAP 全部关闭或降级；新增 TC ≥20 个全部 PASS |
| **依赖** | WBS-6.10（精确覆盖率数据指导） |
| **估计工时** | 3 天 |
| **责任人** | VER-01 |

---

## 7. Part E: 最终文档与验收详细 WBS

### 7.1 WBS-6.13 验证报告 (6-E.1)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-E.1 |
| **任务名称** | 验证报告 |
| **任务描述** | 编写完整验证报告，汇总仿真验证（模块级 + 全链路）和硬件验证（板级）的全部测试结果 |
| **章节结构** | 1) 验证策略概述；2) 仿真验证结果（56 TC + 全链路补充 TC）；3) 硬件验证结果（IBERT/环回/对端互通/吞吐）；4) 覆盖率报告（精确或替代）；5) SVA 断言覆盖；6) 已知限制与未覆盖场景；7) 验证结论 |
| **验收标准** | 报告完整覆盖所有 WBS 验证项；每个 TC 有 PASS/FAIL + 证据（log/截图）；结论明确（通过/有条件通过/不通过） |
| **依赖** | Part C（板级验证）+ Part D（覆盖率） |
| **估计工时** | 2 天 |
| **责任人** | VER-01 |

### 7.2 WBS-6.14 验收报告 (6-E.2)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-E.2 |
| **任务名称** | 验收报告 |
| **任务描述** | 编写项目最终验收报告，对照 Development_Plan.md 全部质量门禁（QG-01~09）逐项检查通过情况，给出整体验收结论 |
| **章节结构** | 1) 项目概述；2) 交付物清单（对照 Dev_Plan 输出）；3) 质量门禁检查（QG-01~09逐项）；4) 性能指标达成（吞吐/延迟/资源）；5) Issue 关闭统计；6) 风险收敛状态；7) 遗留项记录；8) 验收结论与签字栏 |
| **验收标准** | 全部 QG 已检查；验收结论明确；遗留项有跟踪计划 |
| **依赖** | 全部 Part A~D 完成 |
| **估计工时** | 1.5 天 |
| **责任人** | QA-01 |

### 7.3 WBS-6.15 API 参考手册 (6-E.3)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-E.3 |
| **任务名称** | API 参考手册 |
| **任务描述** | 基于 User_Manual §6（寄存器映射）和集成手册 §8（软件驱动集成），编写面向软件工程师的 API 参考手册。含寄存器位字段定义、中断处理流程、DMA 交互接口 |
| **章节结构** | 1) 寄存器完整参考（每寄存器 1 页：偏移/位段/读写属性/默认值/行为描述）；2) 中断向量表与处理时序；3) AXI-Stream TX/RX DMA 描述符格式；4) MDIO Clause 22/45 API；5) 初始化/发送/接收代码示例（C 语言） |
| **验收标准** | 覆盖全部 CSR 寄存器（0x000~0xFFF）；每个位字段有描述/默认值；代码示例可编译 |
| **依赖** | User_Manual V1.0（寄存器映射基线） |
| **估计工时** | 2 天 |
| **责任人** | DOC-01 |

### 7.4 WBS-6.16 遗留 Issue 关闭 + 风险收敛 (6-E.4)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-E.4 |
| **任务名称** | 遗留 Issue 关闭 + 风险收敛 |
| **任务描述** | 逐条审计 Issue_Log 中 25 条 Open Issue，关闭已自动解决的，对仍存续的问题制定处置方案。同步收敛全部 Open 风险 |
| **子任务** | (1) Phase 1/2 设计阶段预填 Issue（ISS-001~015）：逐条评估 10G 实际实现是否已覆盖原风险点，自动解决→Closed，不再适用→Deferred/Won't Fix；(2) Phase 1 终审 Issue（ISS-020~023）：覆盖率/CDC/Lint/SDC — 已在 Phase 5 完成或本 Phase 6 处理；(3) Phase 2 审计 Issue（ISS-027~034）：统计计数器/端口 — 若已在 Phase 5 stats_collector 中实现则 Closed；(4) ISS-018 (axis_if_rx tlast 推断)、ISS-019 (mmcm_cfg) 等少数 Issue 评估是否仍需处理；(5) 风险表 RISK-4-01/02/04、RISK-5-01~08 全部收敛→Closed 或 Deferred；(6) 更新 Issue_Log 统计 |
| **验收标准** | Open Issue 从 25 → ≤5；全部风险已 Closed 或 Deferred 并有处置说明 |
| **依赖** | 无 |
| **估计工时** | 2 天 |
| **责任人** | QA-01 / PM-01 |

### 7.5 WBS-6.17 GJB 438C 格式转换与最终文档封版 (6-E.5)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 6-E.5 |
| **任务名称** | GJB 438C 格式转换 + 最终文档封版 |
| **任务描述** | ISS-016（Deferred）要求最终文档封版时按 GJB 438C 格式化全部核心文档并生成 PDF。Phase 6 末执行此任务 |
| **子任务** | (1) 确定需 GJB 438C 格式化的文档清单（Development_Plan / HLD / DLD / User_Manual / Integration_Guide / Verification_Report / Acceptance_Report / API_Reference）；(2) 创建 GJB 438C 模板（封面/签署页/修改记录/术语定义/标准化审查栏）；(3) 将 Markdown 源文档转换为 GJB 438C 合规 PDF；(4) 归档到 `docs/GJB438C/` |
| **验收标准** | 8 份核心文档全部生成 GJB 438C 合规 PDF；封面 + 签署页 + 修改记录 + 术语定义 + 标准化审查栏完整 |
| **依赖** | 全部文档完成 |
| **估计工时** | 2 天 |
| **责任人** | DOC-01 |

---

## 8. 批次划分与关键路径

### 8.1 批次划分

| 批次 | 内容 | WBS | 工期 | 并行度 |
|------|------|-----|------|--------|
| **Batch 1** (Week 1-2) | Bitstream + IBERT + 硬件调试 | 6-A.1~3 | 8 天 | A.2 依赖 A.1，A.3 可与 A.2 并行 |
| **Batch 2** (Week 2-3) | 引脚约束 + STA + DRC 修复 | 6-B.1~3 | 6.5 天 | B.1→B.2 串行；B.3 可并行 |
| **Batch 3** (Week 3-4) | 环回 + 互通 + 吞吐测试 | 6-C.1~3 | 7 天 | C.1→C.2→C.3 串行（递增依赖） |
| **Batch 4** (Week 4-5) | 覆盖率迁移 + 全链路 + 缺口补充 | 6-D.1~3 | 9 天 | D.1→D.3 串行；D.2 可与 D.1 并行 |
| **Batch 5** (Week 5-6) | 文档撰写 + Issue 收割 | 6-E.1~4 | 7.5 天 | E.1→E.2 串行；E.3/E.4 可并行 |
| **Batch 6** (Week 6 末) | GJB 438C 格式转换 + 封版 | 6-E.5 | 2 天 | 依赖全部文档 |

### 8.2 关键路径分析

```
Batch 1 (Bitstream+IBERT) ──▶ Batch 2 (引脚+STA) ──▶ Batch 3 (板级验证) ──▶ Batch 5 (文档) ──▶ Batch 6 (GJB)
       8d                           6.5d                     7d                     7.5d                2d
                                                                       
       Batch 1 ──▶ Batch 4 (覆盖率) ──▶ Batch 5 (文档) ──▶ Batch 6
                        9d                    (汇合)

关键路径: 8 + 6.5 + 7 + 7.5 + 2 = 31 工作日 ≈ 6 周
```

**关键路径说明**：
- Bitstream 下载是硬件验证的前置条件（阻塞 Batch 3）
- 板级验证结果直接输入验证报告和验收报告
- 覆盖率迁移（Batch 4）与板级验证（Batch 2+3）可并行，不增加关键路径
- 总关键路径 31 天 ≡ 6 周，Buffer 紧凑（仅 1 天余量），需严格控制硬件调试迭代次数

### 8.3 评审节点

| 节点 | 时间 | 内容 | 门禁条件 |
|------|------|------|----------|
| **R6-1** | Week 2 末 | 硬件平台就绪评审 | bitstream 下载成功 + IBERT 眼图合格 + 硬件调试清单完成 |
| **R6-2** | Week 4 末 | 板级验证评审 | 环回/对端互通/吞吐测试全部通过 + STA 签核完成 |
| **R6-3** | Week 6 末 | 最终验收评审（M6 里程碑） | 覆盖率 ≥95% + 全部文档完成 + Issue ≤5 Open + GJB 438C 归档 |

---

## 9. 风险管理表

### 9.1 Phase 6 新增风险

| 编号 | 风险描述 | 类型 | 概率 | 影响 | 缓解措施 | 状态 |
|------|---------|------|------|------|---------|------|
| **RISK-6-01** | 开发板硬件故障或无法获取。xczu15eg 开发板可能尚未就绪，阻塞全部硬件验证任务 | 资源 | M | H | 提前确认开发板状态与排期；若无板可用，Part A/C 降级为 Vivado 硬件仿真（Hardware Emulation）或 ILA-less 纯软件验证 | Open |
| **RISK-6-02** | GTY 322.265625 MHz 参考时钟源精度不足（jitter > 0.3ps RMS），导致 IBERT 眼图闭合 | 硬件 | M | H | 提前测量参考时钟相位噪声；备用方案：使用板载 Si5341 可编程时钟（如有）；记录 IBERT 扫描参数供调优参考 | Open |
| **RISK-6-03** | QuestaSim/VCS License 不可用，无法生成精确代码覆盖率 UCDB，覆盖率 95% 目标无法验证 | 工具 | H | H | 提前向 IT/工具管理确认 License 状态；若不可用：采用增强版 Python RTL 结构分析 + 全链路仿真回归作为替代方案；在验收报告中如实记录工具限制 | Open |
| **RISK-6-04** | 实现后时序在实标引脚约束下出现负 slack（综合前 WNS=+1.233ns，但 IO delay 实标 + 布局布线后余量可能被压缩） | 时序 | M | H | 实现后立即运行 report_timing_summary；负 slack → phys_opt_design → 手动 floorplan → 必要时插入 IO pipeline 寄存器 | Open |
| **RISK-6-05** | SFP+/光模块兼容性问题。不同厂家 SFP+ 模块的信号完整性差异可能导致链路无法建立 | 硬件 | L | M | 使用多厂家 SFP+ 模块测试（至少 2 种）；IBERT 扫描确认眼图合格后再尝试对端互通 | Open |
| **RISK-6-06** | 全链路仿真在 XSim 下编译超时或内存溢出（39 模块 + TB），覆盖率迁移前阻塞回归 | 工具 | M | M | 分批编译（MAC-only → PCS-only → 全链路）；使用 XSim -O3 优化选项；LL-029 性能优化经验复用 | Open |
| **RISK-6-07** | Phase 1/2 预填 Issue（ISS-001~015）中部分为 10G 初始假设，经 Phase 3-5 实际开发后评估工作量可能超出 2 天预算 | 管理 | M | L | 优先关闭显然已解决/不再适用的 Issue；仅对仍存续的 Issue 做分类标记（Deferred），详细方案推迟至 Phase 7 或后续维护版本 | Open |

### 9.2 延续自 Phase 5 的遗留风险

| 编号 | 风险描述 | Phase 5 状态 | Phase 6 处理 |
|------|---------|-------------|-------------|
| RISK-4-01 | GTY 硬件验证 | Open → Phase 6 | 纳入 WBS-6.2 GTY IBERT |
| RISK-4-02 | 322MHz 时序闭合 | Open → Phase 5 | 已缓解（WNS=+1.233ns），Phase 6 纳入 WBS-6.5 实现后 STA 签核 |
| RISK-4-04 | MDIO Clause 45 兼容性 | Open → Phase 7 | Phase 5 已实现 mdio_master_45（C22/C45），Phase 6 板级验证中确认 |

---

## 10. 质量目标

### 10.1 Done Definition (每个 WBS)

| 维度 | 标准 | 验证方法 |
|------|------|----------|
| **硬件测试** | 测试脚本可复现、测试数据记录完整、截图/log 归档 | Hardware_Validation_Report 附录 |
| **时序收敛** | WNS/WHS/TPWS ≥ 0ns、DRC 0 Critical Warning | report_timing_summary + report_drc |
| **覆盖率** | 行 ≥95%、分支 ≥95%、FSM = 100%（精确 UCDB） | QuestaSim/VCS 覆盖率报告或替代方案 |
| **文档完整** | 按章节大纲完成、无占位符/TODO、版本号与日期 | 文档审查 |
| **Issue 关闭** | Open → Closed/Deferred 需有明确理由 + commit 引用 | Issue_Log 逐条审计 |
| **GJB 438C** | 8 文档 PDF 含封面/签署页/修改记录/术语定义/标准化审查栏 | 文档审计 |

### 10.2 阶段质量门禁 (QG)

| 编号 | 门禁项 | 阈值 | 验证阶段 |
|------|--------|------|----------|
| **QG-01** | 行覆盖率 | ≥ 95% | Batch 4 末 (WBS-6-D.1) |
| **QG-02** | 分支覆盖率 | ≥ 95% | Batch 4 末 |
| **QG-03** | FSM 覆盖率 | = 100% | Batch 4 末 |
| **QG-04** | 实现后 WNS/WHS | ≥ 0ns | Batch 1/2 末 (WBS-6-A.1 / B.2) |
| **QG-05** | DRC | 0 Critical Warning | Batch 2 末 (WBS-6-B.3) |
| **QG-06** | Bitstream 生成 | 0 Error | Batch 1 末 (WBS-6-A.1) |
| **QG-07** | IBERT 眼图 | 水平张开度 ≥ 0.5 UI @ BER 10^-12 | Batch 1 末 (WBS-6-A.2) |
| **QG-08** | 对端互通 | 链路建立 + 双向帧收发 | Batch 3 末 (WBS-6-C.2) |
| **QG-09** | 吞吐性能 | 512B+ ≥98% line rate | Batch 3 末 (WBS-6-C.3) |
| **QG-10** | Issue 关闭率 | Open ≤5 | Batch 6 末 (WBS-6-E.4) |
| **QG-11** | GJB 438C 合规 | 8 文档格式完整 | Batch 6 末 (WBS-6-E.5) |

### 10.3 微改进目标

| MI 编号范围 | MI-039 ~ MI-055 | 预计新增 17 条 |
| LL 编号范围 | LL-032 ~ LL-048 | 预计新增 17 条 |

---

## 11. 监督计划

### 11.1 独立 QA 审计

| 审计点 | 时间 | 审计内容 |
|--------|------|---------|
| **QA-6-1** | R6-1 节点 | bitstream 生成质量（0 Error/DRC clean）、IBERT 报告完整性 |
| **QA-6-2** | R6-2 节点 | 板级测试脚本可复现性、测试数据完整性、STA 签核报告 |
| **QA-6-3** | R6-3 节点 | 覆盖率达标审计、Issue 关闭理由充分性、文档 GJB 438C 合规 |

### 11.2 独立 Test 审计

| 审计点 | 时间 | 审计内容 |
|--------|------|---------|
| **TEST-6-1** | Batch 3 末 | 板级测试用例充分性（环回/对端/压力）、测试数据完整性 |
| **TEST-6-2** | Batch 4 末 | 全链路仿真回归 + 覆盖率缺口 TC 充分性 |

### 11.3 独立 Security 审计

| 审计点 | 时间 | 审计内容 |
|--------|------|---------|
| **SEC-6-1** | Batch 2 末 | 实现后 CDC 报告审计（硬件实现后可能暴露新 CDC 路径） |
| **SEC-6-2** | Batch 3 末 | 硬件安全验证（failsafe 机制板级确认、温度保护阈值实际触发） |

### 11.4 PM 进度跟踪

| 跟踪点 | 时间 | 内容 |
|--------|------|------|
| **PM-6-1** | 每周一 | Sprint 进度更新、风险状态刷新、Issue 状态刷新 |
| **PM-6-2** | 每个里程碑 | 实际 vs 计划工期偏差分析、硬件阻塞项升级 |

---

## 12. 文档结构索引

| 文档 | 路径 | 状态 | Phase 6 操作 |
|------|------|------|-------------|
| 开发计划 | `docs/Development_Plan.md` | V1.1 | 追加 Phase 6 实际 vs 计划差异说明 |
| 详细设计 | `docs/Detailed_Design.md` | V0.1 | 最终封版更新（如有实现偏差） |
| Issue Log | `docs/Issue_Log.md` | V1.4 | 收割 25 Open→Closed/Deferred（WBS-6-E.4） |
| 经验教训库 | `docs/Lessons_Learned.md` | 含 LL-031 | 新增 LL-032~048 |
| 微改进日志 | `docs/Micro_Improvement_Log.md` | 含 MI-038 | 新增 MI-039~055 |
| Phase 5 开发计划 | `docs/Phase5_Development_Plan.md` | V1.0 | 归档（不再修改） |
| 覆盖率报告 Phase 5 | `docs/coverage_report_phase5.md` | V1.0 | 作为 Phase 6 覆盖率基线 |
| 用户手册 | `docs/User_Manual_10G_MAC_IP.md` | V1.0 | 作为 API 参考基线，QoS/调试章节补充 |
| 集成手册 | `docs/Integration_Guide_10G_MAC_IP.md` | V1.0 | 引脚实标后更新 §4 |
| **Phase 6 开发计划** | **`docs/Phase6_Development_Plan.md`** | **V1.0** | **本文档** |
| 硬件验证报告 | `docs/Hardware_Validation_Report.md` | 待创建 | WBS-6-A.1~3 |
| IBERT 报告 | `docs/IBERT_Report.md` | 待创建 | WBS-6-A.2 |
| 板级功能测试报告 | `docs/Board_Functional_Test_Report.md` | 待创建 | WBS-6-C.1 |
| 吞吐性能测试报告 | `docs/Throughput_Performance_Report.md` | 待创建 | WBS-6-C.3 |
| 覆盖率报告 Phase 6 | `docs/coverage_report_phase6.md` | 待创建 | WBS-6-D.1 |
| 验证报告 | `docs/Verification_Report.md` | 待创建 | WBS-6-E.1 |
| 验收报告 | `docs/Acceptance_Report.md` | 待创建 | WBS-6-E.2 |
| API 参考手册 | `docs/API_Reference.md` | 待创建 | WBS-6-E.3 |
| GJB 438C 归档 | `docs/GJB438C/` | 待创建 | WBS-6-E.5 |
| Phase 6 审查报告 | `docs/Phase6_Review_Report.md` | 待创建 | 阶段末 |

---

## 13. 版本记录

| 日期 | 版本 | 变更说明 | 作者 |
|------|------|---------|------|
| 2026-08-12 | V1.0 | Phase 6 开发计划初始版本，覆盖 5 部分 17 个 WBS、6 批次、7 条新增风险 + 3 条遗留风险、11 项质量门禁 | File Agent |

---

> **依据标准**: GJB 2786A-2009 / GJB 438C-2021 / GJB 5000A-2008 ML3 / GJB 546A-2020 / GJB 7400-2011 / IEEE 802.3-2022
>
> **关联文档**:
> - [Phase 5 开发计划](C:\work\MAC_10G\docs\Phase5_Development_Plan.md)
> - [覆盖率报告 Phase 5](C:\work\MAC_10G\docs\coverage_report_phase5.md)
> - [集成手册](C:\work\MAC_10G\docs\Integration_Guide_10G_MAC_IP.md)
> - [用户手册](C:\work\MAC_10G\docs\User_Manual_10G_MAC_IP.md)
> - [Issue Log](C:\work\MAC_10G\docs\Issue_Log.md)
> - [经验教训库](C:\work\MAC_10G\docs\Lessons_Learned.md)
>
> *（Phase 6 计划是动态文档，随开发迭代持续更新。建议每个 Batch 结束后刷新进度与风险状态。）*
> *（内容由AI生成，仅供参考）*
