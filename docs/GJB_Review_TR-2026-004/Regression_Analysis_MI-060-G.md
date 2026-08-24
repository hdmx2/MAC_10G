# 回归测试分析报告 — MI-060-G

| 项 | 内容 |
|---|---|
| 任务编号 | MI-060-G |
| 评审问题 | CRT-201：回归测试系统性失败 |
| 评审报告 | TR-2026-004（TR-2026-003 闭环声明"33+ TB 通过"失实） |
| 数据来源 | `sim/mi059b_regression_log.txt`（MI-059-B 全量 TDD 回归，2026/8/13 08:36–08:42） |
| 回归脚本 | `sim/run_regression_mi059b.ps1` |
| 分析范围 | 47 TB 回归结果分析 + 失败 TB 根因定位 + 可修复 TB 代码修复（不运行仿真） |
| 仿真器 | Vivado XSim 2020.2 |

---

## 1. 47 TB 回归测试结果概览

回归脚本扫描 `sim/` 下顶层 `tb_*.sv` 及子目录 TB，共发现 **47** 个测试单元，结果 **PASS 27 / FAIL 20**，失败率 **42.5%**。

### 1.1 失败分类汇总

| 失败类别 | 数量 | 性质 | 本次处置 |
|---|---|---|---|
| TB 端口/接口不匹配（ELAB FAIL） | 4 | TB 代码 | ✅ 已修复 |
| TB 语法错误（COMPILE FAIL） | 1 | TB 代码 | ✅ 已修复 |
| 仿真原语库缺失（ELAB FAIL） | 4 | 测试环境 | ✅ 已修复（脚本加 `-L secureip`） |
| 回归脚本重复计数 | 1 | 测试基础设施 | ✅ 已修复（去重） |
| FCS 字节序约定不一致（FAIL） | 3 | TB/RTL 一致性 | ⚠️ 需仿真确认（未盲目改期望值） |
| CDC 同步器 SVA 过约束（FAIL） | 3 | RTL SVA 缺陷 | ⚠️ 需 RTL 修改（超出 TB 修复范围） |
| TB 输出采集时序/keep 约定（FAIL） | 2 | TB/RTL | ⚠️ 需仿真确认 |
| RTL 行为/边界缺陷待核查（FAIL） | 2 | RTL | ⚠️ 需仿真+RTL 核查 |

> 说明：上表"数量"按 20 条 FAIL 记录统计；其中 `tb_mac_10g_fullchain` 在日志中出现两次（脚本重复添加），实际唯一失败 TB 为 **19** 个。

### 1.2 与 TR-2026-003 闭环声明对比

TR-2026-003 声明"33+ TB 通过"。实际回归 **仅 27 PASS**，且 20 条 FAIL 中多条为编译/精化阶段即失败（连仿真都未进入），表明上一轮闭环未实际执行全量回归或未如实记录结果。CRT-201 成立。

---

## 2. 20 条 FAIL 逐个分析

下表按日志出现顺序列出。状态列：✅已修复 / ⚠️待验证 / ➡️待 RTL。

| # | TB 名称 | 失败类型 | 根因分类 | 根因与修复措施 | 状态 |
|---|---|---|---|---|---|
| 1 | tb_cdc_async_fifo_mi054 | FAIL | RTL SVA 过约束 | `cdc_sync_2ff.sv:61-68` 的 SVA `output_stable_after_sync` 要求信号变化后固定 `SYNC_STAGES` 周期输出稳定，但 CDC 同步延迟本质非确定（±1 周期），该断言数学上无效，对多 bit/快变化输入误触发 `$error`。**修复建议**：放宽为 `##[SYNC_STAGES:SYNC_STAGES+2]` 区间断言或改为 cover 属性。属 RTL 改动，未在本次 TB 范围内修改。 | ⚠️ |
| 2 | tb_crc32_chk_10g | FAIL | FCS 字节序 | 检查器 TB 以"字节反序"构造 FCS 节拍（如 TV-C1 用 `0xAEB1C66C`），而 `crc32_gen_10g` 输出自然序 `~crc`（`0x6CC6B1AE`）。日志显示即便输入自然序 FCS 的 TV-C5 也 FAIL，说明正确字节排列需仿真确定。**未盲目改期望值**（避免掩盖 RTL 缺陷）。 | ⚠️ |
| 3 | tb_crc32_gen_10g | FAIL | FCS 期望值 | TV1/TV2 期望值已被前序 MI 改为自然序（=DUT 输出），但 TV3（60B keep=0x0F）期望 `0x4651EB88` 与 DUT 实际输出 `0x591747A4` 不符，且既非自然序也非反序，疑似 keep 掩码路径 RTL 缺陷或 TB 部分拍数据布局错误。需仿真+参考 CRC 核对。 | ⚠️ |
| 4 | tb_mac_10g | ELAB FAIL | TB 接口错误 | TB 端口连接完全按 `mac_core_10g` 编写，却例化 `mac_10g_top`（接口为 AXI4-Lite/GTY/多时钟，完全不同），触发 18 处 `cannot find port`。**修复**：例化改为 `mac_core_10g`（端口逐一匹配）。 | ✅ |
| 5 | tb_min | COMPILE FAIL | TB 语法错误 | 单行文件含畸形转义 `\(\" "DONE\)`，触发 `VRFC 10-4982 syntax error near '"'`。**修复**：重写为干净的最小冒烟 TB。 | ✅ |
| 6 | tb_pcs_pma_tx_cdc_mi058 | FAIL | RTL SVA 过约束 | 同 #1，复用 `cdc_sync_2ff` 的过严 SVA 误报 `Output not stable within 4 cycles`。 | ⚠️ |
| 7 | tb_pcs_pma_wrapper | ELAB FAIL | 原语库缺失 | 例化真实 PMA，`IBUFDS_GTE4`/`GTHE4_COMMON`/`GTHE4_CHANNEL` 未解析（`VRFC 10-2063`）。**修复**：回归脚本 xelab 增加 `-L secureip`。 | ✅ |
| 8 | tb_pma_cdc_mi058c2 | FAIL | TC6 + CDC SVA | TC6（READ→WAIT_PLL 流程）失败 + `cdc_sync_2ff` SVA 误报。前者需核查 FSM 时序，后者同 #1。 | ⚠️ |
| 9 | tb_rx_boundary_mi047d | FAIL | 边界断言 | 多处 `Assertion failed`，疑 RX 边界用例（超短帧/越界）期望与 RTL 行为不符，需仿真定位具体断言。 | ⚠️ |
| 10 | tb_rx_debug | ELAB FAIL | TB 端口不匹配 | `.*` 隐式连接缺失 `axis_tready_i` 及 4 个 RX 统计输出（`rx_runt_cnt_o` 等）。**修复**：补齐 5 个信号声明（`axis_tready_i=1'b1`）。注：精化通过后运行期仍会暴露 #2 类 FCS 字节序问题（TB 第 54 行用反序 FCS）。 | ✅ |
| 11 | tb_rx_engine_10g | FAIL | FCS 字节序 | TB 以 `{~crc[7:0],~crc[15:8],~crc[23:16],~crc[31:24]}`（反序）构造 FCS（第 87/105/141 行），RTL 检查器期望不同排列，导致 TC-1/TC-2 误报 `unexpected fcs_err`。同 #2 根因。 | ⚠️ |
| 12 | tb_tx_engine_10g | ELAB FAIL | TB 端口不匹配 | RTL REFACTOR 将 `pad_insert_i` 改名 `pad_enable_i` 并新增 `ifg_delay_i/ifg_deficit_i/jumbo_enable_i/tx_underrun_o`，TB 未同步，`.*` 报 `pad_enable_i not found`。**修复**：重命名 `pad_insert_i→pad_enable_i` 并补 4 个信号声明与初始化。 | ✅ |
| 13 | tb_vlan_tag_10g | FAIL | TB 采集时序 | TC1/TC2 `length mismatch exp=80/84 got=0`（输出零字节），TC3 `got=4`。`always_ff` 按 `data_valid_o`+`keep_o` 采集，但 EOF 后仅 drain 4 周期；疑 DUT 流水延迟大于 drain 或 `keep_o` 约定不匹配。需仿真核对输出时序与 keep 语义。 | ⚠️ |
| 14 | phy_adapt_10g_tb | FAIL | 单 TC 失败 | 汇总 `9 PASS / 1 FAIL`，仅 1 个 TC 失败。需定位具体 TC（DDR/SDR 位宽转换边界）。 | ⚠️ |
| 15 | pcs_pma_wrapper_tb | ELAB FAIL | 原语库缺失 | 同 #7，GTHE4 原语未解析。**修复**：脚本加 `-L secureip`。 | ✅ |
| 16 | tb_mac_10g_fullchain | ELAB FAIL | 原语库缺失 | 同 #7。**修复**：脚本加 `-L secureip`。 | ✅ |
| 17 | tb_mdio_master_45 | ELAB FAIL | TB 端口不匹配 | MI-048-C 新增 `wr_protect_en_i`/`wr_denied_o` 端口，TB 未声明，`.*` 报 `wr_protect_en_i not found`。**修复**：补 2 个信号声明并初始化 `wr_protect_en_i=0`。 | ✅ |
| 18 | tb_pma_gtys_wrapper | ELAB FAIL | 原语库缺失 | 同 #7。**修复**：脚本加 `-L secureip`。 | ✅ |
| 19 | tb_pma_reset_controller | FAIL | 脉冲宽度 | TC-003 `PMA_RST pulse too short: 24 cycles (min 32)`。DUT 参数 `PMA_RST_PULSE_CYCLES=32`，实测 24。疑 FSM 脉冲计数器比较逻辑 off-by-N 或提前退出条件；需核对 `pma_reset_controller.sv` 计数器。DUT 内部又例化 5 个 `cdc_sync_2ff`，叠加 #1 SVA 风险。 | ⚠️ |
| 20 | tb_mac_10g_fullchain | ELAB FAIL | 脚本重复计数 | 同 #16 的 TB，被脚本重复添加并运行两次，FAIL 也计两次。**修复**：移除脚本中重复的显式添加块。 | ✅ |

---

## 3. 本次已实施的修复

### 3.1 TB 代码修复（5 个文件）

| 文件 | 修改 |
|---|---|
| `sim/tb_min.sv` | 重写为干净可编译的最小冒烟 TB（修复 `VRFC 10-4982` 语法错误） |
| `sim/tb_mac_10g.sv` | DUT 例化由 `mac_10g_top` 改为 `mac_core_10g`（端口逐一匹配，消除 18 处 `cannot find port`） |
| `sim/tb_rx_debug.sv` | 补 `axis_tready_i` 及 4 个 RX 统计输出声明（消除 `.*` 隐式连接缺失） |
| `sim/tb_tx_engine_10g.sv` | `pad_insert_i`→`pad_enable_i` 重命名；补 `ifg_delay_i/ifg_deficit_i/jumbo_enable_i/tx_underrun_o` 声明与初始化 |
| `sim/tb_mgmt/tb_mdio_master_45.sv` | 补 `wr_protect_en_i`/`wr_denied_o` 声明，初始化 `wr_protect_en_i=0` |

### 3.2 回归脚本修复（1 个文件）

| 文件 | 修改 |
|---|---|
| `sim/run_regression_mi059b.ps1` | (a) xelab 增加 `-L secureip`，解决 4 个 GTHE4 原语 ELAB FAIL；(b) 移除 `tb_mac_10g_fullchain` 重复添加块，消除重复计数 |

### 3.3 未修改项（需仿真/RTL 后续处理）

- **FCS 字节序**（`tb_crc32_chk_10g`/`tb_crc32_gen_10g`/`tb_rx_engine_10g`，以及修复后 `tb_rx_debug` 运行期）：未盲目将期望值改为 DUT 输出。理由：日志证明"输入自然序 FCS"的 TV-C5 仍 FAIL，正确字节排列需仿真确定；盲改会掩盖潜在 RTL 缺陷，违背 CRT-201 验证完整性。
- **CDC SVA 过约束**（`rtl/cdc/cdc_sync_2ff.sv:61-68`）：属 RTL 改动，超出"TB 代码修复"范围，仅在报告给出修复建议。
- **vlan_tag/phy_adapt/rx_boundary/pma_reset**：需仿真定位，未臆改。

---

## 4. 修复后预期结果

> 以下为基于代码静态分析的预期，**须经实际仿真确认**。

| TB | 修复前 | 修复后预期 |
|---|---|---|
| tb_min | COMPILE FAIL | **PASS**（冒烟测试，无功能检查） |
| tb_mdio_master_45 | ELAB FAIL | 大概率 **PASS**（原仅被精化阻塞） |
| tb_tx_engine_10g | ELAB FAIL | 大概率 **PASS**（RED→GREEN TB，端口现已对齐） |
| tb_mac_10g | ELAB FAIL | 精化通过；运行期取决于 XGMII 环回+CRC，**可能仍受 FCS 字节序影响，待验证** |
| tb_rx_debug | ELAB FAIL | 精化通过；运行期**预期暴露 FCS 字节序问题**（TB 第 54 行反序 FCS），需随 #2 一并修 |
| tb_pcs_pma_wrapper / pcs_pma_wrapper_tb / tb_pma_gtys_wrapper | ELAB FAIL | 精化通过（依赖 secureip 可用）；运行期 TBD |
| tb_mac_10g_fullchain（唯一） | ELAB FAIL×2 | 精化通过；运行期 TBD；FAIL 计数 -1（去重） |
| tb_crc32_* / tb_rx_engine_10g | FAIL | 维持 FAIL，直至 FCS 字节序统一 |
| tb_cdc_*（3 个） | FAIL | 维持 FAIL，直至 `cdc_sync_2ff` SVA 放宽 |

**预期净改善**：
- 编译/精化阶段失败由 9 条降为 0（5 个 TB 端口/语法 + 4 个 secureip，前提是 secureip 库可用）。
- 重复计数消除 1 条 → 唯一 FAIL 基线由 20 降为 19。
- 剩余真正运行期失败约 **10** 个（FCS×3、CDC SVA×3、vlan×1、phy_adapt×1、rx_boundary×1、pma_reset×1），需后续 RTL/SVA 修复与仿真闭环。

---

## 5. 独立验证建议

1. **重跑回归**：在 Vivado 2020.2 环境执行 `sim/run_regression_mi059b.ps1`，确认 9 条 ELAB/COMPILE FAIL 消除、`tb_mac_10g_fullchain` 仅计一次。若 secureip 仍无法解析 GTHE4，回退方案：令相关 TB 改用 `pma_gtys_behavioral.sv` 行为模型（不例化真实 GT 原语）。
2. **FCS 字节序闭环**（最高优先级，系统性问题）：
   - 单向量仿真 `tb_crc32_gen_10g`，捕获各 TV 的 DUT 自然序 FCS 输出；
   - 用同一 `crc64b`/`CRC_MAGIC=0x6904BB59` 反推"使检查器残差=Magic"的正确 FCS 字节排列；
   - 统一修正 `tb_crc32_gen_10g`（期望值）、`tb_crc32_chk_10g`（fcs_beat）、`tb_rx_engine_10g` 与 `tb_rx_debug`（FCS 构造）四处，确保 gen/chk 端到端自洽；
   - 重点核查 `tb_crc32_gen_10g` TV3（60B keep=0x0F）`0x591747A4` vs `0x4651EB88` 差异，判定是 RTL keep 掩码缺陷还是 TB 数据布局错误。
3. **CDC SVA 修复**：修改 `rtl/cdc/cdc_sync_2ff.sv` 第 61-68 行，将 `##(SYNC_STAGES) $stable(...)` 改为 `##[SYNC_STAGES:SYNC_STAGES+1]` 容忍 CDC 非确定性，或降级为 `cover` 属性；改后重跑 3 个 CDC TB + `tb_pma_reset_controller`。
4. **pma_reset 脉冲核查**：核对 `pma_reset_controller.sv` PMA_RST 状态计数器比较逻辑（24 vs 32，差 8），确认是否有提前退出条件（如 `tx_resetdone_sync` 提前有效）。
5. **vlan_tag/phy_adapt/rx_boundary**：分别加波形，核对输出有效时序与 keep 语义、DDR/SDR 边界 TC、RX 越界断言。
6. **回归门禁**：将"全量 47 TB 实际 PASS ≥ 阈值"作为闭环必要条件，禁止以部分子集结果声明通过；脚本输出应附带每 TB 的 PASS/FAIL 明细与唯一性校验（避免再次重复计数）。

---

## 6. 结论

CRT-201 回归测试系统性失败属实。20 条 FAIL 中：
- **9 条为 TB 侧/环境侧可立即修复问题**（端口不匹配、语法错误、原语库缺失、重复计数），本次已全部修复；
- **6 条为两处 RTL/一致性系统性缺陷的外在表现**（FCS 字节序、CDC SVA 过约束），需仿真+少量 RTL 改动闭环；
- **其余为边界/时序用例**，需逐个仿真定位。

TR-2026-003"33+ TB 通过"的声明与实际 27 PASS 严重不符，闭环过程失实。建议以本报告修复清单 + 第 5 节验证流程重跑回归后，方可重新提交闭环。
