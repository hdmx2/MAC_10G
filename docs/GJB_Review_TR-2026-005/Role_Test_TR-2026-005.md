# TR-2026-005 评审意见 — FPGA测试工程师

> **评审任务**: TR-2026-005 复审 — 验证 TR-2026-004 的 CRT-201(回归测试)与 CRT-206(覆盖率)整改最终有效性
> **评审角色**: FPGA测试工程师
> **评审日期**: 2026-08-13
> **数据基线**: `sim/mi059b_regression_log.txt`(时间戳 2026/8/13 21:11:37–21:17:08,MI-060-G 重跑)
> **结论摘要**: CRT-201 **未闭环**;CRT-206 **未闭环**。详见第六节。

---

## 一、评审范围

| 序号 | 评审对象 | 文件路径 | 评审重点 |
|------|---------|---------|---------|
| 1 | 回归测试最终结果 | `sim/mi059b_regression_log.txt` | 完整 PASS/FAIL 统计,残留 FAIL 根因 |
| 2 | MI-060-G 修复分析 | `docs/GJB_Review_TR-2026-004/Regression_Analysis_MI-060-G.md` | 修复声明 vs 实测结果一致性 |
| 3 | 回归脚本 | `sim/run_regression_mi059b.ps1` | `-L secureip` 是否加入、去重是否生效 |
| 4 | 覆盖率报告 | `docs/coverage_report_phase5.md` | "100% PASS"声明是否撤销、方案 B 替代证据合理性 |
| 5 | 问题日志 | `docs/Issue_Log.md` | ISS-030~033 状态是否回退 Open |

评审原则:以 21:11:37 重跑日志为唯一客观证据,逐条核对 MI-060-G 修复声明是否在实测中兑现。

---

## 二、CRT-201 回归测试最终结果(完整 PASS/FAIL 统计表)

### 2.1 总体结果

| 指标 | MI-060-G 报告引用(08:36 旧日志) | 本次实测(21:11 重跑) | 变化 |
|------|------|------|------|
| 时间戳 | 2026/8/13 08:36–08:42 | 2026/8/13 21:11:37–21:17:08 | MI-060-G 重跑 |
| Total TBs | 47 | **46** | -1(去重生效) |
| PASS | 27 | **32** | +5 |
| FAIL | 20 | **14** | -6(含去重 -1) |
| 失败率 | 42.5% | **30.4%** | 改善但仍高 |
| 闭环条件(PASS 46/FAIL 0) | — | **未达成(差 14)** | ❌ |

> **关键发现**:MI-060-G 报告(第 4 节)预期"编译/精化阶段失败由 9 条降为 0"。实测 5 条 ELAB FAIL 仍然存在,该预期**未兑现**。

### 2.2 PASS 明细(32 个)

| # | TB 名称 | 结果 |
|---|---------|------|
| 1 | tb_addr_filter_10g | PASS |
| 2 | tb_axi_lite_mi056 | PASS |
| 3 | tb_cdc_pulse_sync_mi058c5 | PASS |
| 4 | tb_clk_gate_ctrl_mi050 | PASS |
| 5 | tb_crc32_chk_10g | PASS |
| 6 | tb_crc32_gen_10g | PASS |
| 7 | tb_flow_ctrl_10g | PASS |
| 8 | tb_min | PASS (no marker, exit 0) |
| 9 | tb_pcs_64b66b_dec | PASS |
| 10 | tb_pcs_64b66b_enc | PASS |
| 11 | tb_pcs_ber_monitor | PASS |
| 12 | tb_pcs_block_sync | PASS |
| 13 | tb_pcs_block_sync_mi058c6 | PASS |
| 14 | tb_pcs_descrambler | PASS |
| 15 | tb_pcs_gearbox | PASS |
| 16 | tb_pcs_rx_elastic_buffer | PASS |
| 17 | tb_pcs_scrambler | PASS |
| 18 | tb_phy_adapt_10g | PASS |
| 19 | tb_reset_sync | PASS |
| 20 | tb_stats_block_10g | PASS |
| 21 | tb_stats_cdc_bridge_mi058c5 | PASS |
| 22 | tb_tx_engine_10g | PASS |
| 23 | pcs_ber_monitor_tb | PASS |
| 24 | pcs_gearbox_tb | PASS |
| 25 | pcs_rx_elastic_buffer_tb | PASS |
| 26 | tb_csr_reg_map | PASS |
| 27 | tb_intr_ctrl | PASS |
| 28 | tb_mdio_master_45 | PASS |
| 29 | tb_pcs_csr_if | PASS (no marker, exit 0) |
| 30 | tb_stats_collector | PASS |
| 31 | tb_pma_link_monitor | PASS |
| 32 | tb_pma_loopback_mux | PASS |

### 2.3 FAIL 明细(14 个 = 5 ELAB + 9 功能)

| # | TB 名称 | 结果 | 类别 | 日志行 |
|---|---------|------|------|--------|
| 1 | tb_mac_10g | ELAB FAIL | 精化 | 122/272 |
| 2 | tb_pcs_pma_wrapper | ELAB FAIL | 精化 | 155/282 |
| 3 | pcs_pma_wrapper_tb | ELAB FAIL | 精化 | 204/296 |
| 4 | tb_mac_10g_fullchain | ELAB FAIL | 精化 | 222/300 |
| 5 | tb_pma_gtys_wrapper | ELAB FAIL | 精化 | 239/306 |
| 6 | tb_cdc_async_fifo_mi054 | FAIL | 功能 | 113/266 |
| 7 | tb_pcs_pma_tx_cdc_mi058 | FAIL | 功能 | 151/281 |
| 8 | tb_pma_cdc_mi058c2 | FAIL | 功能 | 172/286 |
| 9 | tb_rx_boundary_mi047d | FAIL | 功能 | 179/288 |
| 10 | tb_rx_debug | FAIL | 功能 | 183/289 |
| 11 | tb_rx_engine_10g | FAIL | 功能 | 187/290 |
| 12 | tb_vlan_tag_10g | FAIL | 功能 | 197/294 |
| 13 | phy_adapt_10g_tb | FAIL | 功能 | 202/295 |
| 14 | tb_pma_reset_controller | FAIL | 功能 | 253/309 |

> **统计偏差纠正**:评审任务书背景称"仍有 8 个功能 FAIL",漏列了 `tb_cdc_async_fifo_mi054`(日志 113/266 行明确 FAIL,错误 `[cdc_sync_2ff] Output not stable within 4 cycles`)。**实际功能 FAIL 为 9 个**,残留 FAIL 合计 14 个(非 13 个)。本评审以日志实测为准。

### 2.4 MI-060-G 修复声明兑现核查

MI-060-G 声称修复 5 个 TB 文件(9 条可修复 FAIL)+ 脚本 2 项(-L secureip、去重)。逐项核查:

| 修复项 | MI-060-G 声明 | 实测结果(21:11 日志) | 兑现 |
|--------|--------------|---------------------|------|
| tb_min.sv | 重写为干净冒烟 TB → PASS | PASS (no marker, exit 0) | ✅ |
| tb_tx_engine_10g.sv | 端口重命名+补声明 → PASS | PASS | ✅ |
| tb_mdio_master_45.sv | 补 wr_protect_en_i 声明 → PASS | PASS | ✅ |
| tb_rx_debug.sv | 补 5 信号 → 精化通过,运行期暴露 FCS | FAIL(功能,Assertion failed) | ✅ 精化通过(符合预期) |
| **tb_mac_10g.sv** | 例化改 mac_core_10g,端口逐一匹配 → 精化通过 | **仍 ELAB FAIL** | ❌ |
| 脚本 -L secureip | 解决 4 个 GTHE4 原语 ELAB FAIL | **5 个原语 TB 仍 ELAB FAIL,错误信息完全未变** | ❌ |
| 脚本去重 | tb_mac_10g_fullchain 去重,Total 47→46 | Total 46,去重生效 | ✅ |

**兑现结论**:7 项修复中仅 4 项兑现(tb_min/tb_tx_engine_10g/tb_mdio_master_45/去重),tb_rx_debug 精化通过属部分兑现,**tb_mac_10g 修复不完整**,**-L secureip 修复完全无效**。MI-060-G"9 条 ELAB/COMPILE FAIL 降为 0"的核心承诺未兑现——实测仍有 5 条 ELAB FAIL。

---

## 三、残留 FAIL 根因分析(逐个 ELAB FAIL 和功能 FAIL)

### 3.1 ELAB FAIL 根因(5 个)

#### 3.1.1 -L secureip 修复无效(共性根因,影响 4 个 TB)

**证据**:回归脚本 `run_regression_mi059b.ps1` 第 151 行确实已加入 `-L secureip`:
```
xelab.bat -L xil_defaultlib -L unisims -L unimacro -L secureip xil_defaultlib.$tbName ...
```
日志中 5 个 xelab 命令行(第 125/158/207/225/242 行)均含 `-L secureip`。

但 4 个 GTHE4 原语 TB(tb_pcs_pma_wrapper / pcs_pma_wrapper_tb / tb_mac_10g_fullchain / tb_pma_gtys_wrapper)仍报完全相同的错误:
```
ERROR: [VRFC 10-2063] Module <IBUFDS_GTE4> not found  [pma_qpll_wrapper.sv:51]
ERROR: [VRFC 10-2063] Module <GTHE4_COMMON> not found  [pma_qpll_wrapper.sv:65]
ERROR: [VRFC 10-2063] Module <GTHE4_CHANNEL> not found [pma_gtye4_real.sv:116]
```

**根因判定**:
1. `-L secureip` 已正确加入命令行,但**未生效**。错误信息与未加该选项时完全一致,证明 secureip 库中未解析出 GTHE4/IBUFDS_GTE4 原语。
2. 根据 `coverage_report_phase5.md` §0.1,当前环境为 **Vivado 2020.2 WebPACK**(非 Design Edition)。GTHE4_CHANNEL/GTHE4_COMMON 为 UltraScale+ GT 硬核原语,其加密仿真模型虽理论由 secureip 提供,但实际加载依赖:完整 Vivado 安装(非 WebPACK 精简)、正确目标器件关联(需 prj 指定 xczu15eg 等 GTH 器件)、secureip 库版本匹配。
3. 回归脚本采用**裸 xelab 命令行**(无 prj 文件、未指定 `-target`/part),且环境为 WebPACK,secureip 无法关联 GTHE4 模型,故修复无效。
4. **MI-060-G 自相矛盾**:报告第 5 节"独立验证建议"第 1 条自己写道"若 secureip 仍无法解析 GTHE4,回退方案:令相关 TB 改用 `pma_gtys_behavioral.sv` 行为模型"。但 MI-060-G **未执行该回退方案**,直接在第 3.2 节标记"✅ 已修复",属失实声明。

**结论**:`-L secureip` 修复方案在当前 WebPACK 环境下无效。4 个 GTHE4 原语 TB 需执行 MI-060-G 自提的回退方案(改用行为模型 pma_gtys_behavioral.sv)或获取完整 Vivado Design Edition,方可消除 ELAB FAIL。

#### 3.1.2 tb_mac_10g — 修复不完整(层次引用未同步)

- **MI-060-G 声明**:例化由 `mac_10g_top` 改为 `mac_core_10g`,"端口逐一匹配,消除 18 处 cannot find port"。
- **实测错误**(日志 129-140 行):
  ```
  ERROR: [VRFC 10-2991] 'u_tx' is not declared under prefix 'dut' [tb_mac_10g.sv:223]
  ERROR: [VRFC 10-2991] 'u_rx' is not declared under prefix 'dut' [tb_mac_10g.sv:234]
  ```
  错误共涉及 `dut.u_tx`(第 223/224/227/228/249/474 行)与 `dut.u_rx`(第 234/235/238/239/240/250 行)。
- **根因判定**:MI-060-G 只修改了 TB 顶层 DUT 例化模块名(`mac_10g_top`→`mac_core_10g`),但 TB 内部通过**层次路径** `dut.u_tx.*` / `dut.u_rx.*` 探测/驱动 DUT 内部子模块信号(典型用于 force/probe 内部节点)。`mac_core_10g` 内部的子模块例化名并非 `u_tx`/`u_rx`(可能为 `tx_engine_10g`/`rx_engine_10g` 等),故层次引用全部失效,精化失败。
- **结论**:修复不完整。MI-060-G 声称"端口逐一匹配"仅指顶层端口连接,忽略了 TB 内部 12 处层次引用路径未同步修改。需补改 TB 内 `dut.u_tx`→`dut.<实际例化名>`、`dut.u_rx`→`dut.<实际例化名>`。

#### 3.1.3 pcs_pma_wrapper_tb / tb_pcs_pma_wrapper — 双根因(原语 + 端口不匹配)

- **MI-060-G 归因**:单一根因"原语库缺失",修复方式"脚本加 -L secureip"。
- **实测错误**(日志 211-216 行 / 162-166 行)除 GTHE4 原语 `VRFC 10-2063` 外,**另有端口不匹配**:
  ```
  pcs_pma_wrapper_tb: cannot find port 'rx_resetdone_i' / 'tx_resetdone_i' / 'gt_pll_locked_i'
  tb_pcs_pma_wrapper: cannot find port 'rx_resetdone_i' / 'gt_pll_locked_i'
  ```
- **根因判定**:这两个 TB 的端口连接与 `pcs_pma_wrapper` RTL 不一致——RTL 已无 `rx_resetdone_i`/`tx_resetdone_i`/`gt_pll_locked_i` 端口(可能 MI 流程中改名或移除,如改为 `rx_resetdone_o` 输出方向或合并)。即使 secureip 原语问题解决,这两个 TB **仍会因端口不匹配 ELAB FAIL**。
- **结论**:MI-060-G 分析不完整,只识别原语问题、漏判端口问题。这两个 TB 需**同时**修原语(行为模型回退)+ 修端口连接(对齐 RTL 实际端口表)才能通过精化。

#### 3.1.4 tb_mac_10g_fullchain / tb_pma_gtys_wrapper — 纯原语缺失

- **实测错误**:仅 `VRFC 10-2063`(IBUFDS_GTE4/GTHE4_COMMON/GTHE4_CHANNEL not found),无端口不匹配。
- **根因**:纯 GTHE4 原语缺失,同 3.1.1。这两个 TB 无端口问题,一旦原语解析解决(行为模型回退或完整 Vivado),即可通过精化。

### 3.2 功能 FAIL 根因(9 个)

#### 3.2.1 CDC SVA 过约束(3 个)— 需 RTL 修改

| TB | 错误 | 关联 RTL |
|----|------|---------|
| tb_cdc_async_fifo_mi054 | `[cdc_sync_2ff] Output not stable within 4 cycles` ×3 | `rtl/cdc/cdc_sync_2ff.sv:61-68` |
| tb_pcs_pma_tx_cdc_mi058 | `[cdc_sync_2ff] Output not stable within 4 cycles` ×3 | 同上 |
| tb_pma_cdc_mi058c2 | TC6(READ→WAIT_PLL)FAIL + `[cdc_sync_2ff]` ×3 | 同上 + FSM 时序 |

- **根因**:`cdc_sync_2ff.sv` 第 61-68 行 SVA `output_stable_after_sync` 要求信号变化后固定 `SYNC_STAGES` 周期输出稳定,但 CDC 同步延迟本质非确定(±1 周期),该断言数学上无效,对多 bit/快变化输入误触发。
- **MI-060-G 处置**:明确声明"属 RTL 改动,超出 TB 修复范围,仅在报告给出修复建议"(第 3.3 节)。**未修改 RTL**。
- **结论**:这 3 个 FAIL 因 RTL SVA 未修而维持,符合 MI-060-G 范围声明,但证明 CRT-201 未闭环。需修改 `cdc_sync_2ff.sv` 将 `##(SYNC_STAGES) $stable(...)` 放宽为 `##[SYNC_STAGES:SYNC_STAGES+1]` 或降级为 `cover` 属性。tb_pma_cdc_mi058c2 另有 TC6 FSM 时序问题需独立核查。

#### 3.2.2 FCS 字节序(2 个)— 需 RTL/TB 一致性统一

| TB | 错误 |
|----|------|
| tb_rx_engine_10g | TC-1/TC-2 `unexpected fcs_err`/`unexpected frame_err` + Assertion failed ×3 |
| tb_rx_debug | Assertion failed ×3(MI-060-G 预期运行期暴露 FCS 反序问题) |

- **根因**:TB 以反序 `{~crc[7:0],~crc[15:8],~crc[23:16],~crc[31:24]}` 构造 FCS,RTL 检查器期望不同排列,导致误报 fcs_err。
- **MI-060-G 处置**:未盲目改期望值(避免掩盖 RTL 缺陷),声明需仿真确认正确字节排列。
- **注**:`tb_crc32_chk_10g` / `tb_crc32_gen_10g` 在本次 21:11 日志中已 **PASS**(MI-060-G 报告引用 08:36 旧日志时仍标 FAIL),说明前序 MI 已统一 CRC TB 期望值,但 `tb_rx_engine_10g`/`tb_rx_debug` 的 FCS 构造未同步修正。
- **结论**:需统一 gen/chk 端到端 FCS 字节序自洽,并核查 `tb_crc32_gen_10g` TV3(60B keep=0x0F)是否仍存在 keep 掩码 RTL 缺陷。

#### 3.2.3 RX 边界断言(1 个)— 关联 ISS-030~033

| TB | 错误 |
|----|------|
| tb_rx_boundary_mi047d | `Assertion failed` ×3 |

- **根因**:RX 边界用例(超短帧/越界)期望与 RTL 行为不符,需仿真定位具体断言。关联 ISS-030~033(rx_engine runt/jabber/fcs_err/good 计数器)。
- **状态**:ISS-030~033 已回退 Open(详见第五节),tb_rx_boundary_mi047d 仍 FAIL 验证了回退的必要性。
- **结论**:需仿真定位 + RTL 核查 rx_engine 计数器逻辑在集成层的有效性。

#### 3.2.4 TB 采集时序(1 个)— 需仿真核对

| TB | 错误 |
|----|------|
| tb_vlan_tag_10g | TC1 `length mismatch exp=80 got=0`、TC2 `exp=84 got=0`、TC3 `exp=80 got=4`,8 FAILURES |

- **根因**:`always_ff` 按 `data_valid_o`+`keep_o` 采集,EOF 后仅 drain 4 周期,疑 DUT 流水延迟大于 drain 或 `keep_o` 语义不匹配,导致输出零字节。
- **结论**:需仿真核对输出有效时序与 keep 语义,可能需调整 TB drain 周期或对齐 keep 约定。

#### 3.2.5 单 TC 边界失败(1 个)— 需定位

| TB | 错误 |
|----|------|
| phy_adapt_10g_tb | `9 PASS / 1 FAIL` |

- **根因**:仅 1 个 TC 失败,疑 DDR/SDR 位宽转换边界。
- **矛盾**:`coverage_report_phase5.md` §1.1 声称 phy_adapt_10g "10/10 PASS 100%",与回归日志 `9 PASS / 1 FAIL` **直接矛盾**(详见第四节)。
- **结论**:需定位具体失败 TC,并纠正覆盖率报告失实声明。

#### 3.2.6 PMA 复位脉冲(1 个)— 需 RTL 核查

| TB | 错误 |
|----|------|
| tb_pma_reset_controller | `PMA_RST pulse too short: 24 cycles (min 32)`,TC-003 FAIL,TC=8 PASS=7 FAIL=1 |

- **根因**:DUT 参数 `PMA_RST_PULSE_CYCLES=32`,实测 24(差 8),疑 FSM 脉冲计数器比较逻辑 off-by-N 或提前退出条件(如 `tx_resetdone_sync` 提前有效)。DUT 内部又例化 5 个 `cdc_sync_2ff`,叠加 3.2.1 SVA 风险。
- **矛盾**:`coverage_report_phase5.md` §2.2 声称 pma_reset_controller "FSM 7 态,PMA TB 全覆盖"评级 ●(高覆盖),与回归 FAIL 矛盾。
- **结论**:需核对 `pma_reset_controller.sv` 计数器比较逻辑(24 vs 32,差 8)。

---

## 四、CRT-206 覆盖率处置验证

### 4.1 "100% PASS" 声明撤销情况

`coverage_report_phase5.md` 变更记录(第 271 行):
- v1.3(2026-08-13):"MI-060-H(TR-2026-004 CRT-206):撤销'100% PASS'声明;新增 §7 覆盖率处置方案"。

§6.3 闭环结论第 2 条(第 300-303 行)已加修正声明:
> "MI-060-H 修正:上述闭环结论第 2 条原文'全量 TB PASS'表述失实。TR-2026-004 评审发现 47 TB PASS 27/FAIL 20,'100% PASS'声明撤销。覆盖率门禁(QG-03/04/05)未满足。"

**撤销判定**:形式上已撤销"100% PASS"声明。✅(形式合规)

### 4.2 方案 B 替代证据合理性

§7.3 替代证据清单第一行(第 327 行):
> "仿真通过率(修正后):MI-060-G 修复后 47 TB 回归(目标 PASS 47/FAIL 0),置信度:精确,独立验证:独立监督组回归日志复核"

§7.4 风险接受声明前置条件(第 345 行):
> "MI-060-G 修复后 47 TB 全 PASS(PASS 47/FAIL 0)"

**问题**:方案 B 风险接受声明的**核心前置条件**是"47 TB 全 PASS",但本次实测为 **32 PASS / 14 FAIL**,前置条件**完全未满足**。因此:
1. §7.4 风险接受决定**不成立**——其立论基础(仿真通过率作为替代证据)已被 14 FAIL 证伪。
2. §7.3 替代证据清单中"仿真通过率"一行的置信度标注"精确"失实,应标注为"未达标(32/46)"。
3. §7.5 后续行动计划 P0 第一行"MI-060-G 修复 20 FAIL TB 至全 PASS"目标节点"MI-060-J 前"——当前 14 FAIL 未消,该 P0 行动**未完成**。

### 4.3 覆盖率报告内部矛盾(未修正)

`coverage_report_phase5.md` 存在与回归日志直接矛盾的失实声明,**未被 v1.3 修正**:

| 报告位置 | 声明 | 回归日志实测 | 矛盾 |
|---------|------|-------------|------|
| §1.1(第 69 行) | pcs_pma_wrapper "10/10 PASS 100%" | pcs_pma_wrapper_tb **ELAB FAIL** | ❌ |
| §1.1(第 70 行) | phy_adapt_10g "10/10 PASS 100%" | phy_adapt_10g_tb **9 PASS / 1 FAIL** | ❌ |
| §1.1(第 71 行) | Part A/B 合计 "56/56 100% PASS" | 含上述 2 个失败 TB | ❌ |
| §2.2(第 110 行) | pma_reset_controller "PMA TB 全覆盖"评级 ● | tb_pma_reset_controller **FAIL** | ❌ |
| §2.2(第 122 行) | pcs_pma_wrapper "TB 10 TC"评级 ● | pcs_pma_wrapper_tb **ELAB FAIL** | ❌ |
| §6.2(第 289 行) | "模块级 56/56 TC PASS (100%)" | 同 §1.1 矛盾 | ❌ |

**结论**:v1.3 仅在 §6.3/§7 增加修正声明,但 §1.1/§2.2/§6.2 的"100% PASS""全覆盖"失实声明**仍原样保留**,形成报告内部自相矛盾。读者若只看 §1.1 仍会得到"100% PASS"的错误印象。CRT-206 撤销声明不彻底。

### 4.4 覆盖率门禁状态

| 门禁 | 目标 | 估测值 | 状态 |
|------|------|--------|------|
| QG-03 行覆盖 | ≥95% | ~85% | ❌ 未达标 |
| QG-04 分支覆盖 | ≥90% | ~82% | ❌ 未达标 |
| QG-05 FSM 覆盖 | 100% | ~90% | ❌ 未达标 |
| UCDB 客观证据 | — | 无(WebPACK 无 license) | ❌ 无客观证据 |

**结论**:三项门禁均未达标,且无 UCDB 客观证据。方案 B 风险接受的前置条件(47 TB 全 PASS)未满足,风险接受声明不成立。CRT-206 **未闭环**。

---

## 五、ISS-030~033 状态验证

### 5.1 状态核查

| Issue | 模块 | Issue_Log 状态 | 回退理由 | 验证 |
|-------|------|---------------|---------|------|
| ISS-030 | rx_runt_cnt_o | **Open** | MI-047-D 仅模块级验证,集成层回归缺失,CRT-201 回归 20 FAIL TB | ✅ 正确回退 |
| ISS-031 | rx_jabber_cnt_o | **Open** | 同上 | ✅ 正确回退 |
| ISS-032 | rx_fcs_err_cnt_o | **Open** | 同上 | ✅ 正确回退 |
| ISS-033 | rx_good_cnt_o | **Open** | 同上 | ✅ 正确回退 |

- 统计摘要(第 106 行):Open 状态 = 4 ✅
- 版本记录 V1.9(第 164 行):MI-060-A 回退 ISS-030~033 Closed→Open ✅
- `tb_rx_boundary_mi047d` 仍 FAIL(日志 179/288 行),验证了回退的必要性 ✅

### 5.2 处置评价

ISS-030~033 状态回退**正确且必要**。MI-047-D 仅做模块级验证(tb_rx_boundary_mi047d 7 TC 全 PASS 声明),但集成层回归中 tb_rx_boundary_mi047d 仍 FAIL,证明模块级 PASS 不能替代集成层回归。回退 Open 待 MI-060-J 分层集成验证后重新关闭,处置合理。

**小问题**:回退理由引用"CRT-201 回归 20 FAIL TB"(TR-2026-004 时数据),当前 TR-2026-005 实测为 14 FAIL。建议更新为最新数据,但状态(Open)本身正确,不影响闭环判定。

---

## 六、发现的问题(P0/P1/P2 分级)

### P0(阻断闭环,必须解决方可重新提交)

| 编号 | 问题 | 证据 | 影响 |
|------|------|------|------|
| P0-1 | **-L secureip 修复无效,4 个 GTHE4 原语 TB 仍 ELAB FAIL** | 脚本 line 151 已加 -L secureip,但日志 5 个 xelab 命令均含该选项仍报 VRFC 10-2063;环境为 WebPACK(coverage_report §0.1) | MI-060-G"9 条 ELAB/COMPILE FAIL 降为 0"核心承诺未兑现;CRT-201 闭环条件 PASS 46/FAIL 0 差 14 |
| P0-2 | **tb_mac_10g 修复不完整,仍 ELAB FAIL** | 日志 129-140 行 `dut.u_tx`/`dut.u_rx` is not declared;MI-060-G 只改例化模块名未改 TB 内 12 处层次引用 | MI-060-G"端口逐一匹配"声明失实 |
| P0-3 | **9 个功能 FAIL 未解决,CRT-201 远未闭环** | CDC SVA×3(需 RTL 改 cdc_sync_2ff)、FCS 字节序×2、边界断言×1、TB 时序×1、单 TC×1、PMA 脉冲×1 | 闭环条件 PASS 46/FAIL 0 未达成 |
| P0-4 | **CRT-206 方案 B 风险接受前置条件未满足** | coverage_report §7.4 前置条件"47 TB 全 PASS",实测 32/14 | 风险接受声明不成立,CRT-206 未闭环 |

### P1(严重,影响评审可信度)

| 编号 | 问题 | 证据 |
|------|------|------|
| P1-1 | MI-060-G 报告引用 08:36 旧日志,与 21:11 重跑数据不一致;声称修 9 条 ELAB/COMPILE FAIL,实测仅消除 4 条(tb_min/tb_tx_engine_10g/tb_mdio_master_45 + tb_rx_debug 精化通过) | 报告第 1 节"数据来源 08:36–08:42";日志时间戳 21:11:37 |
| P1-2 | pcs_pma_wrapper_tb / tb_pcs_pma_wrapper 双根因(原语 + 端口不匹配)未识别 | 日志 162-163/211-213 行 `cannot find port 'rx_resetdone_i'/'tx_resetdone_i'/'gt_pll_locked_i'`;MI-060-G 仅归因"原语库缺失" |
| P1-3 | coverage_report §1.1/§2.2/§6.2 仍声称 pcs_pma_wrapper/phy_adapt_10g/pma_reset_controller "100% PASS""全覆盖",与回归日志直接矛盾,且 v1.3 未修正这些章节 | 报告第 69/70/71/110/122/289 行 vs 日志 ELAB FAIL/FAIL |
| P1-4 | 评审任务书背景统计"8 个功能 FAIL"有误,实际 9 个(漏列 tb_cdc_async_fifo_mi054) | 日志 113/266 行 |

### P2(改进建议)

| 编号 | 问题 | 建议 |
|------|------|------|
| P2-1 | 4 个 GTHE4 原语 TB 未执行 MI-060-G 自提的回退方案(改用 pma_gtys_behavioral.sv 行为模型) | 立即执行回退方案,消除 4 个 ELAB FAIL |
| P2-2 | Issue_Log ISS-030~033 回退理由引用"20 FAIL"旧数据 | 更新为最新 14 FAIL 数据(状态 Open 不变) |
| P2-3 | 回归脚本采用裸 xelab 命令行(无 prj 文件、未指定 part) | 建议 xelab 增加 `-target`/prj 指定 xczu15eg,关联正确器件库 |
| P2-4 | tb_crc32_gen_10g TV3(60B keep=0x0F)历史疑点(0x591747A4 vs 0x4651EB88) | 虽当前 PASS,仍建议核查 keep 掩码路径是否存在潜在 RTL 缺陷 |

---

## 七、评审结论(CRT-201 / CRT-206 是否闭环)

### 7.1 CRT-201 回归测试 — ❌ 未闭环

**判定依据**:
1. **闭环条件未达成**:要求 PASS 46/FAIL 0(去重后),实测 **PASS 32 / FAIL 14**(失败率 30.4%),差 14 条。
2. **MI-060-G 核心修复承诺未兑现**:声称"9 条 ELAB/COMPILE FAIL 降为 0",实测仍有 **5 条 ELAB FAIL**。其中:
   - `-L secureip` 修复完全无效(4 个 GTHE4 原语 TB 错误信息未变),根因为 WebPACK 环境无 GTHE4 仿真模型,且未执行自提的行为模型回退方案;
   - `tb_mac_10g` 修复不完整(只改例化模块名,未改 12 处层次引用 `dut.u_tx`/`dut.u_rx`);
   - `pcs_pma_wrapper_tb`/`tb_pcs_pma_wrapper` 双根因(原语 + 端口不匹配)未识别。
3. **9 个功能 FAIL 均未解决**:CDC SVA 过约束(3,需 RTL 改 cdc_sync_2ff)、FCS 字节序(2,需 RTL/TB 统一)、RX 边界断言(1,关联 ISS-030~033)、TB 时序(1)、单 TC(1)、PMA 脉冲(1,需 RTL 核查)——MI-060-G 明确声明这些超出 TB 修复范围未改,故维持 FAIL 属预期,但证明 CRT-201 未闭环。
4. **有效修复仅 3 个 TB**(tb_min/tb_tx_engine_10g/tb_mdio_master_45)+ 去重 1 项,净改善有限。

**闭环要求**(重新提交前必须完成):
- 执行行为模型回退方案,消除 4 个 GTHE4 原语 ELAB FAIL;
- 补全 tb_mac_10g 层次引用修复;
- 修 pcs_pma_wrapper_tb / tb_pcs_pma_wrapper 端口不匹配;
- RTL 修改 cdc_sync_2ff.sv SVA(放宽/降级 cover);
- 统一 FCS 字节序(rx_engine/rx_debug);
- 核查 pma_reset_controller 脉冲计数器、vlan_tag 时序、phy_adapt 边界 TC、rx_boundary 断言;
- 重跑回归达 PASS 46/FAIL 0。

### 7.2 CRT-206 覆盖率 — ❌ 未闭环

**判定依据**:
1. **形式上**已撤销"100% PASS"声明(v1.3 §6.3/§7 修正)✅,但**实质上**未闭环:
2. **方案 B 风险接受前置条件未满足**:§7.4 要求"47 TB 全 PASS",实测 32/14,风险接受声明不成立;
3. **覆盖率报告内部矛盾未消除**:§1.1/§2.2/§6.2 仍声称 pcs_pma_wrapper/phy_adapt_10g/pma_reset_controller "100% PASS""全覆盖",与回归日志 ELAB FAIL/FAIL 直接矛盾,v1.3 未修正这些章节;
4. **三项门禁均未达标**(行 85%<95%、分支 82%<90%、FSM 90%<100%),且无 UCDB 客观证据(WebPACK 无 coverage license)。

**闭环要求**:
- 待 CRT-201 闭环(PASS 46/FAIL 0)后,方案 B 风险接受前置条件方可成立;
- 修正 coverage_report §1.1/§2.2/§6.2 失实声明,消除内部矛盾;
- 中期获取 coverage license 后补充 UCDB 精确覆盖率数据。

### 7.3 综合结论

| 评审项 | 结论 | 阻断问题 |
|--------|------|---------|
| CRT-201 回归测试 | **未闭环** | 5 ELAB FAIL(secureip 无效 + 修复不完整) + 9 功能 FAIL(需 RTL 修改) |
| CRT-206 覆盖率 | **未闭环** | 方案 B 前置条件未满足 + 报告内部矛盾未消除 + 门禁未达标 |
| ISS-030~033 状态 | **正确回退 Open** | 无(tb_rx_boundary_mi047d 仍 FAIL 验证回退必要性) |

**建议**:TR-2026-004 的 CRT-201 与 CRT-206 整改**未达最终闭环条件**,不予通过。需完成上述 P0 项整改并重跑回归达 PASS 46/FAIL 0 后,方可重新提交闭环评审。

---

> **评审声明**:本意见基于 `sim/mi059b_regression_log.txt`(2026/8/13 21:11:37 MI-060-G 重跑)客观日志数据,逐条核对 MI-060-G 修复声明在实测中的兑现情况。所有 PASS/FAIL 统计与错误信息均有日志行号可追溯。未修改任何代码文件。
