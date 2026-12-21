# TR-2026-009 候选批次评审记录（文档 / 评审 / 配置管理）

| 项目 | 内容 |
|------|------|
| 评审编号 | TR-2026-009 |
| 记录编号 | TR-2026-009-RR-001 |
| 评审对象 | `MAC_10G` 候选批次：基线 `64b02cc7e663c5385253dc5486fcc15072dc49f9` + 补丁 `0001`–`0018` |
| 候选树 | `a98f2b070e551c699b482e59117f6c3bd2df1c64`（18 个提交，87 个文件变更，+11613/−2418） |
| 候选包 | `fullcase-bundle.zip`，SHA-256 `7867943da63dd58e937b881425f83268c3dcc957046fc9d0179e48e269619599` |
| 评审日期 | 2026-12-21 |
| 评审性质 | 候选批次的文档追溯、评审记录与配置管理专项评审（对应 P0-06） |
| 评审依据 | GJB 5000B-2021（过程管理）、GJB 438C（文档要求，项目内同时存在 438C-2015 与 438C-2021 两种引用，版本统一待标准化审查确认）、GJB 9001C-2017、GJB 546A-2020、GJB 7400-2012、IEEE 802.3 Clause 49/46 |
| 评审方法 | 文档静态审查、配置项与提交对象核对、静态门禁实跑（`python3 ci/run_all.py`） |
| 评审限制 | 本环境无 `vivado` / `xvlog` / `xelab` / `xsim`，未执行任何仿真、综合、实现、时序、功耗、CDC、DRC 与上板验证 |
| 前次评审 | TR-2026-008（2026-08-24，结论：有条件通过） |
| 评审结论 | **不通过，整改中** |

> **声明**：本记录只登记本轮实际完成的审查与文档整改动作，不代替仿真/综合结论，不构成 GJB 5000B / GJB 438C 认证、鉴定或定型结论。记录中的结论与意见均由评审角色给出，未经任何人员签署授权，签署栏一律为“待签”。

---

## 1. 评审范围

| 范围 | 内容 |
|------|------|
| 纳入 | PRD、HLD、DD、RTM、Issue_Log、Micro_Improvement_Log、REV-INDEX、GJB 438C 转换计划、既有评审记录；候选 18 个补丁的文档与配置管理影响 |
| 纳入 | 候选批次的配置项识别、基线标识、构建产物排除、tag 状态 |
| 不纳入 | PCS 64B/66B 码表的技术修正（P0-02，由架构/开发任务负责）；DD/HLD 的 PCS 映射表修订；PRD 的 TOE 范围裁剪（需用户 CR） |
| 不纳入 | RTL 功能正确性、52 条 active 用例的实际执行结果、综合/实现/时序/功耗结论 |

### 1.1 候选树复现核对

| 检查 | 结果 |
|------|------|
| 基线提交 | `64b02cc`，与用户给定一致 |
| 补丁应用方式 | 按编号逐条 `git -c am.keepcr=true am`，未使用 `000*.patch` 通配 |
| 应用结果 | 18/18 成功；`git rev-list --count 64b02cc..HEAD` = 18 |
| 工作区 | `git status --short` 为空 |
| 候选树 | `a98f2b070e551c699b482e59117f6c3bd2df1c64`；未包含 `dist/`、`patches/` |
| bundle 校验 | SHA-256 与评审报告一致 |

---

## 2. 评审角色与分工

| 角色 | 评审范围 | 本轮意见 |
|------|---------|---------|
| 文档工程师（D11） | PRD/HLD/DD/RTM 一致性、438C 文档闭环、追溯矩阵 | 不通过 |
| 项目经理（R7） | 范围基线、CR、里程碑与整改计划 | 不通过 |
| 配置管理员 | 配置项清单、基线标识、tag、构建产物排除 | 不通过 |
| 质量工程师（QA-01） | GJB 5000B 过程证据、评审记录、问题闭环 | 不通过 |
| FPGA 架构师（D1） | PCS/PMA、时钟域、CDC、寄存器映射 | 不通过（PCS 码表问题见 P0-02） |
| FPGA 开发工程师（D2） | RTL 实现与补丁闭环 | 不通过 |
| FPGA 测试工程师（D3） | 用例判定、假 PASS、回归证据 | 不通过 |
| 安全工程师（SEC-01） | 安全启动、写保护、中断与审计 | 不通过 |

> 角色代号沿用项目既有评审记录（D1/D2/D3/D11/R7/QA-01/SEC-01）。本轮无人员实名信息，不填写姓名，不代签。

---

## 3. P0 问题清单（阻断放行，6 项）

| ID | 问题 | 关键证据（仓库相对路径） | 责任角色 | 本轮状态 |
|----|------|------------------------|---------|---------|
| P0-01 | 产品范围声明与 RTL 实现断裂：PRD/HLD 宣称 TOE/TCP/UDP/IP、64 连接、`0x8000` 双子系统；`rtl/` 无对应模块，CSR 仅到 `0x6FF` | `docs/PRD_10G_MAC_IP.md:17,23,734`；`docs/High_Level_Design.md:268-276`；`rtl/mgmt/csr_reg_map.sv:91-97` | 产品经理 + 架构师 | Open（需用户 CR 裁剪范围） |
| P0-02 | PCS 64B/66B 码表不符合 IEEE 802.3 Table 49-1：数据块未置 BTF=`0x1E`，`0x1E`/`0x2D`/`0x07` 语义互换；RTL/DD/HLD/TB/Phase3 评审“同错互证” | `rtl/pcs/pcs_64b66b_enc.sv:91-94,161-164`；`rtl/pcs/pcs_64b66b_dec.sv:197-206`；`docs/Detailed_Design.md:132,142`；`sim/tb_pcs_64b66b_enc.sv:81-95` | 架构师 + 开发 | Open（不由本任务修改） |
| P0-03 | 验证假 PASS 通道：12 条 active 用例超时打印 `TIMEOUT` 后以退出码 0 结束；39/52 条无 `$fatal`；PASS 正则接受 `PASS: 0`、`0/8 PASS` | `sim/tb_rx_engine_10g.sv:64-66`；`sim/run_all_cases.ps1:100-140,124`；`sim/run_regression_mi059b.ps1:253,271-282`；`sim/Makefile:219` | 测试 + 开发 | Open |
| P0-04 | 本轮回归/综合证据缺失：52 条 active 全部 NOT RUN，无本轮 CSV/日志/报告；`sim/fullcase_results/` 被 `.gitignore` 排除 | `.gitignore`；`sim/cases_manifest.json`；`docs/coverage_report_phase5.md:88` | 测试 + 质量 | Open |
| P0-05 | 静态门禁实测 FAIL 且无处置机制：`python3 ci/run_all.py` 为 2540+0+79=2619，整体 FAIL；无 allowlist、无 baseline 差值、无偏差登记；0018 自证 2618 与实际差 1 | `ci/common.py:117`；`ci/run_all.py:392-399`；`ci/README.md:166-170`；`sim/run_all_cases.ps1:31` | 过程质量 + CI | Open |
| P0-06 | GJB 438C/评审受控缺失：PRD 初稿、HLD 待评审、DD 未受控，签署栏为空；缺版本说明、测试报告、接口需求规格；候选 18 提交无 2026-12 评审意见、无 CR 编号、无 tag | `docs/PRD_10G_MAC_IP.md:3-6`；`docs/High_Level_Design.md:5-8`；`docs/Detailed_Design.md:3`；`docs/RTM_10G_MAC_2026-002.md:201-205` | 项目经理 + 文档 + QA | 整改中（本记录、配置项清单、测试报告已建立；签署/CR/tag 仍待办） |

---

## 4. P1 问题清单（放行前必须闭环，11 项）

| ID | 问题 | 关键证据（仓库相对路径） | 责任角色 | 本轮状态 |
|----|------|------------------------|---------|---------|
| P1-01 | VLAN 插入通路位宽截断：`3'd8` 在 3 位向量中截断为 0，>20B 帧每拍丢 4 字节 | `rtl/mac/vlan_tag_10g.sv:185,192-198,265`；`sim/tb_vlan_tag_10g.sv:134` | 开发 | Open |
| P1-02 | RX 块对齐/用户时钟未闭环：`rxusrclk2_i` 仍接 `pcs_clk_int`，`block_sync_offset_i` 未参与对齐 | `rtl/top/mac_10g_top.sv:787-788`；`rtl/pcs/pcs_gearbox.sv:23-24,82,107-108` | 架构师 | Open |
| P1-03 | RX 弹性缓冲使用二进制写指针跨域（非格雷码） | `rtl/pcs/pcs_rx_elastic_buffer.sv:39-71` | 架构师 | Open |
| P1-04 | CDC 约束错域：`set_max_delay`/hold 仍引用 `pcs_clk`，实现阶段真实域为 `txusrclk2` | `constraints/mac_10g.xdc:163-176,257-259` | 架构师 | Open |
| P1-05 | RX 溢出语义不完整：`axis_tready_i` 未被 `rx_engine` 引用，溢出无 `tuser` 错误位 | `rtl/mac/rx_engine_10g.sv:39`；`rtl/top/mac_10g_top.sv:489-534` | 开发 | Open |
| P1-06 | 安全写保护范围不足：仅 PCS/PMA 与 MDIO 受保护，MAC/VLAN/STATS/INTR 锁定态仍可写，无 re-lock | `rtl/interface/axi_lite_if.sv:121-124`；`rtl/mgmt/csr_reg_map.sv:236,267,293` | 开发 | Open |
| P1-07 | 固定解锁码：`SEC_UNLOCK_CODE = KEY^MASK`，无尝试限次，属混淆非密钥 | `rtl/mac/mac_10g_pkg.sv:59-61`；`rtl/mgmt/sec_boot_protect.sv:33` | 架构师 | Open |
| P1-08 | 安全启动信任根片外：仅消费布尔脚，无镜像完整性校验，取证位可被重载清除 | `rtl/top/mac_10g_top.sv:124-131`；`rtl/mgmt/sec_boot_protect.sv:96-101` | 架构师 | Open |
| P1-09 | 配置管理断档：仓库 0 个 tag；MI 台账止于 MI-063；REV-INDEX 仍指 TR-2026-005 为最新有效；`ci/baseline_report.md` 引用不存在的提交 `524ad7a` | `docs/Micro_Improvement_Log.md`；`docs/REV-INDEX-10G-MAC.md`；`ci/baseline_report.md:4,8` | 项目经理 + 配置管理员 | 部分整改（MI-064/065/067 与 REV-INDEX 已补登；CR/tag 仍缺） |
| P1-10 | Issue_Log 假关闭：ISS-004 证据写“RX FIFO 65536”，实际 `RX_CDC_FIFO_DEPTH=16384`，行号不存在 | `docs/Issue_Log.md:39`（整改前）；`rtl/mac/mac_10g_pkg.sv:22` | 质量经理 | 已勘误证据（闭环签署仍待补） |
| P1-11 | RTM 追溯缺口：15 个需求 ID 在 PRD 无定义；28 处 DD 章节引用错；26 条 AC 未覆盖；TX/RX 延迟指标矛盾；F-009 标 ✅ 但 Q-in-Q 未实现 | `docs/RTM_10G_MAC_2026-002.md`；`docs/PRD_10G_MAC_IP.md:405-406,816-867` | 文档 + 需求管理员 | 部分整改（DD 引用、来源说明、AC 覆盖表已补；PRD 定义与 CR 仍缺） |

---

## 5. P2 问题清单（限期整改，10 项）

| ID | 问题 | 关键证据（仓库相对路径） | 责任角色 |
|----|------|------------------------|---------|
| P2-01 | 全 case 入口硬编码 Windows 绝对路径（仓库根写死为 C 盘 work 目录，脚本内为反斜杠形式），并使门禁总数由 2618 变 2619 | `sim/run_all_cases.ps1:31`；`synth/run_vivado.tcl:11-13,92,133` | 开发 |
| P2-02 | 交接包一致性：`README-apply` 声称 tree 为 `9eb3399…`，实测 18 补丁树为 `a98f2b0`；`0000` 方式额外写入仓库根文件 | 交接包 `README-apply.md` §2 | 配置管理员 |
| P2-03 | `crc32_chk_10g` 为死逻辑且判据与 `rx_engine` 相反 | `rtl/mac/crc32_chk_10g.sv:37-68`；`rtl/mac/rx_engine_10g.sv:298` | 开发 |
| P2-04 | VLAN 断言要求帧内整拍，与 4B 尾缓冲冲突，首拍可能误报 | `rtl/mac/vlan_tag_10g.sv:461-466` | 开发 |
| P2-05 | 7 个 RTL 文件注释乱码；顶层 `reset_sync` 数量注释 3/4 不一致 | `rtl/mac/rx_engine_10g.sv:3`；`rtl/top/mac_10g_top.sv:13,223` | 开发 |
| P2-06 | 安全中危项：中断可随时屏蔽、failsafe 不锁存、无 ECC/奇偶、`clk_lost_o[2]` 恒 0 | `rtl/mgmt/intr_ctrl.sv:86-102`；`rtl/mgmt/clock_monitor.sv:104` | 架构师 + 开发 |
| P2-07 | 回归入口与清单元数据：`run_tb.tcl`/`run_tx.tcl` 空壳；两套用例集合并存；manifest `baseline.patch_stack` 过期 | `sim/run_tb.tcl:1-2`；`sim/cases_manifest.json` | 架构师 + 测试 |
| P2-08 | 文档数值错引/声明式闭环：HLD 73 位括注 72、PRD 与 RTM WNS 不一致、覆盖率报告为历史数据 | `docs/High_Level_Design.md:743-744`；`docs/PRD_10G_MAC_IP.md:880,888-893`；`docs/RTM_10G_MAC_2026-002.md:109` | 文档 + 质量 |
| P2-09 | 复位释放策略需复核：TX CDC FIFO 与弹性缓冲写侧直接用顶层 `rst_n` | `rtl/pcs/pcs_pma_wrapper.sv:116-124`；`rtl/pcs/pcs_rx_elastic_buffer.sv:44-71` | 架构师 |
| P2-10 | 0015“清理死模块”只删实例不删文件，`clk_gate_ctrl` 的 TB `FC-042` 仍为 active | `rtl/mgmt/clk_gate_ctrl.sv:12`；`sim/cases_manifest.json:756-761` | 测试 + 开发 |

> P2-02 的 tree 实测值以本记录与配置项清单为准：`a98f2b070e551c699b482e59117f6c3bd2df1c64`。

---

## 6. 本轮整改动作（2026-12-21）

| 动作 | 产出 | 对应问题 | 完成度 |
|------|------|---------|--------|
| 建立候选批次评审记录 | `docs/GJB_Review_TR-2026-009/Review_Record_2026-12-21.md`（本文件） | P0-06 | 已建立；签署待办 |
| 建立配置项清单 | `docs/Configuration_Item_List_2026-12-21.md` | P0-06 / P1-09 | 已建立；CR/tag 待用户批准 |
| 建立本轮测试报告（静态） | `docs/Test_Report_2026-12-21.md` | P0-04 / P0-06 | 已建立；动态/综合 NOT RUN |
| 更新评审索引 | `docs/REV-INDEX-10G-MAC.md`（V1.1） | P1-09 | 已加入 MI-064 与 TR-2026-009 |
| 补登微改进台账 | `docs/Micro_Improvement_Log.md`（MI-064 / MI-065 / MI-067） | P1-09 | 已补登；不填写验证结果 |
| 修正问题台账 | `docs/Issue_Log.md`（ISS-004 证据勘误；新增 ISS-035~ISS-038） | P1-10 | 已修正；新增项状态 Open |
| 修复追溯矩阵 | `docs/RTM_10G_MAC_2026-002.md`（DD 引用、需求来源、26 条 AC 覆盖表） | P1-11 | 部分整改；PRD 定义/CR 待办 |

**未整改（不在本任务范围）**：P0-01（PRD 范围裁剪需用户 CR）、P0-02（PCS 码表由架构/开发修正）、P0-03（TB 假 PASS 由测试/开发修正）、P0-04（需 Windows + Vivado 2020.2 实跑）、P0-05（门禁 allowlist/基线差值由 CI 责任方设计）、P1-01~P1-08、P1-11 的 PRD 侧定义。

---

## 7. 评审结论

**结论：不通过，整改中。**

判定依据：

1. P0 共 6 项，本轮仅 P0-06 进入“整改中”，P0-01~P0-05 均未闭环；按放行规则 P0 未清零不得判定通过。
2. 本轮无任何仿真、综合、实现、时序、功耗、CDC、DRC 结果，动态验证与综合证据为 **NOT RUN**，不得以历史 2026-08 日志替代。
3. 静态门禁实测为 **FAIL**（2540+0+79=2619），且无偏差登记/allowlist，门禁结论不可用于放行。
4. 本轮新增的评审记录、配置项清单、测试报告均为未签署草案；无 CR 编号、无基线 tag，配置管理仍不完整。
5. 文档追溯缺口已部分修复（DD 章节引用、需求来源说明、AC 覆盖表），但 PRD 未定义的 15 个需求 ID 仍需 CR 或 PRD 修订，追溯不能判定为闭环。

**复评前置条件**：

- P0-01~P0-05 逐项关闭并附证据；
- 完成一次 Windows + Vivado 2020.2 的 52 条 active 用例复跑与综合/实现/时序/功耗/CDC/DRC 复跑，日志与报告入库；
- 静态门禁提供 baseline 差值或 allowlist，并对每条偏差登记责任人与期限；
- 本记录与配置项清单完成签署，基线 tag 经用户批准后创建。

---

## 7.1 整改跟踪（2026-12-21）

> **说明**：P0-02 / P0-03 / P0-05 已并入整改分支 `remediation/p0-2026-12-21`。本节只登记后续整改进展，**不改变第 7 节初始评审结论“不通过，整改中”**；复评时仍以第 7 节及本节证据共同判定。

| 项 | 跟踪状态 | 证据 | 遗留 / 边界 |
|----|---------|------|------------|
| P0-02 PCS 64B/66B 码表 | **静态关闭** | PCS checker 遍历 256 种 txc：enc/dec FAIL=0，DEV=1（`0xF1` 标准有序集入口未实现）；原缺陷为终止块 BTF 与 T lane 反序（如 T1 编码为 `0xE1`，按 Table 49-1 应为 `0x99` 等）、`0x66/0x55` 映射错误、非法 txc 映射到 `0xFF`；数据块 SH=01 与 IDLE `0x1E`+`0x07` 原本正确 | XSim **NOT RUN**、综合 **NOT RUN**；DEV=1 需在复评时确认是否接受或补实现 |
| P0-03 验证假 PASS | **静态关闭** | 整改分支收敛 TB 失败出口与 PASS 判据；门禁计数未通过放宽判据获得 | XSim **NOT RUN**，52 条 active 仍未执行；不得据此写回归通过 |
| P0-05 静态门禁 | **静态关闭** | 干净候选树 **2618 = 2539 + 0 + 79**；含文档整改 **2596 = 2539 + 0 + 57**；未放宽 `ci` 判定 | 整体仍为 FAIL；无 allowlist/偏差登记，P0-05 的“可放行”结论仍不成立 |
| P0-06 438C / 评审 / CM | **证据已补，待人工** | 本记录、`docs/Configuration_Item_List_2026-12-21.md`、`docs/Test_Report_2026-12-21.md`、REV-INDEX/MI/Issue/RTM 更新 | 签署栏全部“待签”；PRD 范围 CR（TOE/双子系统）未出；基线 tag 未批准 |
| P0-01 产品范围 | **Open** | PRD/HLD 的 TOE/64 连接/`0x8000` 声明未裁剪，RTL 无对应模块 | 需用户 CR 后才能改 PRD/HLD/RTM |
| P1-01~P1-11 | **Open** | 见第 4 节 | 未在本批闭环；P1-11 仅完成 DD 引用/来源说明/AC 覆盖表的文档侧整改 |

**跟踪结论**：P0-02/P0-03/P0-05 的静态关闭不等于验证通过；P0-01 与全部 P1 仍未闭环，P0-06 待签署与 PRD 范围 CR，P0-04 的动态证据仍为 NOT RUN，放行结论维持“不通过，整改中”。

---

## 8. 签署栏

| 角色 | 姓名/代号 | 意见 | 签署 | 日期 |
|------|----------|------|------|------|
| 文档工程师（D11，编制） | 待签 | 不通过 | ________ | ____-__-__ |
| 项目经理（R7，审核） | 待签 | 不通过 | ________ | ____-__-__ |
| 质量工程师（QA-01，审核） | 待签 | 不通过 | ________ | ____-__-__ |
| 配置管理员（审核） | 待签 | 不通过 | ________ | ____-__-__ |
| 架构师（D1，技术确认） | 待签 | 不通过 | ________ | ____-__-__ |
| 测试工程师（D3，技术确认） | 待签 | 不通过 | ________ | ____-__-__ |
| 项目负责人（批准） | 待签 | 待批准 | ________ | ____-__-__ |

> 签署说明：
> 1. 本表“待签”表示尚未取得相应角色的签署授权，任何姓名、签名、日期均不得代填或推定。
> 2. 签署前须完成第 7 节“复评前置条件”中适用的条目，或由用户在批准栏明确写明允许带条件放行的范围与遗留项。
> 3. 电子签署须与纸质签署件一致；本 Markdown 文件仅作为签署底稿。

---

## 9. 关联文件

| 文件 | 关系 |
|------|------|
| [评审报告索引](../REV-INDEX-10G-MAC.md) | 本记录的索引条目与版本演进 |
| [配置项清单](../Configuration_Item_List_2026-12-21.md) | 候选批次基线、补丁、tree、bundle 校验 |
| [测试报告](../Test_Report_2026-12-21.md) | 本轮静态门禁结果与动态/综合 NOT RUN 声明 |
| [需求追溯矩阵](../RTM_10G_MAC_2026-002.md) | P1-11 整改对象 |
| [问题跟踪日志](../Issue_Log.md) | ISS-035~ISS-038 登记 |
| [微改进日志](../Micro_Improvement_Log.md) | MI-064 / MI-065 / MI-067 补登 |
| [TR-2026-008 评审意见](../GJB_Review_TR-2026-008/Review_Opinion_TR-2026-008.md) | 前次评审结论 |
