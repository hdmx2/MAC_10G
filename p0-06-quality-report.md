# P0-06 / P1-09 / P1-10 / P0-04 证据准备与配置管理整改报告

| 项目 | 内容 |
|------|------|
| 任务 | 补齐全自动化的 GJB 证据、配置管理与问题关闭记录（不代替用户签字） |
| 仓库 | `MAC_10G`（GitHub `hdmx2/MAC_10G`，默认分支 `master`） |
| 工作分支 | `fix/p0-06-quality`（本地；**未推送、未打 tag、未动 master**） |
| 基线提交 | `64b02cc7e663c5385253dc5486fcc15072dc49f9`（tree `87108dd`） |
| 基线补丁 | `remediation-base.patch`，sha256 `2f9d245b1a1f25a1c41eb975b752271d1756109062b705b7cd960b8c7d8d9557`（tree `ba7ce8f0…`，对应 `f427c77`）→ 本地提交 `aadd23e` |
| 整改提交 | `9fef0e3`（内容）、`1218acd`（基线报告重生成） |
| 最终树 | `16191b3a3c945b0a208c6dc037d1686a59c0ca86` |
| 交付补丁 | `p0-06-quality.patch`（相对 `aadd23e`），sha256 `e11f56df4280e2ebe5fdb6333b017124f2fd708e6201e61356f197c6bc03fdf5`，11 文件 +1301/−76 |
| 补丁自检 | 在 `aadd23e` 上 `git apply --check` 通过，应用后 `git write-tree` = `16191b3a…`，与分支 HEAD 树一致 |
| 门禁（`ci/run_all.py`） | **FAIL：2539 / 0 / 57 = 2596**，与整改前同树口径完全一致（未放宽判定、未改计数） |
| 证据检查（`ci/gjb_evidence.py`） | **FAIL：32 项待补**（blocking 7 / major 22 / minor 3），待人工签批 22 行、待人工验证关闭 15 条 |
| 动态验证 | **XSim / Vivado 全部 NOT RUN**（本环境无 `vivado` / `xvlog` / `xelab` / `xsim`） |
| 签署 | 全部保持“待签”；本报告与所改文档**均未代填姓名、日期、结论** |

> **判定声明**：本轮不产生任何仿真、综合、时序、功耗、CDC、DRC 结论；不声称门禁通过；不声称评审通过。
> 证据检查的 32 项发现是**如实登记的证据缺口**，不是通过放宽容差“变绿”的对象。

---

## 1. Finding 汇总

| ID | 任务项 | 文件 / 行 | 改了什么 | 静态验证 |
|----|--------|-----------|---------|---------|
| Q-01 | P0-06 | `ci/gjb_evidence.py:1-924`（新增） | 新增独立证据检查脚本，9 个检查项，输出 JSON + Markdown | 实跑：9 检查项 / 5 FAIL / 32 findings；退出码 1 |
| Q-02 | P0-06 | `ci/gjb_evidence.py:437-508`、报告 §"需人工签批清单" | 只读取签署栏占位，生成 22 行人工签批清单（姓名/角色/日期/结论一律待人工） | 全部签署行仍为“待签/待核验”，无代填 |
| Q-03 | P1-09 | `ci/baseline_report.md:3-12` | 删除不存在的提交 `524ad7a`，改为“基线提交 + 补丁 sha256 + 补丁树”可复现标识，并加追溯勘误 | `git cat-file -t 524ad7a` 失败（旧值）；`64b02cc` 与 `ba7ce8f` 均可 `cat-file` 命中 |
| Q-04 | P1-09 | `docs/Micro_Improvement_Log.md:4,56-62` | 索引目录补入 MI-064 / MI-065 / MI-067，更新“最后更新”，注明 MI-066 未登记 | `mi` 检查 PASS（索引 3/3、正文条目 3/3） |
| Q-05 | P1-09 | `docs/REV-INDEX-10G-MAC.md:7,118,120,230,240` | 登记人工关闭台账与证据规范、V1.2 版本记录（待签）；核对“最新有效”指针本已指向 TR-2026-009 | 指针字符串检查 PASS；无“最新有效=TR-005”残留 |
| Q-06 | P1-09 | `docs/Configuration_Item_List_2026-12-21.md:177-195` | 新增“基线 tag 计划（已准备，未执行）”：tag 名/类型/目标树/前置条件/命令，明确未执行 | `git tag` = 0 条；`git symbolic-ref -q HEAD` = `refs/heads/fix/p0-06-quality` |
| Q-07 | P1-09 | `docs/Configuration_Item_List_2026-12-21.md:18-21,113-122,197-211,226-231` | 登记整改分支、基线补丁树（可追溯）、证据规范、5.3 本轮配置项、校验记录 | `cil` 检查只余 1 项（18 补丁树 `a98f2b0` 不在本仓库，如实登记） |
| Q-08 | P1-10 | `docs/Issue_Closure_Todo_2026-12-21.md:1-…`（新增）、`docs/Issue_Log.md:103` | 15 条“已终结但验证人=`-`”单列台账（状态/行号/原闭环依据/验证人/关闭日期/处置），Issue_Log 加指针 | `iss` 检查：台账与 Issue_Log 集合完全一致（15/15），无漂移 |
| Q-09 | P0-04 | `.gitignore:83-104`、`evidence/README.md`（新增） | 设计 `evidence/<日期>-<批次>/` 路径与命名；白名单 CSV/日志/报告，黑名单 bit/xsa/dcp/wdb/jou/xpr…；写 Windows 采集命令 | `pack` 检查 PASS：4 条白名单可用、4 条二进制全部被拦、`sim/fullcase_results/` 仍被忽略 |
| Q-10 | P2 | `ci/README.md:11,24,90-112,124,138,162,190-203,218-221` | 删除“FAIL 是期望基线/预期存量问题”表述，改为“真实阻断、不得作为放行依据”；同步实测计数 2596；登记新脚本 | 关键词检索无“预期结果/这是预期”残留 |
| Q-11 | P2 | `ci/run_all.py:224-226,322-327` | **仅报告模板文案**：把“基线失败为预期结果”改为“FAIL 是阻断项”；未动 `ok`/退出码/统计 | `git diff` 仅 2 处字符串；`run_all.py` 实测仍 2539/0/57 |
| Q-12 | P1-09/P2 | `ci/baseline_report.md:9-12` | 追溯勘误：记录旧提交不可达、旧口径 2618 与本次实测 2596 的差异来源（22 项 DD 引用修正） | 重生成报告与 `run_all.py` 输出一致（2539/0/57） |

---

## 2. 逐项说明

### Q-01 P0-06 独立证据检查脚本

- **文件/行**：`ci/gjb_evidence.py`（新增 707 行）；`ci/README.md:90-112` 说明其**不属于** `run_all.py` 门禁集合。
- **改了什么**：实现 9 个检查项并输出结构化报告：
  `doc`（GJB 438C 必需文档 14 项 + 文档头编号/版本/日期）、`rev`（TR-2026-009 记录字段/结论/签署/复评条件）、
  `cil`（配置项清单字段 + `git cat-file` 追溯 + tag 自洽）、`rtm`（需求 ID、§8.1 衍生需求与实际缺口一致、链接可解析）、
  `sig`（签署栏占位 + 人工签批清单）、`iss`（假关闭与人工台账一致性）、`mi`（MI 索引/条目）、
  `pack`（P0-04 忽略规则可执行效果）、`link`（交叉指针）。
  输出：终端摘要 / `--json` / `--markdown`；退出码 0/1/2 与 `ci/` 既有约定一致。
- **为什么**：GJB 证据此前只存在于人工文档里，无法自动核对；把“文档存在性、追溯链、签署占位、问题关闭”变成可复跑清单，且**不碰门禁**，避免用放宽判定换取绿色。
- **静态验证**（本机 Linux，Python 3.13.5）：
  - `python3 ci/gjb_evidence.py` → 9 检查项，5 FAIL，32 findings（blocking 7 / major 22 / minor 3），退出码 1；
  - `python3 ci/run_all.py` → 2539 / 0 / 57 = 2596，与基线补丁树同口径**未变**；
  - `git diff aadd23e HEAD -- ci/run_all.py` 仅 2 处文案，`CHECK_MODULES`、`common.CheckResult.ok`、退出码均未改；
  - 过程中发现并修正脚本自身缺陷：`git cat-file -e <rev>^{kind}` 的 f-string 丢花括号导致全部误判“不可追溯”，修复后 `64b02cc`、`ba7ce8f` 均命中。
- **Windows + Vivado 2020.2 命令与验收点**：

```powershell
# 仅静态检查，无需 Vivado；Windows 自托管 runner/工作站
Set-Location <仓库根>
python ci\gjb_evidence.py --json ci\gjb_evidence_report.json --markdown ci\gjb_evidence_report.md
python ci\run_all.py
```

  验收：① `gjb_evidence.py` 能生成 JSON/Markdown 且 finding 数与 Linux 侧一致；② 补齐证据后对应类别 finding 归零；
  ③ `run_all.py` 计数**不得**因本脚本存在而变化（仍为 2539/0/57，直到另有整改）。

### Q-02 P0-06 签署栏“待签”与需人工签批清单

- **文件/行**：`ci/gjb_evidence.py` `check_signatures()`；报告章节“需人工签批清单（姓名/角色/日期/结论）”。
- **改了什么**：扫描 PRD/HLD/DD/用户手册/集成指南/RTM/测试报告/配置项清单/评审记录/REV-INDEX/438C 计划共 11 份受控文档的签署栏；输出 22 行清单，列“文档/签署栏/角色/姓名/日期/结论/当前状态”。姓名一律“待人工填写”，结论“待人工签署”。
- **为什么**：“不能代替用户签字”。脚本只做状态读取，不做签署动作；同时把“缺签署栏”的 5 份文档（PRD/HLD/DD/用户手册/集成指南）显式暴露为 blocking，而不是用空表掩盖。
- **静态验证**：22 行中 20 行为“待签/待签（已填日期无实名）”；仅 `docs/GJB_438C_Conversion_Plan.md` 的“编制=研发项目组 / 2026-08-13”被判“已填（需核验授权）”，以 minor 登记，要求人工核验授权，不推定有效。
- **Windows + Vivado 2020.2**：同上静态命令；验收：清单行数与文档签署栏行数一致，且**不得**出现脚本写入的姓名/日期。

### Q-03 P1-09 基线报告引用不存在的提交

- **文件/行**：`ci/baseline_report.md:3-12`（原第 4 行 `@ 524ad7a`，第 8 行“基线失败为预期结果”）。
- **改了什么**：头部改为 `fix/p0-06-quality @ 9fef0e3` + “基线来源：`64b02cc` + `remediation-base.patch`（sha256 `2f9d245b…`，树 `ba7ce8f0…`）”；正文重生成（`--write-baseline`）；增“追溯勘误”段说明旧值不可达、旧口径 2618 与实测 2596 的差额来源。
- **为什么**：`524ad7a` 在本仓库不存在（`git cat-file -t` 返回 `Not a valid object name`），基线报告因此不可追溯；单改文字而不重跑会造成“报告数字与树不对应”，故按可复现树重生成。
- **静态验证**：`git cat-file -e 64b02cc^{commit}` = 0；`git cat-file -e ba7ce8f^{tree}` = 0；`524ad7a` 仍不可达（作为勘误对象保留说明）；报告统计与 `run_all.py` 实测一致。
- **Windows + Vivado 2020.2 命令与验收点**：

```powershell
git cat-file -e 64b02cc7e663c5385253dc5486fcc15072dc49f9^{commit}; echo $LASTEXITCODE   # 期望 0
git cat-file -e ba7ce8f03f69ad18d613766a13d15ecb35cbc00b^{tree}; echo $LASTEXITCODE       # 期望 0
python ci\run_all.py --write-baseline                                                    # 仅重生成报告
```

  验收：① 报告头部不再出现任何不可达提交；② 报告 total 与同树 `run_all.py` 终端汇总一致；③ 不产生新的仿真/综合结论。

### Q-04 P1-09 MI 台账索引

- **文件/行**：`docs/Micro_Improvement_Log.md:4`（最后更新）、`:56-62`（索引 3 行 + 补齐说明）。
- **改了什么**：索引目录补 MI-064（全 case 回归清单与入口）、MI-065（GT 用户时钟/复位域/中断同步）、MI-067（RX FIFO 深度收敛 16384）；声明 MI-066 无证据不设行；`最后更新` 改为 2026-12-21。
- **为什么**：三条 MI 已在文末补登，但索引仍停在 MI-063，检索时会被判“未登记”；这是 P1-09 配置管理断档的直接证据。
- **静态验证**：`python3 ci/gjb_evidence.py` 的 `mi` 项由 3 findings 变为 **PASS**（索引 3/3、正文 3/3、MI-066 有声明）。
- **Windows + Vivado 2020.2**：无需 Vivado；验收命令 `python ci\gjb_evidence.py`，`mi` 项应为 PASS。

### Q-05 P1-09 REV-INDEX 指针

- **文件/行**：`docs/REV-INDEX-10G-MAC.md:7,118,120,230,240`。
- **改了什么**：核对“最新有效评审 = TR-2026-009（不通过，整改中）”本已正确，未改结论；新增人工关闭台账、`evidence/README.md` 两个索引条目；新增 V1.2 版本记录与“质量工程师（V1.2 更新）待签”签署行。
- **为什么**：本轮新增两份受控文件与一个脚本，若不入索引则又形成“文档存在但索引缺失”的新断档；同时不得把未签版本写成已生效。
- **静态验证**：`link` 检查 6 条交叉指针全部 PASS；`pointer-missing` 为 0。
- **Windows + Vivado 2020.2**：无需 Vivado；验收：`python ci\gjb_evidence.py` 的 `link` 项 PASS，且 REV-INDEX 仍显示 TR-2026-009 为最新有效、TR-2026-005 为前次有效。

### Q-06 P1-09 tag / 基线计划（未执行）

- **文件/行**：`docs/Configuration_Item_List_2026-12-21.md:177-195`。
- **改了什么**：给出 tag 名 `baseline-10g-mac-2026-12-21`、类型（附注）、目标树 `ba7ce8f…`、四项前置条件、批准后命令（含“期望 tree”校验），并显式标注**未执行**。
- **为什么**：任务要求“准备 tag/基线计划但不要打 tag”；计划入清单才能让配置管理员与 QA 共用同一判定口径。
- **静态验证**：`git tag` 输出为空；`git rev-parse HEAD` 仍在 `fix/p0-06-quality`；CIL 的“基线 tag = 未打”与仓库一致（`cil` 项无 tag 冲突 finding）。
- **Windows + Vivado 2020.2 命令与验收点**：仅在用户批准后执行

```powershell
git tag -a baseline-10g-mac-2026-12-21 -m "10G MAC IP 基线：TR-2026-009 整改批次（含 p0-06-quality）"
git rev-parse baseline-10g-mac-2026-12-21^{tree}   # 期望 ba7ce8f… 或经批准的最终树
git push origin baseline-10g-mac-2026-12-21        # 需单独授权
```

  验收：① tag 创建前 CIL 签署与评审记录签署完成；② 推送前确认 0 构建产物被纳入；本轮**不执行**。

### Q-07 P1-09 配置项清单更新

- **文件/行**：`docs/Configuration_Item_List_2026-12-21.md:18-21`（整改分支 / 基线补丁树 / 证据规范）、`:113-122`（新增配置项）、`:197-211`（5.3 本轮整改配置项）、`:226-231`（校验记录）。
- **改了什么**：补记分支 `fix/p0-06-quality`、基线补丁树（可追溯）、`p0-06-quality.patch`、证据规范；登记 6 个新增/修改配置项；校验记录补“补丁摘要/证据检查/本轮门禁/tag”四行。
- **为什么**：原清单只描述 18 补丁候选树（`a98f2b0…`，在本仓库不可达），本轮整改的配置项没有任何登记，属 CM 断档。
- **静态验证**：`cil` 项由 3 findings 降为 1（唯一保留：18 补丁树 `a98f2b0…` 不可达，属另一批次的已知问题，如实登记为 blocking，待提供可达对象）；`64b02cc`、`ba7ce8f` 均通过追溯校验。
- **Windows + Vivado 2020.2**：无需 Vivado；验收：`python ci\gjb_evidence.py` 的 `cil` 项统计中 `base_commit_traceable=True`、`patch_tree_traceable=True`。

### Q-08 P1-10 Issue 假关闭清单

- **文件/行**：`docs/Issue_Closure_Todo_2026-12-21.md`（新增）；`docs/Issue_Log.md:103`（指针）。
- **改了什么**：逐条列出 15 条“状态已终结但验证人=`-`、无关闭日期”的条目（ISS-001~ISS-015：Closed 8 / Resolved 1 / Deferred 6），字段含原状态、Issue_Log 行号、责任人（原值“待定”）、原闭环依据（MI-059-D 或 MI-060-I Deferred 批准）、验证人=待人工验证、关闭日期=待人工填写、处置=待人工验证关闭；另单列 ISS-035~038（Open，非假关闭）。Issue_Log 仅加指针说明，**未改任何行状态、未填姓名/日期**。
- **为什么**：这是假关闭风险的直接证据；但“关闭”必须由验证人签署，不能由脚本或 QA 推定，所以只做清单化与一致性校验。
- **静态验证**：脚本解析 Issue_Log 得 15 条，与台账集合完全一致（`issue-closure-list-drift` 为 0）；台账含“关闭日期”栏；`docs/Issue_Log.md` 主表无该列已登记为 minor 结构性缺口。
- **Windows + Vivado 2020.2**：无需 Vivado；验收：`python ci\gjb_evidence.py` 的 `iss` 项 `closed_without_verifier=15`，且 `closure_list_rows=15`；人工逐条补证据后该数应递减至 0。

### Q-09 P0-04 证据打包与 `.gitignore` 例外

- **文件/行**：`.gitignore:83-104`（P0-04 段）、`evidence/README.md`（新增，命名/类型/采集命令/限制）。
- **改了什么**：
  - 路径：`evidence/<YYYY-MM-DD>-<批次>/`，含 `SUMMARY.md`、`fullcase_results_<时间戳>.csv`、`logs/<CASE-ID>_<tb>.log`、`reports/{repo_state,timing_summary,cdc,drc,power,utilization}_<时间戳>.*`；批次不复用、不覆盖历史。
  - 白名单（`!` 放行）：`*.csv`、`*.log`、`*.md`、`*.json`、`*.rpt`；黑名单（显式封死）：`*.bit`、`*.xsa`、`*.dcp`、`*.wdb`、`*.wdf`、`*.jou`、`*.pb`、`*.xpr`、`*.str`、`*.rpx`、`*.sdb`。
  - `sim/fullcase_results/` 保持忽略（MI-064 约定不变）。
- **为什么**：原 `.gitignore` 整体排除 `sim/fullcase_results/`，导致“跑完也无证据可归档”，P0-04 无法闭环；但若简单放开整个目录，会把 bit/xsa/波形一并入库，反而破坏仓库卫生。
- **静态验证**：`python3 ci/gjb_evidence.py` 的 `pack` 项 **PASS**——用 `git check-ignore --no-index` 实测：4 条白名单路径均**未**被忽略，4 条二进制路径均**被**忽略，`sim/fullcase_results/*.csv` 仍被忽略。
- **已知冲突（遗留）**：`repo_hygiene` 把任意被跟踪的 `*.log`/`*.rpt` 计为构建产物，证据首次入库会使门禁 finding 增加；allowlist 属 P0-05 责任方决定，本轮**不修改**门禁规则。
- **Windows + Vivado 2020.2 命令与验收点（本轮 NOT RUN）**：

```powershell
$repo  = "<仓库根>"; $batch = "2026-12-21-fullcase-01"; $ev = Join-Path $repo "evidence\$batch"
Set-Location $repo
New-Item -ItemType Directory -Force -Path "$ev\logs", "$ev\reports" | Out-Null
git rev-parse HEAD, HEAD^{tree}, status --short | Tee-Object "$ev\reports\repo_state_$(Get-Date -f yyyyMMdd-HHmm).log"
powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1
Copy-Item sim\fullcase_results\*.csv "$ev\fullcase_results_$(Get-Date -f yyyyMMdd-HHmm).csv"
Copy-Item sim\fullcase_results\*.md "$ev\SUMMARY.md"
Copy-Item sim\fullcase_results\* -Recurse -Include *.log -Destination "$ev\logs"
vivado -mode batch -source synth\run_vivado.tcl
# open_run impl_1 后：
# report_timing_summary -file evidence/<批次>/reports/timing_summary_<时间戳>.rpt
# report_cdc -file ...cdc...; report_drc -file ...drc...
# report_power -file ...power...; report_utilization -file ...utilization...
Get-ChildItem $ev -Recurse -File | Get-FileHash -Algorithm SHA256 | Format-Table -AutoSize
git status --short    # 只许出现 csv/log/md/json/rpt，不得出现 bit/xsa/dcp/wdb
```

  验收：① `git status` 无二进制；② `SUMMARY.md` 与实际命令、用例数、Vivado 版本、器件一致；③ 未实跑时只写 NOT RUN；
  ④ 归档后 `gjb_evidence.py` 的 `pack` 仍 PASS。

### Q-10 P2 `ci/README` “FAIL=期望基线”表述

- **文件/行**：`ci/README.md:11`、`:138-139`、`:162`、`:190-203`、`:218-221`；`:24`、`:90-112`、`:124`（新增脚本说明）。
- **改了什么**：把“当前基线失败是预期结果”“这是预期的存量问题”“基线失败…该阶段不修复”等表述改为“FAIL=未通过/阻断，不得作为放行依据”，并补“逐类消除 finding、保留差值”的整改口径；实测计数由 2618 更新为 2596（2539/0/57），保留 2618 作为历史干净树口径对照。
- **为什么**：该表述把真实失败正常化，是 P0-05 “门禁失去意义”的文档根因；同时旧计数与当前树不符，会误导审核。
- **静态验证**：`grep` 无“预期结果/这是预期”残留；`## 5.` 标题改为“当前门禁实测结果（2026-12-21，FAIL 未通过）”；与 `run_all.py` 实测一致。
- **Windows + Vivado 2020.2**：无需 Vivado；验收：README 中所有 FAIL 描述均指向“阻断/整改”，且计数与本地 `python ci\run_all.py` 一致。

### Q-11 P2 `run_all.py` 报告模板文案

- **文件/行**：`ci/run_all.py:224-226`、`:322-327`（`write_baseline` 内两处字符串）。
- **改了什么**：**仅替换文案**——报告导语由“基线失败为预期结果”改为“FAIL 表示门禁未通过，是阻断项，不是可接受的‘期望基线’”；结论三条改为“未通过/不得放行/逐类消除 finding”。生成器不再自动产出“预期失败”表述。
- **为什么**：只改 `baseline_report.md` 会让下次 `--write-baseline` 又把错误表述写回；根因在模板。
- **静态验证**：`git diff aadd23e HEAD -- ci/run_all.py` 只有 2 个 hunk 的字符串，无 `ok`、`CHECK_MODULES`、`return`、统计代码变更；重生成前后 `run_all.py` 均为 2539/0/57。
- **边界**：如评审认为 `run_all.py` 不应有任何改动，可整段回退该 hunk，仅保留 `baseline_report.md` 的人工勘误（本报告 Q-03/Q-12 仍成立，但需在下次重生成时复查）。
- **Windows + Vivado 2020.2**：`python ci\run_all.py --write-baseline` 后检查报告首段与结论段不得出现“预期/期望基线”。

### Q-12 P1-09 基线报告追溯勘误

- **文件/行**：`ci/baseline_report.md:9-12`。
- **改了什么**：记录旧头部 `trae/agent-fba689a2c6824375 @ 524ad7a` 不可达、旧口径 2618（2539/0/79）与本次实测 2596（2539/0/57）的 22 项差额来源（DD 章节引用修正），并声明“未修改任何判定规则”。
- **为什么**：只改数字不写差异原因，会在评审时被当成“悄悄改数”。
- **静态验证**：差额 22 = `doc_traceability` 79→57；`repo_hygiene` 2539 双向一致；`param_consistency` 0。
- **Windows + Vivado 2020.2**：无需 Vivado；验收：报告 `## 5. 结论` 与 `## 1. 总览` 的合计一致，且与终端汇总一致。

---

## 3. 需人工签批清单（姓名 / 角色 / 日期 / 结论）

完整 22 行见 `gjb_evidence_report_20261221.md` 的“需人工签批清单”章节（由脚本从各文档签署栏读取）。要点：

| 文档 | 角色 | 姓名 | 日期 | 结论 | 当前状态 |
|---|---|---|---|---|---|
| `docs/PRD_10G_MAC_IP.md` | 项目经理 / 文档工程师 | 待人工填写 | 待人工填写 | 待人工签署 | **缺签署栏** |
| `docs/High_Level_Design.md` | 项目经理 / 架构师 | 待人工填写 | 待人工填写 | 待人工签署 | **缺签署栏** |
| `docs/Detailed_Design.md` | 项目经理 / 架构师 | 待人工填写 | 待人工填写 | 待人工签署 | **缺签署栏** |
| `docs/User_Manual_10G_MAC_IP.md` | 文档工程师 | 待人工填写 | 待人工填写 | 待人工签署 | **缺签署栏** |
| `docs/Integration_Guide_10G_MAC_IP.md` | 文档工程师 | 待人工填写 | 待人工填写 | 待人工签署 | **缺签署栏** |
| `docs/RTM_10G_MAC_2026-002.md` | 产品经理 / QA | 待人工填写 | 2026-08-12（原值，无实名） | 待人工签署 | 待签（需核验授权） |
| `docs/Test_Report_2026-12-21.md` | D3 / D11 / QA-01 / R7 | 待人工填写 | 待人工填写 | 待人工签署 | 待签 |
| `docs/Configuration_Item_List_2026-12-21.md` | 配置管理员 / D11 / R7 / QA-01 | 待人工填写 | 待人工填写 | 待人工签署 | 待签 |
| `docs/GJB_Review_TR-2026-009/Review_Record_2026-12-21.md` | 7 个角色 + 批准 | 待人工填写 | 待人工填写 | 不通过 / 待批准 | 待签 |
| `docs/REV-INDEX-10G-MAC.md` | D11 / 质量工程师 | 待人工填写 | 待人工填写 | 待人工签署 | 待签 |
| `docs/GJB_438C_Conversion_Plan.md` | 编制 / 审核 / 批准 / 标准化审查 | 研发项目组（需核验授权） | 2026-08-13 | 待人工签署 | 1 行已填待核验 |

> 脚本与质量工程师**不代签**；未取得授权前，上述文档一律视为未签署。

---

## 4. 待人工验证关闭的 15 条 Issue

ISS-001（Closed）、ISS-002（Resolved）、ISS-003（Closed）、ISS-004（Closed）、ISS-005（Closed）、
ISS-006（Deferred）、ISS-007（Closed）、ISS-008（Closed）、ISS-009（Deferred）、ISS-010（Deferred）、
ISS-011（Closed）、ISS-012（Deferred）、ISS-013（Deferred）、ISS-014（Closed）、ISS-015（Deferred）。

明细与关闭规则见 `docs/Issue_Closure_Todo_2026-12-21.md`；全部 15 条的验证人/关闭日期均为待人工，未编造姓名或日期。

---

## 5. 静态验证汇总

| 命令 | 结果 |
|------|------|
| `git rev-parse HEAD HEAD^{tree}` | `1218acd` / `16191b3a3c945b0a208c6dc037d1686a59c0ca86` |
| `git tag` | 0 条（未打 tag） |
| `git symbolic-ref -q HEAD` | `refs/heads/fix/p0-06-quality`（非 detached） |
| `python3 ci/run_all.py` | FAIL：2539 / 0 / 57 = **2596**（与基线补丁树同口径，未变） |
| `python3 ci/gjb_evidence.py` | FAIL：9 检查项 / 5 失败 / **32 findings**（blocking 7、major 22、minor 3） |
| `git apply --check p0-06-quality.patch`（在 `aadd23e` 上） | 通过；应用后 tree = `16191b3a…`，与 HEAD 一致 |
| `git cat-file -e 64b02cc^{commit}` / `ba7ce8f^{tree}` | 均通过 |
| `git status --short`（交付前） | 仅两份未跟踪的证据报告产物，无构建产物 |

---

## 6. Windows + Vivado 2020.2 复跑与验收点（本轮全部 NOT RUN）

| 项 | 命令 | 验收点 | 本轮状态 |
|---|---|---|---|
| 静态门禁 | `python ci\run_all.py` | 2539 / 0 / 57，退出码 1（真实失败） | 已在 Linux 实跑；Windows 未跑 |
| 证据检查 | `python ci\gjb_evidence.py --json ci\gjb_evidence_report.json` | 9 检查项；补齐后对应 finding 归零 | 已在 Linux 实跑 |
| 全 case 回归（52 active） | `powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1` | 退出码 0；CSV 52 行全 PASS；无 `TIMEOUT`/`PASS: 0` | **NOT RUN** |
| 历史入口回归 | `sim\run_regression_mi059b.ps1` | 46/46 通过且判据收紧 | **NOT RUN** |
| 综合 | `vivado -mode batch -source synth\run_vivado.tcl` | 0 error；WNS ≥ 0 | **NOT RUN** |
| 实现 + 报告 | `open_run impl_1` 后 `report_timing_summary/cdc/drc/power/utilization -file evidence/<批次>/reports/...` | WNS/WHS ≥ 0；CDC 无 Unsafe；DRC 关键项 0 | **NOT RUN** |
| 证据归档 | `evidence/README.md` §4 采集命令 | 只出现 csv/log/md/json/rpt；无 bit/xsa/dcp/wdb | **NOT RUN** |

> 验收门槛：动态与综合未实跑前，任何“回归通过 / 时序收敛 / 可放行”的表述均不成立；本轮只完成**证据基础设施与台账**。

---

## 7. 遗留与未修项（如实登记）

| 编号 | 项 | 证据 | 建议责任角色 |
|---|---|---|---|
| L-01 | 5 份受控文档缺签署栏（PRD/HLD/DD/用户手册/集成指南） | `sig` 项 SIG-01~SIG-05（blocking） | D11 / R7 |
| L-02 | 6 份文档头缺 `文档编号`（DD、CSR、集成指南、用户手册、开发计划、安全设计）；2 份缺 `版本`（功耗、热分析） | `doc` 项 DOC-01~DOC-08 | D11 |
| L-03 | 缺《软件版本说明》（GJB 438C VDD） | `doc` DOC-09（blocking） | D11 / R7 |
| L-04 | RTM 含 66 处 `file:///c:/…` 绝对路径链接；REV-INDEX 18 处；Issue_Log “关联文档” 6 条指向不存在的文件名 | `rtm` RTM-01；`repo_hygiene` hardcoded-doc 35 文件 | D11（P1-11/P2-01） |
| L-05 | 配置项清单登记的第 18 补丁树 `a98f2b0…` 在本仓库不可达 | `cil` CIL-01（blocking） | 配置管理员 |
| L-06 | Issue_Log 主表无“关闭日期”列，闭环时间不可追溯 | `iss` minor finding | QA-01 |
| L-07 | 证据目录被跟踪的 `*.log`/`*.rpt` 会被 `repo_hygiene` 计为产物，需 allowlist 决策 | `ci/README.md:218-221` | CI/QA（P0-05） |
| L-08 | PRD/HLD 的 TOE 声明与 `rtl/` 实现断裂（P0-01）需用户 CR；本轮未触碰 | `doc_traceability` TOE 36 项 | R7 / 产品经理 |
| L-09 | MI-064 编号双定义（RTL 注释 vs 批次口径）、MI-066 无证据 | `docs/Micro_Improvement_Log.md:1567` | D11 |
| L-10 | 动态仿真、综合、时序、功耗、CDC、DRC、上板：**NOT RUN** | 本报告 §6 | D3 / D2 |

---

## 8. 交付物

| 文件 | 说明 |
|---|---|
| `p0-06-quality.patch`（共享目录 `mac10g-remediation/`） | 相对 `aadd23e` 的完整补丁；sha256 `e11f56df…3fdf5` |
| `gjb_evidence_report_20261221.json` | 结构化证据报告（9 检查项 / 32 findings / 22 签批行 / 15 关闭项） |
| `gjb_evidence_report_20261221.md` | 同上 Markdown 版（含需人工签批清单与待关闭清单） |
| 分支 `fix/p0-06-quality` | 本地 3 个提交（基线 + 内容 + 报告），未推送、未打 tag |
