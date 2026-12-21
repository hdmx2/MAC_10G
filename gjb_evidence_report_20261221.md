# MAC_10G GJB 证据完备性报告（P0-06）

> 生成时间: 2026-12-21T19:09:19+08:00  
> 仓库状态: `fix/p0-06-quality` @ `1218acd8bcce` / tree `16191b3a3c94`  
> 生成命令: `python3 ci/gjb_evidence.py --markdown ci/gjb_evidence_report.md`  
> 判定: **FAIL — 32 项待补证/待人工**

本报告是**证据清单**，不是评审结论，也不代表门禁通过：动态仿真与综合在本轮均为 NOT RUN。
脚本不参与 `ci/run_all.py` 的判定与计数，签署栏一律保持“待签”。

## 1. 总览

| 检查项 | 结果 | 发现 | 关键统计 |
|---|---|---|---|
| `doc` GJB 438C 必需文档 | FAIL | 9 | required=14, present=13, missing=1, header_incomplete=8 |
| `rev` TR-2026-009 评审记录 | PASS | 0 | record_present=1, fields_missing=0, conclusion=不通过, signed=否（待签） |
| `cil` 配置项清单与基线可追溯性 | FAIL | 1 | cil_present=1, base_commit=64b02cc7e663c5385253dc5486fcc15072dc49f9, base_commit_traceable=True, candidate_tree=a98f2b070e551c699b482e59117f6c3bd2df1c64, candidate_tree_traceable=False, patch_tree=... |
| `rtm` RTM 链接与衍生需求 | FAIL | 1 | rtm_present=1, requirement_ids=40, ids_missing_in_prd=15, derived_ids_listed=15, windows_links=66, broken_relative_links=0 |
| `sig` 签署栏占位与人工签批清单 | FAIL | 6 | signed_docs=11, signature_rows=26, pending_rows=22, docs_without_block=5 |
| `iss` Issue_Log 假关闭核查 | FAIL | 15 | issue_rows=68, final_state=46, closed_without_verifier=15, open_without_verifier=4, closure_list_rows=15 |
| `mi` MI 台账索引一致性 | PASS | 0 | indexed=3, entries=3, pass_claims_in_verification_field=9 |
| `pack` P0-04 归档证据与 .gitignore | PASS | 0 | allowed_probes=4, allowed_wrongly_ignored=0, forbidden_probes=4, forbidden_wrongly_allowed=0, fullcase_results_ignored=True |
| `link` 文档交叉指针 | PASS | 0 | pointers=6, satisfied=6 |

合计 **32** 项；严重度分布：blocking=7, major=22, minor=3

## 2. GJB 438C 必需文档

| 统计项 | 值 |
|---|---|
| required | 14 |
| present | 13 |
| missing | 1 |
| header_incomplete | 8 |

| ID | 类别 | 位置 | 严重度 | 说明 | 责任/状态 |
|---|---|---|---|---|---|
| DOC-01 | `doc-header-incomplete` | `docs/Detailed_Design.md:1` | major | 文档头（前 20 行）缺少 文档编号，不满足 GJB 438C 受控文档标识要求 | 文档工程师 D11 / 待补证 |
| DOC-02 | `doc-header-incomplete` | `docs/CSR_Register_Map.md:1` | major | 文档头（前 20 行）缺少 文档编号，不满足 GJB 438C 受控文档标识要求 | 文档工程师 D11 / 待补证 |
| DOC-03 | `doc-header-incomplete` | `docs/Integration_Guide_10G_MAC_IP.md:1` | major | 文档头（前 20 行）缺少 文档编号，不满足 GJB 438C 受控文档标识要求 | 文档工程师 D11 / 待补证 |
| DOC-04 | `doc-header-incomplete` | `docs/User_Manual_10G_MAC_IP.md:1` | major | 文档头（前 20 行）缺少 文档编号，不满足 GJB 438C 受控文档标识要求 | 文档工程师 D11 / 待补证 |
| DOC-05 | `doc-header-incomplete` | `docs/Development_Plan.md:1` | major | 文档头（前 20 行）缺少 文档编号，不满足 GJB 438C 受控文档标识要求 | 文档工程师 D11 / 待补证 |
| DOC-06 | `doc-header-incomplete` | `docs/Power_Derating_Spec.md:1` | minor | 文档头（前 20 行）缺少 版本，不满足 GJB 438C 受控文档标识要求 | 文档工程师 D11 / 待补证 |
| DOC-07 | `doc-header-incomplete` | `docs/Thermal_Margin_Analysis_MI050.md:1` | minor | 文档头（前 20 行）缺少 版本，不满足 GJB 438C 受控文档标识要求 | 文档工程师 D11 / 待补证 |
| DOC-08 | `doc-header-incomplete` | `docs/Security_Design_Spec.md:1` | major | 文档头（前 20 行）缺少 文档编号，不满足 GJB 438C 受控文档标识要求 | 文档工程师 D11 / 待补证 |
| DOC-09 | `doc-missing` | `docs/Version_Description.md` | blocking | GJB 438C 必需文档缺失（VDD 软件版本说明）；需编制或出具不适用说明 | 文档工程师 D11 / 待补证 |
- 注：缺失项按事实登记，不由脚本代写文档；补齐后重跑本项即可消除。

## 3. TR-2026-009 评审记录

| 统计项 | 值 |
|---|---|
| record_present | 1 |
| fields_missing | 0 |
| conclusion | 不通过 |
| signed | 否（待签） |

无发现。
- 注：评审记录只证明“评审已发生并经文档化”，不构成签署授权。

## 4. 配置项清单与基线可追溯性

| 统计项 | 值 |
|---|---|
| cil_present | 1 |
| base_commit | 64b02cc7e663c5385253dc5486fcc15072dc49f9 |
| base_commit_traceable | True |
| candidate_tree | a98f2b070e551c699b482e59117f6c3bd2df1c64 |
| candidate_tree_traceable | False |
| patch_tree | ba7ce8f03f69ad18d613766a13d15ecb35cbc00b |
| patch_tree_traceable | True |
| tags | 0 |

| ID | 类别 | 位置 | 严重度 | 说明 | 责任/状态 |
|---|---|---|---|---|---|
| CIL-01 | `cil-tree-untraceable` | `docs/Configuration_Item_List_2026-12-21.md:1` | blocking | 候选树 a98f2b070e551c699b482e59117f6c3bd2df1c64 在本仓库不可追溯（可能来自未入库的 18 补丁树），须在归档前提供可达的提交或补丁校验值 | 配置管理员 / 待补证 |
- 注：基线 tag 未创建属当前受控状态（需用户批准），不作为脚本失败原因。

## 5. RTM 链接与衍生需求

| 统计项 | 值 |
|---|---|
| rtm_present | 1 |
| requirement_ids | 40 |
| ids_missing_in_prd | 15 |
| derived_ids_listed | 15 |
| windows_links | 66 |
| broken_relative_links | 0 |

| ID | 类别 | 位置 | 严重度 | 说明 | 责任/状态 |
|---|---|---|---|---|---|
| RTM-01 | `rtm-link-windows-absolute` | `docs/RTM_10G_MAC_2026-002.md` | major | RTM 含 66 处 Windows 绝对路径链接，跨机不可解析（存量整改项） | 文档工程师 D11 / 待整改（本轮未改） |
- 注：RTM 缺少 PRD 定义的 15 个 ID 属 P1-11 已知缺口；本项只校验“缺口清单与 §8.1 登记一致”，不以删除追溯行消除 finding。

## 6. 签署栏占位与人工签批清单

| 统计项 | 值 |
|---|---|
| signed_docs | 11 |
| signature_rows | 26 |
| pending_rows | 22 |
| docs_without_block | 5 |

| ID | 类别 | 位置 | 严重度 | 说明 | 责任/状态 |
|---|---|---|---|---|---|
| SIG-01 | `signature-block-missing` | `docs/PRD_10G_MAC_IP.md:1` | blocking | 缺少签署栏（GJB 438C 受控文档要求编制/审核/批准签署） | 项目经理 R7 / 文档工程师 D11 / 待补证 |
| SIG-02 | `signature-block-missing` | `docs/High_Level_Design.md:1` | blocking | 缺少签署栏（GJB 438C 受控文档要求编制/审核/批准签署） | 项目经理 R7 / 架构师 D1 / 待补证 |
| SIG-03 | `signature-block-missing` | `docs/Detailed_Design.md:1` | blocking | 缺少签署栏（GJB 438C 受控文档要求编制/审核/批准签署） | 项目经理 R7 / 架构师 D1 / 待补证 |
| SIG-04 | `signature-block-missing` | `docs/User_Manual_10G_MAC_IP.md:1` | blocking | 缺少签署栏（GJB 438C 受控文档要求编制/审核/批准签署） | 文档工程师 D11 / 待补证 |
| SIG-05 | `signature-block-missing` | `docs/Integration_Guide_10G_MAC_IP.md:1` | blocking | 缺少签署栏（GJB 438C 受控文档要求编制/审核/批准签署） | 文档工程师 D11 / 待补证 |
| SIG-06 | `signature-unverified-fill` | `docs/GJB_438C_Conversion_Plan.md` | minor | 签署栏“**编制**”已填“研发项目组”/“2026-08-13”，需人工核验签署授权 | 编制 / 审核 / 批准 / 标准化审查 / 待补证 |
- 注：脚本只读取占位状态，不填写任何姓名、签名或日期；“需人工签批清单”见报告同名章节。

## 7. Issue_Log 假关闭核查

| 统计项 | 值 |
|---|---|
| issue_rows | 68 |
| final_state | 46 |
| closed_without_verifier | 15 |
| open_without_verifier | 4 |
| closure_list_rows | 15 |

| ID | 类别 | 位置 | 严重度 | 说明 | 责任/状态 |
|---|---|---|---|---|---|
| ISS-01 | `issue-closed-without-verifier` | `docs/Issue_Log.md:36` | major | ISS-001 状态为 Closed，但验证人为 `-`、无关闭日期；应标“待人工验证关闭”，不得视为已闭环 | QA-01 / 待人工验证关闭 |
| ISS-02 | `issue-closed-without-verifier` | `docs/Issue_Log.md:37` | major | ISS-002 状态为 Resolved，但验证人为 `-`、无关闭日期；应标“待人工验证关闭”，不得视为已闭环 | QA-01 / 待人工验证关闭 |
| ISS-03 | `issue-closed-without-verifier` | `docs/Issue_Log.md:38` | major | ISS-003 状态为 Closed，但验证人为 `-`、无关闭日期；应标“待人工验证关闭”，不得视为已闭环 | QA-01 / 待人工验证关闭 |
| ISS-04 | `issue-closed-without-verifier` | `docs/Issue_Log.md:39` | major | ISS-004 状态为 Closed，但验证人为 `-`、无关闭日期；应标“待人工验证关闭”，不得视为已闭环 | QA-01 / 待人工验证关闭 |
| ISS-05 | `issue-closed-without-verifier` | `docs/Issue_Log.md:40` | major | ISS-005 状态为 Closed，但验证人为 `-`、无关闭日期；应标“待人工验证关闭”，不得视为已闭环 | QA-01 / 待人工验证关闭 |
| ISS-06 | `issue-closed-without-verifier` | `docs/Issue_Log.md:41` | major | ISS-006 状态为 Deferred，但验证人为 `-`、无关闭日期；应标“待人工验证关闭”，不得视为已闭环 | QA-01 / 待人工验证关闭 |
| ISS-07 | `issue-closed-without-verifier` | `docs/Issue_Log.md:42` | major | ISS-007 状态为 Closed，但验证人为 `-`、无关闭日期；应标“待人工验证关闭”，不得视为已闭环 | QA-01 / 待人工验证关闭 |
| ISS-08 | `issue-closed-without-verifier` | `docs/Issue_Log.md:43` | major | ISS-008 状态为 Closed，但验证人为 `-`、无关闭日期；应标“待人工验证关闭”，不得视为已闭环 | QA-01 / 待人工验证关闭 |
| ISS-09 | `issue-closed-without-verifier` | `docs/Issue_Log.md:44` | major | ISS-009 状态为 Deferred，但验证人为 `-`、无关闭日期；应标“待人工验证关闭”，不得视为已闭环 | QA-01 / 待人工验证关闭 |
| ISS-10 | `issue-closed-without-verifier` | `docs/Issue_Log.md:45` | major | ISS-010 状态为 Deferred，但验证人为 `-`、无关闭日期；应标“待人工验证关闭”，不得视为已闭环 | QA-01 / 待人工验证关闭 |
| ISS-11 | `issue-closed-without-verifier` | `docs/Issue_Log.md:46` | major | ISS-011 状态为 Closed，但验证人为 `-`、无关闭日期；应标“待人工验证关闭”，不得视为已闭环 | QA-01 / 待人工验证关闭 |
| ISS-12 | `issue-closed-without-verifier` | `docs/Issue_Log.md:47` | major | ISS-012 状态为 Deferred，但验证人为 `-`、无关闭日期；应标“待人工验证关闭”，不得视为已闭环 | QA-01 / 待人工验证关闭 |
| ISS-13 | `issue-closed-without-verifier` | `docs/Issue_Log.md:48` | major | ISS-013 状态为 Deferred，但验证人为 `-`、无关闭日期；应标“待人工验证关闭”，不得视为已闭环 | QA-01 / 待人工验证关闭 |
| ISS-14 | `issue-closed-without-verifier` | `docs/Issue_Log.md:49` | major | ISS-014 状态为 Closed，但验证人为 `-`、无关闭日期；应标“待人工验证关闭”，不得视为已闭环 | QA-01 / 待人工验证关闭 |
| ISS-15 | `issue-closed-without-verifier` | `docs/Issue_Log.md:50` | major | ISS-015 状态为 Deferred，但验证人为 `-`、无关闭日期；应标“待人工验证关闭”，不得视为已闭环 | QA-01 / 待人工验证关闭 |
- 注：清单中的验证人/关闭日期一律保持待人工，不由脚本推断；Open 条目不属假关闭，仅提示缺验证人。

## 8. MI 台账索引一致性

| 统计项 | 值 |
|---|---|
| indexed | 3 |
| entries | 3 |
| pass_claims_in_verification_field | 9 |

无发现。

## 9. P0-04 归档证据与 .gitignore

| 统计项 | 值 |
|---|---|
| allowed_probes | 4 |
| allowed_wrongly_ignored | 0 |
| forbidden_probes | 4 |
| forbidden_wrongly_allowed | 0 |
| fullcase_results_ignored | True |

无发现。
- 注：本项只验证忽略规则的可执行效果，不产生任何证据文件；本轮证据采集为 NOT RUN。
- 注：注意：证据目录内被跟踪的 *.log 仍会被 `repo_hygiene` 计入构建产物 finding；首次归档前需由 CI/QA 在 P0-05 中决定 allowlist，本脚本不改门禁规则。

## 10. 文档交叉指针

| 统计项 | 值 |
|---|---|
| pointers | 6 |
| satisfied | 6 |

无发现。

## 11. 需人工签批清单（姓名/角色/日期/结论）

> 下表由脚本从各文档签署栏读取占位状态生成；姓名、签名、日期、结论均须由相应角色本人填写，
> 脚本与质量工程师**不代签、不推定**。未取得授权前，一律视为未签署。

| 文档 | 签署栏 | 角色 | 姓名 | 日期 | 结论 | 当前状态 |
|---|---|---|---|---|---|---|
| `docs/RTM_10G_MAC_2026-002.md` | 10. 签署 | D8 产品经理 (编制) | 待人工填写 | 2026-08-12 | 待人工签署 | 待签（已填日期/无实名，需核验授权） |
| `docs/RTM_10G_MAC_2026-002.md` | 10. 签署 | A5 项目管理专家 (审计) | 待人工填写 | 2026-08-12 | 待人工签署 | 待签（已填日期/无实名，需核验授权） |
| `docs/RTM_10G_MAC_2026-002.md` | 10. 签署 | D1 FPGA 架构师 (技术确认) | 待人工填写 | 2026-08-12 | 待人工签署 | 待签（已填日期/无实名，需核验授权） |
| `docs/Test_Report_2026-12-21.md` | 7. 签署 | 测试工程师（D3，编制） | 待人工填写 | 待人工填写 | 待人工签署 | 待签 |
| `docs/Test_Report_2026-12-21.md` | 7. 签署 | 文档工程师（D11，核对） | 待人工填写 | 待人工填写 | 待人工签署 | 待签 |
| `docs/Test_Report_2026-12-21.md` | 7. 签署 | 质量工程师（QA-01，审核） | 待人工填写 | 待人工填写 | 待人工签署 | 待签 |
| `docs/Test_Report_2026-12-21.md` | 7. 签署 | 项目经理（R7，批准） | 待人工填写 | 待人工填写 | 待人工签署 | 待签 |
| `docs/Configuration_Item_List_2026-12-21.md` | 7. 签署 | 配置管理员（编制） | 待人工填写 | 待人工填写 | 待人工签署 | 待签 |
| `docs/Configuration_Item_List_2026-12-21.md` | 7. 签署 | 文档工程师（D11，核对） | 待人工填写 | 待人工填写 | 待人工签署 | 待签 |
| `docs/Configuration_Item_List_2026-12-21.md` | 7. 签署 | 项目经理（R7，批准） | 待人工填写 | 待人工填写 | 待人工签署 | 待签 |
| `docs/Configuration_Item_List_2026-12-21.md` | 7. 签署 | 质量工程师（QA-01，备案） | 待人工填写 | 待人工填写 | 待人工签署 | 待签 |
| `docs/GJB_Review_TR-2026-009/Review_Record_2026-12-21.md` | 8. 签署栏 | 文档工程师（D11，编制） | 待人工填写 | 待人工填写 | 不通过 | 待签 |
| `docs/GJB_Review_TR-2026-009/Review_Record_2026-12-21.md` | 8. 签署栏 | 项目经理（R7，审核） | 待人工填写 | 待人工填写 | 不通过 | 待签 |
| `docs/GJB_Review_TR-2026-009/Review_Record_2026-12-21.md` | 8. 签署栏 | 质量工程师（QA-01，审核） | 待人工填写 | 待人工填写 | 不通过 | 待签 |
| `docs/GJB_Review_TR-2026-009/Review_Record_2026-12-21.md` | 8. 签署栏 | 配置管理员（审核） | 待人工填写 | 待人工填写 | 不通过 | 待签 |
| `docs/GJB_Review_TR-2026-009/Review_Record_2026-12-21.md` | 8. 签署栏 | 架构师（D1，技术确认） | 待人工填写 | 待人工填写 | 不通过 | 待签 |
| `docs/GJB_Review_TR-2026-009/Review_Record_2026-12-21.md` | 8. 签署栏 | 测试工程师（D3，技术确认） | 待人工填写 | 待人工填写 | 不通过 | 待签 |
| `docs/GJB_Review_TR-2026-009/Review_Record_2026-12-21.md` | 8. 签署栏 | 项目负责人（批准） | 待人工填写 | 待人工填写 | 待批准 | 待签 |
| `docs/REV-INDEX-10G-MAC.md` | 5. 签署 | D11 文档工程师 (编制) | 待人工填写 | 2026-08-12 | 待人工签署 | 待签（已填日期/无实名，需核验授权） |
| `docs/REV-INDEX-10G-MAC.md` | 5. 签署 | A5 项目管理专家 (审计) | 待人工填写 | 2026-08-12 | 待人工签署 | 待签（已填日期/无实名，需核验授权） |
| `docs/REV-INDEX-10G-MAC.md` | 5. 签署 | D11 文档工程师 (V1.1 更新) | 待人工填写 | 待人工填写 | 待人工签署 | 待签 |
| `docs/REV-INDEX-10G-MAC.md` | 5. 签署 | 质量工程师 (V1.2 更新) | 待人工填写 | 待人工填写 | 待人工签署 | 待签 |
| `docs/GJB_438C_Conversion_Plan.md` | 四级签署栏 | **编制** | 研发项目组 | 2026-08-13 | 待人工签署 | 已填（需核验授权） |
| `docs/GJB_438C_Conversion_Plan.md` | 四级签署栏 | **审核** | 独立监督组 | 待人工填写 | 待人工签署 | 已填姓名/未填日期（待核验） |
| `docs/GJB_438C_Conversion_Plan.md` | 四级签署栏 | **批准** | 项目负责人 | 待人工填写 | 待人工签署 | 已填姓名/未填日期（待核验） |
| `docs/GJB_438C_Conversion_Plan.md` | 四级签署栏 | **标准化审查** | 标准化审查组 | 待人工填写 | 待人工签署 | 已填姓名/未填日期（待核验） |

## 12. 待人工验证关闭的 Issue（不编造姓名/日期）

共 **15** 条：状态为 Closed/Resolved 但验证人为 `-`，且 Issue_Log 无关闭日期列。
处置口径：保持原状态不变，由质量角色逐条补验证人与关闭证据后签署关闭；详见 [Issue_Closure_Todo_2026-12-21.md](../docs/Issue_Closure_Todo_2026-12-21.md)。

| Issue | Issue_Log 行 | 原状态 | 责任人 | 验证人 | 关闭日期 | 处置 |
|---|---|---|---|---|---|---|
| ISS-001 | 36 | Closed | 待定 | 待人工验证 | 待人工填写 | 待人工验证关闭 |
| ISS-002 | 37 | Resolved | 待定 | 待人工验证 | 待人工填写 | 待人工验证关闭 |
| ISS-003 | 38 | Closed | 待定 | 待人工验证 | 待人工填写 | 待人工验证关闭 |
| ISS-004 | 39 | Closed | 待定 | 待人工验证 | 待人工填写 | 待人工验证关闭 |
| ISS-005 | 40 | Closed | 待定 | 待人工验证 | 待人工填写 | 待人工验证关闭 |
| ISS-006 | 41 | Deferred | 待定 | 待人工验证 | 待人工填写 | 待人工验证关闭 |
| ISS-007 | 42 | Closed | 待定 | 待人工验证 | 待人工填写 | 待人工验证关闭 |
| ISS-008 | 43 | Closed | 待定 | 待人工验证 | 待人工填写 | 待人工验证关闭 |
| ISS-009 | 44 | Deferred | 待定 | 待人工验证 | 待人工填写 | 待人工验证关闭 |
| ISS-010 | 45 | Deferred | 待定 | 待人工验证 | 待人工填写 | 待人工验证关闭 |
| ISS-011 | 46 | Closed | 待定 | 待人工验证 | 待人工填写 | 待人工验证关闭 |
| ISS-012 | 47 | Deferred | 待定 | 待人工验证 | 待人工填写 | 待人工验证关闭 |
| ISS-013 | 48 | Deferred | 待定 | 待人工验证 | 待人工填写 | 待人工验证关闭 |
| ISS-014 | 49 | Closed | 待定 | 待人工验证 | 待人工填写 | 待人工验证关闭 |
| ISS-015 | 50 | Deferred | 待定 | 待人工验证 | 待人工填写 | 待人工验证关闭 |

## 复跑方式

```bash
python3 ci/gjb_evidence.py                       # 终端摘要
python3 ci/gjb_evidence.py --json out.json       # 结构化 JSON
python3 ci/gjb_evidence.py --markdown out.md     # Markdown 报告
```

> 本脚本不改变 `ci/run_all.py` 的判定与计数；补齐证据后重跑即可消除对应 finding。

