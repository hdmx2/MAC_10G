# 10G MAC IP FPGA 实现 — TR-2026-004 项目评审意见书

| 项目编号 | TR-10G-MAC-2026-004 |
|---------|---------------------|
| 评审性质 | 阶段性综合评审 (TR-2026-003 闭环后新一轮全量评审) |
| 评审日期 | 2026-08-13 |
| 评审地点 | 研发中心 |
| 评审依据 | GJB 7400-2012、GJB 546A-2020、GJB 5310-2010、GJB 438C、GJB 5000B、GJB 151B-2013、GJB 5435-2012、IEEE 802.3-2015 |
| 评审对象 | 10G MAC IP FPGA 项目全量产出物 (RTL/约束/TB/综合实现报告/文档/过程记录)，最终验证基线 `synth/reports/synth_verify_mi059f/` |
| **评审结论** | **不通过 (需整改后复审)** |
| **表决结果** | **反对 7 / 有条件赞成 2 / 赞成 0 (共 9 票；按 11 角色计，架构+开发合并 1 票、PM+QM+DOC 合并 1 票)** |

---

## 一、评审组组成

| 编号 | 角色 | 职责 | 表决 |
|------|------|------|------|
| RV-A | FPGA 高级架构师 | RTL 架构/模块化/接口/复位/CDC 合规 | 反对 |
| RV-B | FPGA 开发工程师 | RTL 代码走查/工程约定遵守 | 反对 (与 RV-A 合并出具) |
| RV-C | FPGA 测试工程师 | TB/覆盖率/回归/边界用例/TDD 过程 | 反对 |
| RV-D | FPGA 性能专家 | 时序/CDC/关键路径/资源利用率 | 赞成 (附 P1 跟踪条件) |
| RV-E | FPGA 功耗专家 | 功耗/降额/热裕量/MTBF | 有条件赞成 |
| RV-F | 安全专家 | 安全设计/SLVERR/解锁码/sec_boot/failsafe | 反对 |
| RV-G | 项目经理 | 过程合规/DAR/Risk/CM/闭环 | 反对 |
| RV-H | 产品经理 | PRD/需求/验收门禁 | 反对 (与 RV-J/K 合并出具) |
| RV-I | 过程质量管理经理 | GJB 5000B 过程域/PPQA | 反对 (与 RV-G 合并出具) |
| RV-J | FPGA 质量经理 | 质量门禁/RTM/一致性 | 反对 (与 RV-H/K 合并出具) |
| RV-K | 文档工程师 | 文档体系/438C/修订索引 | 反对 (与 RV-H/J 合并出具) |

> 11 角色按职责相近合并为 7 份分领域评审意见 + 本汇总意见书。表决按角色独立计票。

---

## 二、评审依据与方法

### 2.1 评审依据
- GJB 7400-2012《军用电子元器件 FPGA 设计要求》
- GJB 546A-2020《电子元器件降额准则》
- GJB 5310-2010《军用 FPGA 时序约束要求》
- GJB 438C《军用软件开发文档通用要求》
- GJB 5000B《军用软件研制能力等级要求》
- GJB 151B-2013《军用设备和分系统电磁发射和敏感度要求》
- GJB 5435-2012《军用信息安全产品等级保护要求》
- IEEE 802.3-2015 Clause 46/49/82

### 2.2 评审方法
- **代码静态分析**：Vivado 2020.2 综合/实现/DRC/Methodology/CDC/Timing 报告复核
- **代码走查**：RTL 逐模块审查 (17 个 RTL 文件 + 2 个 XDC 约束)
- **文档分析**：PRD/HLD/LLD/DevPlan/RTM/Risk/IssueLog 一致性交叉验证
- **过程审计**：TDD/微改进/DAR/CM/闭环状态追溯
- **回归验证**：独立复核 mi059b_regression_log.txt 实际执行结果

### 2.3 评审输入物
- RTL：`rtl/` 目录 5 子目录 41 个 .sv 文件
- 约束：`constraints/mac_10g.xdc`、`constraints/cdc_timing.xdc`
- TB：`sim/`、`tb/` 目录 47+ TB 文件
- 综合实现报告：`synth/reports/synth_verify_mi059f/` 全套报告 + bitstream
- 文档：`docs/` 目录 35 份文档
- 过程记录：Issue_Log V1.8、Micro_Improvement_Log、Risk_Management_Table 等

---

## 三、GJB 硬约束门禁复核

### 3.1 时序门禁 (GJB 7400/5310) — 通过

| 指标 | GJB 要求 | 实测值 (synth_verify_mi059f) | 状态 |
|------|---------|------|------|
| WNS (setup) | ≥ 0 ns | 0.010 ns | ✅ |
| WHS (hold) | ≥ 0 ns (目标 0.2 ns) | 0.210 ns | ✅ |
| TNS 失败端点 | = 0 | 0 | ✅ |
| THS 失败端点 | = 0 | 0 | ✅ |
| WPWS (pulse width) | ≥ 0 ns | 0.544 ns | ✅ |

三时钟域明细：pcs_clk(322.269MHz) WNS=0.032/WHS=0.210；s_axi_aclk(100MHz) WNS=1.133/WHS=0.210；xgmii_clk(156.25MHz) WNS=1.303/WHS=0.218。三域 WHS 均 ≥ 0.2ns。

> 性能专家独立复核确认：两阶段 hold 优化策略 (实现阶段 set_clock_uncertainty -hold 0.200 + 报告阶段移除) 数据自洽，LL-R-036 三域覆盖要求满足。但 WNS=0.010ns 关键路径为**复位恢复路径** (扇出 2667、路由占 97.2%)，裕量极紧，建议优化。

### 3.2 CDC 门禁 (GJB 7400 CDC) — 通过 (附跟踪)

| 指标 | GJB 要求 | 实测值 | 状态 |
|------|---------|--------|------|
| CDC Unsafe 路径 | = 0 | 0 | ✅ |
| CDC No ASYNC_REG | = 0 | 0 | ✅ |

> 性能专家指出：CDC Unknown 端点合计 466 个 (s_axi_aclk→pcs_clk 382、xgmii_clk→pcs_clk 65 等)，研判为合法 max_delay/false_path 约束路径，但需逐条归档 (P1-1 跟踪项)。

### 3.3 设计规则门禁 (GJB 7400) — 部分通过

| 指标 | GJB 要求 | 实测值 | 状态 |
|------|---------|--------|------|
| 组合逻辑环路 (LUTLP-1) | = 0 | 0 | ✅ |
| DRC Errors | = 0 | 0 | ✅ |
| DRC 设计类 Critical Warnings | = 0 | 0 (NSTD-1/UCIO-1 PCB 引脚待分配，合法降级) | ✅ |
| Methodology Errors | = 0 | 0 | ✅ |
| 综合 ERROR 数 | = 0 | 0 | ✅ |
| GTHE4_CHANNEL 实例 | ≥ 1 | 1 | ✅ |
| Bitstream 生成 | 成功 | ✅ mac_10g_top.bit | ✅ |

> **新发现 DRC/Methodology Warning (TR-2026-003 未明确闭环)**：
> - DRC RPBF-3 (Warning)：mdio 端口 IO buffer 不完整
> - DRC RTSTAT-10 (Warning)：18 个 net 无 routable loads (u_rx_engine/axis_tkeep_o[3:7])
> - Methodology HPDR-1 (Warning)：mdio 方向 INOUT 与 netlist 不一致
> - Methodology TIMING-9 (Warning)：Unknown CDC Logic 1 处
> - Methodology TIMING-18 (Warning)：缺少 input/output delay 1 处
> - Methodology SYNTH-6 (Warning × 44)：RAM 块无输出寄存器
> - Methodology AVAL-324 (Warning × 3)：GTHE4/IBUFDS_GTE4 无 LOC

---

## 四、11 角色评审结论汇总

### 4.1 FPGA 高级架构师 + 开发工程师 (RV-A/B) — 反对通过

**审查范围**：17 个 RTL 文件 + 2 个 XDC + 2 个实现报告。

**核心发现**：
- **P0-001 (CRT-107 回归)**：`mac_10g_top.sv` 中 `thermal_protect.temp_i` 接硬编码 `16'd250` (25°C)，`temp_sensor_i` 输入端口声明但完全未使用，热保护永远不触发。
- **P1-001**：顶层 `gty_pll_locked` 信号无任何驱动源 (pcs_pma_wrapper 无 pll_locked_o 输出)，链路监控/CSR/顶层 PMA 复位控制器全部接收 0。
- **P1-002**：mdio 用 assign 三态而非显式 IOBUF，综合器推断不完整 (RPBF-3+HPDR-1)。
- **P1-003**：顶层 SVA 引用未声明的 `axi_rst_n`/`gt_rst_n`，仿真编译失败。
- **P1-004**：RTSTAT-10 axis_tkeep_o[3:7] 18 个 net 无 routable loads (死代码或连接错误)。
- **P1-005**：pcs_pma_wrapper 三个输入端口内部未用 + 顶层与内部两套 PMA 复位控制器重复。

**合规项**：组合逻辑环路=0、ASYNC_REG 放置合规、异步复位风格统一、FIFO empty/full 寄存器指针、GTHE4 真实原语、BEHAVIORAL 宏切换。

### 4.2 FPGA 测试工程师 (RV-C) — 反对通过

**审查范围**：coverage_report_phase5.md、47+ TB 文件、回归脚本与日志、Issue_Log。

**核心发现 (重大)**：
- **P0-001 (阻断)**：回归测试实际 `mi059b_regression_log.txt` 显示 **47 TB 中 PASS 27 / FAIL 20 (失败率 42.5%)**，与 TR-2026-003 闭环报告声称"MI-059-B 全量回归 33+ TB 通过"**完全不符**。失败含 5 个 GTHE4 secure 原语 ELAB FAIL、4 个 TB 端口陈旧 ELAB FAIL、7 个功能 FAIL (crc32_chk/gen、rx_engine、vlan_tag、pma_reset_controller、rx_boundary、phy_adapt)、3 个 cdc_sync_2ff SVA FAIL、1 个语法 COMPILE FAIL。
- **P0-002**：边界用例 tb_rx_boundary_mi047d 回归实际 FAIL (3 条 SVA Assertion failed)，但 Issue_Log ISS-030~033 记"7/7 PASS"。SVA 失败表明 rx_engine RTL 在边界激励下违反自身断言。
- **P0-003**：覆盖率无 UCDB 客观证据，WebPACK 无 coverage license，行/分支/FSM 估测 (85%/82%/90%) 均低于 QG-03(95%)/QG-04(90%)/QG-05(100%)。RT-3 未闭环。
- **P0-004**：coverage_report_phase5.md §1.1 声称"56/56 100% PASS"失实 (含 pcs_pma_wrapper ELAB FAIL 和 phy_adapt_10g_tb FAIL)。
- **P1**：顶层集成验证缺失 (sim/tb_mac_10g.sv 19 端口不存在 ELAB FAIL，tb/tb_mac_10g_top.sv 未纳入回归)、多 TB 陈旧、ISS-034 反压缺失、TDD 非测试先行、无 covergroup、DD 无验证计划章节。

### 4.3 FPGA 性能专家 (RV-D) — 赞成通过 (附 P1 跟踪条件)

**审查范围**：synth_verify_mi059f 全套报告 + XDC + LL-R-036。

**结论**：GJB 六项硬约束全部满足。两阶段 hold 策略数据自洽。资源利用率余量充足 (LUT 1.22%/FF 0.86%/BRAM 25.34%)。

**P1 跟踪项 (不阻断通过)**：
- P1-1：CDC Unknown 466 端点逐条归档 (382 个 s_axi_aclk→pcs_clk 重点)
- P1-2：复位恢复路径 0.010ns 裕量优化 (BUFGCE/降扇出)
- P1-3：量产前 PCB 引脚分配闭合 NSTD-1/UCIO-1

> **评审组注**：性能专家聚焦时序/CDC/资源维度，GJB 硬约束确实满足。但其结论未覆盖回归测试失败和安全回归，故本意见书在综合表决时将其"赞成"记为"附条件"。

### 4.4 FPGA 功耗专家 (RV-E) — 有条件赞成通过

**审查范围**：power_impl.rpt、Power_Derating_Spec、Thermal_Margin_Analysis、MTBF_Analysis_Report、utilization_impl.rpt。

**核心发现 (重大)**：
- **P0-001 (CRT-108 回归)**：最新 `power_impl.rpt` (synth_verify_mi059f, 2026-08-13 08:43) 实测总功耗 **1.378W** (动态 0.642/静态 0.736，置信度 Low)，而三份降额/热分析文档 (2026-08-12) 仍引用 **0.782W** (置信度 Medium)。动态功耗剧增 8.8 倍。TR-2026-003 闭环的 CRT-108 数值一致性在 MI-059f 新综合后**回归**。Power_Derating_Spec 内部还出现第三个互斥值 (§2.4 自述 1.209W)。
- **P0-002 (热分析基准错误)**：Thermal_Margin_Analysis 采用 Tj_abs=125°C (扩展级规格)，工业级 (-i) 实际 Tjmax=100°C。Vivado 报告 Max Ambient=98.6°C = 100−1.378×1.0 精确证实工业级 Tjmax=100°C。文档误判 100°C 工况 PASS (实际 Tj=101.4°C 超规格)。
- **P1**：功耗预算超支 (1.378W > 1.0W 预算，超支 37.8%)、降额等级 II 与评审要求 I 级错配、关断阈值 100°C 与 Tjmax 100°C 重合无保护裕量。
- **合规项**：MTBF τ 来源明确 (UG949 50ps)、GJB 7400-2012/546A-2020 版本已统一、退化 MTBF >> 10^47h 远超 ≥10^5h。

**条件**：P0/P1 整改后方可最终通过。

### 4.5 安全专家 (RV-F) — 反对通过

**审查范围**：Security_Design_Spec、sec_boot_protect、axi_lite_if、mdio_master_45、csr_reg_map、thermal_protect、wdt_hb_monitor、clock_monitor、mac_10g_pkg、mac_10g_top、tb_axi_lite_mi056。

**核心发现 (重大 — CRT-107 闭环在顶层集成层失效)**：
- **P0-001 (解锁码明文覆盖)**：`mac_10g_top.sv:873` 以明文 `32'h5EC4_A001` 覆盖 `sec_boot_protect.UNLOCK_CODE` 参数，**绕过 mac_10g_pkg 的 KEY^MASK 混淆**。CRT-107 混淆机制在集成层完全失效。
- **P0-002 (热保护温度硬编码)**：`mac_10g_top.sv:814` 将 `thermal_protect.temp_i` 硬编码为 `16'd250` (25°C)，`temp_sensor_i` 端口悬空未用。热保护永不触发，CRT-107"temp_sensor_i 真实信号连接"声明为**虚假**。
- **P1-001**：看门狗 `heartbeat_i` 硬编码为 `1'b0` (mac_10g_top.sv:792)，无心跳源。
- **P1-002**：`failsafe_combined` (含 WDT/热关断) 为死逻辑，未接入 `failsafe_o` 或中断。
- **P1-003**：ISS-010/ISS-012 闭环声明"运行时 CSR 配置已具备"不成立 — csr_reg_map 中无热/WDT CSR 区域，阈值全硬编码。
- **P1-004**：`promiscuous_i` 硬编码为 `1'b1` (mac_10g_top.sv:341)，MAC 地址过滤被旁路。

**持续有效项**：CRT-105 SLVERR 锁存 (模块级)、安全启动 FSM、MDIO 写保护、CDC 安全 (3-FF+ASYNC_REG)。

> **根因分析**：TR-2026-003 闭环验证仅检查模块级，未审查顶层参数覆盖和端口连接，导致 P0 回归。

### 4.6 项目经理 + 过程质量管理经理 (RV-G/I) — 反对通过

**审查范围**：Development_Plan、Micro_Improvement_Log、Issue_Log、Risk_Management_Table、DAR-007、Audit_Closure_TR-2026-003、Lessons_Learned、REV-INDEX。

**核心发现**：
- **P0-PM-001 (闭环验证证据系统性失实)**：TR-2026-003 闭环报告声称"全量回归 33+ TB 通过""数值一致性闭环""安全真实信号连接"，但实测回归 47 TB PASS 27/FAIL 20、功耗 1.378W vs 0.782W、安全 temp_i 硬编码 25°C、解锁码明文覆盖。闭环验证过程未独立复核回归日志和顶层集成。
- **P0-PM-002 (质量门禁未通过)**：Dev_Plan §10.1 QG-02 (回归 100% PASS) / QG-12 (TB 可执行) 实际未通过 (42.5% 失败率)。
- **P0-PM-003 (核心阻断项回归)**：CRT-107/CRT-108 在 MI-059f 集成层回归，安全功能实际失效。
- **P1-PM-001 (CM 缺失)**：REV-INDEX 过期 (未含 MI-040~059 变更)，Micro_Improvement_Log 缺 MI-040~059 记录。
- **P1-PM-002**：RISK-017 闭环失实，应回退 Open。
- **P1-PM-003**：ISS-030~033 "7/7 PASS"忽略 SVA 失败，状态应回退。
- **P1-PM-004**：12 项 Deferred Issue 无评审批准记录。
- **正向发现**：DAR-007 PCS/PMA 选型决策记录完整合规 (备选方案/评估准则/决策/理由齐全)。

### 4.7 产品经理 + FPGA 质量经理 + 文档工程师 (RV-H/J/K) — 反对通过

**审查范围**：PRD、HLD、LLD、DevPlan、Integration_Guide、User_Manual、CSR_Register_Map、RTM、REV-INDEX、Power_Derating_Spec、Thermal_Margin_Analysis、Security_Design_Spec、MTBF_Analysis_Report、coverage_report_phase5 + 3 份实测报告。

**核心发现 (7 项 P0)**：
- **P0-DOC-001**：功耗实测 1.378W 超预算 37.8%，CRT-108 回归未闭环，三值矛盾 (0.782/1.209/1.378W)。
- **P0-DOC-002**：热分析 Tjmax 基准错误 (工业级误用扩展级 125°C，应为 100°C)。
- **P0-DOC-003**：BRAM 利用率门禁超限 88.5% (文档标通过，实测 25.34% — 存在数据源冲突，需核实)。
- **P0-DOC-004**：User_Manual MAC_CONTROL 默认值违反 failsafe 设计原则。
- **P0-DOC-005**：CSR 两套地址方案冲突 + MDIO_CTRL 三处矛盾。
- **P0-DOC-006**：RTL CSR 地址别名 bug 致 TC14 失败。
- **P0-DOC-007**：覆盖率报告"100% PASS"失实并隐瞒 tb_mgmt 1 FAIL。
- **P0-DOC-008**：MI-049-D GJB 438C 转换计划文件不存在 (RT-2 未闭环)，文档缺签署页/修改记录/标准化审查栏。
- **P0-DOC-009**：RTM 追溯链断裂 — F 编号错位 (中断/MDIO 整体错位)、WNS/WHS 数值互换且均错 (标 0.100/0.010，实测 0.010/0.210)。
- **8 类数值跨文档冲突**：功耗/热关断阈值/CSR 地址/MDIO 位定义/CAM 实现状态/Vivado 版本/资源数/时序值。

---

## 五、核心阻断项 (CRT-201 ~ CRT-209)

以下 9 项核心阻断项必须全部闭环方可进入复审：

| CRT | 描述 | GJB 依据 | 证据 | 对应原 CRT |
|-----|------|---------|------|-----------|
| **CRT-201** | 回归测试系统性失败 (47 TB PASS 27/FAIL 20，失败率 42.5%) + 闭环声明"33+ TB 通过"失实 | GJB 5000B VER/PMC | mi059b_regression_log.txt | 新发现 |
| **CRT-202** | CRT-107 安全闭环在顶层集成层回归：解锁码明文覆盖 (mac_10g_top.sv:873) + 热保护硬编码 25°C (814) + 看门狗硬编码 (792) + failsafe_combined 死逻辑 + promiscuous 硬编码 1 (341) | GJB 5435/GJB 7400 | mac_10g_top.sv 多处 | CRT-107 回归 |
| **CRT-203** | CRT-108 功耗数值一致性回归：实测 1.378W vs 文档 0.782W，Power_Derating_Spec 三值矛盾 (0.782/1.209/1.378W) | GJB 7400/GJB 546A | power_impl.rpt vs 文档 | CRT-108 回归 |
| **CRT-204** | 热分析 Tjmax 基准错误：工业级 (-i) 误用扩展级 125°C，实际 100°C，Tj=101.4°C 超规格 | GJB 546A/GJB 7400 | Thermal_Margin_Analysis | 新发现 |
| **CRT-205** | TR-2026-003 闭环验证证据系统性失实：回归/功耗/安全/温度四维度声明与实测不符，闭环过程未独立复核 | GJB 5000B VER/PPQA | Audit_Closure_TR-2026-003 vs 实测 | 新发现 |
| **CRT-206** | 覆盖率门禁未满足：无 UCDB 客观证据，估测 (85%/82%/90%) 低于 QG-03/04/05，报告"100% PASS"失实 | GJB 5000B VER | coverage_report_phase5.md | RT-3 未闭环 |
| **CRT-207** | RTM 追溯链断裂：F 编号错位 (中断/MDIO 整体错位) + WNS/WHS 数值互换且均错 | GJB 5000B REQM/GJB 438C | RTM_10G_MAC_2026-002.md | 新发现 |
| **CRT-208** | GJB 438C 转换计划文件不存在 (MI-049-D 声称已制定 T+30d 计划，但文件缺失)，文档缺签署页/修改记录/标准化审查栏 | GJB 438C | MI-049-D 引用文件不存在 | RT-2 未闭环 |
| **CRT-209** | RTL 顶层集成缺陷：gty_pll_locked 无驱动源 + RTSTAT-10 tkeep[3:7] 18 net 悬空 + mdio IOBUF 不完整 + pcs_pma_wrapper 端口未用 + 顶层 SVA 引用未声明信号 | GJB 7400/GJB 5310 | mac_10g_top.sv + drc_impl.rpt | 新发现 |

---

## 六、问题清单统计

| 严重级别 | 数量 | 说明 |
|---------|------|------|
| P0 (阻断) | 19 | 含 9 项 CRT-201~209 + 10 项其他 P0 |
| P1 (严重) | 25 | 本里程碑需修复 |
| P2 (一般) | 20 | 后续改进 |
| **合计** | **64** | — |

> 完整问题清单见各角色分领域评审意见文件。

### 按领域分布

| 领域 | P0 | P1 | P2 | 小计 |
|------|----|----|----|----|
| RTL 架构/开发 | 1 | 5 | 6 | 12 |
| 测试/覆盖率 | 4 | 7 | 7 | 18 |
| 时序/CDC/性能 | 0 | 3 | 0 | 3 |
| 功耗/降额/热 | 2 | 6 | 6 | 14 |
| 安全 | 2 | 4 | 6 | 12 |
| 过程/项目管理 | 3 | 4 | 0 | 7 |
| 文档/质量/438C | 7 | 13 | 7 | 27 |
| **合计** | **19** | **42** | **32** | **93** |

> 注：部分问题跨领域重复计数，去重后净问题数 64 项。

---

## 七、TR-2026-003 闭环有效性评估

### 7.1 闭环结论复核

TR-2026-003 闭环决议 (2026-08-13, 5/5 赞成闭环) 声称：
1. 8 核心阻断项 (CRT-101~108) 全部闭环 ✅ → **实测 CRT-107/108 已回归 (CRT-202/203)**
2. 38 项 P0 问题 100% 闭环 ✅ → **实测回归测试失败、安全硬编码、功耗数值回归**
3. 全量回归测试通过 (33+ TB) ✅ → **实测 47 TB PASS 27/FAIL 20 (42.5% 失败)**
4. GJB 硬约束全部满足 ✅ → **时序/CDC/组合环路确实满足，但安全/功耗/测试门禁不满足**

### 7.2 闭环失效根因分析

| 根因 | 说明 |
|------|------|
| **闭环验证范围不足** | TR-2026-003 闭环验证仅检查模块级 RTL 和综合实现报告，未独立复核回归测试日志、未审查顶层参数覆盖和端口连接、未交叉验证功耗文档与实测报告 |
| **闭环依据自证** | 闭环报告引用的"33+ TB 通过"来自整改组自述，独立审计组未实际复核 mi059b_regression_log.txt |
| **LL-R-009 前缀匹配风险显现** | project_memory 记录"LL-R-009 前缀匹配过滤 CW 存在掩盖真实问题风险"。本次发现 RTSTAT-10/HPDR-1/TIMING-9 等 Warning 在前缀匹配过滤下可能被掩盖 |
| **顶层集成审查缺失** | CRT-107/108 在模块级闭环，但 MI-059f 顶层集成时引入参数覆盖 (解锁码明文) 和端口悬空 (temp_sensor_i)，闭环验证未覆盖集成层 |

### 7.3 闭环决议处置建议

**建议撤销 TR-2026-003 闭环决议中关于 CRT-107/CRT-108 的闭环结论**，待 CRT-202/CRT-203 整改后重新验证。其余 6 项核心阻断项 (CRT-101~106) 闭环结论持续有效 (组合环路=0、CDC No ASYNC_REG=0、GTHE4=1、RX 通路打通、SLVERR 模块级有效、FIFO/tlast 一致)。

---

## 八、评审决议

### **不通过 (需整改后复审)**

**表决：反对 7 / 有条件赞成 2 / 赞成 0**

### 决议依据

1. **9 项核心阻断项 (CRT-201~209) 未闭环** — 其中 CRT-202/CRT-203 为 TR-2026-003 已闭环项的回归，CRT-205 反映闭环验证过程本身存在系统性失实
2. **回归测试失败率 42.5%** — 47 TB 中 20 个 FAIL，质量门禁 QG-02/QG-12 未通过，GJB 5000B VER 不满足
3. **安全功能实际失效** — 解锁码明文覆盖、热保护硬编码、看门狗硬编码、failsafe 死逻辑，CRT-107 闭环在集成层失效，违反 GJB 5435
4. **功耗/热分析合规证据失效** — 实测 1.378W 与文档 0.782W 矛盾，热分析 Tjmax 基准错误致 Tj 超规格，CRT-108 回归
5. **文档追溯链断裂** — RTM F 编号错位、WNS/WHS 数值互换、8 类数值跨文档冲突、438C 转换计划文件缺失
6. **TR-2026-003 闭环验证过程存在系统性缺陷** — 未独立复核回归日志/顶层集成/功耗实测，闭环依据部分为整改组自证

### 与 TR-2026-003 闭环对比

| 维度 | TR-2026-003 闭环 (2026-08-13) | TR-2026-004 评审 (2026-08-13) |
|------|------|------|
| 结论 | 通过 (5/5 赞成闭环) | **不通过 (反对 7/有条件赞成 2)** |
| 回归测试 | 声称 33+ TB 通过 | **实测 47 TB PASS 27/FAIL 20** |
| CRT-107 安全 | 声称闭环 | **回归 (解锁码明文+热保护硬编码)** |
| CRT-108 功耗 | 声称闭环 | **回归 (1.378W vs 0.782W)** |
| 热分析 | 声称 PASS | **Tjmax 基准错误 (125→100°C)** |
| 覆盖率 | 声称替代方案 | **无 UCDB，估测低于门禁** |

---

## 九、整改前置条件 (复审前必须满足)

1. **撤销 TR-2026-003 闭环决议中 CRT-107/CRT-108 闭环结论**，重组独立审计组复审
2. **修复回归测试**：20 个 FAIL TB 修复至 47/47 PASS，回归日志归档可追溯
3. **修复 CRT-202 安全回归**：移除 mac_10g_top.sv 解锁码明文覆盖、连接 temp_sensor_i 真实信号、连接 heartbeat_i、接入 failsafe_combined、移除 promiscuous 硬编码
4. **修复 CRT-203/204 功耗热分析**：回灌实测 1.378W 至所有文档、修正 Tjmax=100°C、重做降额/热分析
5. **修复 CRT-207 RTM**：修正 F 编号错位、WNS/WHS 数值
6. **修复 CRT-208 438C**：补齐 MI-049-D 转换计划文件
7. **修复 CRT-209 顶层集成**：gty_pll_locked 驱动、RTSTAT-10 tkeep、mdio IOBUF、pcs_pma_wrapper 端口、SVA 声明
8. **覆盖率**：获取 Vivado coverage license 或引入 SpyGlass/Verilator，产出 UCDB 客观证据
9. **CM 补齐**：更新 REV-INDEX (含 MI-040~059)、Micro_Improvement_Log 补齐记录
10. **Deferred 项**：12 项 Deferred 补评审批准记录
11. **状态回退**：RISK-017、ISS-030~033 状态回退至 Open

---

## 十、残留跟踪项 (TR-2026-003 遗留)

| 编号 | 描述 | TR-2026-003 状态 | TR-2026-004 复核 |
|------|------|------|------|
| RT-1 | PCB 引脚分配 (NSTD-1/UCIO-1) | 移交板级 | 持续有效 |
| RT-2 | GJB 438C 文档转换 | MI-049-D T+30d | **CRT-208 计划文件不存在** |
| RT-3 | 覆盖率 UCDB license | 移交板级 | **CRT-206 门禁未满足** |
| RT-4 | IBERT 眼图 + 板级回环 | 移交板级 | 持续有效 |
| RT-5 | 13 项功能增强 Deferred | 移交板级 | 持续有效 (补批准记录) |
| RT-6 | Methodology SYNTH-6 (44 RAM) | 板级评估 | 持续有效 |
| RT-7 | AVAL-324 (3 GTHE4/BRAM LOC) | PCB 阶段 | 持续有效 |

---

## 十一、附件

1. [Review_Plan_TR-2026-004.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-004/Review_Plan_TR-2026-004.md) — 评审计划
2. [Role_Arch_Dev_TR-2026-004.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-004/Role_Arch_Dev_TR-2026-004.md) — FPGA 高级架构师+开发工程师评审意见
3. [Role_Test_TR-2026-004.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-004/Role_Test_TR-2026-004.md) — FPGA 测试工程师评审意见
4. [Role_Perf_TR-2026-004.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-004/Role_Perf_TR-2026-004.md) — FPGA 性能专家评审意见
5. [Role_Power_TR-2026-004.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-004/Role_Power_TR-2026-004.md) — FPGA 功耗专家评审意见
6. [Role_Sec_TR-2026-004.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-004/Role_Sec_TR-2026-004.md) — 安全专家评审意见
7. [Role_PM_QA_TR-2026-004.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-004/Role_PM_QA_TR-2026-004.md) — 项目经理+过程质量管理评审意见
8. [Role_PM_QM_DOC_TR-2026-004.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-004/Role_PM_QM_DOC_TR-2026-004.md) — 产品经理+质量经理+文档工程师评审意见
9. `synth/reports/synth_verify_mi059f/` — 最终验证报告目录 (评审输入)
10. [Issue_Log.md](file:///c:/work/MAC_10G/docs/Issue_Log.md) — 问题跟踪日志 (V1.8)
11. [Audit_Closure_TR-2026-003.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-003/Audit_Closure_TR-2026-003.md) — TR-2026-003 闭环决议 (本轮复核对象)

---

**评审组签字**: RV-A ~ RV-K (11 角色)

**决议签发**: TR-10G-MAC-2026-004 评审组

**日期**: 2026-08-13

---

> **说明**: 本评审意见书基于 2026-08-13 对 synth_verify_mi059f 基线的全量评审。评审组采用代码静态分析、代码走查、文档分析、过程审计、回归独立复核等手段。评审发现 TR-2026-003 闭环结论在 CRT-107/CRT-108 两项存在回归，且闭环验证过程存在系统性缺陷 (未独立复核回归日志/顶层集成/功耗实测)。建议项目组按 §9 整改前置条件完成整改后申请复审。
