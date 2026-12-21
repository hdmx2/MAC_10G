# 10G MAC IP 候选批次测试报告（静态评审 / 门禁）

| 项目 | 内容 |
|------|------|
| 文档编号 | TEST-10G-MAC-2026-12-21 |
| 文档版本 | V0.1（草案，待签） |
| 报告日期 | 2026-12-21 |
| 报告对象 | 基线 `64b02cc7e663c5385253dc5486fcc15072dc49f9` + 补丁 `0001`–`0018`（树 `a98f2b070e551c699b482e59117f6c3bd2df1c64`） |
| 报告范围 | 本轮静态评审与静态门禁；动态仿真、综合、实现、时序、功耗、CDC、DRC、上板 |
| 执行环境 | Linux 沙箱，Python 3.13.5；**无** `vivado` / `xvlog` / `xelab` / `xsim` / `iverilog` / `verilator` / `make` |
| 关联评审 | [TR-2026-009 评审记录](GJB_Review_TR-2026-009/Review_Record_2026-12-21.md) |
| 关联配置 | [候选批次配置项清单](Configuration_Item_List_2026-12-21.md) |
| 报告结论 | **静态门禁 FAIL；动态仿真 NOT RUN；综合/实现 NOT RUN。本轮无任何仿真或综合通过结论。** |

> **判定声明**：本报告**不写 PASS**。除 `param_consistency` 的静态检查结果为 0 项发现外，`repo_hygiene` 与 `doc_traceability` 均为 FAIL；52 条 active 用例一条也未执行。历史 2026-08 的 51/51、46/46、56 TC 等结果只作背景，不能作为本候选批次的验证证据。

---

## 1. 测试范围与限制

| 项 | 内容 |
|----|------|
| 纳入 | 静态门禁三项检查（仓库卫生、参数一致性、文档可追溯性）；文档/追溯静态评审；TB 清单一致性核对 |
| 纳入 | 本轮文档整改对 `doc_traceability` 的影响量化 |
| 不纳入 | XSim 仿真、cocotb 仿真、Vivado 综合/实现、时序、功耗、CDC、DRC、bitstream、上板互通 |
| 限制 1 | 沙箱无 Vivado/XSim，`sim/cases_manifest.json` 中 52 active + 3 optional 全部无法执行 |
| 限制 2 | 仓库无 `sim/fullcase_results/`（被 `.gitignore` 排除），无本轮 CSV、逐 case 日志、汇总报告 |
| 限制 3 | 历史 `synth/reports/` 与 `sim/logs/` 为 2026-08 及更早数据，只能佐证，不能替代本轮复跑 |
| 限制 4 | 本报告不修改 RTL/sim/ci，不改变任何门禁判定规则 |

---

## 2. 静态评审与门禁结果

### 2.1 门禁总览

执行命令：`python3 ci/run_all.py`（仓库根目录）

| 检查 | 本轮结果 | 发现数 | 关键统计 |
|------|---------|-------:|---------|
| `repo_hygiene` | **FAIL** | 2539 | 构建产物被跟踪约 2465；硬编码路径：文档 35 个文件、脚本 39 个文件 |
| `param_consistency` | 0 项发现（该项通过） | 0 | params=19，sources=52，sources_matched=52，value_mismatches=0 |
| `doc_traceability` | **FAIL** | 57 | dd-section-missing 6；rtm-id-missing-in-prd 15；toe-claim-without-rtl 36 |
| **合计** | **FAIL** | **2596** | 退出码 1；不构成放行判据 |

> **口径说明**：干净候选树（未含本批文档整改）为 **2618 = 2539 + 0 + 79**；含本批文档整改后为 **2596 = 2539 + 0 + 57**。`doc_traceability` 由 79 降到 57，全部来自 DD 引用修正；`repo_hygiene` 为 2539，未通过删除产物或改规则“变绿”。

### 2.2 doc_traceability 变化明细

| 类别 | 整改前 | 整改后 | 说明 |
|------|------:|------:|------|
| `dd-section-missing` | 28 | 6 | RTM 的 25 处不存在章节引用全部改到实际章节；另修正 7 处“编号存在但语义错”的引用（RD 原 §1/§3/§5/§13/§14）；剩余 6 处位于历史评审/整改记录，未改动 |
| `rtm-id-missing-in-prd` | 15 | 15 | 已在 RTM §8.1 登记来源与“衍生需求待 CR”，但 PRD 未增补 ID，按事实保留 finding；不以删行或改判定消除 |
| `toe-claim-without-rtl` | 36 | 36 | PRD/HLD 的 TOE 声明未裁剪（需用户 CR）；`rtl/` 仍无 TCP/UDP/IP 模块 |
| **合计** | **79** | **57** | 下降 22 项，全部来自 DD 引用修正 |

**剩余 6 项 `dd-section-missing`（历史记录，未改动）**：

| 文件:行 | 引用号 | 性质 |
|---------|------|------|
| `docs/GJB_Review_TR-2026-004/Role_PM_QM_DOC_TR-2026-004.md:132` | 2681 | 源码行号误写为 DD 章节号 |
| `docs/GJB_Review_TR-2026-004/Role_PM_QM_DOC_TR-2026-004.md:185` | 2681 | 同上 |
| `docs/GJB_Review_TR-2026-004/Role_PM_QM_DOC_TR-2026-004.md:211` | 2726 | 同上 |
| `docs/Remediation_Plan_TR-10G-MAC-2026-005.md:57` | 4303 | 同上 |
| `docs/Review_Report.md:150` | 7.4.3.2 | DD 章节结构已变化，旧引用失效 |
| `docs/Review_Report.md:152` | 7.4.4.1 | 同上 |

> 处理原则：上述文件是已形成的评审/整改记录，按“不删除、不覆盖他人已确认记录”的规则，本轮不改写；由文档工程师在下一轮以“勘误说明”方式处理，或由 CI allowlist 登记后豁免。

### 2.3 静态评审确认的阻断项（不计入门禁计数）

| 项 | 结论 | 证据 |
|----|------|------|
| PCS 64B/66B 码表（原缺陷） | 终止块 BTF 与 T lane 反序（如 T1 编码为 `0xE1`，按 Table 49-1 应为 `0x99` 等）、`0x66/0x55` 映射错误、非法 txc 映射到 `0xFF`；数据块 SH=01 与 IDLE `0x1E`+`0x07` 原本正确 | 候选树原行号 `rtl/pcs/pcs_64b66b_enc.sv:91-94,161-164`；`rtl/pcs/pcs_64b66b_dec.sv:197-206` |
| PCS checker（整改后） | 遍历 256 种 txc：enc/dec **FAIL=0**；**DEV=1**（`0xF1` 标准有序集入口未实现） | 整改分支 PCS checker 实测；**XSim NOT RUN** |
| 假 PASS 通道（整改分支静态关闭） | 12 条超时看护以退出码 0 结束；39/52 条无 `$fatal`；PASS 正则接受 `PASS: 0` | `sim/tb_rx_engine_10g.sv:64-66`；`sim/run_all_cases.ps1:100-140,124` |
| 静态门禁（整改分支静态关闭） | 干净候选树 2618 → 含文档整改 2596，整体仍 FAIL；未放宽 ci 判定、无 allowlist | `ci/common.py:117`；`ci/run_all.py:392-399` |
| 文档受控 | PRD 初稿、HLD 待评审、DD 未受控；签署栏为空 | `docs/PRD_10G_MAC_IP.md:3-6`；`docs/High_Level_Design.md:5-8` |

> 上表是评审发现，不是门禁 finding；其关闭需 RTL/CI/文档分别整改并复跑，不能用文档表述消除。截至本增量更新，P0-02/P0-03/P0-05 已在整改分支完成**静态关闭**（详见 [TR-2026-009 §7.1](GJB_Review_TR-2026-009/Review_Record_2026-12-21.md)）；XSim/综合仍为 **NOT RUN**，因此不构成验证通过。

---

## 3. 动态仿真（NOT RUN）

| 项 | 结果 |
|----|------|
| 用例清单 | `sim/cases_manifest.json`：74 条（52 active / 3 optional / 19 excluded） |
| 本轮执行 | **0 条**（52 active + 3 optional 全部 NOT RUN） |
| 执行工具 | 无 `xvlog` / `xelab` / `xsim`；`make` 亦不可用 |
| 本轮证据 | 无 CSV、无逐 case 日志、无汇总 Markdown；`sim/fullcase_results/` 不存在 |
| 历史证据 | `sim/mi059b_regression_log.txt`、`docs/coverage_report_phase5.md` 等为 2026-08 数据，不能代表候选状态 |
| 结论 | **NOT RUN（视同不通过）**；不得写“52 active 全 PASS”或“回归通过” |

---

## 4. 综合 / 实现 / 时序 / 功耗 / CDC / DRC（NOT RUN）

| 项 | 结果 |
|----|------|
| 综合 | **NOT RUN**（无 Vivado） |
| 实现 / bitstream | **NOT RUN** |
| 时序（WNS/WHS/TNS/THS） | **NOT RUN**；历史 WNS=0.004ns / WHS=0.210ns 仅作背景，且属近零裕量 |
| 功耗 / 结温 | **NOT RUN**；历史 1.393W/1.399W 口径存在多版本，不能回灌为本轮结论 |
| CDC | **NOT RUN**；仅做静态约束与 RTL 走查（并发现 P1-03/P1-04） |
| DRC | **NOT RUN** |
| 资源 | **NOT RUN**；RX FIFO 16384 对应约 48 个 BRAM 为估算，需综合确认 |
| 结论 | **NOT RUN（视同不通过）**；`synth/run_vivado.tcl` 仅 OOC 综合，不含实现/功耗/CDC/DRC 汇总 |

---

## 5. Windows + Vivado 2020.2 复跑方案

### 5.1 环境要求

| 项 | 要求 |
|----|------|
| 操作系统 | Windows（自托管 runner 或工作站） |
| 工具 | Vivado 2020.2（XSim：`xvlog` / `xelab` / `xsim`） |
| 器件 | `xczu15eg-ffvb1156-2-i` |
| 仓库 | 候选树 `a98f2b0…`，工作区干净 |
| 路径 | 执行前把 `synth/run_vivado.tcl`、`sim/run_all_cases.ps1` 等脚本中的 Windows 绝对路径改为实际仓库根（P2-01） |

### 5.2 复跑命令

```powershell
# 0) 仓库根目录，确认候选树与工作区
git rev-parse HEAD^{tree}    # 期望 a98f2b070e551c699b482e59117f6c3bd2df1c64
git status --short           # 期望为空

# 1) 全 case 回归（52 active + 可选 3）
powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1 -IncludeOptional

# 2) 历史入口复跑（对照用；判据需按 §5.3 收紧）
powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_regression_mi059b.ps1

# 3) 综合（OOC）
vivado -mode batch -source synth\run_vivado.tcl

# 4) 实现（执行前核对脚本路径与器件）
vivado -mode batch -source sim\run_impl_mi057.tcl

# 5) 实现后补时序/CDC/DRC/功耗/资源汇总
#    Vivado Tcl 控制台执行：
open_run impl_1
report_timing_summary -file synth/reports/timing_summary.rpt
report_cdc            -file synth/reports/cdc.rpt
report_drc            -file synth/reports/drc.rpt
report_power          -file synth/reports/power.rpt
report_utilization    -file synth/reports/utilization.rpt
```

### 5.3 验收点（必须同时满足）

| 类别 | 验收标准 |
|------|---------|
| 回归退出码 | `run_all_cases.ps1` 退出码 0 |
| 用例结果 | CSV 52 行全部 `result=PASS`；不接受 exit-code-only、仅 `TIMEOUT`、`PASS: 0`、`0/n PASS` |
| 失败出口 | 日志无 `[FAIL]`、`FAIL=n(n>0)`、`ERROR:`；TIMEOUT=0、COMPILE_ERROR=0、NOT_RUN=0 |
| 证据归档 | 逐 case 日志、CSV、汇总 Markdown 作为配置项入库，不得被 `.gitignore` 排除 |
| 时序 | WNS ≥ 0，覆盖 `xgmii_clk` 6.400ns、`txusrclk2` 3.103ns、`s_axi_aclk` 10.000ns、`gt_refclk` 6.400ns |
| 保持 | WHS ≥ 0；PCS 域建议 ≥ 0.2ns |
| CDC | `report_cdc` 无 Unsafe/Critical；重点复核 RX 弹性缓冲、TX CDC FIFO 复位、`vlan_ctrl`/`vlan_tci` |
| DRC | 关键 DRC 告警 0（GT/BUFG_GT/时钟相关优先） |
| 资源 | 与 `utilization.rpt` 基线对比；BRAM 主要由 16K×73 RX FIFO 贡献 |
| 功耗 | `report_power` 给出总功耗与结温；门控收益必须为 0（PRD §10.1：门控预留未实现） |
| 文档回灌 | 复跑数值写回 PRD/RTM/本报告，并注明报告目录、文件名、行号与运行时间；不得覆盖历史基线报告 |
| 结论门槛 | 上述全部达标后才可写“仿真/综合通过”；任一项缺失保持 NOT RUN/FAIL |

### 5.4 复跑后必须回灌的文档

| 文档 | 回灌内容 |
|------|---------|
| 本报告 | 把 §3/§4 的 NOT RUN 替换为实测结果，附日志路径 |
| `docs/RTM_10G_MAC_2026-002.md` | P-001 WNS/WHS、§8.2 AC 覆盖状态、§8 统计 |
| `docs/Issue_Log.md` | ISS-035~ISS-038 的验证人与关闭证据（仅在真实执行后填写） |
| `docs/Configuration_Item_List_2026-12-21.md` | 新增日志/报告配置项与校验值 |
| `docs/REV-INDEX-10G-MAC.md` | 如触发新一轮评审，登记复评记录 |

---

## 6. 结论

1. **静态门禁：FAIL。** `repo_hygiene` 2539 项、`param_consistency` 0 项、`doc_traceability` 57 项，合计 2596 项（干净候选树口径 2618 = 2539+0+79），整体不通过。
2. **文档追溯：部分改善，未闭环。** DD 引用缺失由 28 降到 6（剩余均在历史记录）；PRD 未定义 ID 15 项与 TOE 声明 36 项按事实保留，需 CR/PRD 修订。
3. **动态仿真：NOT RUN。** 52 active + 3 optional 全部未执行，无本轮日志/CSV；不得写任何仿真通过结论。
4. **综合/实现/时序/功耗/CDC/DRC：NOT RUN。** 历史报告仅作背景，不能替代复跑。
5. **PCS 码表：静态检查通过，验证未执行。** 整改分支 checker 遍历 256 种 txc，enc/dec FAIL=0，DEV=1（`0xF1` 标准有序集入口未实现）；XSim/综合仍 NOT RUN，不能写“验证通过”。
6. **总体判定：不通过（NOT RUN + FAIL）。** P0-02/P0-03/P0-05 仅为静态关闭，不改变本报告“动态与综合 NOT RUN”的判定；本报告不构成放行、鉴定或定型依据，复跑完成并按 §5.4 回灌后须重新出具报告。

---

## 7. 签署

| 角色 | 姓名/代号 | 签署 | 日期 |
|------|----------|------|------|
| 测试工程师（D3，编制） | 待签 | ________ | ____-__-__ |
| 文档工程师（D11，核对） | 待签 | ________ | ____-__-__ |
| 质量工程师（QA-01，审核） | 待签 | ________ | ____-__-__ |
| 项目经理（R7，批准） | 待签 | ________ | ____-__-__ |

> 本轮未取得任何人员签署授权；姓名、签名、日期均不得代填。动态/综合复跑完成后，本报告须升版并重新签署。

---

## 8. 关联文件

| 文件 | 说明 |
|------|------|
| [TR-2026-009 评审记录](GJB_Review_TR-2026-009/Review_Record_2026-12-21.md) | 本轮评审范围、P0/P1/P2 清单与结论 |
| [配置项清单](Configuration_Item_List_2026-12-21.md) | 基线、补丁、tree、bundle 校验与产物排除 |
| [需求追溯矩阵](RTM_10G_MAC_2026-002.md) | DD 引用修正、衍生需求来源、26 条 AC 覆盖表 |
| [问题跟踪日志](Issue_Log.md) | ISS-035~ISS-038（Open） |
| [微改进日志](Micro_Improvement_Log.md) | MI-064/065/067 补登 |
| [评审报告索引](REV-INDEX-10G-MAC.md) | TR-2026-009 索引与最新有效指针 |
