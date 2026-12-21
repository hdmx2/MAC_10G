# 评审报告索引 — 10G MAC IP FPGA 项目

> **文档编号**: REV-INDEX-10G-MAC
> **对应评审项**: MAJ-026, M-DOC-001, M-DOC-002 (R7 项目经理 / R11 文档工程师)
> **创建日期**: 2026-08-12
> **文档版本**: V1.1
> **最后更新**: 2026-12-21（加入 TR-2026-009 候选批次评审记录、MI-064，以及 P1-09/P1-10 人工关闭台账与 P0-04 证据规范指针）
> **目的**: 建立 8+ 份既有评审报告的版本演进关系与最新有效版本索引，解决 MAJ-026 "既有评审 8+ 份关系复杂缺索引" 问题

---

## 1. 文档命名规范 (M-DOC-001)

### 1.1 命名规则

| 文档类型 | 命名格式 | 示例 |
|---------|---------|------|
| 评审报告 | `Review_Report_<Phase>_<标识>.md` | `Review_Report_Phase5_Final.md` |
| 审计报告 | `<Phase>_Audit_Report.md` | `Phase1_Audit_Report.md` |
| GJB 评审纪要 | `<编号>_Review_Minutes_<TR编号>.md` | `00_Review_Minutes_TR-10G-MAC-2026-002.md` |
| 角色评审意见 | `<序号>_<角色>_Review.md` | `01_FPGA_Senior_Architect_Review.md` |
| 整改计划 | `Remediation_Plan_<TR编号>.md` | `Remediation_Plan_TR-10G-MAC-2026-002.md` |
| DAR 记录 | `DAR-<ISS编号>-<主题>.md` | `DAR-007-PCS-PMA-Selection.md` |
| RTM 矩阵 | `RTM_<项目>_<编号>.md` | `RTM_10G_MAC_2026-002.md` |

### 1.2 版本演进标识

- **Supersede 关系**: 新版本文档在文首标注 `> **取代**: <旧文档名>`，旧文档标注 `> **已被取代**: <新文档名>`
- **有效版本**: 仅最新版本为有效版本，历史版本保留但标注"参考用，非有效"

---

## 2. 评审报告索引

### 2.1 按时间顺序排列

| # | 文档 | 日期 | 阶段 | 评审范围 | 结论 | 状态 | Supersede |
|---|------|------|------|---------|------|------|-----------|
| 1 | [Review_Report.md](file:///c:/work/MAC_10G/docs/Review_Report.md) | 2026-08-06 | TR-001 | 初始评审（MAC_1G→10G 迁移） | 有条件通过 | 📦 历史版本 | 被 V2 取代 |
| 2 | [Review_Report_V2.md](file:///c:/work/MAC_10G/docs/Review_Report_V2.md) | 2026-08-07 | TR-001 V2 | TR-001 整改后复审 | 有条件通过 | 📦 历史版本 | 取代 V1，被 Phase1_Final 取代 |
| 3 | [Phase1_Audit_Report.md](file:///c:/work/MAC_10G/docs/Phase1_Audit_Report.md) | 2026-08-07 | Phase 1 审计 | Phase 1 交付物审计 | 有条件通过 | 📦 历史版本 | — |
| 4 | [Review_Report_Phase1_Final.md](file:///c:/work/MAC_10G/docs/Review_Report_Phase1_Final.md) | 2026-08-07 | Phase 1 终审 | Phase 1 最终评审 | 通过 | 📦 历史版本 | 取代 V2 |
| 5 | [Phase2_Batch1_Audit_Report.md](file:///c:/work/MAC_10G/docs/Phase2_Batch1_Audit_Report.md) | 2026-08-08 | Phase 2 Batch1 | tx/rx_engine 审计 | 有条件通过 | 📦 历史版本 | — |
| 6 | [Phase2_ReReview_Report.md](file:///c:/work/MAC_10G/docs/Phase2_ReReview_Report.md) | 2026-08-09 | Phase 2 复审 | Phase 2 整改复审 | 通过 | 📦 历史版本 | — |
| 7 | [Phase3_Review_Report.md](file:///c:/work/MAC_10G/docs/Phase3_Review_Report.md) | 2026-08-10 | Phase 3 | PCS 子系统评审 | 通过 | 📦 历史版本 | — |
| 8 | [Review_Report_Phase4.md](file:///c:/work/MAC_10G/docs/Review_Report_Phase4.md) | 2026-08-11 | Phase 4 | PMA/接口集成评审 | 有条件通过 | 📦 历史版本 | — |
| 9 | [Phase5_Development_Plan.md](file:///c:/work/MAC_10G/docs/Phase5_Development_Plan.md) | 2026-08-11 | Phase 5 计划 | Phase 5 开发计划 | — | 📦 计划文档 | — |
| 10 | [GJB_Review_TR-2026-002/](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-002/) | 2026-08-12 | TR-002 GJB 评审 | 国军标全量评审（11 角色） | 不通过（需整改） | 📦 历史版本 | MI-040~053 整改后由 TR-003 取代 |
| 11 | [GJB_Review_TR-2026-003/](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-003/) | 2026-08-13 | TR-003 GJB 评审 | TR-002 整改复审 (83 项) | 不通过→闭环通过 (MI-054~059) | 📦 历史版本 | 部分 CRT-107/108 闭环结论后被 TR-004 撤销 |
| 12 | [GJB_Review_TR-2026-004/](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-004/) | 2026-08-13 | TR-004 GJB 评审 | TR-003 闭环有效性复审 (64 项) | 不通过→最终通过 (MI-060-A~K, Run6) | 📦 历史版本 | MI-060 整改后通过 |
| 13 | [GJB_Review_TR-2026-005/](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-005/) | 2026-08-23 | TR-005 GJB 评审 | TR-004 整改有效性复审 + CM 验证 | 有条件通过 (P0 整改后闭环) | 📦 历史版本（基线 64b02cc 之前） | MI-061 整改完成 (TR-2026-005 最终闭环 2026-08-24) |
| 14 | **[GJB_Review_TR-2026-009/](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-009/)** | **2026-12-21** | **TR-009 候选批次评审** | **候选树 64b02cc + 0001–0018 的文档/评审/配置管理专项评审** | **不通过，整改中** | **🟡 最新（整改中，未签署）** | **不取代 TR-005 对既有基线的结论；候选批次尚未放行、未打 tag** |

### 2.2 当前有效评审结论

**最新有效评审**: TR-2026-009（候选批次评审, 2026-12-21）

**结论**: **不通过，整改中** — 评审对象为基线 `64b02cc` + 补丁 `0001`–`0018` 的候选树（tree `a98f2b0…`），P0 6 项、P1 11 项、P2 10 项，本轮仅完成文档追溯/评审记录/配置管理部分整改，详见 [Review_Record_2026-12-21.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-009/Review_Record_2026-12-21.md)

**签署状态**: 未签署（全部为“待签”）；未打基线 tag；未推送。

**前次有效评审**: TR-2026-005（2026-08-23，有条件通过 → 2026-08-24 最终闭环）。该结论针对候选批次之前的既有基线，不覆盖候选批次的 P0 问题。

**前次核心阻塞项（存档）**: CRT-201 回归 46TB PASS 32/FAIL 14 / CRT-203 功耗 1.399W 未回灌 / CM 不合规 / LL-060 未入库，详见 [Review_Opinion_TR-2026-005.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-005/Review_Opinion_TR-2026-005.md)

**前次整改状态（存档）**: MI-061 批次整改完成 (A~G, TR-2026-005 最终闭环)，已达成: 全量回归 46/46 PASS (MI-061-B8, 2026-08-23) / 功耗 1.399W 回灌 5 文档 (MI-061-C) / LL-060-001~003 入库 LL-R-039~041 (MI-061-D)

### 2.3 Supersede 关系图

```
Review_Report.md (TR-001)
    └── 取代 → Review_Report_V2.md (TR-001 V2)
                └── 取代 → Review_Report_Phase1_Final.md (Phase 1 终审)

Phase1_Audit_Report.md ─── 独立审计，无 supersede
Phase2_Batch1_Audit_Report.md → Phase2_ReReview_Report.md (复审闭环)
Phase3_Review_Report.md ─── 独立评审
Review_Report_Phase4.md ─── 独立评审

GJB_Review_TR-2026-002/ (TR-002, MI-040~053 整改)
    └── 取代 → GJB_Review_TR-2026-003/ (TR-003, MI-054~059 整改, 闭环通过)
                └── 取代 → GJB_Review_TR-2026-004/ (TR-004, MI-060-A~K 整改, 最终通过)
                            └── 取代 → GJB_Review_TR-2026-005/ (TR-005) ← 既有基线有效评审
                                        └── 新增 → GJB_Review_TR-2026-009/ (TR-009) ← 候选批次评审（不通过，整改中）
                                                    ├── Review_Record_2026-12-21.md
                                                    ├── 关联: Configuration_Item_List_2026-12-21.md
                                                    └── 关联: Test_Report_2026-12-21.md
```

---

## 3. 文档清单与分类

### 3.1 核心交付文档

| 文档 | 用途 | GJB 438C 对应 |
|------|------|---------------|
| PRD_10G_MAC_IP.md | 软件需求规格说明 | SRS |
| High_Level_Design.md | 概要设计说明 | HLD |
| Detailed_Design.md | 详细设计说明 | DD |
| Development_Plan.md | 开发计划 | SDP |
| CSR_Register_Map.md | 寄存器映射 | 接口设计文档 |
| User_Manual_10G_MAC_IP.md | 用户手册 | SUM |
| Integration_Guide_10G_MAC_IP.md | 集成指南 | 接口需求规格 |
| Version_Description.md | 软件版本说明（VDD 草案，2026-12-21 新增，待签） | VDD |

### 3.2 过程管理文档

| 文档 | 用途 |
|------|------|
| Risk_Management_Table.md | 风险管理表 |
| Issue_Log.md | 问题跟踪日志 |
| Lessons_Learned.md | 经验教训（历史） |
| Lessons_Learned_Remediation.md | 经验教训（整改期） |
| Micro_Improvement_Log.md | 微改进日志 |
| RTM_10G_MAC_2026-002.md | 需求追溯矩阵 |
| DAR-007-PCS-PMA-Selection.md | 决策分析记录 |
| Configuration_Item_List_2026-12-21.md | 候选批次配置项清单（草案，待批准） |
| Issue_Closure_Todo_2026-12-21.md | Issue 人工验证关闭台账（15 条待人工，草案，P1-10） |
| REV-INDEX-10G-MAC.md (本文档) | 评审报告索引 |

### 3.3 验证文档

| 文档 | 用途 |
|------|------|
| PCS_Verification_Plan.md | PCS 验证计划 |
| coverage_report_phase5.md | 覆盖率报告（2026-08 历史数据，非候选批次证据） |
| Test_Report_2026-12-21.md | 候选批次静态评审/门禁结果；动态与综合 NOT RUN |
| Manual_Signoff_Checklist_2026-12-21.md | 人工签批清单与待验证关闭项汇总（姓名/日期/结论一律待签/待填/待验证；2026-12-21 新增） |
| evidence/README.md | 归档证据路径与命名规范、`.gitignore` 白名单、Windows 采集命令（P0-04；本轮 NOT RUN） |
| MTBF_Analysis_Report.md | MTBF 分析报告 |
| Retrospective_Report.md | 回顾报告 |

---

## 4. 微改进 (MI) 阶段递进索引（全量）

> **覆盖范围**: MI-040 ~ MI-060, 对应 TR-2026-002 (MI-040~053) / TR-2026-003 (MI-054~059) / TR-2026-004 (MI-060) 三个整改轮次。
> **阶段递进详情**: 详见 [Remediation_Plan_TR-10G-MAC-2026-003.md](file:///c:/work/MAC_10G/docs/Remediation_Plan_TR-10G-MAC-2026-003.md) §三 整改批次规划 + §四~§十 各 MI 子项跟踪；TR-2026-004 整改详见 Remediation_Plan_TR-10G-MAC-2026-004.md。

### 4.1 TR-2026-002 整改批次 (MI-040 ~ MI-053)

| MI 编号 | 范围 | 关键交付 | 状态 |
|---------|------|---------|------|
| MI-040 | MAC Core 10G 集成验证 | 顶层 TX/RX 数据通路打通, 64-bit 全链路集成 TB | ✅ 已完成 |
| MI-041 | 组合环路修复 (CRT-101) | cdc_async_fifo 环路消除, LUTLP-1 临时闭环 (后由 MI-054 根治) | ✅ 已完成 |
| MI-042 | CDC ASYNC_REG 修复 (CRT-102) | 3-FF + ASYNC_REG 属性补齐, CDC 路径约束落地 (后由 MI-054 根治) | ✅ 已完成 |
| MI-043 | Failsafe 输出端口连接 (RISK-017) | failsafe_o 顶层连接, 时钟丢失/过温联动 | ✅ 已完成 |
| MI-044 | 时钟域管理优化 | 4 时钟域 reset_sync 独立化, CDC 策略矩阵完整 | ✅ 已完成 |
| MI-045 | FIFO 深度调整 | TX FIFO 8192 / RX FIFO 16384, 按 10G 线速重算（MI-067 由 65536 收敛） | ✅ 已完成 |
| MI-046 | MDIO Clause 45 完善 | mdio_master_45.sv C22/C45 双模式, ISS-005 闭环 | ✅ 已完成 |
| MI-047 | rx_engine 边界条件修复 (含 ISS-030~033) | runt/jabber/fcs_err/good 计数器逻辑 (MI-047-D 模块级 PASS, 集成回归回退) | 🔄 进行中 |
| MI-048 | 安全启动保护 (sec_boot_protect) | 安全启动状态机 + 红键/黑键隔离 | ✅ 已完成 |
| MI-049 | GJB 438C 转换计划制定 | 5 份核心文档 GJB 438C 转换计划 (T+30d), ISS-016/P1-038 关联 | ✅ 已完成 |
| MI-050 | 时钟门控控制 + 热分析 | 时钟门控 CG 逻辑 + XPE 功耗预估热分析 | ✅ 已完成 |
| MI-051 | FWFT 预取合规 | cdc_async_fifo FWFT 预取时序合规 | ✅ 已完成 |
| MI-052 | AXI-Lite 读通道修复 | AXI4-Lite 读通道 SLVERR/响应修复 | ✅ 已完成 |
| MI-053 | WHS 0.2ns hold 优化 (两阶段策略) | set_clock_uncertainty -hold 两阶段, MI-059-E 达成 WHS=0.210ns | ✅ 已完成 |

### 4.2 TR-2026-003 整改批次 (MI-054 ~ MI-059)

> **整改批次**: MI-054 ~ MI-059 (TR-2026-003)

| MI 编号 | 范围 | 关键交付 | 状态 |
|---------|------|---------|------|
| MI-054 | CRT-101 组合环路根治 + CRT-102 CDC ASYNC_REG 残留 | LUTLP-1=0, TIMING-23=0, loops=0, No ASYNC_REG=0 | ✅ 已完成 |
| MI-055 | CRT-104 RX 通路悬空 + CRT-106 FIFO/tlast 错位 | RX 全通路 valid 打通, FIFO 格式统一, tlast 全链路 | ✅ 已完成 |
| MI-056 | CRT-105 AXI-Lite SLVERR + CRT-107 安全硬编码 | SLVERR 稳定, 安全输入连接真实信号 | ✅ 已完成 |
| MI-057 | CRT-103 GTYE4 物理层 + CRT-108 数值回灌 | GTHE4 声明, 数值统一回灌 (含功耗置信度 Low→Medium) | ✅ 已完成 |
| MI-058 | P1 批量整改(时序/CDC/协议/文档) | A/B/C/D/E 全部完成 (C1~C6 + D1~D10 + E 综合+实现+bitstream) | ✅ 已完成 |
| MI-059 | P2 整改 + Open 项闭环 + WHS 目标 + 全量回归 + 复审 (TR-2026-003 最终闭环批次) | P2-001~018 + ISS Open + P1-046 WHS 0.2ns + 全量回归 + 5 角色复审 | 🔄 进行中 |

> **MI-059 阶段递进说明**: MI-059 为 TR-2026-003 最终闭环批次, 承接 MI-054~MI-058 的 P0/P1 整改成果, 完成 18 项 P2 整改 (含 P2-002 功耗置信度 / P2-005 覆盖率限制 / P2-018 文档过程整改) + Issue_Log Open 项闭环 + WHS 0.2ns 目标 (MI-059-E) + 全量 TB 回归 (MI-059-B) + 5 角色独立审计复审 (MI-059-G)。

### 4.3 TR-2026-004 整改批次 (MI-060)

> **MI-061-E 修正 (2026-08-23)**: 子任务定义按 Remediation_Plan_TR-10G-MAC-2026-004.md 统一口径, 状态按工程实际 (synth_verify_mi060j Run6 已执行) 更正。

| MI 编号 | 范围 | 关键交付 | 状态 |
|---------|------|---------|------|
| MI-060-A | CRT-205 闭环验证失实整改 | 撤销声明 + ISS/RISK 状态回退 | ✅ 已完成 |
| MI-060-B | CRT-202 安全回归修复 | 5 处硬编码移除, 安全回归 5/5 | ✅ 已完成 |
| MI-060-C | CRT-209 顶层集成修复 | 5 处集成缺陷修复 (含 GTY 状态端口 input→output) | ✅ 已完成 |
| MI-060-D | CRT-203/204 功耗热分析回灌 | 1.378W 回灌 + Tjmax 100°C 修正 (后由 MI-061-C 更新至 1.399W) | ✅ 已完成 |
| MI-060-E | CRT-207 RTM 追溯链修复 | F 编号错位 + WNS/WHS 互换修复 | ✅ 已完成 |
| MI-060-F | CRT-208 438C 转换计划 | 文件创建 + 引用链闭合 | ✅ 已完成 |
| MI-060-G | CRT-201 回归测试修复 | 5 TB 修复 + 脚本 (残留问题由 MI-061-B1~B8 根治) | ✅ 已完成 |
| MI-060-H | CRT-206 覆盖率处置 | 方案 B + 撤销 100% 声明 | ✅ 已完成 |
| MI-060-I | CM 配置管理补齐 | REV-INDEX + Micro_Improvement_Log + Deferred 批准记录 (残留缺陷由 MI-061-E 补齐) | ✅ 已完成 |
| MI-060-J | 综合+实现+bitstream 最终验证 | Run6 全门禁 13/14 PASS, WNS=0.006/WHS=0.210, bitstream 生成 | ✅ 已完成 |
| MI-060-K | TR-2026-004 复审闭环 | 5/5 赞成最终通过 (2026-08-13) | ✅ 已完成 |

### 4.4 TR-2026-005 整改批次 (MI-061)

| MI 编号 | 范围 | 关键交付 | 状态 |
|---------|------|---------|------|
| MI-061-A | CRT-209 残留 SVA 修正 | mac_10g_top.sv axi_rst_n→s_axi_rst_n (AS-04/05) | ✅ 已完成 |
| MI-061-B1 | CRT-201 GTHE4 行为模型回退 + 集成缺陷根治 | 5 ELAB FAIL TB 恢复 + 5 项 RTL 缺陷修复 (XGMII /T/ 填充/FCS 剥离/PAUSE 检测) | ✅ 已完成 |
| MI-061-B2~B7 | CRT-201 回归 FAIL TB 修复 | CDC 断言/FCS 字节序/pma_reset/rx_boundary/vlan/phy_adapt | ✅ 已完成 |
| MI-061-B8 | CRT-201 全量回归 | 46/46 PASS / 0 FAIL (2026-08-23, mi059b_regression_log.txt) | ✅ 已完成 |
| MI-061-C | CRT-203/204/P1 数值回灌 | 1.399W + Tjmax 100°C + WNS 0.006 + 置信度 Low 回灌 5 文档 | ✅ 已完成 |
| MI-061-D | LL-060-001~003 入库 | LL-R-039~041 + LL-R-038 (含 IMP-L5 转化方式) | ✅ 已完成 |
| MI-061-E | CM 补齐 | REV-INDEX 更新 + Micro_Improvement_Log 对齐 + Deferred 签署 | ✅ 已完成 |
| MI-061-G | P1-001 TIMING-18×17 新增端口约束 | mac_10g.xdc: temp_sensor_i[15:0]+heartbeat_i (17端点) false_path | ✅ 已完成 |
| MI-061-F | TR-2026-005 独立监督组最终决议 | IS1~IS5 5/5 赞成最终通过 (2026-08-24, Audit_Closure_TR-2026-005.md) | ✅ 已完成 |

> **MI-060 阶段递进说明 (MI-061-E 统一口径)**: MI-060 为 TR-2026-004 整改批次, 按 Remediation_Plan_TR-10G-MAC-2026-004.md 定义, 子任务 A~K 与 9 项核心阻断项 (CRT-201~209) 一一对应: A=CRT-205 / B=CRT-202 / C=CRT-209 / D=CRT-203+204 / E=CRT-207 / F=CRT-208 / G=CRT-201 / H=CRT-206 / I=CM 补齐 / J=最终实现验证 (Run6) / K=复审闭环。MI-060-I 的 CM 记录残留缺陷 (REV-INDEX 过期 / 子任务错配 / Deferred 签署未完成) 由 TR-2026-005 发现并经 MI-061-E 补齐。

### 4.5 候选批次补登 (MI-064 / MI-065 / MI-067)

> **补登日期**: 2026-12-21。候选批次（基线 `64b02cc` + 补丁 `0001`–`0018`）产生的微改进此前未登记；本轮只补登有提交与代码证据的条目，**不填写验证结果**。完整字段见 [Micro_Improvement_Log.md](file:///c:/work/MAC_10G/docs/Micro_Improvement_Log.md) 对应条目。

| MI 编号 | 范围 | 关键交付 | 证据 | 状态 |
|---------|------|---------|------|------|
| MI-064 | 全 case 回归清单与入口 | `sim/cases_manifest.json`（74 条：52 active / 3 optional / 19 excluded）、`sim/run_all_cases.ps1`、`.github/workflows/vivado-regression.yml` fullcase 作业 | 提交 `a770ec4` | 已补登（未执行，NOT RUN） |
| MI-065 | GT 用户时钟、复位域与中断同步 | `TXOUTCLK/RXOUTCLK` → `BUFG_GT`；PCS 域时钟改由 GT 用户时钟派生；QPLL 复位改 `gt_refclk`；`xgmii_rst_n` 与弹性缓冲读写复位拆分；中断前 3-FF 同步与 `tx_fifo_starve` | 提交 `cb08063`、`52a4cea` | 已补登（静态闭环，未仿真） |
| MI-067 | RX FIFO 深度 65536→16384 及统计/门控收尾 | `RX_CDC_FIFO_DEPTH=16384`（`rtl/mac/mac_10g_pkg.sv:22`）；统计清零/溢出/快照；删除 `clk_gate_ctrl` 悬空实例 | 提交 `8a9ed58`；HLD §5.4.2/§9.4.6；PRD §10.1 | 已补登（静态闭环，待综合确认 BRAM） |

> **MI-066 未登记**：仓库内未找到与 MI-066 对应的提交、代码注释或文档证据，本轮不编造条目。若后续确认其存在，应在 Micro_Improvement_Log 补登并说明与 MI-064/065/067 的边界。
>
> **编号说明**：候选树 RTL 注释中亦存在 `MI-064`（安全状态可观测寄存器 `0x610/0x614`、AXI-Lite 地址锁存）与 `MI-065-CR/DP/SEC` 用法，与“全 case 回归 = MI-064”的批次口径并存，属编号双定义风险，已登记为遗留项，待统一编号规则。

---

## 5. 签署

| 角色 | 姓名/代号 | 签署 | 日期 |
|------|---------|------|------|
| D11 文档工程师 (编制) | — | ________ | 2026-08-12 |
| A5 项目管理专家 (审计) | — | ________ | 2026-08-12 |
| D11 文档工程师 (V1.1 更新) | 待签 | ________ | ____-__-__ |
| 质量工程师 (V1.2 更新) | 待签 | ________ | ____-__-__ |

---

### 5.1 版本记录

| 版本 | 日期 | 变更说明 | 编制 |
|------|------|---------|------|
| V1.0 | 2026-08-12 | 初版：建立评审报告索引与 MI-040~061 递进关系 | D11 文档工程师 |
| V1.1 | 2026-12-21 | 加入 TR-2026-009 候选批次评审记录与 MI-064/065/067 补登；更新“最新有效”指针；标注 TR-2026-005 为前次有效评审；补充配置项清单/测试报告索引 | 文档工程师（待签） |
| V1.2 | 2026-12-21 | P0-06/P1-09/P1-10 同步：登记 Issue 人工验证关闭台账与 `evidence/README.md` 证据规范；新增 `ci/gjb_evidence.py` 证据检查（独立于门禁，不参与计数）；本版仍未经签署 | 质量工程师（待签） |


---

*本索引解决 MAJ-026 "既有评审 8+ 份关系复杂缺索引" 问题，明确版本演进与当前有效基线。*
