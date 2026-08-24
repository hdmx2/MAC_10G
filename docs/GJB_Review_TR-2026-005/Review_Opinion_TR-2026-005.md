# 10G MAC IP FPGA 实现 — TR-2026-005 项目评审意见书

| 项目编号 | TR-10G-MAC-2026-005 |
|---------|---------------------|
| 评审性质 | TR-2026-004 整改后复审 (验证 MI-060-A~K 整改最终有效性) |
| 评审日期 | 2026-08-13 |
| 评审依据 | GJB 7400-2012、GJB 546A-2020、GJB 5310-2010、GJB 438C、GJB 5000B、GJB 151B-2013、GJB 5435-2012、IEEE 802.3-2015 |
| 评审对象 | MI-060-A~K 整改交付物 + MI-060-J 综合+实现+bitstream 验证报告 (`synth/reports/synth_verify_mi060j/`) |
| **评审结论** | **有条件通过 (需完成 P0 整改后最终闭环)** |
| **表决结果** | **赞成有条件通过 6 / 反对 3 (共 9 票；按 11 角色合并计)** |

---

## 一、评审组组成与表决

| 角色 | 表决 | 核心理由 |
|------|------|---------|
| FPGA 高级架构师+开发工程师 | 赞成有条件 | CRT-202/209 整改有效，MI-060-J 硬约束达标 |
| FPGA 测试工程师 | 反对 | CRT-201 回归 46 TB PASS 32/FAIL 14，未达 PASS 46/FAIL 0 |
| FPGA 性能专家 | 赞成有条件 | WNS=0.006/WHS=0.210/环路=0/CDC=0 达标 |
| FPGA 功耗专家 | 赞成有条件 | 功耗 1.399W 基线合理，但需回灌文档 |
| 安全专家 | 赞成有条件 | CRT-202 安全回归 5/5 完全闭环 |
| 项目经理+过程质量管理 | 反对 | CRT-201 未闭环、CM 不合规、LL-060 未入库 |
| 产品经理+FPGA 质量经理+文档工程师 | 反对 | CRT-203 功耗 1.399W 未回灌、PRD 仍 1.209W |

---

## 二、MI-060-J GJB 硬约束门禁复核 — 通过

基于 `synth/reports/synth_verify_mi060j/` (2026-08-13 21:38) 客观工具证据：

| 门禁项 | GJB 要求 | MI-060-J 实测 | 状态 |
|--------|---------|------|------|
| WNS (setup) | ≥ 0 ns | 0.006 ns | ✅ |
| WHS (hold) | ≥ 0 ns (目标 0.2 ns) | 0.210 ns (三域均≥0.2ns) | ✅ |
| TNS/THS 失败端点 | = 0 | 0 | ✅ |
| 组合逻辑环路 | = 0 | 0 (check_timing loops=0) | ✅ |
| CDC Unsafe | = 0 | 0 | ✅ |
| CDC No ASYNC_REG | = 0 | 0 | ✅ |
| DRC Errors | = 0 | 0 | ✅ |
| Methodology Errors | = 0 | 0 | ✅ |
| 设计类 Critical Warnings | = 0 | 0 (NSTD-1/UCIO-1 PCB 引脚待分配) | ✅ |
| GTHE4 实例 | ≥ 1 | 1 (CHANNEL+COMMON) | ✅ |
| Bitstream 生成 | 成功 | ✅ mac_10g_top.bit | ✅ |

> "All user specified timing constraints are met." — timing_summary_impl.rpt

### 与 MI-059f 对比 (MI-060-B/C 整改影响)

| 指标 | MI-059f | MI-060-J | 变化 | 说明 |
|------|---------|---------|------|------|
| WNS | 0.010 ns | 0.006 ns | -0.004 ns | 新增端口/逻辑致关键路径略紧 |
| WHS | 0.210 ns | 0.210 ns | 不变 | hold 优化策略保持 |
| 总端点 | 24859 | 220995 | +196136 | 新增端口扩展端点 |
| 功耗 | 1.378 W | 1.399 W | +0.021 W | 新增 temp_sensor/heartbeat 逻辑 |
| DRC RPBF-3 | 1 (Warning) | 0 | 消失 | mdio IOBUF 修复 ✅ |
| DRC RTSTAT-10 | 18 net | 2 net | -16 | tkeep 修复 ✅ (残留 GTHE4 时钟) |
| Methodology HPDR-1 | 1 | 0 | 消失 | mdio 方向修复 ✅ |
| Methodology SYNTH-6 | 44 | 18 | -26 | BER FIFO 优化 ✅ |
| Methodology TIMING-18 | 1 | 17 | +16 | **新增输入端口未加 delay** ⚠️ |
| DRC BUFC-1 | 0 | 1 (新) | +1 | mdio IBUFCTRL 无 loads ⚠️ |

---

## 三、9 项核心阻断项 (CRT-201~209) 闭环状态

| CRT | 描述 | MI-060 整改 | MI-060-J 验证 | 最终闭环状态 |
|-----|------|------------|-------------|------------|
| **CRT-201** | 回归测试系统性失败 | MI-060-G 修复 5 TB + 脚本 | 重跑 46 TB PASS 32/FAIL 14 | ❌ **未闭环** |
| **CRT-202** | 安全回归 (5 处硬编码) | MI-060-B 移除 5 处 | RTL 逐行确认 5/5 修复 | ✅ **完全闭环** |
| **CRT-203** | 功耗数值一致性 | MI-060-D 回灌 1.378W | MI-060-J 实测 1.399W，PRD 仍 1.209W | ❌ **未闭环** |
| **CRT-204** | 热分析 Tjmax 错误 | MI-060-D 修正 100°C | Thermal_Margin 修正有效，PRD Tjmax 仍 125°C | ⚠️ **有条件闭环** |
| **CRT-205** | 闭环验证证据失实 | MI-060-A 撤销声明+状态回退 | 撤销声明+ISS/RISK 回退已落实 | ✅ **闭环** |
| **CRT-206** | 覆盖率 UCDB 缺失 | MI-060-H 方案 B | 撤销"100% PASS"声明，但门禁未达标 | ⚠️ **有条件闭环** |
| **CRT-207** | RTM 追溯链断裂 | MI-060-E 修正 F 编号+WNS/WHS | 修正有效，MI-060-J WNS=0.006 未回灌 | ⚠️ **有条件闭环** |
| **CRT-208** | 438C 转换计划缺失 | MI-060-F 创建文件 | 文件存在+内容完整+引用链闭合 | ✅ **完全闭环** |
| **CRT-209** | RTL 顶层集成缺陷 | MI-060-C 修复 5/5 | 4/5 修复 (SVA 残留 2 处) | ⚠️ **基本闭环** |

**闭环汇总**：完全闭环 3 项 (CRT-202/205/208) + 有条件闭环 4 项 (CRT-204/206/207/209) + 未闭环 2 项 (CRT-201/203)

---

## 四、核心发现

### 4.1 已确认闭环项 (正向)

**CRT-202 安全回归 — 完全闭环 (5/5)**
逐行核查 `mac_10g_top.sv` 确认 5 处安全硬编码全部移除：
- UNLOCK_CODE：明文 `32'h5EC4_A001` → 引用 `mac_10g_pkg::SEC_UNLOCK_CODE` (KEY^MASK 混淆) ✅
- temp_i：硬编码 `16'd250` (25°C) → 连接 `temp_sensor_i` 真实输入 (line 874) ✅
- heartbeat_i：硬编码 `1'b0` → 连接 `heartbeat_i` 真实输入 (line 839) ✅
- failsafe_combined：死逻辑 → 赋值 `wdt_timeout_axi | thermal_shutdown_o | clk_lost_o | sec_fault_o` (line 859) + 接入 intr_ctrl 中断上报 (line 762) ✅
- promiscuous：硬编码 `1'b1` → `1'b0` 安全默认 (line 347) ✅

**CRT-205 过程整改 — 闭环**
- Audit_Closure_TR-2026-003.md 已添加撤销声明 (撤销 CRT-107/108 闭环结论 + "33+ TB 通过"声明 + "覆盖率替代方案"声明) ✅
- ISS-030~033 已回退 Closed→Open ✅
- RISK-017 已回退 Closed→Open ✅
- 独立监督机制 (IS1~IS5) 已建立 ✅

**CRT-208 438C 转换计划 — 完全闭环**
- GJB_438C_Conversion_Plan.md 已创建 (签署页/修改记录/标准化审查栏/T+30d 计划完整) ✅
- MI-049-D 引用链闭合 ✅

**CRT-209 顶层集成 — 基本闭环 (4/5)**
- gty_pll_locked：pcs_pma_wrapper 端口 input→output + 内部驱动 + 顶层连接 ✅
- tkeep：RTSTAT-10 从 18→2 (残留 GTHE4 时钟，非设计缺陷) ✅
- mdio IOBUF：显式实例化，RPBF-3/HPDR-1 消失 ✅
- pcs_pma_wrapper 端口：方向修正 ✅
- **SVA 残留**：line 1007/1016 仍引用未声明的 `axi_rst_n` (应 `s_axi_rst_n`)，致 XSim 编译失败 ❌

### 4.2 未闭环项 (P0 阻断)

**P0-001：CRT-201 回归测试未闭环**
MI-060-G 重跑 (2026-08-13 21:11) 实测 46 TB **PASS 32 / FAIL 14** (失败率 30.4%)，远未达"PASS 46/FAIL 0"闭环条件。
- 5 个 ELAB FAIL：`-L secureip` 修复无效 (WebPACK 无 GTHE4 仿真模型) + tb_mac_10g 修复不完整 (12 处层次引用未同步) + 双根因未识别
- 9 个功能 FAIL：CDC SVA 过约束×3 (需 RTL 改 cdc_sync_2ff) + FCS 字节序×2 + RX 边界×1 + TB 时序×1 + PMA 脉冲×1 + 单 TC×1
- MI-060-G 声称"9 条 ELAB/COMPILE FAIL 降为 0"，实测仅兑现 4 条

**P0-002：CRT-203 功耗数值未真闭环**
MI-060-J 实测功耗 **1.399 W** (power_impl.rpt，Dynamic 0.664 + Static 0.736)，三份文档均未回灌最新值：
- Power_Derating_Spec：1.378 W (MI-060-D 回灌值，非最新)
- Thermal_Margin_Analysis：1.378 W (同上)
- PRD §10.1：**1.209 W** (MI-057-D 旧值，MI-060-D 声称回灌但实际未更新)
- 原始三值矛盾 (0.782/1.209/1.378W) 演变为新的三值矛盾 (1.209/1.378/1.399W)

**P0-003：SVA 残留 2 处致仿真编译失败**
`mac_10g_top.sv` line 1007/1016 的 SVA 断言 (AS-04/AS-05) 仍引用未声明的 `axi_rst_n` (应为 `s_axi_rst_n`)，导致 XSim 仿真编译失败。这是 CRT-209 修复不完整的残留。

**P0-004：LL-060-001~003 经验教训未入库**
Audit_Closure_TR-2026-004.md 声称已录入 LL-060-001 (闭环验证必须独立复核) / LL-060-002 (模块级不能替代集成级) / LL-060-003 (参数交叉校验机制)，但检索 `Lessons_Learned_Remediation.md` "LL-060" 零匹配，经验教训仅存于决议正文未入库。

**P0-005：CM 配置管理不合规**
- REV-INDEX §2.2 过期 (仍标 TR-2026-002，未含 MI-040~060 变更)
- Micro_Improvement_Log MI-060-B~K 子任务定义与 Remediation_Plan 语义错位
- MI-060-J 标"待启动"但工程已执行 (状态脱节)
- 12 项 Deferred 签署栏全空白

### 4.3 新发现问题 (MI-060-J 报告)

| 编号 | 问题 | 严重级别 | 说明 |
|------|------|---------|------|
| P1-001 | TIMING-18 × 17 | P1 | 新增 17 个 input ports 无 input delay (temp_sensor_i/heartbeat_i 等)，mac_10g.xdc 遗漏约束 |
| P1-002 | PRD Tjmax 仍 125°C | P1 | PRD §10.1 Tj_max 未修正为 100°C，"热裕量 98.8°C"失实 |
| P1-003 | RTM WNS 未回灌 | P1 | RTM 仍标 WNS=0.010ns (MI-059f)，MI-060-J 实测 WNS=0.006ns |
| P1-004 | 功耗置信度矛盾 | P1 | power_impl.rpt 报告 Low，文档声称 Medium |
| P2-001 | BUFC-1 (新) | P2 | mdio IBUFCTRL 无 loads，MDIO 读功能可能受影响 |
| P2-002 | RTSTAT-10 残留 2 | P2 | rxoutclk_int/txoutclk_int (GTHE4 时钟) 无 routable loads |
| P2-003 | TIMING-9 × 1 | P2 | 1 处 Unknown CDC (非 Unsafe) |

---

## 五、与 TR-2026-004 对比

| 维度 | TR-2026-004 (不通过) | TR-2026-005 (有条件通过) |
|------|------|------|
| GJB 硬约束门禁 | 未验证 (MI-060-J 未执行) | **全部达标** (MI-060-J 客观证据) |
| CRT-201 回归 | 47 TB PASS 27/FAIL 20 (42.5%) | 46 TB PASS 32/FAIL 14 (30.4%) — **改善但未达标** |
| CRT-202 安全 | 5 处硬编码回归 | **5/5 完全闭环** ✅ |
| CRT-203 功耗 | 1.378W vs 0.782W 三值矛盾 | 1.399W vs 1.209W 新三值矛盾 — **未真闭环** |
| CRT-204 热分析 | Tjmax 125°C 错误 | Thermal_Margin 修正 100°C — **基本闭环** (PRD 待修正) |
| CRT-205 过程 | 闭环失实 | **撤销声明+状态回退** ✅ |
| CRT-206 覆盖率 | UCDB 缺失+"100% PASS"失实 | 撤销声明+方案 B — **有条件闭环** |
| CRT-207 RTM | F 编号错位+WNS/WHS 互换 | **修正完成** (MI-060-J WNS 未回灌) |
| CRT-208 438C | 文件不存在 | **完全闭环** ✅ |
| CRT-209 集成 | 5 处缺陷 | **4/5 修复** (SVA 残留 2 处) |
| DRC RPBF-3/HPDR-1 | 存在 | **消失** ✅ |
| Bitstream | 未验证 | **成功生成** ✅ |

---

## 六、评审决议

### **有条件通过 (需完成 P0 整改后最终闭环)**

**表决：赞成有条件通过 6 / 反对 3**

### 决议依据

**赞成有条件通过的理由**：
1. **GJB 硬约束门禁全部达标** — MI-060-J 客观工具证据确认 WNS=0.006ns/WHS=0.210ns/组合环路=0/CDC Unsafe=0/No ASYNC_REG=0/Errors=0/设计类 CW=0/GTHE4=1/Bitstream 成功
2. **CRT-202 安全回归完全闭环** — 5 处安全硬编码全部移除，RTL 逐行确认
3. **CRT-205/208 完全闭环** — 过程整改有效 + 438C 计划补齐
4. **CRT-209 基本闭环** — 4/5 顶层集成缺陷修复，DRC RPBF-3/HPDR-1 消失
5. **MI-060-J bitstream 成功生成** — 可交付板级验证

**反对的理由 (P0 未闭环)**：
1. **CRT-201 回归测试未通过** — 46 TB PASS 32/FAIL 14 (30.4%)，GJB 5000B VER 不满足
2. **CRT-203 功耗数值未真闭环** — MI-060-J 实测 1.399W，PRD 仍 1.209W，原始根因复发
3. **SVA 残留 2 处** — 致 XSim 仿真编译失败
4. **CM 不合规** — REV-INDEX 过期/LL-060 未入库/Micro_Improvement_Log 错配

### 有条件通过前置条件 (最终闭环须满足)

1. **CRT-201 回归测试**：修复 14 个 FAIL TB 至 PASS 46/FAIL 0
   - 5 个 ELAB FAIL：实施 GTHE4 行为模型回退方案 (MI-060-G 已提出未执行) + 修复 tb_mac_10g 12 处层次引用
   - 9 个功能 FAIL：修复 cdc_sync_2ff SVA 过约束 (放宽为区间断言) + 核查 FCS 字节序 + 修复 PMA 脉冲计数器
2. **CRT-203 功耗回灌**：1.399W 回灌至 PRD/Power_Derating_Spec/Thermal_Margin_Analysis 全部文档
3. **P0-003 SVA 修正**：mac_10g_top.sv line 1007/1016 `axi_rst_n` → `s_axi_rst_n`
4. **P0-004 LL-060 入库**：LL-060-001~003 录入 Lessons_Learned_Remediation.md
5. **P0-005 CM 补齐**：更新 REV-INDEX (含 MI-040~060) + 修正 Micro_Improvement_Log + Deferred 签署栏填写
6. **P1 文档回灌**：PRD Tjmax 125→100°C + RTM WNS 0.010→0.006ns + 功耗置信度修正为 Low
7. **独立监督组 IS1~IS5 最终决议**：复核上述 P0 整改后 5/5 赞成最终闭环

---

## 七、问题清单统计

| 严重级别 | 数量 | 说明 |
|---------|------|------|
| P0 (阻断) | 5 | CRT-201/203 + SVA 残留 + LL-060 未入库 + CM 不合规 |
| P1 (严重) | 4 | TIMING-18×17 + PRD Tjmax + RTM WNS + 功耗置信度 |
| P2 (一般) | 3 | BUFC-1 + RTSTAT-10 残留 + TIMING-9 |
| **合计** | **12** | — |

---

## 八、残留跟踪项

| 编号 | 描述 | 阻断最终闭环 |
|------|------|------------|
| RT-1 | CRT-201 回归测试修复至 PASS 46/FAIL 0 | ✅ 是 |
| RT-2 | CRT-203 功耗 1.399W 回灌全部文档 | ✅ 是 |
| RT-3 | SVA 残留 2 处修正 | ✅ 是 |
| RT-4 | LL-060-001~003 入库 + CM 补齐 | ✅ 是 |
| RT-5 | 覆盖率 UCDB license 采购 (方案 B 升级方案 A) | 否 |
| RT-6 | PCB 引脚分配 (NSTD-1/UCIO-1) + IBERT 眼图 + 板级回环 | 否 (板级阶段) |
| RT-7 | GJB 438C 文档转换执行 (T+30d) | 否 |
| RT-8 | 13 项功能增强 Deferred (板级验证阶段) | 否 |

---

## 九、附件

1. [Review_Plan_TR-2026-005.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-005/Review_Plan_TR-2026-005.md) — 评审计划
2. [Role_Test_TR-2026-005.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-005/Role_Test_TR-2026-005.md) — 测试工程师评审 (CRT-201/206)
3. [Role_PM_QM_DOC_TR-2026-005.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-005/Role_PM_QM_DOC_TR-2026-005.md) — 文档/质量评审 (CRT-203/204/207/208)
4. [Role_Arch_Dev_Perf_Power_Sec_TR-2026-005.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-005/Role_Arch_Dev_Perf_Power_Sec_TR-2026-005.md) — 架构/开发/性能/功耗/安全评审 (CRT-202/209+新Warning)
5. [Role_PM_QA_TR-2026-005.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-005/Role_PM_QA_TR-2026-005.md) — 过程/项目管理评审 (CRT-205+CM)
6. `synth/reports/synth_verify_mi060j/` — MI-060-J 最终验证报告 (评审输入)
7. [Audit_Closure_TR-2026-004.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-004/Audit_Closure_TR-2026-004.md) — TR-2026-004 有条件通过决议 (本评审复核对象)
8. [Review_Opinion_TR-2026-004.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-004/Review_Opinion_TR-2026-004.md) — TR-2026-004 原始评审意见

---

**评审组签字**: RV-A ~ RV-K (11 角色)

**决议签发**: TR-10G-MAC-2026-005 评审组

**日期**: 2026-08-13

---

> **说明**: 本评审基于 MI-060-A~K 整改交付物和 MI-060-J 综合+实现+bitstream 验证报告的独立复审。相比 TR-2026-004 (不通过)，本次 GJB 硬约束门禁已全部达标 (MI-060-J 客观证据)、CRT-202 安全回归完全闭环、CRT-205/208 完全闭环、CRT-209 基本闭环。但 CRT-201 回归测试 (46 TB PASS 32/FAIL 14) 和 CRT-203 功耗数值 (1.399W 未回灌) 两项 P0 未闭环，SVA 残留 2 处致仿真编译失败，CM 不合规。评审组以 6/3 表决有条件通过，需完成 7 项前置条件后方可最终闭环。
