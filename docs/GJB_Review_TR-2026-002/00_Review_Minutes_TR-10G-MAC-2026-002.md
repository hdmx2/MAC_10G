# 评审纪要 — 10G MAC IP FPGA 实现项目国军标评审

> **评审编号**: TR-10G-MAC-2026-002
> **评审日期**: 2026-08-12
> **评审对象**: `c:\work\MAC_10G`（10G MAC IP FPGA 完整源代码及文档）
> **目标器件**: `xczu15eg-ffvb1156-2-i`（Xilinx Zynq UltraScale+ MPSoC，工业级）
> **综合工具**: Vivado 2020.2
> **合规基准**: GJB 5000B + GJB 438C + GJB 546A + GJB 7400 + GJB 151B
> **评审模式**: 多角色独立意见汇编（11 角色独立评审 + 本汇总纪要）
> **静态分析证据**: `synth/reports/gjb_review_2026-002/`（8 份 Vivado 报告）

---

## 一、评审概况

### 1.1 评审目的

依据国军标对 FPGA 开发项目的要求，由 11 类专业角色组成评审组，采用代码静态分析（Vivado 综合 2020.2 实际重跑）、代码走查（42 RTL + 3 XDC + 仿真体系）、文档分析（27 份文档 + 过程记录）等手段，对 10G MAC IP FPGA 项目的全部产出物进行严格评审，输出正式评审意见，识别合规风险与技术缺陷，提出整改建议。

### 1.2 评审组组成（11 角色）

| # | 角色 | 意见文档 | 评审结论 |
|---|------|---------|---------|
| R1 | FPGA 高级架构师 | [01_FPGA_Senior_Architect_Review.md](01_FPGA_Senior_Architect_Review.md) | 不通过 |
| R2 | FPGA 开发工程师 | [02_FPGA_Dev_Engineer_Review.md](02_FPGA_Dev_Engineer_Review.md) | 有条件通过 |
| R3 | FPGA 测试工程师 | [03_FPGA_Test_Engineer_Review.md](03_FPGA_Test_Engineer_Review.md) | 有条件通过 |
| R4 | FPGA 性能专家 | [04_FPGA_Performance_Expert_Review.md](04_FPGA_Performance_Expert_Review.md) | 不通过 |
| R5 | FPGA 功耗专家 | [05_FPGA_Power_Expert_Review.md](05_FPGA_Power_Expert_Review.md) | 不通过 |
| R6 | 安全专家 | [06_Security_Expert_Review.md](06_Security_Expert_Review.md) | 不通过 |
| R7 | 项目经理 | [07_Project_Manager_Review.md](07_Project_Manager_Review.md) | 有条件通过 |
| R8 | 产品经理 | [08_Product_Manager_Review.md](08_Product_Manager_Review.md) | 有条件通过 |
| R9 | FPGA 质量经理 | [09_FPGA_Quality_Manager_Review.md](09_FPGA_Quality_Manager_Review.md) | 不通过 |
| R10 | 过程质量管理 | [10_Process_Quality_Mgmt_Review.md](10_Process_Quality_Mgmt_Review.md) | 有条件通过 |
| R11 | 文档工程师 | [11_Documentation_Engineer_Review.md](11_Documentation_Engineer_Review.md) | 有条件通过 |

**投票汇总**: 不通过 5 票 / 有条件通过 6 票 / 通过 0 票

### 1.3 评审方法与过程

| 阶段 | 方法 | 工具/手段 | 产出 |
|------|------|----------|------|
| A 静态分析 | Vivado 综合（实际重跑） | `synth_design` + 8 类 `report_*` | 8 份报告（timing/cdc/drc/utilization/power/methodology/clocks/clock_interaction） |
| B 代码走查 | 逐文件人工审阅 | 42 RTL + 3 XDC + 仿真体系 | 各角色意见中的问题清单 |
| C 文档审计 | GJB 438C/5000B 对照 | 27 份文档 + 过程记录 | R7/R8/R9/R10/R11 意见 |
| D 角色意见 | 11 角色独立撰写 | 基于 A/B/C 证据 | 11 份独立评审文档 |
| E 汇总纪要 | 问题去重合并 | 本文档 | 评审纪要 + 整改跟踪表 |

### 1.4 静态分析关键数据（Vivado 综合实际重跑）

| 指标 | 数值 | 门禁要求 | 判定 |
|------|------|---------|------|
| Critical Warnings | 46 | =0 | ❌ 不达标 |
| Warnings | 101 | 越少越好 | ⚠️ 偏多 |
| Errors | 0 | =0 | ✅ 达标 |
| WNS（建立时间） | 1.233 ns | ≥0 | ✅ 达标（但含组合逻辑环，不可信） |
| WHS（保持时间） | 0.077 ns | ≥0 | ⚠️ 达标但裕量极小 |
| 组合逻辑环（LUTLP-1） | 2 个 | =0 | ❌ 不达标 |
| Timing Loops | 19 个 | =0 | ❌ 不达标 |
| CDC 端点 No ASYNC_REG | 48 个 | =0 | ❌ 不达标 |
| 方法论违例 | 83 个 | 越少越好 | ⚠️ 偏多 |
| 资源利用率 LUT | 0.26% | — | ⚠️ 极低（PMA 行为模型未综合） |
| 总功耗 | 0.782 W | 需有预算 | ⚠️ 无预算指定 |

---

## 二、综合评审结论

### **评审结论：不通过（需整改后复审）**

**判定依据**：

1. **5 个角色给出"不通过"**（R1 架构师、R4 性能、R5 功耗、R6 安全、R9 质量），超过半数，且覆盖技术、性能、安全、质量四大核心维度。
2. **存在 11 项 Critical（P0）阻断性问题**，涉及组合逻辑环、CDC 同步器缺标注、Failsafe 输出未连接、GTYE4 行为模型无法上板、配置管理违规、质量门禁超标等，任一项未闭环均不可放行。
3. **GJB 5000B 过程合规性不足**：ISS-007 选型无 DAR 记录、CM 违规、度量数据缺失、文档未转 GJB 438C 格式。
4. **静态分析数据不可信**：2 个组合逻辑环 + 19 个 timing loops 导致 WNS=1.233ns 的时序收敛结论无法采信。

### 放行条件（复审前必须完成）

所有 Critical（P0）问题闭环 + 以下 Major 问题整改：
- 清除全部备份文件/时间戳副本/双副本
- 重跑综合使 Critical Warnings = 0
- CDC 全端点标注 ASYNC_REG 并重跑 report_cdc
- 补充覆盖率报告（或采用第三方工具）与 Lint 检查
- 补充 ISS-007 DAR 记录
- 文档转 GJB 438C 格式

---

## 三、问题汇总（全角色去重合并，按严重度分级）

### 3.1 Critical（P0 阻断性问题）— 共 11 项

| 编号 | 问题 | 责任角色 | 证据 | GJB 条款 | 整改建议 | 优先级 |
|------|------|---------|------|---------|---------|--------|
| CRT-001 | **2 个组合逻辑环致时序分析不可信**：u_tx_cdc/u_rptr_sync（21 LUTs）和 u_mac_core/u_tx（26 LUTs）形成组合反馈环，DRC LUTLP-1 Critical Warning | R1/R2/R4/R9 | DRC 报告 LUTLP-1#1/#2；[mac_10g_top.sv:218](file:///c:/work/MAC_10G/rtl/top/mac_10g_top.sv) `assign mac_tx_axis_tvalid = !tx_fifo_empty` | GJB 7400 可靠性 | 打断组合反馈：将 FIFO empty/full 信号寄存化，valid/ready 改为寄存器输出 | P0 |
| CRT-002 | **CDC 48 端点无 ASYNC_REG 标注**：5 个跨时钟域交叉全部"No ASYNC_REG"，同步器缺少 ASYNC_REG 属性 | R1/R2/R4 | CDC 报告；methodology TIMING-10#1 | GJB 7400 可靠性 | 在 cdc_sync_2ff 同步器寄存器添加 `(* ASYNC_REG = "true" *)`，重跑 report_cdc 验证 | P0 |
| CRT-003 | **Failsafe 三件套输出未连接**：wdt_hb_monitor/thermal_protect/clock_monitor 输出在顶层悬空，违反安全性设计要求 | R1/R2/R6 | [mac_10g_top.sv](file:///c:/work/MAC_10G/rtl/top/mac_10g_top.sv) 实例化段 | GJB 5435 安全性 | 将 Failsafe 输出连接到顶层输出端口或中断控制器 | P0 |
| CRT-004 | **GTYE4 行为模型无法上板**：pma_gtys_wrapper.sv 为行为模型，非 GTYE4 原语，资源利用率 LUT 仅 0.26% | R1/R6/R7 | [pma_gtys_wrapper.sv](file:///c:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.sv)；utilization.rpt LUT 0.26% | GJB 7400 可靠性 | 完成 ISS-007 选型 DAR，替换为真实 GTYE4 IP 或自研原语封装 | P0 |
| CRT-005 | **mac_10g_top.sv 双副本致 module 重定义**：rtl/mac/（466 行旧）与 rtl/top/（742 行活跃）同名并存，综合触发 Synth 8-2490 | R1/R2/R7/R9/R10 | 综合日志第 23 行 CRITICAL WARNING [Synth 8-2490] | GJB 5000B CM | 删除 rtl/mac/mac_10g_top.sv 旧副本，仅保留 rtl/top/ 活跃版 | P0 |
| CRT-006 | **46 Critical Warnings 超质量门禁**：门禁要求 Critical=0，实际 46 个 | R9 | synthesis_summary.txt | GJB 5000B 质量 | 逐条分析消除全部 Critical Warnings，重跑综合至 0 | P0 |
| CRT-007 | **覆盖率报告缺失（ISS-020）**：XSim 不支持 -coverage all，无代码覆盖率数据 | R3/R9 | ISS-020 | GJB 5000B VER | 引入第三方覆盖率工具（如 VCS/D Riviera）或手动覆盖率分析 | P0 |
| CRT-008 | **ISS-007 选型无 DAR 记录**：PCS/PMA 自研 vs Xilinx IP 选型未定，无正式决策分析与解决记录 | R7/R8/R10 | ISS-007 | GJB 5000B DAR | 完成正式 DAR 记录，明确选型方案及理由 | P0 |
| CRT-009 | **文档未转 GJB 438C 格式（ISS-016）**：27 份文档全为 Markdown，缺封面/签署页/修改记录/术语/标准化审查栏 | R11 | docs/ 目录全部 .md | GJB 438C | 按 ISS-016 计划转 GJB 438C 正式 PDF | P0 |
| CRT-010 | **无安全启动/防篡改/故障注入防护设计** | R6 | RTL 全量扫描无相关设计 | GJB 151B/5435 | 补充安全启动、防篡改、故障注入防护设计 | P0 |
| CRT-011 | **需求追溯链路完整性未确认**：PRD→HLD→DD→code→test 全链路追溯缺失 | R8 | 文档交叉引用检查 | GJB 5000B REQM | 建立需求追溯矩阵（RTM），确认每条需求有实现和验证 | P0 |

### 3.2 Major（严重问题）— 共 28 项

| 编号 | 问题 | 责任角色 | 证据 | GJB 条款 | 整改建议 |
|------|------|---------|------|---------|---------|
| MAJ-001 | 备份文件/时间戳副本残留（4 个 .sv.bak + 2 个时间戳 .sv） | R2/R7/R9/R10 | rtl/mac/*.sv.bak, rtl/pcs/*_20260811_*.sv | GJB 5000B CM | 清除全部备份/时间戳文件 |
| MAJ-002 | 复位风格不统一（735 异步 Reset + 3 同步 Reset 混用） | R2 | utilization.rpt 寄存器类型 | GJB 7400 | 统一为异步复位同步释放 |
| MAJ-003 | XDC 端口名不匹配（m_axis_rx_tuser/s_axis_tx_tuser/mdio_out/gty_rxp_in 等不存在） | R1/R2 | [mac_10g.xdc:42-70](file:///c:/work/MAC_10G/constraints/mac_10g.xdc) | GJB 7400 | 修正 XDC 端口名与 RTL 对齐 |
| MAJ-004 | XDC 方向错误（输出端口用 set_input_delay，输入端口用 set_output_delay） | R2 | [mac_10g.xdc:42-53](file:///c:/work/MAC_10G/constraints/mac_10g.xdc) | GJB 7400 | 修正 input/output delay 方向 |
| MAJ-005 | cdc_timing.xdc 和 pma_gtys_wrapper.xdc 未在综合脚本中加载 | R1/R2 | synth/run_vivado.tcl | GJB 7400 | 在综合脚本中添加 read_xdc 加载全部约束 |
| MAJ-006 | 19 个 timing loops 未消除 | R4 | timing_summary.rpt check_timing #9 | GJB 7400 | 消除全部 timing loops |
| MAJ-007 | WHS=0.077ns 保持时间裕量极小 | R4 | timing_summary.rpt | GJB 7400 | 优化保持时间裕量至 ≥0.2ns |
| MAJ-008 | 77 个端口缺少 input/output delay | R4 | methodology TIMING-18（77 个） | GJB 7400 | 补充全部端口 I/O delay 约束 |
| MAJ-009 | set_clock_groups 与 set_max_delay 冲突 | R4 | [mac_10g.xdc:24-28,81-90](file:///c:/work/MAC_10G/constraints/mac_10g.xdc) | GJB 7400 | 统一 CDC 约束策略，避免冲突 |
| MAJ-010 | 无 impl（布局布线/bitstream）脚本 | R4 | synth/ 仅综合脚本 | GJB 5000B 工程 | 补充 impl + write_bitstream 脚本 |
| MAJ-011 | 无功耗预算指定 | R5 | power.rpt "Power Budget Unspecified" | GJB 546A | 明确设计功耗预算并验证余量 |
| MAJ-012 | 功耗置信度 Medium（无仿真活动文件） | R5 | power.rpt Confidence: Medium | GJB 546A | 提供仿真活动文件提升置信度至 High |
| MAJ-013 | 无时钟门控设计 | R5 | RTL 全量扫描 | GJB 546A | 添加时钟门控降低动态功耗 |
| MAJ-014 | GJB 546A 降额分析缺失 | R5 | 无降额分析文档 | GJB 546A | 补充元器件降额分析报告 |
| MAJ-015 | 热设计无结温余量分析 | R5 | power.rpt 结温 25.8°C | GJB 546A | 补充全温域结温余量分析 |
| MAJ-016 | 行为模型 PMA 无法验证 GJB 151B EMC | R6 | pma_gtys_wrapper.sv | GJB 151B | 替换真实 GTYE4 后进行 EMC 验证 |
| MAJ-017 | AXI-Lite 接口无访问权限控制 | R6 | axi_lite_if.sv | GJB 5435 | 添加访问权限控制机制 |
| MAJ-018 | MDIO 接口无访问控制 | R6 | mdio_master_45.sv | GJB 5435 | 添加 MDIO 访问控制 |
| MAJ-019 | 无信息流安全分析 | R6 | 无安全分析文档 | GJB 5435 | 补充信息流安全分析报告 |
| MAJ-020 | Lint 检查缺失（ISS-022） | R3/R9 | ISS-022 | GJB 5000B 质量 | 引入 Lint 工具（如 SpyGlass）执行检查 |
| MAJ-021 | TB 多版本残留（tb_csr_reg_map.wdb/_green/_refactor/_v3） | R3 | sim/tb_mgmt/ | GJB 5000B CM | 清理多版本 TB 残留 |
| MAJ-022 | sim 目录大量临时日志未清理 | R3 | sim/xelab*.log, xvlog*.log 等 | GJB 5000B CM | 清理临时日志，添加 .gitignore |
| MAJ-023 | CDC 形式化验证缺失 | R3 | 无形式化验证报告 | GJB 7400 | 引入 CDC 形式化验证工具 |
| MAJ-024 | 残余风险评估缺失（TR-001 MAJ-008 未闭环） | R7/R10 | Review_Report.md MAJ-008 | GJB 5000B 风险 | 补充残余风险评估并闭环 |
| MAJ-025 | ISS-019 mmcm_cfg 模块未交付 | R7/R8 | ISS-019 | GJB 7400 | 交付 mmcm_cfg 模块或更新需求 |
| MAJ-026 | 8+份既有评审报告缺索引 | R7/R11 | docs/Review_Report*.md | GJB 438C | 建立评审报告索引文档 |
| MAJ-027 | 验收准则明确性不足 | R8 | PRD_10G_MAC_IP.md | GJB 5000B REQM | 明确可测的验收准则 |
| MAJ-028 | coverage_report_phase5.md 与 ISS-020 矛盾 | R8/R11 | docs/coverage_report_phase5.md vs ISS-020 | GJB 5000B 质量 | 澄清覆盖率状态，消除矛盾 |

### 3.3 Minor（一般问题）— 共 12 项

| 编号 | 问题 | 责任角色 | 整改建议 |
|------|------|---------|---------|
| MIN-001 | 静态功耗占比 91%（器件未充分利用） | R5 | 评估是否可选用更小器件降本 |
| MIN-002 | mmcm_cfg 未交付导致 clk_gen 占位 | R1 | 关联 MAJ-025 |
| MIN-003 | 集成测试 tb_fullchain 状态需确认 | R3 | 确认 tb_fullchain 是否通过 |
| MIN-004 | 边界用例覆盖需确认（runt/jabber/CRC 错误等） | R3 | 补充边界用例测试 |
| MIN-005 | 文档版本号规范性 | R11 | 统一文档版本号规则 |
| MIN-006 | 文档间引用一致性 | R11 | 检查并修正文档交叉引用 |
| MIN-007 | 文档命名不规范（Review_Report 多版本） | R11 | 规范文档命名 |
| MIN-008 | Git 提交规范 | R10 | 统一 Git commit message 规范 |
| MIN-009 | IEEE 802.3 Clause 49 合规性确认 | R8 | 补充合规性对照表 |
| MIN-010 | 需求变更管理记录 | R8 | 完善需求变更记录 |
| MIN-011 | 无缺陷密度度量 | R9/R10 | 建立缺陷密度度量 |
| MIN-012 | TR-001 问题闭环状态复核 | R9 | 复核 TR-001 全部问题闭环状态 |

### 3.4 Observation（观察项）— 共 6 项

| 编号 | 问题 | 责任角色 | 说明 |
|------|------|---------|------|
| OBS-001 | TDD 全流程落地良好（Red→Green→Refactor） | R3 | 优势保持 |
| OBS-002 | CDC MTBF >>10^47 小时满足 GJB 7400 | R1 | 优势保持，但需形式化验证支撑 |
| OBS-003 | 文档体系完整（27 份覆盖全生命周期） | R11 | 优势保持 |
| OBS-004 | 分层架构清晰（7 子域高内聚低耦合） | R1 | 优势保持 |
| OBS-005 | IEEE 802.3 Clause 49 功能实现完整 | R1 | 优势保持 |
| OBS-006 | Failsafe 三件套齐全（设计意图良好） | R6 | 设计意图良好但输出未连接需整改 |

---

## 四、问题统计

| 严重度 | 数量 | 责任角色覆盖 |
|--------|------|-------------|
| Critical（P0） | 11 | R1/R2/R3/R4/R5/R6/R7/R8/R9/R10/R11（全员） |
| Major | 28 | R1/R2/R3/R4/R5/R6/R7/R8/R9/R10/R11（全员） |
| Minor | 12 | R1/R3/R5/R8/R9/R10/R11 |
| Observation | 6 | R1/R3/R6/R11 |
| **合计** | **57** | — |

### 问题按 GJB 条款分布

| GJB 标准 | 问题数 | 主要问题 |
|---------|--------|---------|
| GJB 5000B（过程/质量） | 22 | CM 违规、DAR 缺失、VER 不达标、REQM 追溯、MA 缺失、文档格式 |
| GJB 7400（可靠性） | 18 | 组合逻辑环、CDC、时序、XDC、行为模型、降额 |
| GJB 438C（文档） | 5 | 格式、签署、命名、引用、索引 |
| GJB 546A（降额） | 5 | 功耗预算、降额分析、热设计、时钟门控 |
| GJB 5435/151B（安全/EMC） | 7 | Failsafe、安全启动、EMC、访问控制、信息流 |

---

## 五、整改跟踪表

| 编号 | 严重度 | 问题摘要 | 责任人 | 完成期限 | 状态 | 验证方法 |
|------|--------|---------|--------|---------|------|---------|
| CRT-001 | P0 | 组合逻辑环（2 个） | FPGA 开发 | T+7d | Open | 重跑 DRC，LUTLP-1=0 |
| CRT-002 | P0 | CDC 48 端点无 ASYNC_REG | FPGA 开发 | T+7d | Open | 重跑 report_cdc，No ASYNC_REG=0 |
| CRT-003 | P0 | Failsafe 输出未连接 | FPGA 开发 | T+5d | Open | RTL 走查确认连接 |
| CRT-004 | P0 | GTYE4 行为模型 | 架构师 | T+30d | Open | 替换真实 GTYE4，重跑综合 |
| CRT-005 | P0 | mac_10g_top.sv 双副本 | 配置管理 | T+1d | Open | 删除旧副本，综合无重定义警告 |
| CRT-006 | P0 | 46 Critical Warnings | FPGA 开发 | T+14d | Open | 重跑综合，Critical=0 |
| CRT-007 | P0 | 覆盖率报告缺失 | 测试工程师 | T+14d | Open | 提供覆盖率报告 |
| CRT-008 | P0 | ISS-007 无 DAR | 项目经理 | T+7d | Open | 完成 DAR 记录 |
| CRT-009 | P0 | 文档未转 GJB 438C | 文档工程师 | T+30d | Open | 全部文档转 PDF |
| CRT-010 | P0 | 无安全启动/防篡改 | 安全专家 | T+30d | Open | 补充安全设计 |
| CRT-011 | P0 | 需求追溯链路 | 产品经理 | T+14d | Open | 建立 RTM 矩阵 |
| MAJ-001~028 | Major | 28 项严重问题 | 各角色 | T+14~30d | Open | 见各问题详情 |
| MIN-001~012 | Minor | 12 项一般问题 | 各角色 | T+30d | Open | 见各问题详情 |

---

## 六、项目优势（评审组认可）

1. **TDD 全流程落地**：Red→Green→Refactor 节奏严格，Git 提交含 SVA 断言与 cover 点
2. **CDC 设计规范（设计意图）**：3-FF 同步器 + Gray 码异步 FIFO + 握手同步 + 异步复位同步释放；MTBF >>10^47 小时
3. **Failsafe 三件套齐全（设计意图）**：看门狗+心跳、三级过温保护、时钟监测
4. **文档体系完整**：27 份文档覆盖 PRD/HLD/DD/Dev_Plan/Risk/Issue/Lessons/Review/MTBF/Coverage/Manual
5. **IEEE 802.3 Clause 49 合规（功能层）**：64B/66B 编解码/自同步加扰/块同步/Gearbox/弹性缓冲/BER 监测
6. **分层架构清晰**：rtl/ 按 cdc/interface/mac/mgmt/pcs/pma/top 七子域分层
7. **微改进方法落地**：MI-001~039 记录持续改进
8. **既有评审体系丰富**：Phase1~Phase5 多轮评审，问题管理意识强

---

## 七、评审组签署

| # | 角色 | 评审结论 | 签署 | 日期 |
|---|------|---------|------|------|
| R1 | FPGA 高级架构师 | 不通过 | ___________ | 2026-08-12 |
| R2 | FPGA 开发工程师 | 有条件通过 | ___________ | 2026-08-12 |
| R3 | FPGA 测试工程师 | 有条件通过 | ___________ | 2026-08-12 |
| R4 | FPGA 性能专家 | 不通过 | ___________ | 2026-08-12 |
| R5 | FPGA 功耗专家 | 不通过 | ___________ | 2026-08-12 |
| R6 | 安全专家 | 不通过 | ___________ | 2026-08-12 |
| R7 | 项目经理 | 有条件通过 | ___________ | 2026-08-12 |
| R8 | 产品经理 | 有条件通过 | ___________ | 2026-08-12 |
| R9 | FPGA 质量经理 | 不通过 | ___________ | 2026-08-12 |
| R10 | 过程质量管理 | 有条件通过 | ___________ | 2026-08-12 |
| R11 | 文档工程师 | 有条件通过 | ___________ | 2026-08-12 |

**评审组长（汇总）**: ___________  日期: 2026-08-12

---

## 八、附件清单

### 8.1 角色评审意见（11 份）

| 文件 | 角色 |
|------|------|
| [01_FPGA_Senior_Architect_Review.md](01_FPGA_Senior_Architect_Review.md) | R1 FPGA 高级架构师 |
| [02_FPGA_Dev_Engineer_Review.md](02_FPGA_Dev_Engineer_Review.md) | R2 FPGA 开发工程师 |
| [03_FPGA_Test_Engineer_Review.md](03_FPGA_Test_Engineer_Review.md) | R3 FPGA 测试工程师 |
| [04_FPGA_Performance_Expert_Review.md](04_FPGA_Performance_Expert_Review.md) | R4 FPGA 性能专家 |
| [05_FPGA_Power_Expert_Review.md](05_FPGA_Power_Expert_Review.md) | R5 FPGA 功耗专家 |
| [06_Security_Expert_Review.md](06_Security_Expert_Review.md) | R6 安全专家 |
| [07_Project_Manager_Review.md](07_Project_Manager_Review.md) | R7 项目经理 |
| [08_Product_Manager_Review.md](08_Product_Manager_Review.md) | R8 产品经理 |
| [09_FPGA_Quality_Manager_Review.md](09_FPGA_Quality_Manager_Review.md) | R9 FPGA 质量经理 |
| [10_Process_Quality_Mgmt_Review.md](10_Process_Quality_Mgmt_Review.md) | R10 过程质量管理 |
| [11_Documentation_Engineer_Review.md](11_Documentation_Engineer_Review.md) | R11 文档工程师 |

### 8.2 静态分析证据（8 份，`synth/reports/gjb_review_2026-002/`）

| 文件 | 内容 |
|------|------|
| synthesis_summary.txt | 综合汇总（46 CW/101 W/0 E, WNS=1.233ns） |
| timing_summary.rpt | 时序汇总（WNS/TNS/WHS/THS + Top 20 路径 + 19 loops） |
| clock_interaction.rpt | 时钟交互报告（5 个 CDC 交叉） |
| cdc.rpt | CDC 报告（48 端点 No ASYNC_REG） |
| drc.rpt | 设计规则检查（2 个 LUTLP-1 组合逻辑环） |
| utilization.rpt | 资源利用率（LUT 0.26%, BRAM 17.20%） |
| power.rpt | 功耗预估（0.782W, 置信度 Medium） |
| methodology.rpt | 方法论检查（83 违例） |

---

*本评审纪要依据 GJB 5000B/438C/546A/7400/151B 综合要求编制，评审组对结论负责。整改完成后需申请复审，所有 Critical（P0）问题闭环后方可放行。*
