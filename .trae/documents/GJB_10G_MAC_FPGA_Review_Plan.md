# 10G MAC IP FPGA 实现 — 国军标（GJB）正式评审计划

> **评审编号**: TR-10G-MAC-2026-002
> **评审日期**: 2026-08-12
> **评审对象**: `c:\work\MAC_10G`（10G MAC IP FPGA 完整源代码及文档）
> **目标器件**: `xczu15eg-ffvb1156-2-i`（Xilinx Zynq UltraScale+ MPSoC，工业级）
> **综合工具**: Vivado 2020.2
> **合规基准**: GJB 5000B（军用软件研制能力等级要求）+ GJB 438C（军用软件开发文档通用要求）+ GJB 546A（电子元器件降额）+ GJB 7400（可靠性）+ GJB 151B（电磁兼容）
> **评审模式**: 多角色独立意见汇编（11 角色独立评审 + 1 份汇总评审纪要）

---

## 一、评审概述

### 1.1 评审目的

依据国军标对 FPGA 开发项目的要求，由 11 类专业角色组成评审组，采用代码静态分析（含 Vivado 综合实际重跑）、代码走查、文档分析等手段，对 10G MAC IP FPGA 项目的全部产出物（RTL 源码、约束文件、仿真测试、构建脚本、文档体系、开发过程记录）进行严格评审，输出正式评审意见，识别合规风险与技术缺陷，提出整改建议。

### 1.2 评审范围

| 维度 | 范围 | 规模 |
|------|------|------|
| RTL 源码 | `rtl/` 下 42 个活跃 `.sv` 文件（cdc/interface/mac/mgmt/pcs/pma/top 七个子域） | ~8,316 行 |
| 约束文件 | `constraints/mac_10g.xdc`、`constraints/cdc_timing.xdc`、`rtl/pma/pma_gtys_wrapper.xdc` | 3 份手写 |
| 仿真测试 | `sim/` 下 23 个 SV testbench + 9 个 Python testbench + Makefile + TDD 脚本 + 集成 TB | 32+ TB |
| 构建脚本 | `synth/run_vivado.tcl` + 综合报告 `synth/reports/*.rpt` + 日志 | 1 份主脚本 |
| 文档体系 | `docs/` 下 27 份 `.md` 文档（PRD/HLD/DD/Dev_Plan/Risk/Issue/Lessons/Review/MTBF/Coverage/Manual 等） | 27 份 |
| 过程记录 | Issue_Log（35 条）、Risk_Management_Table（23 条）、Lessons_Learned（30+ 条）、Micro_Improvement_Log（MI-001~039）、Git 提交历史（150+ commits） | 全量 |
| 既有评审 | Review_Report.md（TR-001，5C/8M/8m/6O）、Phase1~Phase5 各阶段评审报告 | 8+ 份 |

### 1.3 评审组组成（11 角色）

| # | 角色 | 评审重点 | GJB 关联 |
|---|------|---------|---------|
| R1 | FPGA 高级架构师 | 时钟架构、原语选择（GTYE4/MMCM/BUFG）、分层架构、CDC 拓扑、IP 选型 | GJB 7400 可靠性 |
| R2 | FPGA 开发工程师 | RTL 编码规范、FSM 设计、复位策略、多驱动、流水线、SystemVerilog 包/参数 | GJB 5000B 工程 |
| R3 | FPGA 测试工程师 | testbench 覆盖率、TDD 流程、断言（SVA）、仿真环境、集成测试、边界用例 | GJB 5000B 验证 |
| R4 | FPGA 性能专家 | 时序收敛（WNS/TNS/WHS）、关键路径深度、时钟频率、吞吐/延迟、布线资源 | GJB 7400 性能 |
| R5 | FPGA 功耗专家 | 功耗预估、时钟门控、资源利用率、热设计、降额（GJB 546A） | GJB 546A 降额 |
| R6 | 安全专家 | 信息安全、GJB 151B 电磁兼容、防篡改、故障注入防护、安全启动 | GJB 151B EMC |
| R7 | 项目经理 | WBS/进度/里程碑、风险管理、配置管理、资源分配 | GJB 5000B 项目 |
| R8 | 产品经理 | 需求追溯（PRD→HLD→DD→code→test）、需求完整性、验收准则 | GJB 5000B 需求 |
| R9 | FPGA 质量经理 | 质量门禁、缺陷管理、V&V、不符合项、度量分析 | GJB 5000B 质量 |
| R10 | 过程质量管理 | GJB 5000B 过程合规、配置管理（CM）、决策分析与解决（DAR）、度量分析（MA） | GJB 5000B 过程 |
| R11 | 文档工程师 | GJB 438C 文档格式、文档完整性、签署页/修改记录/术语、文档一致性 | GJB 438C 文档 |

### 1.4 评审方法

| 方法 | 工具/手段 | 应用范围 |
|------|----------|---------|
| **代码静态分析（实际执行）** | Vivado 2020.2 `synth_design` 重跑 + `report_timing`/`report_clock_interaction`/`report_cdc`/`report_drc`/`report_utilization`/`report_power` | 全部 RTL + XDC |
| **xvlog 编译验证** | `xvlog -sv` 逐文件编译，检查前向引用/语法/多驱动警告 | 全部 RTL |
| **代码走查** | 逐文件人工阅读，对照 xilinx-fpga-dev skill 中的 79 条 CXP 经验与 GJB 规范 checklist | 全部 RTL + XDC |
| **文档分析** | 27 份文档逐份审阅，对照 GJB 438C 格式要求与 GJB 5000B 过程要求 | 全部文档 |
| **过程审计** | Issue_Log/Risk/Lessons/Git 历史/微改进日志交叉核对 | 过程记录 |
| **既有评审复核** | Review_Report.md（TR-001）问题闭环状态复核 | 8 份既有评审报告 |

---

## 二、当前状态分析（基于 Phase 1 探索结果）

### 2.1 项目优势（已识别）

1. **TDD 全流程落地**：Red→Green→Refactor 节奏严格，Git 提交含 SVA 断言与 cover 点
2. **CDC 设计规范**：3-FF 同步器 + ASYNC_REG 标注；Gray 码异步 FIFO；握手同步；异步复位同步释放；MTBF >>10^47 小时满足 GJB 7400
3. **Failsafe 三件套齐全**：看门狗+心跳（wdt_hb_monitor）、三级过温保护（thermal_protect）、时钟监测（clock_monitor）
4. **文档体系完整**：27 份文档覆盖 PRD/HLD/DD/Dev_Plan/Risk/Issue/Lessons/Review/MTBF/Coverage/Manual，交叉引用良好
5. **IEEE 802.3 Clause 49 合规**：64B/66B 编解码/自同步加扰/块同步/Gearbox/弹性缓冲/BER 监测完整实现
6. **分层架构清晰**：rtl/ 按 cdc/interface/mac/mgmt/pcs/pma/top 七子域分层，高内聚低耦合

### 2.2 已识别的关键风险/问题（来自既有 Issue_Log + 探索发现）

| 编号 | 严重度 | 状态 | 问题 | GJB 关联 |
|------|--------|------|------|---------|
| ISS-003 | Critical | Open | 5 时钟域 CDC 策略矩阵需形式化验证 | GJB 7400 可靠性 |
| ISS-007 | Critical | Open | PCS/PMA 自研 vs Xilinx IP 选型未定；`pma_gtys_wrapper.sv` 为行为模型 | GJB 5000B 决策 |
| ISS-016 | 合规 | Deferred | GJB 438C 格式转换延期至最终封版 | GJB 438C |
| ISS-019 | Minor | Open | `mmcm_cfg` 模块未交付，`clk_gen` 占位 | GJB 7400 |
| ISS-020 | Major | Open | 覆盖率报告缺失（XSim 不支持 -coverage all） | GJB 5000B 验证 |
| ISS-021 | Major | Open | CDC 报告缺失 | GJB 7400 |
| ISS-022 | Major | Open | Lint 检查缺失 | GJB 5000B 质量 |
| — | 新发现 | — | `rtl/mac/mac_10g_top.sv`（466 行旧副本）与 `rtl/top/mac_10g_top.sv`（742 行活跃版）同名并存 | GJB 5000B 配置管理 |
| — | 新发现 | — | 4 个 `.sv.bak` 备份文件残留在版本控制中 | GJB 5000B 配置管理 |
| — | 新发现 | — | 顶层 `mac_10g_top.sv` 端口含 GTY 串行接口，但 PMA 为行为模型，上板存在断链风险 | GJB 7400 |
| — | 新发现 | — | 仅综合脚本，无独立 impl（布局布线/bitstream）脚本 | GJB 5000B 工程 |
| — | 新发现 | — | 文档全为 Markdown，未转 GJB 438C 正式 PDF | GJB 438C |

### 2.3 探索阶段未决项（需在评审中确认）

- Critical Warning 实际数量（既有日志 `synth/vivado_synth.log` 需复核，重跑确认）
- WNS/TNS 时序实际值（既有 `synth/reports/timing_summary.rpt` 需复核）
- 多驱动问题是否存在（CXP 项目教训 I-074/075/078 同类风险，需逐 `always_ff` 扫描）
- ASYNC_REG filter 名是否与 RTL 寄存器名对齐（CXP I-049 同类风险）
- XDC 是否含 Tcl 控制流命令 proc/catch/if（CXP I-069/070 同类风险）
- GTY 时钟约束是否用 create_clock 而非 create_generated_clock（CXP I-022 同类风险）

---

## 三、评审执行方案

### 3.0 阶段划分

```
阶段 A: 静态分析执行（实际跑工具）→ 阶段 B: 代码走查（逐文件）→ 阶段 C: 文档与过程审计 → 阶段 D: 多角色评审意见撰写 → 阶段 E: 汇总评审纪要
```

### 3.1 阶段 A：代码静态分析（实际执行工具验证）

**A1. 环境配置与 xvlog 编译验证**

```
步骤:
1. 配置 Vivado 2020.2 环境（PowerShell $env:PATH）
2. 对 rtl/ 下全部 42 个 .sv 文件执行 xvlog -sv 逐文件编译
3. 收集 ERROR/WARNING，重点关注:
   - 前向引用（VRFC 10-3380，CXP I-003/I-072 同类）
   - 跨 generate 块层次引用（CXP I-016 同类）
   - 未连接端口 WARNING
   - 多驱动 WARNING（Synth 8-6859 前兆）
4. 记录编译结果到评审证据
```

**A2. Vivado 综合（synth_design）实际重跑**

```
步骤:
1. 基于 synth/run_vivado.tcl 脚本，执行完整综合
   - 目标器件: xczu15eg-ffvb1156-2-i
   - 模式: out_of_context
   - 策略: Flow_PerfOptimized_high
2. 综合后生成报告（保存到 synth/reports/gjb_review_2026-002/）:
   - report_timing_summary -max_paths 20 → timing_summary.rpt（WNS/TNS/WHS/THS）
   - report_clock_interaction → clock_interaction.rpt（CDC 路径）
   - report_cdc → cdc.rpt（CDC 违例）
   - report_drc → drc.rpt（设计规则检查）
   - report_utilization → utilization.rpt（资源利用率）
   - report_power → power.rpt（功耗预估）
   - report_methodology → methodology.rpt（方法论检查）
3. 重点检查:
   - CRITICAL WARNING 数量必须为 0（CXP QA-L 质量门禁）
   - CRITICAL WARNING 类型分类（Designutils 20-1307 / Synth 8-6859 / Timing 38-285 等）
   - WNS >= 0（建立时间收敛）
   - WHS >= 0（保持时间收敛）
   - CDC 无未约束的异步路径
   - DRC 无 Error 级违例
```

**A3. 关键路径深度分析**

```
步骤:
1. 从 timing_summary.rpt 提取 Top 10 关键路径
2. 分析每条路径的组合逻辑深度（CXP 经验: >30 级几乎必然违例）
3. 识别是否需要流水线插入（CXP I-073/076/077 同类）
4. 检查 CDC false_path / set_clock_groups 约束是否完整生效
```

### 3.2 阶段 B：代码走查（逐文件人工审阅）

**B1. RTL 逐文件走查 checklist（每文件必查）**

依据 xilinx-fpga-dev skill V1.1 的 79 条 CXP 经验 + GJB 规范，对 42 个 RTL 文件逐个走查：

- [ ] **多驱动扫描**：每个 `reg_*` 寄存器是否仅被一个 `always_ff` 驱动（CXP I-074/075/078）
- [ ] **CDC 同步器**：跨时钟域信号是否经过 2-FF/3-FF 同步器；ASYNC_REG 是否标注（CXP I-048/049）
- [ ] **复位风格**：是否统一异步复位 `@(posedge clk or negedge rst_n)`（CXP I-056, UG949）
- [ ] **FSM 设计**：状态机是否完备（full case / parallel case）；是否有死锁/不可达状态
- [ ] **参数化**：64 位常量是否用 `longint` + `64'd`（CXP I-007）
- [ ] **SystemVerilog 包**：`.svh` 是否显式 import（CXP I-002）
- [ ] **跨 generate 块引用**：是否合并 generate 块避免跨块引用（CXP I-016）
- [ ] **FIFO ram_style**：大容量 FIFO 是否标注 `(* ram_style = "block" *)`（CXP I-041）
- [ ] **for 循环非阻塞赋值**：是否避免 for 循环内多次非阻塞赋值（CXP I-055）
- [ ] **mark_debug 覆盖**：关键状态机/计数器/错误信号是否有 mark_debug（CXP I-045/046）
- [ ] **前向引用**：是否避免 use before declaration（CXP I-003）
- [ ] **GTY 时钟缓冲**：GTY TXOUTCLK/RXOUTCLK 是否用 BUFG_GT（CXP I-072，本项目用 GTYE4 行为模型需评估）
- [ ] **GTYE4 端口/参数**：是否对照 IP 示例代码（CXP I-008~I-018）
- [ ] **编码规范**：命名/注释/缩进/模块端口顺序

**B2. XDC 约束走查 checklist（每文件必查）**

依据 xilinx-fpga-dev skill 第 8 章 XDC 约束规范：

- [ ] 无 `proc`/`catch`/`if`/`for`/`foreach`/`while` Tcl 控制流命令（CXP I-069/070）
- [ ] 实例层次路径与 RTL 完全对齐（CXP I-019）
- [ ] GTY/GTH 时钟用 `create_clock` 而非 `create_generated_clock`（CXP I-022）
- [ ] MMCM 时钟名和 multiply_by/divide_by 与 RTL 一致（CXP I-036/039）
- [ ] CLOCK_DEDICATED_ROUTE 覆盖跨时钟区域（CXP I-026/027/028）
- [ ] CDC false_path 覆盖寄存器路径（CXP I-054）
- [ ] 无 `set_false_path -datapath_only`（CXP I-071）
- [ ] 时钟引脚无 `set_input_delay`（CXP I-069）
- [ ] set_clock_groups 与 set_false_path 不冲突（CXP I-069）
- [ ] CDC false_path 显式列出时钟名（CXP I-037）
- [ ] UltraScale+ 无 SCHMITT_TRIGGER/CONFIG_VOLTAGE/CFGBVS 等无效属性（CXP I-032）

**B3. 仿真测试走查 checklist**

- [ ] testbench 是否覆盖所有 RTL 模块（42 个 RTL vs 32+ TB，识别未覆盖模块）
- [ ] SVA 断言是否充分（cover 点 + assert）
- [ ] 边界用例是否覆盖（最小帧/最大帧/runt/jabber/CRC 错误/PAUSE/VLAN）
- [ ] 集成测试是否覆盖全链路（tb_fullchain）
- [ ] CDC 测试是否覆盖（cdc_check.tcl + cdc_report.rpt）
- [ ] 覆盖率报告是否可追溯（ISS-020 缺失风险）
- [ ] TDD Red→Green 流程是否规范

### 3.3 阶段 C：文档与过程审计

**C1. GJB 438C 文档格式审计（R11 文档工程师主导）**

- [ ] PRD/HLD/DD/Dev_Plan/Risk 五份核心文档是否含 GJB 438C 要求的：封面、签署页、修改记录、术语定义、标准化审查栏
- [ ] 文档版本号/日期/作者是否规范
- [ ] 文档间引用是否一致（PRD 需求号 → HLD 设计项 → DD 模块 → TB 用例）
- [ ] 当前全为 Markdown，ISS-016 延期风险评估

**C2. GJB 5000B 过程合规审计（R10 过程质量管理主导）**

- [ ] 需求开发与管理（REQM）：需求变更是否追溯
- [ ] 技术解决方案（TS）：设计决策是否有 DAR 记录（ISS-007 选型决策）
- [ ] 验证（VER）：TDD 流程是否规范；覆盖率是否达标
- [ ] 配置管理（CM）：.sv.bak 残留、mac_10g_top.sv 双副本是否违反 CM 规范
- [ ] 度量分析（MA）：是否有项目度量数据（缺陷密度/进度/工作量）
- [ ] 决策分析与解决（DAR）：ISS-007 PCS/PMA 选型是否有正式 DAR
- [ ] 不符合项管理：35 条 Issue 是否闭环管理

**C3. 需求追溯审计（R8 产品经理主导）**

- [ ] PRD 需求项 → HLD 设计项 → DD 模块 → RTL 代码 → TB 用例 → 文档 全链路追溯
- [ ] 需求覆盖率：PRD 中每条需求是否有对应实现和验证
- [ ] 验收准则是否明确可测

**C4. 风险管理审计（R7 项目经理主导）**

- [ ] 23 条风险是否有完整的识别/分析/应对/监控记录
- [ ] 是否有残余风险评估（Review_Report.md MAJ-008 指出缺失）
- [ ] 风险状态是否及时更新

### 3.4 阶段 D：多角色评审意见撰写（11 份独立文档）

每个角色基于 A/B/C 阶段收集的证据，撰写独立评审意见。每份意见包含：

```
# [角色名] 评审意见 — TR-10G-MAC-2026-002

## 1. 评审范围与依据
## 2. 评审方法
## 3. 评审发现
  3.1 优势
  3.2 问题（按 Critical/Major/Minor/Observation 分级）
    每个问题含: 编号 / 描述 / 证据（文件:行号）/ GJB 条款 / 整改建议 / 优先级
## 4. 评审结论（通过/有条件通过/不通过）
## 5. 签署
```

各角色评审重点（基于 A/B/C 阶段证据）：

| 角色 | 重点输入 | 重点输出 |
|------|---------|---------|
| R1 架构师 | A2 综合报告 + B1 RTL 走查 + 时钟架构图 | 架构合理性、GTY 行为模型风险、时钟域设计、IP 选型 |
| R2 开发工程师 | A1 xvlog 编译 + B1 RTL 走查 | 编码规范、多驱动、FSM、复位、参数化、SV 包 |
| R3 测试工程师 | A1 编译 + B3 仿真走查 + 覆盖率报告 | TB 覆盖率、TDD 流程、SVA、边界用例、集成测试 |
| R4 性能专家 | A2 timing/clock_interaction + A3 关键路径 | WNS/TNS、关键路径深度、CDC 时序、布线资源 |
| R5 功耗专家 | A2 power/utilization 报告 + B1 时钟门控扫描 | 功耗预估、资源利用率、降额（GJB 546A）、热设计 |
| R6 安全专家 | B1 RTL + XDC + 文档 | GJB 151B EMC、防篡改、故障注入、安全启动、信息流 |
| R7 项目经理 | C4 风险 + Dev_Plan + Git 历史 | WBS/进度/里程碑、风险管理、配置管理、资源 |
| R8 产品经理 | C3 需求追溯 + PRD | 需求完整性、追溯性、验收准则、需求变更 |
| R9 质量经理 | 全部 Issue_Log + Review_Report 闭环 + 质量门禁 | 质量门禁、缺陷管理、V&V、不符合项、度量 |
| R10 过程质量 | C2 GJB 5000B 过程审计 | 过程合规、CM、DAR、MA、VER、REQM |
| R11 文档工程师 | C1 GJB 438C 格式审计 + 27 份文档 | 文档格式、完整性、一致性、签署 |

### 3.5 阶段 E：汇总评审纪要

综合 11 份角色意见，输出评审纪要：

```
# 评审纪要 — TR-10G-MAC-2026-002

## 1. 评审概况（日期/对象/组组成/依据）
## 2. 评审方法与过程
## 3. 综合评审结论（通过/有条件通过/不通过）
## 4. 问题汇总（全角色去重合并，按 Critical/Major/Minor/Observation 分级）
  - 每个问题: 编号 / 描述 / 责任角色 / GJB 条款 / 整改建议 / 责任人 / 完成期限
## 5. 整改跟踪表
## 6. 评审组签署（11 角色）
```

---

## 四、产出文件清单

### 4.1 评审意见文档（12 份）

输出目录：`c:\work\MAC_10G\docs\GJB_Review_TR-2026-002\`

| # | 文件名 | 角色 |
|---|--------|------|
| 0 | `00_Review_Minutes_TR-10G-MAC-2026-002.md` | 评审纪要（汇总） |
| 1 | `01_FPGA_Senior_Architect_Review.md` | R1 FPGA 高级架构师 |
| 2 | `02_FPGA_Dev_Engineer_Review.md` | R2 FPGA 开发工程师 |
| 3 | `03_FPGA_Test_Engineer_Review.md` | R3 FPGA 测试工程师 |
| 4 | `04_FPGA_Performance_Expert_Review.md` | R4 FPGA 性能专家 |
| 5 | `05_FPGA_Power_Expert_Review.md` | R5 FPGA 功耗专家 |
| 6 | `06_Security_Expert_Review.md` | R6 安全专家 |
| 7 | `07_Project_Manager_Review.md` | R7 项目经理 |
| 8 | `08_Product_Manager_Review.md` | R8 产品经理 |
| 9 | `09_FPGA_Quality_Manager_Review.md` | R9 FPGA 质量经理 |
| 10 | `10_Process_Quality_Mgmt_Review.md` | R10 过程质量管理 |
| 11 | `11_Documentation_Engineer_Review.md` | R11 文档工程师 |

### 4.2 静态分析证据文件

输出目录：`c:\work\MAC_10G\synth\reports\gjb_review_2026-002\`

| 文件 | 内容 |
|------|------|
| `xvlog_compile_log.txt` | xvlog 逐文件编译日志 |
| `vivado_synth_log.txt` | Vivado 综合完整日志 |
| `timing_summary.rpt` | 时序汇总（WNS/TNS/WHS/THS + Top 20 路径） |
| `clock_interaction.rpt` | 时钟交互报告 |
| `cdc.rpt` | CDC 报告 |
| `drc.rpt` | 设计规则检查 |
| `utilization.rpt` | 资源利用率 |
| `power.rpt` | 功耗预估 |
| `methodology.rpt` | 方法论检查 |
| `critical_warnings_summary.md` | CRITICAL WARNING 汇总分析 |

---

## 五、执行步骤（实施阶段）

### Step 1: 创建输出目录结构
- 创建 `docs/GJB_Review_TR-2026-002/`
- 创建 `synth/reports/gjb_review_2026-002/`

### Step 2: 阶段 A — 静态分析执行
- 2.1 配置 Vivado 环境，执行 xvlog 逐文件编译，记录编译结果
- 2.2 执行 Vivado synth_design 完整综合，生成 8 类报告
- 2.3 分析关键路径深度，CDC 约束生效情况
- 2.4 汇总 CRITICAL WARNING，分类统计

### Step 3: 阶段 B — 代码走查
- 3.1 逐文件走查 42 个 RTL（按 B1 checklist）
- 3.2 逐文件走查 3 个 XDC（按 B2 checklist）
- 3.3 走查仿真测试体系（按 B3 checklist）

### Step 4: 阶段 C — 文档与过程审计
- 4.1 GJB 438C 文档格式审计（27 份文档）
- 4.2 GJB 5000B 过程合规审计
- 4.3 需求追溯审计
- 4.4 风险管理审计

### Step 5: 阶段 D — 多角色评审意见撰写
- 5.1 R1~R11 各角色基于 A/B/C 证据撰写独立评审意见（11 份文档）
- 每份意见含：评审范围/方法/发现（优势+问题分级）/结论/签署

### Step 6: 阶段 E — 汇总评审纪要
- 6.1 综合 11 份角色意见，去重合并问题
- 6.2 按 Critical/Major/Minor/Observation 分级
- 6.3 形成整改跟踪表
- 6.4 输出评审纪要（00_Review_Minutes）

### Step 7: 最终交付与汇报
- 汇总 12 份评审文档 + 10 份静态分析证据
- 向用户报告评审结论与关键发现

---

## 六、假设与决策

### 6.1 假设
1. Vivado 2020.2 环境可用（`C:\Xilinx\Vivado\2020.2`），许可证有效（WebPACK/免费许可证即可综合 xczu15eg）
2. 项目源码当前状态与 Git HEAD（`af6d7b6`）一致，无未提交修改
3. 综合过程可正常完成（既有 `synth/vivado_synth.log` 显示曾成功综合）
4. TRAE 沙箱可能阻止 Vivado batch 模式（CXP I-012 教训），如遇阻则使用 WMI 方式启动独立进程，或退化为基于既有日志/报告的文档分析

### 6.2 决策
1. **输出格式**：多角色独立意见汇编（11 份角色意见 + 1 份汇总纪要 = 12 份文档），符合用户选择
2. **静态分析深度**：完整重跑 Vivado 综合验证（用户选择），实际执行 synth_design + 全量报告
3. **GJB 基准**：GJB 5000B（过程）+ GJB 438C（文档）+ GJB 546A（降额）+ GJB 7400（可靠性）+ GJB 151B（EMC）综合（用户选择推荐项）
4. **既有评审关系**：本次为独立评审（TR-002），复核 TR-001（Review_Report.md）问题闭环状态，但不简单延续
5. **评审文档格式**：Markdown（与项目现有文档一致），最终封版时按 ISS-016 统一转 GJB 438C PDF
6. **GTYE4 行为模型**：作为已知限制记录（关联 ISS-007/RISK-006），不阻塞本次评审，但标注为 Critical 风险

---

## 七、验证步骤

### 7.1 评审过程验证
- [ ] 阶段 A 静态分析：xvlog 编译日志 + Vivado 综合日志 + 8 类报告齐全
- [ ] 阶段 B 代码走查：42 个 RTL + 3 个 XDC + 仿真体系全部走查记录
- [ ] 阶段 C 文档审计：27 份文档 + 过程记录全部审计
- [ ] 阶段 D 角色意见：11 份独立意见全部完成，格式统一
- [ ] 阶段 E 汇总纪要：问题去重合并，分级正确，整改跟踪表完整

### 7.2 评审质量验证
- [ ] 每个 Critical/Major 问题均有证据（文件:行号 + 报告引用）
- [ ] 每个问题均关联 GJB 条款
- [ ] 每个问题均有整改建议和优先级
- [ ] 评审结论有充分依据（问题数量/严重度/闭环情况）
- [ ] 11 角色签署栏完整

### 7.3 交付物完整性
- [ ] 12 份评审文档（1 纪要 + 11 角色意见）已创建
- [ ] 10 份静态分析证据文件已归档
- [ ] 文档间交叉引用正确（纪要引用各角色意见，角色意见引用证据文件）
