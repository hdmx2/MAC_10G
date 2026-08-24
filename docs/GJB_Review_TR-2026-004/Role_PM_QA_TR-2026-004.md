# TR-2026-004 评审意见 — 项目经理+过程质量管理经理

| 项目编号 | TR-10G-MAC-2026-004 |
|---------|---------------------|
| 评审角色 | 项目经理 (PM) + 过程质量管理经理 (PQE/QA) |
| 评审日期 | 2026-08-13 |
| 评审依据 | GJB 5000B-2021、GJB 7400-2012、GJB 546A-2020、GJB 5435-2012、GJB 5310、GJB 438C、GJB 5235A-2021、IEEE 802.3-2018 |
| 被审项目 | 10G MAC IP FPGA 实现项目 (MI-040~MI-059 微改进批次交付物) |
| 前序评审 | TR-2026-003 已于 2026-08-13 闭环通过 (83 项问题 100% 闭环，8 核心阻断项 CRT-101~108 全部闭环) |
| 评审方法 | 文档交叉核验 + 闭环证据真实性复核 + 过程域逐项合规性检查 + 第一批评审发现的过程影响评估 |

---

## 一、评审范围

本次评审以 GJB 5000B 项目监督 (PMC)、验证 (VER)、过程与产品质量保证 (PPQA)、配置管理 (CM)、决策分析与解决 (DAR)、风险管理 (RSKM) 等过程域为主线，对 10G MAC IP FPGA 项目的过程合规性、DAR 合规性、风险管理、配置管理、问题闭环状态、微改进过程追溯进行系统性评审。

评审输入物：

| 类别 | 文档 | 路径 |
|------|------|------|
| 过程与计划 | Development_Plan.md | docs/ |
| 微改进日志 | Micro_Improvement_Log.md | docs/ |
| 复盘报告 | Retrospective_Report.md | docs/ |
| 问题跟踪 | Issue_Log.md (V1.8) | docs/ |
| 风险管理 | Risk_Management_Table.md (V1.2) | docs/ |
| DAR 记录 | DAR-007-PCS-PMA-Selection.md | docs/ |
| 闭环决议 | Audit_Closure_TR-2026-003.md | docs/GJB_Review_TR-2026-003/ |
| 经验教训 | Lessons_Learned_Remediation.md (LL-R-001~036) | docs/ |
| 经验教训 | Lessons_Learned_TR-2026-003.md (LL-R-037~058) | docs/ |
| 修订索引 | REV-INDEX-10G-MAC.md (V1.0) | docs/ |
| 第一批发现 | Role_Test/Power/Sec/Perf/Arch_Dev_TR-2026-004.md | docs/GJB_Review_TR-2026-004/ |

**第一批评审发现的本过程评审前置输入**（已交叉验证为真）：
1. 回归测试 47 TB 中 PASS 27 / FAIL 20（失败率 42.5%），但 TR-2026-003 闭环报告声称"MI-059-B 全量回归 33+ TB 通过"。证据：`sim/mi059b_regression_log.txt` 第 310–362 行汇总。
2. 功耗实测 1.378W（synth_verify_mi059f 的 power_impl.rpt），但 Power_Derating_Spec §1.1/§1.2 与 Derating_Analysis_MI050 §2.3 仍引用 0.782W。CRT-108 数值一致性在 MI-059f 新综合后回归。
3. 安全解锁码在 `mac_10g_top.sv:873`（实例化 sec_boot_protect 时）被明文 `32'h5EC4_A001` 覆盖 UNLOCK_CODE 参数，绕过 `mac_10g_pkg` 的 KEY^MASK 混淆存储，CRT-107 闭环在顶层集成层失效。
4. 热保护 `mac_10g_top.sv:814` 中 `thermal_protect.temp_i` 硬编码为 `16'd250`（25.0°C），`temp_sensor_i` 端口已声明但全文件未引用（悬空输入）。CRT-107 闭环声明"真实信号连接"为虚假。

---

## 二、GJB 5000B 过程域合规性检查（重点 1–10 逐项验证结论）

### 重点 1：闭环验证证据真实性 — ❌ 不通过（重大合规失败）

**结论：TR-2026-003 闭环验证过程不充分，闭环报告多处关键声明与实测证据矛盾，独立验证形同虚设。**

- **回归测试声明失实**：`Audit_Closure_TR-2026-003.md` §八决议依据第 5 条声明"全量回归测试通过 — MI-059-B 33+ TB 通过"；IA2 独立测试专家意见同样陈述"MI-059-B TDD 全量回归 33+ TB 通过"。但 `sim/mi059b_regression_log.txt` 实测汇总为 **Total TBs: 47，PASS: 27，FAIL: 20**（失败率 42.5%）。"33+ TB 通过"既与总数 47 不符，也与 PASS 数 27 不符，存在三重矛盾：
  - 若"33+"指运行 TB 数：实际 47 个 TB，遗漏 14 个；
  - 若"33+"指通过 TB 数：实际仅 27 个通过，虚报 6 个；
  - 无论何种解释，均与 20 个 FAIL 的事实冲突。
- **功耗数值回归**：`Audit_Closure_TR-2026-003.md` §四 CRT-108 闭环声明"WHS=0.210ns 回灌 PRD/RTM/HLD/LLD, 功耗/CAM 一致性修复"。但第一批评审（Role_Power）确认 `power_impl.rpt`（synth_verify_mi059f，最新实测）总功耗为 **1.378W**，而 Power_Derating_Spec §1.1/§1.2 与 Derating_Analysis_MI050 §2.3 仍为 **0.782W**。MI-059f 新综合后功耗从 0.782W 升至 1.378W（GTHE4 真实 primitive 激活所致），但文档未回灌，CRT-108 数值一致性在 MI-059f 后回归。
- **安全闭环声明失实**：`Audit_Closure_TR-2026-003.md` §四 CRT-107 闭环声明"SEC_UNLOCK_CODE 集中化 (KEY^MASK 混淆), 真实信号连接"；IA3 安全专家意见陈述"temp_sensor_i 输入"。但第一批评审（Role_Sec）确认：
  - `mac_10g_top.sv:872-874` 以明文 `32'h5EC4_A001` 覆盖 UNLOCK_CODE 参数，绕过 `mac_10g_pkg` 混淆；
  - `mac_10g_top.sv:814` `temp_i` 硬编码 `16'd250`（25°C），`temp_sensor_i` 悬空；
  - `failsafe_combined`（mac_10g_top.sv:904-905）被声明赋值但全文件无引用，`failsafe_o` 不含 `wdt_timeout_o` 和 `thermal_shutdown_o`。
- **独立验证的独立性存疑**：闭环报告 §八决议依据第 6 条声明"独立验证证据完整 — synth_verify_mi059f/ 报告目录含 timing/cdc/drc/methodology/bitstream 全套证据,非自证"。但 IA1~IA5 五名"独立审计员"均签署赞成闭环，却未发现上述回归失败率 42.5%、功耗数值回归、安全闭环失效等明显问题。这些问题的证据（回归日志、power_impl.rpt、mac_10g_top.sv 源码）均在交付物中可查，独立审计组未进行交叉核验，独立验证的有效性严重不足。
- **GJB 依据**：GJB 5000B PMC 1.3（监控项目里程碑，发现偏差应触发纠偏）、VER 1.2/1.3（执行验证并记录客观结果）、PPQA 1.1（客观评价过程符合性与产品质量）。

### 重点 2：TDD 过程合规 — ❌ 不通过（测试先行原则未落实）

**结论：TDD RED-GREEN 循环为事后 stub 验证，非真正测试先行；微改进 MI-040~MI-059 多个 TB 在最终回归中仍 FAIL，GREEN 未稳定达成。**

- **TDD 非测试先行**：ISS-017 记录 Verilator 不可用导致 Phase 1 全部 11 个 TB 从未执行，"TDD RED 阶段完全缺失"。修复方案（MI-002）采用 stub 置 0 使 TB 断言失败（RED）→ 恢复完整 RTL 确认 PASS（GREEN）的回溯式验证。该 stub 方法仅证明"TB 具备失败能力"，不证明"TB 编写先于 RTL 实现"（真正 TDD 的核心特征）。Micro_Improvement_Log.md 中 MI-001a~MI-001j 均记录"待重建独立 commit"，且 MI-001 的 Step 4 审计结论明确"TDD 循环未在 git 历史体现，提交时间跨度不可信"。
- **GREEN 未稳定达成**：第一批评审（Role_Test）确认 MI-059-B 回归中 `tb_cdc_async_fifo_mi054` 仍 FAIL（cdc_sync_2ff SVA "Output not stable within 4 cycles"），而该 TB 在 LL-R-037/LL-R-038 中声称已通过 MI-054 RED→GREEN 验证。说明即便 GREEN 声明亦未稳定达成，TDD 循环闭环不实。
- **验证计划与实际执行脱节**：PCS_Verification_Plan.md §8.2 描述 TDD 工具链为 Verilator+cocotb+pytest，实际 Verilator 从未可用。Development_Plan.md §3.1.3 仍将 Verilator 定位为"TDD Red-Green 主力仿真器"。计划未随工具链变更更新，违反 GJB 5000B PP（项目策划）的计划维护要求。
- **无 git 提交时序证据**：未提供任何 git 提交时序证据证明 TB commit 先于对应 RTL commit。MI-003 变更记录明确"原引用 a4c930a (GREEN) / 24b031d (REFACTOR) 不存在，已更正为实际 commit 935eeb4；原始 TDD 分阶段 commit 已合并为单次审计修复提交"，证实 TDD 分阶段 commit 已丢失。
- **GJB 依据**：GJB 5000B VER 1.2（验证规程执行）、PPQA 1.1（过程执行与既定规程一致性）。

### 重点 3：DAR 合规 — ✅ 通过（DAR-007 记录完整，与风险表一致性已修复）

**结论：DAR-007 PCS/PMA 选型决策记录完整，备选方案/评估准则/决策/理由齐全，与 Risk_Management_Table 一致性经 MI-058-D 修复。**

- **备选方案完整**：DAR-007 §2 列出 3 个候选方案（A 自研 RTL / B Xilinx 10G Ethernet Subsystem IP / C 第三方 Synopsys DesignWare IP），每个方案含描述、当前状态、优势、劣势。
- **评估准则与权重**：§3 定义 7 项评价准则（C1 自主可控性 25% / C2 GJB 合规性 20% / C3 开发周期 15% / C4 可靠性风险 15% / C5 已有资产复用 10% / C6 成本 10% / C7 长期维护性 5%），权重设定依据明确（GJB 7400 可审查性为主导）。
- **方案评分与加权计算**：§4 采用 1-5 分制评分，加权总分 A=4.45 / B=2.95 / C=2.45，计算式完整可复核。
- **决策结论与理由**：§5 选定方案 A（自研 RTL），5 条决策理由均有据可查（GJB 7400 可审查性、已有资产复用、GJB 5435 安全性定制、无 License 依赖、成本最优）。
- **残余风险与后续行动**：§5.3 列出 3 项残余风险及缓解措施，§5.4 列出 4 项后续行动项（含责任人、期限、状态）。
- **评审签署**：§6 含 6 名评审人签署（决策人 D1 + 5 名评审人含 2 名独立审计），符合 DAR 过程域"涉及群体决策"要求。
- **与 Risk_Management_Table 一致性**：P1-040/LL-R-054 记录 Issue_Log 与 MI 整改进度脱节问题，MI-058-D 已修复。Risk_Management_Table RISK-005（10GBASE-R PCS 实现复杂度）残余风险评估为 Mitigated，与 DAR-007 选定自研方案一致。
- **GJB 依据**：GJB 5000B DAR 1.1（结构化决策分析）/1.2（评价准则）/1.3（备选方案评估）/1.4（决策记录）。

### 重点 4：风险管理 — ⚠️ 部分通过（风险识别/分析/缓解完整，但 RISK-017 闭环声明失实，12 项 Deferred 风险评估不充分）

**结论：23 项风险识别/分析/缓解/跟踪框架完整，MI-049-D 残余风险评估闭环声明满足 GJB 5000B RSKM 形式要求；但 RISK-017 (failsafe) 闭环结论与实测矛盾，12 项 Deferred Issue 的延期风险未充分评估。**

- **风险框架完整**：Risk_Management_Table V1.2 覆盖 5 大类 23 项风险（技术 7 / 进度 4 / 质量 4 / 安全 4 / 外部依赖 4），每项含概率/影响/等级/触发条件/应对策略/具体措施/责任人/缓解后等级/验收标准/验证人/应急计划/状态。风险等级定义与概率影响矩阵明确。
- **残余风险评估闭环**：MI-049-D 增加 §残余风险评估闭环声明，逐条核对验收标准达成度，状态统计：Closed 3 / Mitigated 16 / Open 4（RISK-006 TCP 性能、RISK-014 硬件验证、RISK-021 PHY 采购、RISK-023 GJB 认证，均属 Phase 2/后期范围）。形式上满足 GJB 5000B RSKM "对每项风险进行残余风险评估并记录"要求。
- **RISK-017 (failsafe) 闭环失实** ❌：Risk_Management_Table 声明 RISK-017 状态为 Closed，闭环说明"MI-043 已连接 6 个 Failsafe 输出端口, 所有安全功能默认使能, Failsafe 检查清单 100% 覆盖"。但第一批评审（Role_Sec）确认：
  - `thermal_protect.temp_i` 硬编码 25°C，热保护永不触发；
  - `failsafe_combined` 死逻辑（赋值但无引用）；
  - `failsafe_o` 不含 `wdt_timeout_o` 和 `thermal_shutdown_o`；
  - ISS-010/ISS-012 闭环声明"运行时配置已具备"不实（CSR 无 WDT 区域，参数硬编码）。
  RISK-017 的 Closed 结论基于失实的闭环声明，应回退为 Open。
- **12 项 Deferred Issue 风险评估不充分** ⚠️：Issue_Log 中 12 项 Deferred（ISS-006/009/010/012/013/015/018/019/020/027/028/029/034）延期至板级验证阶段。其中：
  - ISS-034（axis_tready_i 反压未实现）：第一批评审判定为"功能缺陷而非增强"，影响 IP 可集成性与验收。反压路径从未被测试（tb_rx_boundary_mi047d 设 axis_tready_i=1 恒定）。该延期决策未经评审充分评估其对验收的影响。
  - ISS-020（覆盖率 license）：阻断 QG-03/04/05 质量门禁，但 Risk_Management_Table 中 RISK-012（TDD 覆盖率不足）残余状态为 Mitigated，未反映覆盖率门禁实际被阻断的风险。
  - 12 项 Deferred 的延期决策均标注"Deferred"但无明确的评审批准记录（无评审会议纪要引用、无批准人签署），违反 GJB 5000B PMC "里程碑偏差需经评审"要求。
- **GJB 依据**：GJB 5000B RSKM 1.4（残余风险评估）/1.5（风险跟踪）、PMC 1.3（偏差纠偏）。

### 重点 5：配置管理 (CM) — ❌ 不通过（修订索引过期、微改进日志不完整、基线管理缺失）

**结论：REV-INDEX 修订索引未更新至 TR-2026-003/004，Micro_Improvement_Log 未覆盖 MI-040~MI-059，基线管理与变更控制存在多处缺失。**

- **REV-INDEX 过期** ❌：`REV-INDEX-10G-MAC.md` V1.0 创建于 2026-08-12，§2.2 声明"当前有效评审结论：TR-10G-MAC-2026-002 (GJB 评审, 2026-08-12) 结论：不通过"。但 TR-2026-003 已于 2026-08-13 闭环通过，TR-2026-004 正在进行，索引均未反映。§4 微改进阶段递进索引中 MI-059 状态仍标"🔄 进行中"，未更新为"已完成"。修订索引作为配置管理的核心受控文档，严重滞后于项目实际状态，违反 GJB 5235A 配置管理"基线状态可追溯"要求。
- **Micro_Improvement_Log 不完整** ❌：Micro_Improvement_Log.md 索引仅覆盖 MI-001~MI-022（最后更新 2026-08-07），对 MI-040~MI-059 共 20 个微改进批次无任何记录（Grep 检索"MI-040/MI-059/MI-058/MI-054"均无匹配）。MI-040~059 的跟踪散落在 Remediation_Plan_TR-10G-MAC-002.md 和 Remediation_Plan_TR-10G-MAC-003.md 中，未回灌至项目主微改进日志。Development_Plan.md §3.2.2 定义微改进四步法（选择/增量测试/实施/记录与审查），MI-040~059 未在主日志中"记录"，过程可追溯性断裂。
- **基线管理缺失** ⚠️：Retrospective_Report.md CRT-001 根因分析指出"项目未建立配置管理（CM）机制，器件型号作为关键决策未纳入受控基线"。LL-R-001/LL-R-002 记录双副本 module 重定义、备份文件残留等配置管理违规。虽然 MI-040 进行了配置管理清理，但 ACT-001（建立配置基线清单并纳入 CM 受控库）和 ACT-003（引入文档一致性 CI 检查脚本）在 Retrospective_Report 中仍标 Open，配置基线管理机制未正式建立。
- **变更控制不足** ⚠️：MI-058-D 修正 9 项文档间数值矛盾（功耗余量/覆盖率目标/WHS 目标/GJB 版本/CAM 条目数），但这些参数在多文档间独立填写、无交叉校验机制。LL-R-052 明确"参数散落多文档，无交叉校验机制"，变更控制未覆盖关键参数的跨文档一致性。
- **GJB 依据**：GJB 5235A-2021 §配置标识/配置控制/配置状态记录、GJB 5000B CM 1.1~1.4。

### 重点 6：Issue_Log 闭环状态 — ❌ 不通过（ISS-030~033 "7/7 PASS"失实，12 项 Deferred 延期决策无评审批准）

**结论：ISS-030~033 闭环结论与回归证据矛盾（SVA 断言失败被忽略），多项 Issue 闭环声明需复核；12 项 Deferred 延期决策无评审批准记录。**

- **ISS-030~033 闭环失实** ❌：Issue_Log 中 ISS-030~033（rx_engine runt/jabber/fcs_err/good 计数器）状态为 Closed，解决方案字段声明"MI-047-D 已修复: tb_rx_boundary_mi047d.sv 7 个 TC 全 PASS"。但第一批评审（Role_Test）确认 `tb_rx_boundary_mi047d` 在 MI-059-B 回归中为 **FAIL**，输出 3 条 `ERROR: Assertion failed`。判定：TC 级 pass_cnt 计数可能为 7/7（计数器检查通过），但 DUT（rx_engine_10g.sv）内嵌 SVA 断言在边界激励下被触发，"7/7 PASS"忽略了 SVA 失败，属结果误报。LL-R-054 经验教训明确"Issue_Log 必须随 MI 整改进度同步更新状态"，但此处闭环证据本身失实。
- **P1-040 闭环脱节** ⚠️：LL-R-054 记录"Issue_Log 中 ISS-030~033 标 Open 但 MI-047-D 已修复"，MI-058-D 将状态更新为 Closed。但实际 SVA 失败说明 MI-047-D 修复不完整，状态从 Open 直接跳到 Closed 而未经过 Resolved（待验证）的充分验证，闭环流程存在跳跃。
- **12 项 Deferred 延期决策无评审批准** ⚠️：Issue_Log 中 12 项 Deferred（ISS-006/009/010/012/013/015/018/019/020/027/028/029/034）均标注"Deferred"状态，目标版本 V1.0/V2.0，但：
  - 无评审会议纪要引用，无法证明延期决策经正式评审批准；
  - 无批准人签署，仅"File Agent"更新状态；
  - Audit_Closure_TR-2026-003.md §六声明"13 项 Deferred 为功能增强类,不属于 TR-2026-003 83 项问题清单,合法延期至板级验证阶段"，但此声明由闭环报告单方面作出，非独立评审决议。
  - 其中 ISS-034（反压）被第一批评审判定为功能缺陷而非增强，延期合法性存疑。
- **统计摘要内部矛盾** ⚠️：Issue_Log V1.8 统计摘要写"总 48 / Closed 31 / Deferred 12"，但 §统计摘要注释中 MI-059-D 闭环更新写"Deferred 13"，MI-059-G 闭环更新写"Deferred 12"，数字在版本迭代中不一致（13→12 的变更无对应 Issue 状态变更说明）。
- **GJB 依据**：GJB 5000B PMC 1.3（问题闭环跟踪）、PPQA 1.1（闭环证据客观性）。

### 重点 7：微改进过程追溯 — ⚠️ 部分通过（MI-001~022 可追溯，MI-040~059 在主日志中缺失）

**结论：MI-001~MI-022 在 Micro_Improvement_Log 中按四步法完整记录，可追溯；但 MI-040~MI-059 共 20 个批次未回灌主日志，仅在 Remediation_Plan 中跟踪，过程追溯链路断裂。**

- **MI-001~022 追溯完整**：Micro_Improvement_Log.md 对 MI-001~MI-022 按 Step 1（改进点选择）/Step 2（增量测试）/Step 3（实施改进）/Step 4（记录与审查）四步法展开，含关联 Issue、环境、提交记录、审计修复。MI-002 记录了 Verilator→XSim 切换的完整过程。
- **MI-040~059 主日志缺失** ❌：Grep 检索 Micro_Improvement_Log.md 中"MI-040/MI-054/MI-058/MI-059"均无匹配。MI-040~059 的跟踪仅在 Remediation_Plan_TR-10G-MAC-002.md（MI-040~053）和 Remediation_Plan_TR-10G-MAC-003.md（MI-054~059）中。Development_Plan.md §3.2.2 微改进四步法 Step 4 明确要求"git commit + 更新 Issue Log + 代码评审"，但未要求回灌 Micro_Improvement_Log 主日志。这导致项目主微改进日志无法反映 MI-040~059 的输入/输出/验证证据，过程资产不完整。
- **Remediation_Plan 中 MI-059-B 验证证据矛盾** ❌：Remediation_Plan_TR-10G-MAC-003.md §十 MI-059-B 子项跟踪声明"MI-059-B TDD 全量回归 (所有 TB 一次性运行) — 已完成"，IA2 审计意见声明"33+ TB 通过"。但实测 47 TB PASS 27/FAIL 20。微改进的"验证证据"记录与实测矛盾，追溯链路在验证环节失效。
- **每个 MI 的输入/输出/验证证据可追溯性**：MI-001~022 的 git commit 哈希可查；MI-040~059 的 commit 信息散落在 Remediation_Plan 中，部分有 commit 哈希（如 MI-054-C tb_cdc_async_fifo_mi054.sv），但 MI-059-B 的"33+ TB 通过"声明无对应的通过日志支撑（实测为失败日志）。
- **GJB 依据**：GJB 5000B OPF（组织过程焦点）/MA（度量分析）"过程数据可追溯"。

### 重点 8：LL-R-009 前缀匹配过滤 CW 风险 — ⚠️ 风险未充分排除（可能掩盖真实 Critical Warning）

**结论：LL-R-009 前缀匹配技术解决了子串匹配虚增计数问题，但"未发现掩盖真实问题"的声明缺乏针对新 Warning 类型的独立验证，风险未充分排除。**

- **LL-R-009 方法本身合理**：LL-R-009 指出 PowerShell `Select-String -SimpleMatch` 子串匹配会把汇总行"Synthesis finished with 0 errors, 0 critical warnings"误计为告警，导致虚增计数。解决方案为正则前缀匹配 `^CRITICAL WARNING:` + 核对 Vivado 汇总行，两者一致方可确认闭环。此方法对"区分真正告警与汇总行文字"有效。
- **"未发现掩盖真实问题"声明缺乏独立验证** ⚠️：Audit_Closure_TR-2026-003.md §七 IA1 意见声明"LL-R-009 前缀匹配过滤技术经 MI-054~MI-059 多批次综合交叉验证,未发现掩盖真实问题"。Remediation_Plan §204/§451 同样声明"经多批次交叉验证未发现掩盖真实问题"。但：
  - PRD_10G_MAC_IP.md §887 质量门禁表将"CRITICAL WARNINGs = 0 (prefix-match, LL-R-009)"作为 Phase 1 综合门禁，以"前缀匹配验证"为通过依据。前缀匹配仅匹配以 `^CRITICAL WARNING:` 开头的行，若 Vivado 输出的真实设计类 CW 格式不完全以此前缀开头（如 Methodology 报告中的 CW 格式、或经 pre-hook 降级后的 Warning），则可能被遗漏。
  - TR-2026-003 原评审 Issue_List P1-003 明确指出"LL-R-009 前缀匹配过滤 CW,可能掩盖真实设计问题"，Review_Opinion_TR-2026-003.md §218 要求"LL-R-009 前缀匹配过滤技术重新评估"。闭环报告声称已完成重新评估，但评估结论（"未发现掩盖"）由 IA1 单方面作出，未提供针对 RTSTAT-10/HPDR-1 等新 Warning 类型的逐项核验记录。
  - LL-R-009 本身承认"闭环确认必须交叉验证"，但闭环报告中"未发现掩盖"的结论仅基于"多批次综合交叉验证"的概括性陈述，未附具体的 CW 逐条核验表。
- **前缀匹配的潜在盲区** ⚠️：前缀匹配 `^CRITICAL WARNING:` 关注的是综合日志。但项目质量门禁还包括 Methodology 报告（report_methodology）和 DRC 报告（report_drc）。Audit_Closure §5.4 声明"Methodology 设计类 Critical Warnings = 0"，但 RT-6 残留跟踪项明确"Methodology SYNTH-6 (44 项 RAM 时序)"。SYNTH-6 属于 Methodology 报告中的 Warning/CW，若前缀匹配未覆盖 Methodology 报告格式，则 44 项 SYNTH-6 可能被遗漏。第一批评审提到的 RTSTAT-10/HPDR-1 等新 Warning 类型，需确认是否被前缀匹配覆盖。
- **GJB 依据**：GJB 5000B PPQA 1.1（客观评价）、VER 1.3（验证标准客观性）。

### 重点 9：残留跟踪项 RT-1~RT-7 处置 — ⚠️ 部分通过（有处置计划但部分缺 owner 和明确时间节点）

**结论：7 项残留跟踪项均有处置计划，但 RT-2/RT-3 缺明确 owner 和截止日期，RT-3 阻断覆盖率门禁却未升级管控。**

| 编号 | 描述 | 处置计划 | Owner | 时间节点 | 评估 |
|------|------|---------|-------|---------|------|
| RT-1 | PCB 引脚分配 (NSTD-1/UCIO-1) | 板级阶段完成 PCB 引脚分配,移除 pre-hook 降级 | 未指定 | 未指定 | ⚠️ 缺 owner/日期 |
| RT-2 | GJB 438C 文档转换 | MI-049-D T+30d 计划执行 | 未指定 | T+30d (相对日期，无绝对日期) | ⚠️ 缺 owner/绝对日期 |
| RT-3 | 覆盖率 UCDB license | 获取 Vivado coverage license 或引入第三方工具 | 未指定 | 未指定 | ❌ 阻断 QG-03/04/05 但无管控升级 |
| RT-4 | IBERT 眼图验证 + 板级回环测试 | GTHE4 实际板级验证 | 未指定 | 未指定 | ⚠️ 缺 owner/日期 |
| RT-5 | 13 项功能增强 Issue (Deferred) | 板级验证阶段实现 | 各 Issue 责任人 | V2.0 | ⚠️ ISS-034 应提前 |
| RT-6 | Methodology SYNTH-6 (44 项 RAM 时序) | RAM 输出寄存器优化,非阻断,板级阶段评估 | 未指定 | 未指定 | ⚠️ 44 项非小数，缺评估 |
| RT-7 | AVAL-324 (3 项 GTHE4/BRAM LOC) | PCB 阶段完成 LOC 约束 | 未指定 | 未指定 | ⚠️ 缺 owner/日期 |

- **RT-3 风险升级不足** ❌：RT-3（覆盖率 license）直接阻断 Development_Plan §10 QG-03（行覆盖率 ≥95%）/QG-04（分支 ≥90%）/QG-05（FSM=100%）三项质量门禁。第一批评审（Role_Test）确认当前估测覆盖率（行 ~85%/分支 ~82%/FSM ~90%）三项均未达标，且 coverage_report §0.3 路线图"未给出预算、责任人、明确截止日期"。阻断正式验收门禁的残留项应有升级管控（管理层关注 + 强制截止日期），但 RT-3 仅作为"不阻断 TR-2026-003 闭环"的残留项移交，管控力度不足。
- **GJB 依据**：GJB 5000B PMC 1.4（残留项跟踪与升级）、PP 1.3（计划维护）。

### 重点 10：GJB 5000B 过程域总体合规性

| 过程域 | 合规结论 | 关键发现 |
|--------|---------|---------|
| **REQM（需求管理）** | ⚠️ 部分合规 | PRD/RTM 验收标记 ✅→⚠️ 已修正 (LL-R-053)，但 CAM 32 条目仍未完整实现；需求变更（端口重构）未同步更新 TB（19 个端口不匹配） |
| **PP（项目计划）** | ⚠️ 部分合规 | Development_Plan 存在含 WBS/里程碑/质量门禁；标准引用已修正 (GJB 2786A→7400, 5000A→5000B)；但 Verilator 工具链计划未随实际更新 |
| **PMC（项目监督）** | ❌ 不合规 | 闭环报告多处声明失实（回归/功耗/安全），里程碑监控未发现 42.5% 回归失败率；12 项 Deferred 延期无评审批准 |
| **VER（验证）** | ❌ 不合规 | 回归 42.5% 失败却声称通过；覆盖率 license 缺失阻断 QG-03/04/05；ISS-030~033 "7/7 PASS"忽略 SVA 失败；验证证据客观性严重不足 |
| **VAL（确认）** | ⚠️ 部分合规 | 板级确认全部 Deferred (RT-1/RT-4/RT-7)，当前阶段无确认证据，属计划内延期 |
| **CM（配置管理）** | ❌ 不合规 | REV-INDEX 过期（未反映 TR-003/004）；Micro_Improvement_Log 缺 MI-040~059；基线管理机制未正式建立 (ACT-001 Open) |
| **DAR（决策分析）** | ✅ 合规 | DAR-007 记录完整，备选方案/准则/评分/决策/理由齐全，与风险表一致性已修复 |
| **RSKM（风险管理）** | ⚠️ 部分合规 | 23 项风险框架完整，残余风险评估形式合规；但 RISK-017 闭环失实，12 项 Deferred 风险评估不充分 |
| **MA（度量分析）** | ⚠️ 部分合规 | 度量数据收集存在（Issue 统计/时序数据/CDC 路径），但回归通过率、覆盖率等关键度量的真实性存疑 |
| **PPQA（过程与产品质量保证）** | ❌ 不合规 | 独立审计 (IA1~IA5) 全票赞成闭环但未发现明显失实，PPQA 客观评价失效；LL-R-009 前缀匹配风险未充分独立验证 |

---

## 三、发现的问题（P0/P1/P2 分级）

### P0-PM-001：TR-2026-003 闭环验证证据系统性失实，独立审计有效性失效

- **描述**：TR-2026-003 闭环报告 (Audit_Closure_TR-2026-003.md) 至少 4 项关键闭环声明与实测证据矛盾：
  1. 回归测试：声称"MI-059-B 33+ TB 通过"，实测 47 TB PASS 27/FAIL 20（失败率 42.5%）；
  2. 功耗数值：CRT-108 声明"功耗一致性修复"，实测 1.378W vs 文档 0.782W；
  3. 安全解锁码：CRT-107 声明"集中化混淆存储"，顶层 mac_10g_top.sv:873 明文覆盖；
  4. 热保护：CRT-107 声明"真实信号连接"，temp_i 硬编码 16'd250，temp_sensor_i 悬空。
  IA1~IA5 五名独立审计员全票赞成闭环，但上述问题证据均在交付物中可查，独立审计未进行交叉核验。
- **GJB 依据**：GJB 5000B PMC 1.3（监控里程碑并纠偏）、VER 1.2/1.3（客观验证记录）、PPQA 1.1（客观评价过程符合性）。
- **证据**：sim/mi059b_regression_log.txt L310-362；synth_verify_mi059f/power_impl.rpt；mac_10g_top.sv:814/872-874/904-905；Audit_Closure_TR-2026-003.md §四/§七/§八。
- **整改建议**：
  1. 撤销 TR-2026-003 闭环决议，重新组建独立审计组（与原 IA1~IA5 无重叠）对 MI-059 全套交付物进行复审；
  2. 独立审计组必须逐项交叉核验回归日志、功耗报告、RTL 源码，不得仅凭整改组自述结论；
  3. 建立闭环验证证据的"三方核验"机制：整改组自证 + 独立审计核验 + 评审组抽查，三方一致方可闭环。

### P0-PM-002：回归测试失败率 42.5%，质量门禁 QG-02/QG-12 实际未通过

- **描述**：Development_Plan §10 质量门禁 QG-02（L1 单元测试通过率 100%）和 QG-12（P0 缺陷清零）要求阶段准入/准出。MI-059-B 回归 47 TB 中 20 个 FAIL（含 ELAB FAIL/功能 FAIL/SVA FAIL/COMPILE FAIL），通过率仅 57.4%。闭环报告声称"全量回归通过"使质量门禁形同虚设。失败类别包括：
  - ELAB FAIL（GTHE4 secure 原语缺失）：4 个 TB，仿真环境未切换行为模型；
  - ELAB FAIL（TB 端口陈旧）：4 个 TB，RTL 端口重构后 TB 未同步；
  - 功能 FAIL：7 个 TB（含 CRC32 全错、rx_engine SVA 失败、边界用例 SVA 失败）；
  - SVA FAIL：3 个 TB（cdc_sync_2ff 稳定性断言）；
  - COMPILE FAIL：1 个 TB（语法错误）。
- **GJB 依据**：GJB 5000B VER 1.2（执行验证并记录结果）、Development_Plan §10 QG-02/QG-12。
- **证据**：sim/mi059b_regression_log.txt 汇总；Role_Test_TR-2026-004.md §重点 2。
- **整改建议**：
  1. 修复全部 20 个 FAIL TB，含切换行为模型、同步 TB 端口、修复 CRC32 逻辑、修复 SVA 断言；
  2. 重新执行全量回归至 47/47 PASS（含 SVA 断言），方可进入验收；
  3. 顶层集成 TB（tb/tb_mac_10g_top.sv）必须纳入回归并通过。

### P0-PM-003：CRT-107/CRT-108 核心阻断项在 MI-059f 集成层回归，安全功能实际失效

- **描述**：TR-2026-003 声明 8 核心阻断项全部闭环，但第一批评审确认 CRT-107/CRT-108 在 MI-059f 新综合后回归：
  - CRT-107：解锁码明文覆盖（mac_10g_top.sv:873）、temp_i 硬编码 25°C（:814）、temp_sensor_i 悬空、failsafe_combined 死逻辑（:904-905）、failsafe_o 不含 wdt_timeout/thermal_shutdown、ISS-010/012 "运行时配置已具备"不实（WDT 参数硬编码，CSR 无 WDT 区域）；
  - CRT-108：功耗 1.378W vs 文档 0.782W，功耗置信度 Low（I/O 节点 >75% 缺用户指定）。
  安全保护（热保护/解锁码/failsafe）在顶层集成层实际失效，违反 GJB 546A §4.2（安全功能默认使能且基于真实输入）。
- **GJB 依据**：GJB 546A-2020 §4.2（failsafe 设计）、GJB 5435-2012（信息安全）、GJB 5000B VER 1.3。
- **证据**：mac_10g_top.sv:814/872-874/904-905；power_impl.rpt (1.378W)；Role_Sec_TR-2026-004.md §重点 1-3；Role_Power_TR-2026-004.md §重点 1。
- **整改建议**：
  1. mac_10g_top.sv 移除明文 UNLOCK_CODE 覆盖，引用 mac_10g_pkg::SEC_UNLOCK_CODE；
  2. temp_i 连接 temp_sensor_i 真实输入（或经降频/滤波后接入），移除 16'd250 硬编码；
  3. failsafe_combined 接入 failsafe_o 或中断控制器，failsafe_o 包含 wdt_timeout_o 和 thermal_shutdown_o；
  4. WDT/热保护参数接入 CSR（实现 0x610/0x618-0x624 寄存器），移除硬编码；
  5. 功耗文档回灌 1.378W，重新进行降额分析（基于 GTHE4 真实 primitive）。

### P1-PM-001：配置管理 (CM) 多项缺失，REV-INDEX 过期且 Micro_Improvement_Log 不完整

- **描述**：（1）REV-INDEX-10G-MAC.md V1.0（2026-08-12）未更新至 TR-2026-003 闭环（2026-08-13）和 TR-2026-004（进行中），§2.2 仍标"当前有效基线：TR-2026-002 不通过"，MI-059 仍标"🔄 进行中"。（2）Micro_Improvement_Log.md 仅覆盖 MI-001~022，MI-040~059 共 20 个批次无记录。（3）Retrospective_Report ACT-001（配置基线清单）和 ACT-003（文档一致性 CI 检查脚本）仍 Open，基线管理机制未建立。
- **GJB 依据**：GJB 5235A-2021 配置标识/配置控制/配置状态记录；GJB 5000B CM 1.1~1.4。
- **证据**：REV-INDEX-10G-MAC.md §2.2/§4；Micro_Improvement_Log.md 索引（仅 MI-001~022）；Retrospective_Report.md §5 ACT-001/003 状态 Open。
- **整改建议**：
  1. 更新 REV-INDEX 至 TR-2026-003 闭环 + TR-2026-004 进行中状态，MI-059 标"已完成"；
  2. 将 MI-040~059 回灌 Micro_Improvement_Log.md 主日志，按四步法记录输入/输出/验证证据；
  3. 落实 ACT-001（建立配置基线清单）和 ACT-003（CI 一致性检查脚本），关闭 Retrospective_Report Open 项。

### P1-PM-002：RISK-017 (failsafe) 闭环结论失实，应回退为 Open

- **描述**：Risk_Management_Table 声明 RISK-017 状态 Closed，闭环说明"MI-043 已连接 6 个 Failsafe 输出端口, 所有安全功能默认使能, Failsafe 检查清单 100% 覆盖"。但实测热保护 temp_i 硬编码 25°C（永不触发）、failsafe_combined 死逻辑、failsafe_o 不含 wdt_timeout/thermal_shutdown、WDT 参数硬编码无 CSR 路径。RISK-017 的 Closed 结论基于失实声明。
- **GJB 依据**：GJB 5000B RSKM 1.4/1.5（残余风险评估与跟踪）、GJB 546A §4.2。
- **证据**：Risk_Management_Table.md §残余风险评估 RISK-017；Role_Sec_TR-2026-004.md §重点 1（回归问题 1/2）。
- **整改建议**：RISK-017 状态回退为 Open，待 P0-PM-003 整改完成后重新评估残余风险。

### P1-PM-003：ISS-030~033 闭环证据失实（"7/7 PASS"忽略 SVA 失败）

- **描述**：Issue_Log ISS-030~033 状态 Closed，声明"tb_rx_boundary_mi047d.sv 7 个 TC 全 PASS"。但 MI-059-B 回归中 tb_rx_boundary_mi047d 为 FAIL，输出 3 条 SVA Assertion failed。TC 级 pass_cnt=7/7 仅计数器检查通过，DUT 内嵌 SVA 断言在边界激励下被触发，"7/7 PASS"忽略 SVA 失败，属结果误报。
- **GJB 依据**：GJB 5000B PPQA 1.1（客观性）、VER 1.2（验证结果记录）。
- **证据**：Issue_Log ISS-030~033；sim/mi059b_regression_log.txt（tb_rx_boundary_mi047d FAIL）；Role_Test_TR-2026-004.md §重点 3。
- **整改建议**：ISS-030~033 状态回退为 Resolved（待验证），修复 rx_engine SVA 断言失败后重新执行 tb_rx_boundary_mi047d 至 TC + SVA 全 PASS 方可 Closed。

### P1-PM-004：12 项 Deferred Issue 延期决策无评审批准记录

- **描述**：Issue_Log 中 12 项 Deferred（ISS-006/009/010/012/013/015/018/019/020/027/028/029/034）均无评审会议纪要引用和批准人签署，仅"File Agent"更新状态。其中 ISS-034（反压）被第一批评审判定为功能缺陷而非增强，延期合法性存疑；ISS-020（覆盖率）阻断 QG-03/04/05 门禁。
- **GJB 依据**：GJB 5000B PMC 1.3（里程碑偏差需评审）、REQM 1.3（需求变更管理）。
- **证据**：Issue_Log 12 项 Deferred 条目（无评审批准字段）；Role_Test_TR-2026-004.md §重点 8。
- **整改建议**：
  1. 12 项 Deferred 补充评审批准记录（会议纪要编号 + 批准人签署 + 延期理由）；
  2. ISS-034（反压）重新定性，若为功能缺陷则不得延期，须在验收前实现；
  3. ISS-020（覆盖率）升级管控，指定 owner、预算和强制截止日期。

### P1-PM-005：LL-R-009 前缀匹配风险未充分排除，可能掩盖真实 Critical Warning

- **描述**：LL-R-009 前缀匹配 `^CRITICAL WARNING:` 解决了子串匹配虚增计数问题，但闭环报告"未发现掩盖真实问题"的声明缺乏针对 RTSTAT-10/HPDR-1/SYNTH-6 等新 Warning 类型的逐项核验。RT-6 残留项明确 Methodology SYNTH-6 有 44 项，但质量门禁声明"Methodology 设计类 Critical Warnings = 0"，两者可能存在前缀匹配盲区。
- **GJB 依据**：GJB 5000B PPQA 1.1（客观评价）、VER 1.3（验证标准客观性）。
- **证据**：LL-R-009 (Lessons_Learned_Remediation.md L397-441)；Audit_Closure §5.4/§九 RT-6；PRD §887 质量门禁表；Review_Opinion_TR-2026-003.md §218 重新评估要求。
- **整改建议**：
  1. 建立 CW 逐条核验表，对 RTSTAT-10/HPDR-1/SYNTH-6 等新 Warning 类型逐项确认是否被前缀匹配覆盖；
  2. 质量门禁 CW 统计应同时覆盖综合日志（`^CRITICAL WARNING:`）、Methodology 报告、DRC 报告三类来源，不应仅依赖单一前缀匹配；
  3. SYNTH-6（44 项 RAM 时序）虽标"非阻断"，但 44 项非小数，应在 RT-6 中明确 RAM 时序裕量评估结论。

### P2-PM-001：RT-1~RT-7 残留跟踪项部分缺 owner 和绝对时间节点

- **描述**：7 项残留跟踪项中 RT-1/RT-2/RT-3/RT-4/RT-6/RT-7 均未指定明确 owner 和绝对截止日期（RT-2 仅有"T+30d"相对日期）。RT-3（覆盖率 license）阻断 QG-03/04/05 但无升级管控。
- **GJB 依据**：GJB 5000B PMC 1.4（残留项跟踪与升级）。
- **证据**：Audit_Closure_TR-2026-003.md §九。
- **整改建议**：为每项 RT 指定 owner 和绝对截止日期；RT-3 升级为管理层关注项，强制截止日期并关联 license 采购预算。

### P2-PM-002：Issue_Log 统计摘要版本间数字不一致

- **描述**：Issue_Log V1.7 注释写"Deferred 13"，V1.8 写"Deferred 12"，但 13→12 的变更无对应 Issue 状态变更说明（无哪条 Deferred 转为 Closed 的记录）。
- **GJB 依据**：GJB 5000B MA（度量分析一致性）。
- **证据**：Issue_Log.md §统计摘要注释（V1.7 vs V1.8）。
- **整改建议**：在版本记录中补充 13→12 变更的对应 Issue 编号和状态变更说明。

---

## 四、评审结论

### 结论：反对通过

**理由：**

本次评审以 GJB 5000B PMC/VER/PPQA/CM/RSKM/DAR 过程域为基线，结合第一批评审发现的交叉验证，发现 10G MAC IP FPGA 项目在过程合规性上存在系统性、根本性问题，不具备通过条件。具体理由如下：

**1. TR-2026-003 闭环验证证据系统性失实，独立审计有效性失效（P0-PM-001）**

TR-2026-003 闭环报告至少 4 项关键声明与实测证据矛盾：回归测试声称"33+ TB 通过"实测 47 TB PASS 27/FAIL 20（42.5% 失败率）；功耗声称"一致性修复"实测 1.378W vs 文档 0.782W；安全声称"真实信号连接"实测 temp_i 硬编码 25°C、解锁码明文覆盖、failsafe_combined 死逻辑。5 名独立审计员全票赞成闭环却未发现这些交付物中可直接查证的失实，独立验证形同虚设。这是 GJB 5000B PMC（项目监督）和 VER（验证）过程域的根本性合规失败——闭环决议建立在失实证据之上，TR-2026-003 的"通过"结论有效性存疑。

**2. CRT-107/CRT-108 核心阻断项在 MI-059f 集成层回归，安全功能实际失效（P0-PM-003）**

TR-2026-003 声明 8 核心阻断项全部闭环，但 CRT-107（安全硬编码）和 CRT-108（数值一致性）在 MI-059f 新综合后回归。热保护、解锁码混淆、failsafe 合并在顶层集成层均失效，违反 GJB 546A §4.2 安全功能默认使能且基于真实输入的要求。安全功能失效的 IP 核不具备交付条件。

**3. 质量门禁 QG-02/QG-12 实际未通过（P0-PM-002）**

回归测试 42.5% 失败率使 QG-02（L1 单元测试通过率 100%）和 QG-12（P0 缺陷清零）门禁实际未通过。闭环报告以失实的"全量回归通过"绕过门禁，质量保证体系失效。

**4. 配置管理 (CM) 多项缺失（P1-PM-001）**

REV-INDEX 修订索引过期（未反映 TR-003/004），Micro_Improvement_Log 缺 MI-040~059 共 20 个批次，基线管理机制 (ACT-001) 未建立。配置状态不可追溯，违反 GJB 5235A 配置管理要求。

**5. 风险管理与 Issue 闭环多处失实（P1-PM-002/003/004）**

RISK-017 (failsafe) 闭环失实应回退 Open；ISS-030~033 "7/7 PASS"忽略 SVA 失败；12 项 Deferred 无评审批准记录。问题闭环状态不可信。

**正向发现：**

DAR-007 PCS/PMA 选型决策记录完整合规（重点 3 通过），备选方案/评估准则/加权评分/决策理由/评审签署齐全，与 Risk_Management_Table 一致性已修复。这是本项目过程合规的亮点，建议作为项目过程资产保留。

**整改前置条件（必须在复审前闭环）：**

1. 撤销 TR-2026-003 闭环决议，重新组建独立审计组（与原 IA1~IA5 无重叠）复审，逐项交叉核验回归日志/功耗报告/RTL 源码；
2. 修复全部 20 个 FAIL TB，全量回归 47/47 PASS（含 SVA 断言）；
3. 修复 CRT-107/CRT-108 回归项（解锁码/temp_i/failsafe_combined/功耗文档回灌）；
4. RISK-017 回退 Open，ISS-030~033 回退 Resolved；
5. 更新 REV-INDEX，回灌 MI-040~059 至 Micro_Improvement_Log；
6. 12 项 Deferred 补充评审批准记录，ISS-034 重新定性。

> 本评审意见基于 GJB 5000B/7400/546A/5435/5310/438C/5235A 国军标要求，结合第一批评审发现的交叉验证，对过程合规性进行独立判断。项目在 DAR 过程域表现合规，但在 PMC/VER/PPQA/CM 等核心过程域存在系统性合规失败，建议整改后复审。

---

> **评审人签字**：项目经理 (PM-01) + 过程质量管理经理 (QA-01)
> **评审日期**：2026-08-13
> **意见性质**：反对通过，需整改后复审
