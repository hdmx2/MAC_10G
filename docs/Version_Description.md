# 软件版本说明（VDD）— 10G MAC IP FPGA

| 项目 | 内容 |
|------|------|
| 文档编号 | MAC10G-VDD-001（沿用 `MAC10G-<TYPE>-001` 页头体系；编号待配置管理员确认） |
| 文档版本 | V0.1（草案，未签署） |
| 编制日期 | 2026-12-21 |
| 编制角色 | 文档工程师（D11） |
| 适用产品 | MAC_10G — 10G 以太网 MAC + 10GBASE-R PCS/PMA FPGA IP 核 |
| 适用器件 | Xilinx Zynq UltraScale+ xczu15eg-ffvb1156-2-i |
| 工具链 | Vivado 2020.2（XSim 仿真、综合实现） |
| 密级 | 内部（沿用 [Development_Plan.md](Development_Plan.md) 页头口径；密级最终值待确认） |
| 依据标准 | GJB 438C《军用软件开发文档通用要求》（VDD 软件版本说明） |
| 签署状态 | **未签署**；姓名、日期、结论一律待人工填写，本文档不代签 |

> **本文件性质**：按 GJB 438C 的“软件版本说明”结构，登记**当前仓库可核实的版本事实**。
> 凡仓库内无证据的项，一律标“待确认”，不推定、不编造；版本号冲突处如实并列两种口径。
> 本文件为新增文档，补齐 `ci/gjb_evidence.py` 的 DOC 类缺口（原 DOC-09：VDD 缺失）。

---

## 1. 范围与用途

本说明用于标识 MAC_10G IP 本版本的**版本号、基线、组成、环境与已知限制**，供配置管理、评审与交付使用。

- 覆盖范围：`rtl/`（MAC + 10GBASE-R PCS/PMA 数据通路）、`sim/`、`docs/`、`ci/`、`constraints/`、`synth/`。
- 不覆盖：L3/L4 协议栈卸载（TOE）实现——`rtl/` 中无对应模块，范围处置见 `docs/CR-2026-001-L3L4-Scope.md`（**待用户批准**）。
- 本说明**不给出**任何仿真、综合、时序、功耗结论；相关状态见 §5。

---

## 2. 版本标识

### 2.1 产品版本号（存在两套口径，待确认）

| 口径 | 版本标识 | 证据位置 | 状态 |
|------|---------|---------|------|
| 文档口径 | IP 版本 v0.1.1（0x0000_0A01） | [User_Manual_10G_MAC_IP.md](User_Manual_10G_MAC_IP.md) 页头 | 与 RTL 不一致 |
| RTL 口径 | `PCS_VERSION` = `32'h0101_0001` | `rtl/mgmt/csr_reg_map.sv:163`（只读寄存器，SVA 见同文件 `:442-460`） | 与文档不一致 |

> **结论：产品版本号待确认。** 两处数值不同（0x0000_0A01 ↔ 0x0101_0001），
> 本文档不判断哪一侧为权威值；判定权属架构师（D1）与配置管理员。登记来源见 `ci/gjb_evidence.py` 之外的静态核对。

### 2.2 文档版本现状（截至 2026-12-21）

| 文档 | 文档版本 | 证据位置 |
|------|---------|---------|
| PRD | V1.0 | `docs/PRD_10G_MAC_IP.md` 页头 |
| HLD | V0.2（Draft） | `docs/High_Level_Design.md` 页头 |
| DD | v0.1 | `docs/Detailed_Design.md` 页头 |
| RTM | V1.6 | `docs/RTM_10G_MAC_2026-002.md` 页头 |
| CSR 寄存器映射 | V1.0 | `docs/CSR_Register_Map.md` 页头 |
| 用户手册 | v1.0 | `docs/User_Manual_10G_MAC_IP.md` 页头 |
| 集成指南 | v1.0（页头）/ v1.1（变更记录末行） | `docs/Integration_Guide_10G_MAC_IP.md` 页头与 §10；**页头与变更记录不一致，待确认** |
| 功耗降额 | v1.3（修订记录末版） | `docs/Power_Derating_Spec.md` 页头与 §修订记录 |
| 热分析 | v1.2（修订记录末版） | `docs/Thermal_Margin_Analysis_MI050.md` 页头与 §修订记录 |
| 测试报告 | V0.1（草案，待签） | `docs/Test_Report_2026-12-21.md` 页头 |
| 配置项清单 | V0.1（草案，待批准） | `docs/Configuration_Item_List_2026-12-21.md` 页头 |
| 评审索引 | V1.1（页头）/ V1.2（新增版本行） | `docs/REV-INDEX-10G-MAC.md` |

---

## 3. 基线

### 3.1 代码基线（本版本来源）

| 项 | 值 | 核实方式 |
|----|----|---------|
| 团队默认分支 | `master` | `git branch -r` |
| 基线提交 | `64b02cc`（`64b02cc7e663c5385253dc5486fcc15072dc49f9`） | `git log --oneline` |
| 基线树 | `87108dd`（`64b02cc^{tree}`） | `git rev-parse` |
| 本轮整改树 | 提交 `2f414c5` / tree `c934c7741e186cc4b212ae6990efab61146f4fe4` | 由 `remediation-tree-2f414c5.patch` 应用得到，补丁 sha256 `769a8ad64d31f9b3d77f9eb15c1b65077996eef1a8e2691dffe0e5319875ee55` |
| 本轮工作分支 | `fix/doc-closure`（本地） | `git symbolic-ref -q HEAD` |
| tag | **未创建** | `git tag` 输出为空 |
| 推送状态 | **未推送**（不改 `master`、不打 tag） | 本轮约定 |

> 基线可复现命令：

```bash
git checkout 64b02cc
git apply --whitespace=nowarn remediation-tree-2f414c5.patch
git write-tree        # 期望 c934c7741e186cc4b212ae6990efab61146f4fe4
```

### 3.2 静态门禁基线（`ci/run_all.py`，同树口径）

| 检查 | 本版本实测 | 门禁判定 |
|------|-----------|---------|
| `repo_hygiene` | 2538 findings | FAIL |
| `param_consistency` | 0 findings | PASS |
| `doc_traceability` | 51 findings | FAIL |
| 合计 | 2538 / 0 / 51 = **2589** | **FAIL** |

> 整改前基线（提交 `b689cc2`，同上树）为 2539 / 0 / 57 = 2596，差额来源见 §6。
> **本版本不解门禁误判为通过**：上述计数是真实阻断项，不是“期望基线”。

### 3.3 证据检查基线（`ci/gjb_evidence.py`，不参与门禁）

| 项 | 本版本实测 |
|----|-----------|
| 检查项 / 失败项 | 9 / 4 |
| findings | 20（blocking 3 / major 16 / minor 1） |
| 待人工签批行 | 37 |
| 待人工验证关闭 | 15 |

> 明细与逐项处置见 [Manual_Signoff_Checklist_2026-12-21.md](Manual_Signoff_Checklist_2026-12-21.md)。

---

## 4. 本版本组成（配置项）

| 目录 | 内容 | 数量（实测命令） |
|------|------|-----------------|
| `rtl/` | SystemVerilog 源文件 | 49（`find rtl -name '*.sv'` 计数）；top 1 / mac 10 / pcs 10 / pma 7 / mgmt 10 / cdc 7 / interface 4 |
| `sim/` | SV testbench `tb_*.sv` | 49（含 `sim/tb_*/` 子目录内副本；`find sim -name 'tb_*.sv'`） |
| `sim/` | cocotb testbench `tb_*.py` | 10（`ls sim/tb_*.py`） |
| `sim/cases_manifest.json` | 全 case 回归清单 | 74 条登记（`cases` 数组长度） |
| `docs/` | 跟踪文档 | 91 个 `.md`（`find docs -name '*.md'`，含本文件与本轮新增清单） |
| `ci/` | 静态检查脚本 | 7（`common.py`、`run_all.py`、`repo_hygiene.py`、`param_consistency.py`、`params_manifest.py`、`doc_traceability.py`、`gjb_evidence.py`） |
| `constraints/` | 时序约束 | 2（`mac_10g.xdc`、`cdc_timing.xdc`） |
| `synth/` | 综合/实现脚本与历史报告 | `run_vivado.tcl`、`run_impl_*.tcl`、`synth_verify_*` 等（含历史构建产物，见 §7 限制 L-03） |
| 顶层模块 | `mac_10g_top` | `rtl/top/mac_10g_top.sv` |

> 配置项逐条登记以 [Configuration_Item_List_2026-12-21.md](Configuration_Item_List_2026-12-21.md) 为准；本节只给目录级组成，不替代配置项清单。

---

## 5. 构建、仿真与验证环境

| 项 | 状态 | 说明 |
|----|------|------|
| 综合（`synth/run_vivado.tcl`） | **NOT RUN** | 需 Windows + Vivado 2020.2；本轮环境无 Vivado |
| 仿真（XSim，`sim/Makefile`） | **NOT RUN** | 同上；本轮环境无 `xvlog`/`xelab`/`xsim`/`make` |
| cocotb 回归 | **NOT RUN** | 同上 |
| 时序 / CDC / DRC / 功耗报告 | **NOT RUN** | 无实现结果，不出结论 |
| 上板验证 | **NOT RUN** | 无硬件 |

> 已执行的验证仅为**静态检查**：`python3 ci/run_all.py`、`python3 ci/gjb_evidence.py`、`python3 ci/doc_traceability.py`。
> 静态检查通过不等于功能验证通过；本版本**不得**依据本文件宣称“回归通过/时序收敛/可放行”。

### 5.1 环境约束（仓库既有事实）

- `sim/Makefile` 与 `sim/run_*.ps1` 为 Windows 语义（硬编码工作区绝对路径、以 `;` 作 PATH 分隔），Linux 下不可直接执行。
- 器件为 `xczu15eg-ffvb1156-2-i`，物理层依赖 GTHE4 硬核原语；无 Vivado 不能独立编译。

---

## 6. 变更记录

| 日期 | 版本 | 变更内容 | 证据 |
|------|------|---------|------|
| 2026-12-21 | V0.1（草案） | 首次编制 VDD，登记版本标识、基线、组成、环境与限制 | 本文件 |
| 2026-12-21 | — | 代码侧相对基线无 RTL 功能变更（本批次仅文档与 CI 脚本） | `git diff --stat b689cc2..HEAD -- rtl/` |
| 2026-12-21 | — | `repo_hygiene` 2539→2538：仅因 `docs/RTM_10G_MAC_2026-002.md` 移除 75 处 `file:///c:/…` 硬编码路径，该文件不再被计为 `hardcoded-path-doc`；未改判定规则 | 见 [RTM](RTM_10G_MAC_2026-002.md) 与 `ci/repo_hygiene.py:64-70,127-137` |
| 2026-12-21 | — | `doc_traceability` 57→51：6 项 `dd-section-missing` 归零（DD 章节引用改指真实章节）；`toe-claim-without-rtl` 36、`rtm-id-missing-in-prd` 15 未变 | `python3 ci/doc_traceability.py` |

> 上一版本（本 VDD 之前）无正式“软件版本说明”，故无历史 VDD 行可对照；此前的版本演进见 [REV-INDEX-10G-MAC.md](REV-INDEX-10G-MAC.md)。

---

## 7. 已知问题与限制

| 编号 | 问题 | 证据 | 影响 |
|------|------|------|------|
| L-01 | 产品版本号两套口径（0x0000_0A01 ↔ 0x0101_0001） | §2.1 | 交付标识不唯一，待 D1/配置管理员定值 |
| L-02 | 门禁未通过（`repo_hygiene` 2538、`doc_traceability` 51） | §3.2 | 不可作为放行依据 |
| L-03 | 仓库被 Git 跟踪的构建产物约 2538 项（`.wdb`/`.log`/`.jou`/`xsim.dir/` 等） | `ci/run_all.py` 输出 | 交付包需清洗，属配置管理整改 |
| L-04 | PRD/HLD 的 L3/L4 卸载声明在 `rtl/` 无实现（`toe-claim-without-rtl` 36 项） | `ci/doc_traceability.py` | 范围处置待 `CR-2026-001` 批准 |
| L-05 | 15 个 RTM 衍生需求 ID 在 PRD 中无定义 | `ci/doc_traceability.py` | 追溯链上行断点，待需求补编号 |
| L-06 | 15 条 Issue“已终结但验证人为空” | [Issue_Closure_Todo_2026-12-21.md](Issue_Closure_Todo_2026-12-21.md) | 闭环证据不足，不得视为已闭环 |
| L-07 | 动态验证全部 NOT RUN | §5 | 本版本无功能/时序证据 |
| L-08 | `docs/Security_Design_Spec.md` 页头缺文档编号（DOC） | `ci/gjb_evidence.py` | 由安全任务责任方处置，本轮不触碰 |

---

## 8. 未确认项（待确认清单）

| 编号 | 待确认项 | 建议确认角色 | 当前处理 |
|------|---------|-------------|---------|
| U-01 | 产品版本号以哪套为准（§2.1） | D1 架构师 + 配置管理员 | 并列登记，不择一 |
| U-02 | 本 VDD 文档编号 `MAC10G-VDD-001` 是否符合配置管理编号体系 | 配置管理员 | 标注“待配置管理员确认” |
| U-03 | 集成指南页头 v1.0 与变更记录 v1.1 不一致，以哪个为准 | D11 + 配置管理员 | 并列登记 |
| U-04 | 功耗/热分析文档版本号（v1.3/v1.2 后是否需因 MI-062-C 升版） | D11 + 配置管理员 | 标注“修订记录未登记该版本” |
| U-05 | 密级最终值 | 项目经理 R7 | 暂沿用“内部” |
| U-06 | 交付基线是否以本轮 `fix/doc-closure` 树（`c934c77` + 本轮文档改动）为准 | 配置管理员 + R7 | 未打 tag |

---

## 9. 签署

| 角色 | 姓名/代号 | 日期 | 结论 |
|------|-----------|------|------|
| 编制 | 待签 | 待签 | 待签 |
| 审核 | 待签 | 待签 | 待签 |
| 批准 | 待签 | 待签 | 待签 |

> 本栏姓名/日期/结论均未填写，由签署责任人本人手工填写；未签署前本文件仅为草案，不构成受控发布。
> 本文档由文档工程师（D11）编制，**未代任何角色签字**。
