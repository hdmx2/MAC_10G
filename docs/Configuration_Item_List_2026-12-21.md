# 10G MAC IP 候选批次配置项清单

| 项目 | 内容 |
|------|------|
| 文档编号 | CIL-10G-MAC-2026-12-21 |
| 文档版本 | V0.1（草案，待批准） |
| 编制日期 | 2026-12-21 |
| 编制角色 | 配置管理员 / 文档工程师（D11） |
| 适用基线 | `64b02cc7e663c5385253dc5486fcc15072dc49f9`（`origin/master`） |
| 候选批次 | 补丁 `0001`–`0018` |
| 整改分支 | `remediation/p0-2026-12-21`（整改补丁以文件交付，**未提交、未推送、未打 tag**） |
| 最终门禁 | **2596 = 2539 + 0 + 57**（含本批文档）；干净候选树 **2618 = 2539 + 0 + 79** |
| 候选树 | `a98f2b070e551c699b482e59117f6c3bd2df1c64` |
| 候选包 | `fullcase-bundle.zip` |
| 候选包 SHA-256 | `7867943da63dd58e937b881425f83268c3dcc957046fc9d0179e48e269619599` |
| 基线 tag | **未打（待用户批准）** |
| 推送状态 | **未推送**（仅本地独立分支） |
| 本轮整改分支 | `fix/p0-06-quality`（本地分支；未推送、未打 tag、未动 master） |
| 基线补丁树 | `ba7ce8f03f69ad18d613766a13d15ecb35cbc00b`（`64b02cc` + `remediation-base.patch`，补丁 sha256 `2f9d245b1a1f25a1c41eb975b752271d1756109062b705b7cd960b8c7d8d9557`；本批整改在此树上叠加） |
| 本轮整改补丁 | `p0-06-quality.patch`（P0-06 / P1-09 / P1-10 / P0-04 证据与配置管理整改） |
| 归档证据规范 | `evidence/README.md`（仅 CSV/日志/报告；bit/xsa/dcp/wdb 禁用；本轮 **NOT RUN**） |
| 文档状态 | 草案；签署栏为空，未经批准 |

> 本清单只登记候选批次的配置项标识与校验值，不表示该批次已通过评审、已验证或已获准归档。评审结论见 [TR-2026-009 评审记录](GJB_Review_TR-2026-009/Review_Record_2026-12-21.md)。

---

## 1. 基线标识

| 项 | 值 | 校验方式 |
|----|----|---------|
| 基线分支 | `origin/master` | `git rev-parse origin/master` |
| 基线提交 | `64b02cc7e663c5385253dc5486fcc15072dc49f9` | 完整 SHA-1，短号 `64b02cc` |
| 基线提交说明 | `TR-2026-008 整改批次全量一致性门禁` | `git log -1` |
| 候选树对象 | `a98f2b070e551c699b482e59117f6c3bd2df1c64` | `git rev-parse HEAD^{tree}` |
| 候选提交数 | 18 | `git rev-list --count 64b02cc..HEAD` |
| 变更规模 | 87 files changed, 11613 insertions(+), 2418 deletions(-) | `git diff --shortstat 64b02cc..HEAD` |
| 工作区 | 干净（`git status --short` 无输出） | 复现时实测 |

> 交接包 `README-apply.md` 曾声称 18 补丁树为 `9eb3399a4dcd9ecb7d9dc5dfdf307b2300c38d88`，与实测 `a98f2b0…` 不一致，已登记为 P2-02。本清单以实测 `a98f2b0…` 为准。

---

## 2. 补丁配置项（18 项）

| 序号 | 补丁文件 | 提交 | 提交说明 |
|------|---------|------|---------|
| 0001 | `patches/0001-ci-Vivado.patch` | `d19d7880c4763ef8054b300d1de8793ee9fcf562` | ci: 增加静态门禁与 Vivado 自托管回归入口 |
| 0002 | `patches/0002-fix-rtl-XGMII-FCS-CDC-GT.patch` | `9aac862f71c71055a5501ea3be8c0f0a7924cbe4` | fix(rtl): 统一 XGMII/FCS 契约并修复 CDC、GT 复位、中断与安全门控 |
| 0003 | `patches/0003-docs-sim.patch` | `2378e371c7c14abdeb7a5ee35c8523503e622cb2` | docs+sim: 回灌参数与接口描述，加固回归入口失败出口 |
| 0004 | `patches/0004-fix-datapath-p1.patch` | `8bb3afec30317b7a96fd7bb2a365b4c9ddec273e` | fix(rtl): 修复数据通路 P1 |
| 0005 | `patches/0005-fix-clock-reset.patch` | `cb08063688152657d12b75ba68cea0df03ec5857` | fix(rtl): 修正 GT 用户时钟、复位域与中断同步 |
| 0006 | `patches/0006-fix-security-safety.patch` | `52a4cea7957698d6facff55db7bbcb5db6e8c2ce` | fix(rtl): 加固安全启动、失效保护与监控 |
| 0007 | `patches/0007-fix-stats-resource.patch` | `8a9ed582d381015b33c0dc6350221b6ebf7a1ef1` | fix(rtl): 补齐统计清零/溢出并收敛 RX FIFO 与时钟门控 |
| 0008 | `patches/0008-verify-datapath.patch` | `663744668a60016d592b0ba8bcbfeacd6b74774e` | test: 修复无效判定并补 MAC-PCS 回环 |
| 0009 | `patches/0009-fix-tail-fcs-rxlast.patch` | `819b78665eb8c6499bf2db36975d32dc6a24781a` | fix(rtl): 修正 TX 尾拍/FCS 选项与 RX 空尾拍 |
| 0010 | `patches/0010-fix-term-crc.patch` | `1574a630adca0454cf9f3cd858b3aafdead90a62` | fix(rtl): 支持 RX 多 TERM 组合并统一 CRC 生成器 |
| 0011 | `patches/0011-fix-csr-vlan.patch` | `3d86aff5299bc7785d88cb98dde15c784a9e6ff9` | fix(rtl): 接通 PCS/PMA CSR 与 VLAN 路径 |
| 0012 | `patches/0012-fix-pcs-tx-block.patch` | `945eece600abaa1c5f642bc2896fc7292187b3bc` | fix(pcs): 移除 TX 双块注入并补 gearbox 溢出 |
| 0013 | `patches/0013-test-hardening.patch` | `4cc31489a3743477b8dacceb55c80f9b48df3473` | test: 加固 PCS/PMA 与 CDC 验证判定 |
| 0014 | `patches/0014-fix-cdc-handshake.patch` | `1b9dfcb97ca80ed3d8eaceae8b9537727fc0167c` | fix(cdc): 握手 ack 保持到 req 撤销 |
| 0015 | `patches/0015-rtl-cleanup.patch` | `b8569fe2c1c865a79b874a825be35930dee88c57` | refactor(rtl): 清理死模块并修正顶层断言 |
| 0016 | `patches/0016-vlan.patch` | `753e1b2ac5b467dd8a06dfcea0b117f6023f541f` | feat(mac): 实现 VLAN 标签插入与剥离 |
| 0017 | `patches/0017-vlan-stats.patch` | `5eee5b9898da0154f9fcb13e50f9b49edf4bca2c` | fix(mac): 修正 VLAN 剥离后的统计长度并暴露计数器 |
| 0018 | `patches/0018-fullcase-regression.patch` | `a770ec4c1452c62a40d8c8fea526db96e79ad38f` | test: 全 case 回归清单与入口 (MI-064) |

> 补丁日期均为 2026-12-20（提交作者日期）。`patches/0000-all-fullcase.patch` **未使用**：使用它会额外在仓库根写入 `fullcase-report.md` 与 `0018-fullcase-regression.patch`，与 18 补丁树不一致。

### 2.1 复现命令

```bash
git clone https://github.com/hdmx2/MAC_10G.git MAC_10G
cd MAC_10G
git checkout 64b02cc
git config user.name "GJB Review"
git config user.email review@local
for p in patches/000[1-9]-*.patch patches/001[0-8]-*.patch; do
  git -c am.keepcr=true am "$p" || exit 1
done
git rev-list --count 64b02cc..HEAD   # 期望 18
git status --short                  # 期望为空
git rev-parse HEAD^{tree}           # 期望 a98f2b070e551c699b482e59117f6c3bd2df1c64
sha256sum fullcase-bundle.zip       # 期望 7867943d…619599
```

> 不要使用 `patches/000*.patch`：该通配只匹配 `0001`–`0009`，会漏掉 `0010`–`0018`。

### 2.2 整改补丁（2026-12-21）

| 补丁 | 范围 | 关键内容 | 状态 |
|------|------|---------|------|
| `p0-02-pcs.patch` | PCS 64B/66B | 修正终止块 BTF 与 T lane 反序（如 T1 由 `0xE1` 改为 `0x99` 等）、`0x66/0x55` 映射、非法 txc 映射到 `0xFF`；数据块 SH=01 与 IDLE `0x1E`+`0x07` 原本正确，未改 | 静态 checker：256 种 txc，enc/dec FAIL=0，DEV=1（`0xF1` 标准有序集入口未实现）；XSim NOT RUN |
| `p0-03-05-test-gate.patch` | TB 判定 / 静态门禁 | 收敛假 PASS 失败出口与 PASS 判据；固定门禁计数口径，未放宽 `ci` 判定 | 2618（干净树）/ 2596（含文档）；整体仍 FAIL |
| `p0-06-docs.patch` | 文档 | 评审记录、配置项清单、测试报告、REV-INDEX、MI 台账、Issue_Log、RTM | 已应用；签署与 PRD 范围 CR 待人工 |

> 整改补丁位于整改分支 `remediation/p0-2026-12-21`，**未提交、未推送、未打 tag**。本轮仅产出增量文档 patch，不重出上述整包；三条补丁的配置项标识与最终门禁口径以本表为准。

---

## 3. 配置项划分

| 配置项类别 | 目录 | 内容与数量 | 受控状态 |
|-----------|------|-----------|---------|
| RTL 源码 | `rtl/` | 49 个 `.sv`，按 `top/mac/pcs/pma/mgmt/cdc/interface` 划分；顶层 `rtl/top/mac_10g_top.sv` | 纳入候选树（Git 跟踪） |
| 文档 | `docs/` | 候选树原有 84 个 `.md`；本轮新增 3 份，合计 87 个 `.md`（另有 3 个 `.txt` 证据）；评审记录子目录 `GJB_Review_TR-2026-002`~`009` | 纳入候选树；新增文档为草案 |
| 仿真资产 | `sim/` | 57 个 `.sv`（含 39 个 `tb_*.sv` 与目录式 TB）、11 个 `.py`（cocotb/脚本）、`cases_manifest.json`、`run_all_cases.ps1` | 纳入候选树；`sim/fullcase_results/` 排除 |
| CI / 门禁 | `ci/`、`.github/workflows/` | 6 个 `.py`、`README.md`、`baseline_report.md`；2 个 workflow（`static-checks.yml`、`vivado-regression.yml`） | 纳入候选树；门禁当前 FAIL |
| 约束 | `constraints/`、`rtl/pma/` | `constraints/mac_10g.xdc`、`constraints/cdc_timing.xdc`、`rtl/pma/pma_gtys_wrapper.xdc` | 纳入候选树；存在 P1-04 错域问题 |
| 综合/实现脚本与历史报告 | `synth/` | 35 个 `.tcl`（含 `run_vivado.tcl`、`run_impl_*.tcl`、`run_bitstream_*.tcl`）与 `reports/`、`impl_mi0*` 历史目录 | 脚本纳入；历史报告仅作佐证，不代表候选批次 |

> 数量统计口径：候选树工作区文件计数（`find`），不含 `.git/`。文档数量随本轮新增文件变化，以最终提交后的 `git ls-files docs` 为准。

### 3.1 本轮新增文档配置项

| 文件 | 类型 | 状态 |
|------|------|------|
| `docs/GJB_Review_TR-2026-009/Review_Record_2026-12-21.md` | 候选批次评审记录 | 草案，待签 |
| `docs/Configuration_Item_List_2026-12-21.md` | 配置项清单 | 草案，待批准 |
| `docs/Test_Report_2026-12-21.md` | 测试报告（静态） | 草案，待签 |
| `docs/Issue_Closure_Todo_2026-12-21.md` | Issue 人工验证关闭台账（15 条） | 草案，待人工逐条关闭（P1-10） |
| `evidence/README.md` | 归档证据路径/命名规范与 `.gitignore` 白名单说明 | 草案（P0-04；本轮 NOT RUN） |
| `ci/gjb_evidence.py` | GJB 证据完备性检查脚本（独立于门禁，不参与 `run_all.py` 计数） | 已加入（P0-06） |

### 3.2 本轮修改文档配置项

| 文件 | 修改范围 |
|------|---------|
| `docs/REV-INDEX-10G-MAC.md` | 增加 TR-2026-009 索引与 MI-064；更新“最新有效”指针与版本 |
| `docs/Micro_Improvement_Log.md` | 补登 MI-064 / MI-065 / MI-067（2026-12-21 补登） |
| `docs/Issue_Log.md` | ISS-004 证据勘误；新增 ISS-035~ISS-038（Open） |
| `docs/RTM_10G_MAC_2026-002.md` | DD 章节引用、15 个需求来源说明、26 条 AC 覆盖状态表 |

---

## 4. 构建产物与排除说明

候选树沿用了基线仓库的构建残留。静态门禁 `repo_hygiene` 实测 2539 项发现，其中构建产物相关约 2465 项，主要包括：

| 类别 | 示例 | 处理 |
|------|------|------|
| Vivado 波形/日志 | `*.wdb`、`*.log`、`*.jou`、`*.pb`、`*.str` | 已列入 `.gitignore`，但多数仍被 Git 跟踪（`artifact-tracked-ignored`） |
| 综合/实现工程 | `*.xpr`、`*.dcp`、`*.rpt`、`*.rpx`、`xsim.dir/`、`.Xil/`、`.cache/`、`.hw/` | 不纳入配置项，不得作为候选批次证据 |
| 临时源码/脚本 | `temp_*.sv`、`temp_*`、`run_*.tcl`（仓库根） | 不纳入配置项 |
| 回归运行产物 | `sim/fullcase_results/`（CSV/Markdown/逐 case 日志） | `.gitignore` 排除，本轮不存在 |
| 例外 | `sim/logs/*.log` | `.gitignore` 显式保留（N-06），仍属历史证据 |

**排除原则**：

1. 构建产物、波形、Vivado 工程与运行日志不作为配置项，不进入基线 tag。
2. 本轮**没有**产生任何新的仿真/综合产物；`sim/fullcase_results/` 为空且被忽略，不能作为验证证据。
3. 历史 `synth/reports/` 数值只作佐证，不得回灌为本轮 WNS/WHS/功耗结论。
4. `patches/`、`dist/`、`fullcase-bundle.zip` 不入树；候选树内已核对无这些目录。
5. 仓库根仍有约 2465 个被跟踪的构建产物，属于 P0-05/P1-09 存量问题，需在门禁整改时 `git rm --cached` 并补 `.gitignore`。

---

## 5. 变更控制与基线状态

| 项 | 状态 | 说明 |
|----|------|------|
| CR 编号 | **缺失** | 18 个补丁无“变更申请—影响分析—批准”记录，仅有 MI 编号线索；属 P0-06/P1-09 |
| 变更范围 | 未受控 | PRD 宣称 TOE/双子系统，候选 RTL 仅 MAC + PCS/PMA；范围裁剪需用户 CR（P0-01） |
| 配置项清单 | 本文件（草案） | 待项目经理/配置管理员批准 |
| 基线 tag | **未打（待用户批准）** | 未创建轻量/附注 tag，未推送 |
| 基线归档 | 未执行 | 报告/日志/评审记录未归档为受控基线 |
| 评审记录 | TR-2026-009（本批） | 结论“不通过，整改中”，签署待办；§7.1 已登记 P0-02/03/05 静态关闭 |
| 整改分支 | `remediation/p0-2026-12-21` | 三件整改补丁未提交、未推送、未打 tag |
| 门禁结论 | FAIL | 干净候选树 2618 = 2539+0+79；含文档整改 2596 = 2539+0+57；未放宽 ci、无 allowlist/偏差登记 |

### 5.1 基线批准前置条件

1. 用户明确批准候选树 `a98f2b0…` 作为基线，并指定 tag 名称与类型（轻量/附注）。
2. P0-01~P0-06 关闭或有用户批准的 waiver；至少完成一次 Vivado 2020.2 仿真/综合复跑并回灌日志。
3. 本清单与 TR-2026-009 评审记录完成签署。
4. 构建产物从 Git 索引移除或提供可解释的 allowlist。

### 5.2 基线 tag 计划（已准备，未执行）

| 项 | 计划值 |
|----|--------|
| 建议 tag 名 | `baseline-10g-mac-2026-12-21` |
| 类型 | 附注 tag（annotated），附基线说明、评审编号与门禁口径 |
| 目标对象 | 待批准树 `ba7ce8f03f69ad18d613766a13d15ecb35cbc00b`（`64b02cc` + `remediation-base.patch` + 本批整改） |
| 允许执行的前置条件 | ① 用户明确批准 tag 名与类型；② P0-01~P0-06 关闭或出具 waiver；③ 评审记录与本清单完成签署；④ 证据目录至少有一批真实复跑结果（P0-04） |
| 执行命令（**本轮未执行**，批准后由配置管理员执行） | 见下方代码块 |
| 当前状态 | **未执行**：`git tag` 输出为空；本轮不打 tag、不推送、不改 `master` |

```bash
# 仅在用户批准后执行；本轮禁止执行
git tag -a baseline-10g-mac-2026-12-21 -m "10G MAC IP 基线：TR-2026-009 整改批次（含 p0-06-quality）"
git show --stat baseline-10g-mac-2026-12-21
git rev-parse baseline-10g-mac-2026-12-21^{tree}   # 期望 ba7ce8f03f69ad18d613766a13d15ecb35cbc00b
# 推送需另获授权：
# git push origin baseline-10g-mac-2026-12-21
```

### 5.3 本轮整改配置项（P0-06 / P1-09 / P1-10 / P0-04）

| 文件 | 整改内容 | 证据位置 |
|------|---------|---------|
| `ci/gjb_evidence.py` | 新增独立证据检查（GJB 438C 文档、评审记录、配置项清单、RTM 链接、签署栏、Issue 关闭、MI 索引、证据目录、交叉指针） | 脚本头部说明 + `--json/--markdown` 报告 |
| `ci/README.md` | 纠正“FAIL 是期望基线”的表述；登记新脚本与实测计数 | §1、§5、§6 |
| `ci/baseline_report.md` | 修正不可追溯提交 `524ad7a`；标注基线来源与生成口径 | 报告头部与结论 |
| `docs/Micro_Improvement_Log.md` | 索引目录补入 MI-064/065/067；更新“最后更新” | 索引与文末补登章节 |
| `docs/REV-INDEX-10G-MAC.md` | 登记人工关闭台账与证据规范；V1.2 版本记录（待签） | §3、§5 |
| `docs/Issue_Log.md` | 增加指向人工关闭台账的说明（不改原表状态） | 统计摘要更新段 |
| `docs/Issue_Closure_Todo_2026-12-21.md` | 15 条“已终结无验证人”条目的人工关闭台账 | §1 明细 |
| `evidence/README.md` + `.gitignore` | 归档证据路径/命名、白名单例外、二进制排除 | README §3/§4；`.gitignore` P0-04 段落 |

> 上述改动均为文档、脚本与忽略规则；**未修改 `rtl/`、`sim/`、`constraints/`**，未改变 `ci/run_all.py` 的判定与计数。


---

## 6. 校验记录

| 校验 | 命令 | 结果 |
|------|------|------|
| 补丁数量 | `git rev-list --count 64b02cc..HEAD` | 18 |
| 工作区 | `git status --short` | 空 |
| 树对象 | `git rev-parse HEAD^{tree}` | `a98f2b070e551c699b482e59117f6c3bd2df1c64` |
| bundle 摘要 | `sha256sum fullcase-bundle.zip` | `7867943da63dd58e937b881425f83268c3dcc957046fc9d0179e48e269619599` |
| 变更规模 | `git diff --shortstat 64b02cc..HEAD` | 87 files, +11613/−2418 |
| 静态门禁 | `python3 ci/run_all.py` | FAIL：干净候选树 2618（2539 / 0 / 79）；含文档整改 2596（2539 / 0 / 57） |
| 整改分支 | `remediation/p0-2026-12-21` | 补丁文件存在；未提交、未推送、未打 tag |
| 本轮整改分支 | `fix/p0-06-quality`（本地） | 已提交本地变更；未推送、未打 tag、未动 `master` |
| 本轮整改树 | `git rev-parse HEAD^{tree}`（`fix/p0-06-quality`） | `ba7ce8f03f69ad18d613766a13d15ecb35cbc00b` |
| 基线补丁摘要 | `sha256sum remediation-base.patch` | `2f9d245b…7d8d9557`（与任务给定值一致） |
| 证据检查 | `python3 ci/gjb_evidence.py` | FAIL（证据待补，见下）；不参与 `ci/run_all.py` 计数 |
| 静态门禁（本轮树） | `python3 ci/run_all.py` | FAIL：2539 / 0 / 57 = 2596（未放宽判定） |
| tag | `git tag` | 空（未打 tag） |

---

## 7. 签署

| 角色 | 姓名/代号 | 签署 | 日期 |
|------|----------|------|------|
| 配置管理员（编制） | 待签 | ________ | ____-__-__ |
| 文档工程师（D11，核对） | 待签 | ________ | ____-__-__ |
| 项目经理（R7，批准） | 待签 | ________ | ____-__-__ |
| 质量工程师（QA-01，备案） | 待签 | ________ | ____-__-__ |

> 本清单为草案，未经签署不得作为基线归档依据；不得代填姓名、签名或日期。
