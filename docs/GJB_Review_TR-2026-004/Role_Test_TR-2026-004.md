# TR-2026-004 评审意见 — FPGA测试工程师

> **评审项**: TR-2026-004
> **评审角色**: FPGA测试工程师
> **评审日期**: 2026-08-13
> **评审依据**: GJB 7400-2012、GJB 5000B、GJB 438C、GJB 5310、GJB 546A
> **被审项目**: 10G MAC IP FPGA 实现项目（MI-059-B 阶段产出物）
> **前序评审**: TR-2026-003 已于 2026-08-13 闭环通过，RT-3（覆盖率 license）为残留跟踪项

---

## 一、评审范围

本次评审以 GJB 5000B 验证（VER）过程域、过程与产品质量保证（PPQA）过程域为主线，结合 GJB 438C 可追溯性要求，对 10G MAC IP FPGA 项目的测试产出物进行符合性审查。评审对象覆盖以下证据链：

| 类别 | 评审对象 | 路径 |
|------|---------|------|
| 覆盖率报告 | coverage_report_phase5.md | docs/ |
| 验证计划 | PCS_Verification_Plan.md / Detailed_Design.md | docs/ |
| 质量门禁 | Development_Plan.md §10（QG-03/04/05/06/07） | docs/ |
| 代表性 TB | tb_rx_boundary_mi047d / tb_axi_lite_mi056 / tb_cdc_async_fifo_mi054 / tb_pcs_block_sync_mi058c6 / tb_pcs_pma_tx_cdc_mi058 / tb_stats_cdc_bridge_mi058c5 / tb_pma_cdc_mi058c2 / tb_pcs_64b66b_enc / tb_pcs_64b66b_dec / tb_mac_10g / tb/tb_mac_10g_top | sim/、tb/ |
| 回归证据 | mi059b_regression_log.txt / run_regression_mi059b.ps1 | sim/ |
| Lint 检查 | run_lint_check.tcl | sim/ |
| Issue 跟踪 | Issue_Log.md | docs/ |

评审重点按任务书要求覆盖 9 项：覆盖率 license 替代方案合规性、回归完整性、边界用例覆盖、TDD 过程合规、TB 质量、日志归档、Lint 检查、Deferred 测试项、negedge 驱动规范（LL-R-017）。

---

## 二、GJB 合规性检查（重点 1–9 逐项结论）

### 重点 1：覆盖率 license 缺失替代方案合规性（RT-3 残留项）

**结论：不满足 GJB 5000B QG-03/04/05 质量门禁要求，RT-3 未闭环。**

- coverage_report_phase5.md §0 明确声明：当前环境为 Vivado 2020.2 WebPACK，**缺少 coverage license**，无法生成 UCDB 代码覆盖率数据。Development_Plan.md §10 质量门禁定义为：QG-03 行覆盖率 ≥95%（L1）、QG-04 分支覆盖率 ≥90%（L1）、QG-05 FSM 覆盖率 =100%。
- 替代方法采用"RTL 结构分析 + 仿真通过率"二层估测，估测精度自述为 ±10%（行）/±15%（分支）/±5%（FSM）。估测结果为行 ~85%、分支 ~82%、FSM ~90%，**三项均未达标**。
- GJB 5000B VER 过程域要求验证证据须**客观、可重复、可追溯**。RTL 结构分析依赖 Python parser 与人工 TB 激励映射，属主观推断，无 UCDB 二进制证据支撑，不可由独立第三方重复复现，不构成客观验收证据。
- §0.3 覆盖率收集路线图将精确覆盖率推迟至"中期采购 Vivado Design Edition license"与"长期引入 QuestaSim/VCS"，但**未给出预算、责任人、明确截止日期**，属于开放承诺，闭环风险高。
- ISS-020 状态保持 Open/Deferred，与 RT-3 一致未关闭。
- **GJB 依据**：GJB 5000B VER 1.2/1.3（验证规程与标准）、PPQA 1.1（客观评价过程符合性）。

### 重点 2：回归测试完整性

**结论：回归未通过，证据与"33+ TB 通过"声明严重矛盾，完整性不足。**

- mi059b_regression_log.txt 汇总明确：**Total TBs: 47，PASS: 27，FAIL: 20**（失败率 42.5%），与任务书所述"MI-059-B 全量回归 33+ TB 通过"完全不符。
- 失败按类别分布：
  - **ELAB FAIL（GTHE4/IBUFDS_GTE4 secure 原语缺失）**：tb_pcs_pma_wrapper、pcs_pma_wrapper_tb、tb_mac_10g_fullchain（出现 3 次）、tb_pma_gtys_wrapper。根因为 pma_gtye4_real.sv 实例化真实 GTHE4_CHANNEL/GTHE4_COMMON/IBUFDS_GTE4 原语，XSim 无 secure IP 行为模型；回归脚本虽加 `-L unisims -L unimacro` 仍无法解析。仿真环境应切用 pma_gtys_behavioral.sv 行为模型而未切。
  - **ELAB FAIL（TB 端口不匹配，TB 陈旧）**：tb_mac_10g（19 个端口不存在，如 stats_snapshot_i/stats_clear_i/rx_good_cnt_o/addr_type_o 等）、tb_tx_engine_10g（pad_enable_i）、tb_rx_debug（axis_tready_i）、tb_mdio_master_45（wr_protect_en_i）。表明 RTL 端口已重构而 TB 未同步更新。
  - **功能 FAIL**：tb_crc32_chk_10g（4/5 失败，正确 FCS 被误判 fail）、tb_crc32_gen_10g（4/4 失败，CRC 值全错）、tb_rx_engine_10g（unexpected fcs_err/frame_err + assertion）、tb_vlan_tag_10g（length mismatch）、tb_pma_reset_controller（PMA_RST 脉冲 24 cycles < min 32）、phy_adapt_10g_tb（9 PASS/1 FAIL）、**tb_rx_boundary_mi047d（3 个 SVA assertion failed）**。
  - **SVA FAIL（cdc_sync_2ff "Output not stable within 4 cycles"）**：tb_cdc_async_fifo_mi054、tb_pcs_pma_tx_cdc_mi058、tb_pma_cdc_mi058c2。
  - **COMPILE FAIL**：tb_min（syntax error near '"'）。
- 回归脚本覆盖范围：扫描 sim/tb_*.sv 及 sim 子目录共 47 TB，但 **tb/tb_mac_10g_top.sv（独立顶层集成 TB）未纳入回归**，且与 sim/tb_mac_10g.sv 端口视图互相矛盾（详见重点 5），顶层集成验证事实上未执行。
- coverage_report_phase5.md §1.1 声称"模块级 56/56 TC 100% PASS"，仅统计 pcs_gearbox/pcs_ber_monitor/pcs_rx_elastic_buffer/pcs_pma_wrapper/phy_adapt_10g 五个 TB。但回归日志显示其中 **pcs_pma_wrapper（ELAB FAIL）与 phy_adapt_10g_tb（FAIL）实际失败**，"100% PASS"结论失实。
- **GJB 依据**：GJB 5000B VER 1.2（执行验证并记录结果）、PMC 1.3（监控项目里程碑，回归失败应触发纠偏）。

### 重点 3：边界用例覆盖

**结论：边界覆盖不完整，且现有 7 个 TC 实际未通过（SVA 失败），"7/7 PASS"声明不可靠。**

- tb_rx_boundary_mi047d.sv 定义 7 TC：runt(<64B)/jabber(>1518B)/fcs_err/good(64B)/PAUSE/VLAN/计数累加。
- 回归日志：**tb_rx_boundary_mi047d : FAIL**，输出 3 条 `ERROR: Assertion failed`。Issue_Log ISS-030~033 声称"tb_rx_boundary_mi047d.sv 7 个 TC 全 PASS"，与回归证据矛盾。判定：TC 级 pass_cnt 计数可能为 7/7（计数器检查通过），但 DUT（rx_engine_10g.sv）内嵌 SVA 断言在边界激励下被触发，说明 RTL 在边界场景下违反其自身断言约束。"7/7 PASS"忽略了 SVA 失败，属结果误报。
- IEEE 802.3 要求的边界场景缺失项：
  - **奇数字节对齐**：所有 TC 均以 64-bit 整 beat 发送（tkeep 全 1），未测试非 8 字节整数倍帧（如 65/67/71 字节）的 tkeep 边界与帧尾对齐。
  - **CRC/帧长精确边界**：TC-2 用 1600B 测 jabber，未测试恰好 1518B（max_frame_len）与 1519B（越界 1 字节）的精确阈值边界；未测试 63B vs 64B 最小帧精确边界。
  - **VLAN**：仅单层 0x8100 标签，未覆盖 Q-in-Q 双标签、PCP/DEI 字段、VLAN 剥离/插入边界。
  - **IFG 最小值（12B）边界**、**FCS 跨 beat 边界**：均未覆盖。
- **GJB 依据**：GJB 5000B VER 1.1（选定验证方法覆盖需求）、IEEE 802.3 Clause 46/49 边界合规。

### 重点 4：TDD 过程合规

**结论：TDD RED-GREEN 证据为事后 stub 验证，非真正测试先行，合规性弱。**

- ISS-017 记录：Verilator 不可用导致 Phase 1 全部 11 TB 从未执行，"TDD RED 阶段完全缺失"。修复方案为切换 XSim + 创建 sim/tdd_cycle.py，以"stub 置 0 使 TB 断言失败（RED）→ 恢复完整 RTL 确认 PASS（GREEN）"实现循环。
- 该 stub 方法仅证明"TB 具备失败能力"，**不证明 TB 编写先于 RTL 实现**（真正 TDD 的核心特征），属回溯式 RED 验证。
- 多个 TB 头注释标注 RED/GREEN 预期（如 tb_axi_lite_mi056 标注 TC1/TC2 当前 RTL FAIL、GREEN 后全 PASS；tb_cdc_async_fifo_mi054 标注"RED: 组合 empty/full → FAIL"）。但当前回归中 tb_cdc_async_fifo_mi054 仍 FAIL（cdc_sync_2ff SVA），说明即便 GREEN 声明亦未稳定达成。
- PCS_Verification_Plan.md §8.2 描述 TDD 工具链为 Verilator+cocotb+pytest，实际 Verilator 从未可用 → **验证计划与实际执行脱节**，计划未随工具链变更更新。
- 未提供 git 提交时序证据证明 TB commit 先于对应 RTL commit。
- **GJB 依据**：GJB 5000B VER 1.2、PPQA 1.1（过程执行与既定规程一致性）。

### 重点 5：TB 质量

**结论：自检查机制普遍具备，但 SVA 与 covergroup 普遍缺失，部分 TB 无超时保护，顶层集成 TB 不可用。**

- **SVA 断言**：所查 11 个 TB 均未在 TB 层编写 SVA（DUT 内 SVA 部分在 `ifdef XSIM` 内，且恰为边界/CDC TB 触发失败的主因）。PCS_Verification_Plan §2.3 要求"Protocol Assertions 实时"与 Dev_Plan §3.1.3"无 SVA 的模块不得进入集成阶段"，未落实。
- **自检查机制**：tb_rx_boundary_mi047d、tb_axi_lite_mi056、tb_cdc_async_fifo_mi054、tb_pcs_64b66b_enc/dec、tb_pcs_block_sync_mi058c6、tb_pcs_pma_tx_cdc_mi058、tb_stats_cdc_bridge_mi058c5、tb_mac_10g、tb_mac_10g_top 均有 pass/fail 计数与汇总，合规。
- **覆盖率收集点**：coverage_report §0.2 自述"TB 中未实例化 covergroup"，功能覆盖率 100% 目标（QG 外但 PCS_Verification_Plan §7.1 要求）无任何收集机制。
- **超时看门狗**：tb_rx_boundary_mi047d✓、tb_axi_lite_mi056✓、tb_cdc_async_fifo_mi054✓、tb_pcs_pma_tx_cdc_mi058✓、tb_stats_cdc_bridge_mi058c5✓、tb_pma_cdc_mi058c2✓、tb_mac_10g_top✓；**tb_pcs_64b66b_enc✗、tb_pcs_64b66b_dec✗、tb_pcs_block_sync_mi058c6✗**（无超时保护，存在死锁风险）。
- **顶层集成 TB 矛盾**：sim/tb_mac_10g.sv 与 tb/tb_mac_10g_top.sv 对 mac_10g_top 采用两套互不兼容的端口视图（前者用扁平 stats/control 端口 → ELAB FAIL；后者用 AXI-Stream+GTY+独立时钟）。前者陈旧不可用，后者未纳入回归，**顶层集成验证实际未执行任何通过证据**。
- **GJB 依据**：GJB 5000B VER 1.1/1.2、GJB 438C 可追溯性。

### 重点 6：仿真日志归档（ISS-025）

**结论：ISS-025 仅部分落实。**

- ISS-025 要求：创建 sim/logs/ 目录，每次仿真输出 sim/logs/{module}_sim.log，并纳入版本控制。
- 实际：sim/logs/ 目录仅含 **2 个文件**（cdc_sync_2ff_sim.log、reset_sync_sim.log）。MI-059-B 回归输出为单文件汇总 sim/mi059b_regression_log.txt，非 per-module 归档；47 个 TB 中 45 个无独立归档日志。
- **GJB 依据**：GJB 5000B VER 1.2（记录验证结果）、GJB 438C 可追溯性。

### 重点 7：Lint 检查

**结论：0 ERROR 结论对所测维度（语法/综合）可靠，但作为唯一 Lint 门禁不充分。**

- run_lint_check.tcl 三层方法：Layer1 xvlog 语法、Layer2 synth_design 综合期、Layer3 report_methodology。门禁判据为 Layer1 ERROR==0 且 Layer2 ERROR==0。
- 统计 CRITICAL WARNING/WARNING 数量但**未设门禁阈值**；report_cdc 生成但未纳入门禁。
- Verilator Lint 不可用（ISS-017），无独立专业 Lint 工具（如 SpyGlass）。Vivado synth_design 方法本质为综合副作用，非语义级 Lint，无法捕获功能缺陷（如 tb_crc32_gen_10g 全错值、rx_engine SVA 失败均未被 Lint 拦截）。
- 0 ERROR 结论可信范围限于语法与综合可综合性；不构成全面 Lint 合规证据。
- **GJB 依据**：GJB 5000B VER 1.1（验证方法充分性）、QG-06。

### 重点 8：Deferred 测试项

**结论：ISS-034 反压缺失影响 IP 核心功能完整性，应在验收前实现；ISS-020 阻断覆盖率门禁。**

- **ISS-018（tlast 推断，Deferred）**：axis_if_rx 的 tlast 由 FIFO 传播而非 tkeep 推断。对当前 loopback TB（自供 tlast）无影响，但外部 DMA 不供 tlast 时帧边界丢失，集成互操作风险。可接受延期，但须在集成前闭环。
- **ISS-034（反压，Deferred）**：axis_tready_i 端口已声明但 rx_engine FSM 未门控，下游反压时仍持续输出，存在 FIFO 溢出丢包风险。AXI-Stream valid/ready 握手为协议核心要求；tb_rx_boundary_mi047d 设 axis_tready_i=1 恒定，**反压路径从未被测试**。判定为功能缺陷而非增强，影响 IP 可集成性与验收。
- **ISS-020（覆盖率，Deferred）**：RT-3 核心，无 UCDB 则 QG-03/04/05 无法客观验证，阻断正式验收门禁。
- **GJB 依据**：GJB 5000B VER 1.1、REQM（需求与验收标准一致性）。

### 重点 9：negedge 驱动规范（LL-R-017）

**结论：LL-R-017 应用不一致，约半数 TB 仍用 posedge 驱动，存在采样竞争风险。**

- **遵循 negedge 驱动**：tb_rx_boundary_mi047d（xb task `@(negedge clk)`，注释"Drive on negedge to avoid posedge race"）、tb_axi_lite_mi056（`@(negedge clk)`）、tb_cdc_async_fifo_mi054（`@(negedge wr_clk/rd_clk)`）、tb_pcs_pma_tx_cdc_mi058（`@(negedge xgmii_clk)`，注释 LL-R-017）。
- **未遵循（posedge 驱动）**：tb_pcs_64b66b_enc（drive_xgmii `@(posedge clk)`+NBA）、tb_pcs_64b66b_dec（drive_block `@(posedge clk)`）、tb_pcs_block_sync_mi058c6（`@(posedge clk)`）、tb_stats_cdc_bridge_mi058c5（`@(posedge s_axi_aclk)` 驱动 rd_addr/rd_req）、tb_mac_10g_top（`@(posedge s_axi_aclk/xgmii_clk)` 驱动 AXI 与数据）。
- posedge 驱动 + NBA 与 DUT always_ff posedge 采样同沿，存在竞争；SIM-01（TC5-PAUSE stats 竞争）已为此类问题先例。
- **GJB 依据**：GJB 5000B PPQA（编码规范一致性）。

---

## 三、发现的问题（P0/P1/P2 分级）

### P0-001 回归测试大规模失败，与"33+ TB 通过"声明矛盾，阻断验收

- **描述**：MI-059-B 回归日志实测 47 TB 中 PASS 27 / FAIL 20，失败率 42.5%。任务书及覆盖率报告却以"33+ TB 通过""56/56 100% PASS"陈述，与证据严重不符。
- **GJB 依据**：GJB 5000B VER 1.2、PMC 1.3、PPQA 1.1（客观性）。
- **证据**：sim/mi059b_regression_log.txt 第 310–362 行汇总；coverage_report_phase5.md §1.1。
- **整改建议**：①重新执行回归并修复全部 FAIL（含 ELAB/COMPILE/功能/SVA）；②修正覆盖率报告中"100% PASS"失实表述；③未达全绿前不得进入验收。

### P0-002 边界用例 tb_rx_boundary_mi047d SVA 失败，"7/7 PASS"结果误报

- **描述**：tb_rx_boundary_mi047d 回归 FAIL（3 条 Assertion failed），Issue_Log ISS-030~033 仍记"7 个 TC 全 PASS"。SVA 失败表明 rx_engine RTL 在边界激励下违反自身断言。
- **GJB 依据**：GJB 5000B VER 1.2、GJB 438C 可追溯性。
- **证据**：sim/mi059b_regression_log.txt 第 198–201 行；Issue_Log ISS-030~033。
- **整改建议**：①定位 rx_engine SVA 触发根因并修复 RTL 或修正断言约束；②区分 TC 级与 SVA 级结果，统一 PASS 判据（SVA 失败即整体 FAIL）；③更新 Issue_Log 闭环状态。

### P0-003 覆盖率无 UCDB 客观证据，QG-03/04/05 门禁未满足，RT-3 未闭环

- **描述**：WebPACK 无 coverage license，行/分支/FSM 覆盖率均为估测（85%/82%/90%），三项均低于门禁（95%/90%/100%）。估测不可重复，不构成客观验收证据。
- **GJB 依据**：GJB 5000B VER 1.2/1.3、QG-03/04/05。
- **证据**：coverage_report_phase5.md §0/§2.3；Development_Plan.md §10。
- **整改建议**：①落实 license 采购预算/责任人/截止日期并纳入里程碑；②license 到位前，不得声明 QG-03/04/05 通过；③补充独立功能覆盖率 covergroup 作为过渡客观证据。

### P1-001 覆盖率报告"56/56 100% PASS"含实际失败模块，报告失实

- **描述**：§1.1 所列 5 个模块中 pcs_pma_wrapper（ELAB FAIL）、phy_adapt_10g_tb（FAIL）回归实际失败，却计入 100% PASS。
- **GJB 依据**：GJB 5000B PPQA 1.1、GJB 438C。
- **证据**：coverage_report_phase5.md §1.1；mi059b_regression_log.txt 第 176–186、236–237 行。
- **整改建议**：据实重写覆盖率报告通过率统计，标注失败模块与缺口。

### P1-002 顶层集成 TB 端口不匹配且未纳入回归，集成验证未执行

- **描述**：sim/tb_mac_10g.sv 因 19 个端口不存在 ELAB FAIL；tb/tb_mac_10g_top.sv 端口视图不同且未纳入回归脚本。顶层集成无任何通过证据，coverage_report §1.2 三项集成 TB 标"待运行"。
- **GJB 依据**：GJB 5000B VER 1.2、GJB 438C 可追溯性。
- **证据**：mi059b_regression_log.txt 第 130–157 行；run_regression_mi059b.ps1 第 82–103 行（仅扫 sim/）；tb/tb_mac_10g_top.sv。
- **整改建议**：①统一 mac_10g_top 端口定义并同步两套 TB；②将 tb/tb_mac_10g_top.sv 纳入回归；③完成至少一轮顶层集成回归全绿。

### P1-003 多个模块 TB 陈旧，端口不匹配致 ELAB FAIL

- **描述**：tb_tx_engine_10g（pad_enable_i）、tb_rx_debug（axis_tready_i）、tb_mdio_master_45（wr_protect_en_i）、tb_mac_10g 均因 RTL 端口重构后未同步而无法 elaborate，对应模块（tx_engine/mdio/顶层）仿真验证实际缺失。
- **GJB 依据**：GJB 5000B VER 1.2、PPQA。
- **证据**：mi059b_regression_log.txt 第 137–156、209、228、274 行。
- **整改建议**：按当前 RTL 端口表逐个修订 TB 并补回归。

### P1-004 ISS-034 反压未实现且未测试，AXI-Stream 核心功能缺失

- **描述**：rx_engine axis_tready_i 端口声明但 FSM 未门控；边界 TB 恒置 tready=1，反压路径零覆盖。下游反压将致 FIFO 溢出丢包。
- **GJB 依据**：GJB 5000B VER 1.1、REQM（验收标准：AXI-Stream 握手）。
- **证据**：Issue_Log ISS-034；tb_rx_boundary_mi047d.sv 第 164 行（axis_tready_i = 1）。
- **整改建议**：①实现 axis_tready_i 门控逻辑；②新增反压 TB（tready=0 持续多拍、随机反压）；③验收前闭环，不宜继续 Deferred。

### P1-005 TDD RED 阶段为事后 stub 验证，非测试先行

- **描述**：ISS-017 用 stub 置 0 制造失败模拟 RED，不证明 TB 先于 RTL；PCS_Verification_Plan §8.2 仍写 Verilator 工具链而实际未用；无 git 时序证据。
- **GJB 依据**：GJB 5000B VER 1.2、PPQA 1.1。
- **证据**：Issue_Log ISS-017；PCS_Verification_Plan.md §8.2。
- **整改建议**：①后续新增模块严格 TB commit 先于 RTL commit 并留证据；②更新验证计划工具链描述与实际一致；③以 git log 佐证 RED-GREEN 时序。

### P1-006 TB 未实例化 covergroup，功能覆盖率 100% 目标无收集机制

- **描述**：coverage_report §0.2 确认 TB 中未实例化 covergroup；PCS_Verification_Plan §2.4/§7.1 定义 7 类 covergroup 但无一落地。
- **GJB 依据**：GJB 5000B VER 1.1、QG（功能覆盖率）。
- **证据**：coverage_report_phase5.md §0.2；PCS_Verification_Plan.md §2.4/§7.1。
- **整改建议**：在关键 TB（编码器 Block Type、block_sync FSM、gearbox slip、BER 阈值、弹性缓冲水位）中实例化 covergroup 并收集。

### P1-007 Detailed_Design.md 无验证计划章节，验证计划与设计文档脱节

- **描述**：任务书称 DD"含验证计划章节"，实测 DD 仅在 §6.8/§2 附带 2 处 SVA/覆盖率零散提及，无独立验证计划章节；验证策略全在独立 PCS_Verification_Plan.md，未回溯入 DD。
- **GJB 依据**：GJB 438C（设计文档应含验证/测试相关可追溯内容）。
- **证据**：Detailed_Design.md 章节结构（§1–§9 仅模块设计，无验证章节）；关键词检索仅 2 命中。
- **整改建议**：在 DD 增设验证计划章节或建立 DD 与 PCS_Verification_Plan 的显式追溯引用。

### P2-001 ISS-025 仿真日志归档仅 2/47 落实

- **描述**：sim/logs/ 仅含 cdc_sync_2ff_sim.log、reset_sync_sim.log；回归为单文件汇总，per-module 归档未落实。
- **GJB 依据**：GJB 5000B VER 1.2、GJB 438C。
- **证据**：sim/logs/ 目录；run_regression_mi059b.ps1（输出单汇总日志）。
- **整改建议**：回归脚本改为 per-TB 输出 sim/logs/{tb}_sim.log 并纳入版本控制。

### P2-002 LL-R-017 negedge 驱动规范应用不一致

- **描述**：tb_pcs_64b66b_enc/dec、tb_pcs_block_sync_mi058c6、tb_stats_cdc_bridge_mi058c5、tb_mac_10g_top 仍用 posedge 驱动，与 SIM-01 先例同类竞争风险。
- **GJB 依据**：GJB 5000B PPQA（规范一致性）。
- **证据**：上述 TB 驱动 task 源码。
- **整改建议**：统一改为 negedge 驱动并加注释引用 LL-R-017。

### P2-003 部分 TB 无超时看门狗

- **描述**：tb_pcs_64b66b_enc、tb_pcs_64b66b_dec、tb_pcs_block_sync_mi058c6 无超时 initial，存在死锁挂起风险。
- **GJB 依据**：GJB 5000B VER 1.2（验证可执行性）。
- **证据**：上述 TB 源码。
- **整改建议**：补 `initial begin #大数; $display("TIMEOUT"); $finish; end`。

### P2-004 边界用例缺失 IEEE 802.3 关键场景

- **描述**：缺奇字节对齐、精确 1518B/1519B/63B/64B 阈值、VLAN Q-in-Q、IFG 最小值、FCS 跨 beat 边界。
- **GJB 依据**：GJB 5000B VER 1.1、IEEE 802.3。
- **证据**：tb_rx_boundary_mi047d.sv TC 设计。
- **整改建议**：补充上述边界 TC 并回归。

### P2-005 Lint 仅综合维度，WARNING/CW 未门禁，无独立 Lint 工具

- **描述**：run_lint_check.tcl 仅门禁 ERROR，CRITICAL WARNING/WARNING 仅统计；无 SpyGlass/Verilator 独立 Lint；report_cdc 未纳入门禁。
- **GJB 依据**：GJB 5000B VER 1.1、QG-06。
- **证据**：run_lint_check.tcl 第 233–237 行门禁判据。
- **整改建议**：对 CRITICAL WARNING 设门禁阈值；CDC 报告纳入门禁；引入独立 Lint 工具。

### P2-006 GTHE4 secure 原语致 5 个 PMA TB ELAB FAIL

- **描述**：pma_gtye4_real.sv 实例化真实 GTHE4 原语，XSim 无 secure IP；存在 pma_gtys_behavioral.sv 行为模型未启用。
- **GJB 依据**：GJB 5000B VER 1.2（验证环境可用性）。
- **证据**：mi059b_regression_log.txt 第 183–186、245–248、260–263、286–289、304–307 行。
- **整改建议**：PMA TB 切换实例化 pma_gtys_behavioral.sv 或以宏切换 real/behavioral。

### P2-007 cdc_sync_2ff SVA 在 3 个 CDC TB 触发失败

- **描述**：tb_cdc_async_fifo_mi054、tb_pcs_pma_tx_cdc_mi058、tb_pma_cdc_mi058c2 均报"Output not stable within 4 cycles"，同步器 SVA 或激励需排查。
- **GJB 依据**：GJB 5000B VER 1.2、GJB 5310/CDC。
- **证据**：mi059b_regression_log.txt 第 114–116、173–175、194–196 行。
- **整改建议**：分析 SVA 触发条件，判定为 SVA 过严或 RTL 缺陷并修复。

---

## 四、评审结论

### 结论：反对通过 TR-2026-004 验收

**理由（基于测试证据链的客观性）：**

1. **回归测试未通过且证据失实**。MI-059-B 实测 27 PASS / 20 FAIL，与"33+ 通过"声明矛盾；覆盖率报告"56/56 100% PASS"含实际失败模块。GJB 5000B VER/PPQA 要求验证证据客观可追溯，当前证据链存在实质性失实，不具备验收基础。

2. **覆盖率门禁未满足且 RT-3 未闭环**。WebPACK 无 coverage license，行/分支/FSM 覆盖率均为估测且低于 QG-03/04/05 门禁；估测不可重复，无 UCDB 客观证据。QG-03/04/05 不应判通过。

3. **顶层集成验证缺失**。两套顶层 TB 端口互斥，sim/tb_mac_10g.sv ELAB FAIL，tb/tb_mac_10g_top.sv 未纳入回归；集成级无任何通过证据，违反 GJB 5000B VER 对集成验证的要求。

4. **核心功能缺陷未闭环**。ISS-034 反压未实现且零测试覆盖，AXI-Stream 握手为协议核心；ISS-020 覆盖率阻断门禁；tb_rx_boundary_mi047d SVA 失败表明边界场景 RTL 断言被违反。

5. **TDD 与 TB 质量合规性弱**。RED 阶段为事后 stub 验证，非测试先行；TB 普遍缺 SVA 与 covergroup；LL-R-017 应用不一致；部分 TB 无超时保护。

**放行前置条件（建议复审前必须闭环）：**

- P0-001：修复全部回归 FAIL 并全绿，修正覆盖率报告失实统计；
- P0-002：定位并修复 rx_engine 边界 SVA 失败，统一 PASS 判据；
- P0-003：落实 coverage license 采购计划（预算/责任人/截止日期），license 到位前不得声明 QG-03/04/05 通过；
- P1-002/P1-003：统一顶层端口并修订陈旧 TB，完成至少一轮顶层集成回归全绿；
- P1-004：实现并测试反压，ISS-034 不宜继续 Deferred。

**可接受延期项（纳入后续里程碑跟踪）：** ISS-018（tlast 推断）、ISS-020（覆盖率 license 落地）、P2 类整改项。

> 综上，当前测试产出物不满足 GJB 5000B 验证过程域与质量门禁的客观性、完整性、可追溯性要求。建议退回整改，待上述前置条件闭环后复审。

---

*评审人：FPGA测试工程师 | 评审日期：2026-08-13 | 文档版本：V1.0*
