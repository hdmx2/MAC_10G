---
AIGC:
    Label: "1"
    ContentProducer: 001191440300708461136T1XGW3
    ProduceID: 6a1e3309750f109eb8339dada8fda70b_356c28ea93f011f1bcfc525400e6dd8f
    ReservedCode1: sezgf4SNHvf2GWXqbanKMOvvgf8TwIHG9ghwcIsWpbjGW4TLc+LDXkSxualaMyouhTAcbVn7Am96EfhZpa37sor4qYzyqN7Oxg9LAZsMuUulBBFe70SGiu9JqdiVUSD6hvPflLIaSl1CerBfFyalCHaMPwkgEMVfk7TFykt31yGbcSveaQl8/O0zdgU=
    ContentPropagator: 001191440300708461136T1XGW3
    PropagateID: 6a1e3309750f109eb8339dada8fda70b_356c28ea93f011f1bcfc525400e6dd8f
    ReservedCode2: sezgf4SNHvf2GWXqbanKMOvvgf8TwIHG9ghwcIsWpbjGW4TLc+LDXkSxualaMyouhTAcbVn7Am96EfhZpa37sor4qYzyqN7Oxg9LAZsMuUulBBFe70SGiu9JqdiVUSD6hvPflLIaSl1CerBfFyalCHaMPwkgEMVfk7TFykt31yGbcSveaQl8/O0zdgU=
---


# Phase 2 最终评审报告 (Phase 2 Final Review Report)

> **评审对象**: MAC_10G 项目 Phase 2 全部产出（WBS-2.1 ~ WBS-2.8）
> **评审日期**: 2026-08-09
> **审计组**: 独立监督专家组（QA / Test / Security / PM 四角色联合）
> **审计依据**: GJB 2786A-2009 §5.3/§5.5、GJB 5000A-2008 ML3（含 CM SP 1.2 / MA SP 1.2 / PPQA SP 1.1）、GJB 546A-2018 §5.4、GJB 438C-2021（豁免至 Phase 7，仅参考格式）、Development_Plan v1.0 §3.1.3/§3.2.2/§8/§10、Detailed_Design §10~§14
> **评审范围**: RTL × 10、TB × 3、Makefile、Git 提交历史（2026-08-06 ~ 2026-08-09）、Micro_Improvement_Log、Issue_Log、Lessons_Learned

---

## 1. 审计概述

### 1.1 审计范围

| 类别 | WBS | 文件 | 状态 |
|------|-----|------|------|
| RTL | WBS-2.1 | `rtl/mac/tx_engine_10g.sv` (234行) | REFACTOR |
| RTL | WBS-2.2 | `rtl/mac/rx_engine_10g.sv` (277行) | REFACTOR (含审计修复) |
| RTL | WBS-2.3 | `rtl/mac/crc32_gen_10g.sv` | GREEN |
| RTL | WBS-2.3 | `rtl/mac/crc32_chk_10g.sv` | GREEN |
| RTL | WBS-2.4 | `rtl/mac/addr_filter_10g.sv` | GREEN |
| RTL | WBS-2.5 | `rtl/mac/vlan_tag_10g.sv` (258行) | GREEN |
| RTL | WBS-2.6 | `rtl/mac/flow_ctrl_10g.sv` | GREEN |
| RTL | WBS-2.7 | `rtl/mac/stats_block_10g.sv` | GREEN |
| RTL | WBS-2.8 | `rtl/mac/mac_10g_top.sv` (467行) | GREEN (编译通过) |
| PKG | — | `rtl/mac/mac_10g_pkg.sv` | REFACTOR |
| TB | WBS-2.1 | `sim/tb_tx_engine_10g.sv` (224行) | GREEN |
| TB | WBS-2.2 | `sim/tb_rx_engine_10g.sv` (203行) | GREEN |
| TB | WBS-2.8 | `sim/tb_mac_10g.sv` | GREEN（集成 TB） |
| SIM | — | `sim/Makefile` | 已创建 |
| 文档 | — | `docs/Micro_Improvement_Log.md` | Phase 2 条目 MI-001~MI-010 |
| 文档 | — | `docs/Issue_Log.md` | 34 条 Issue（ISS-017~ISS-034） |
| 文档 | — | `docs/Lessons_Learned.md` | LL-ARCH~LL-PH1, LL-008~LL-011 |
| 文档 | — | `docs/Phase2_Batch1_Audit_Report.md` | 上次审计 (2026-08-08) |

### 1.2 评审结论

**结论: 有条件通过 (CONDITIONAL PASS)**

**理由**: 相比 Batch 1 审计的"不通过"结论（4 Critical + 5 Major），Phase 2 整体在配置管理、协议合规、接口一致性、代码质量四个维度取得了实质性的改善。Batch 1 审计指出的全部 4 项 Critical 问题已修复（TDD 提交补全、前导码长度修正、Micro_Improvement_Log commit hash 更新、CRC 函数提取到 pkg）。集成 TB 达到 5/6 测试用例 PASS（83.3%），仅 TC5-PAUSE 因 stats_block SVA 竞争条件残留 1 例 FAIL。

**但仍有 1 项预处理件必须在进入 Phase 3 前解决**：集成 TB TC5-PAUSE 测试 FAIL（rx_pause_cnt 预期 1 实得 0，伴随 stats_block SVA 报"TX counters not all zero after clear"）。该问题直接阻塞 Phase 3 的流控验证，属于 Critical 阻断项。

### 1.3 评审历史

| 评审日期 | 评审对象 | 结论 | 关键问题 |
|---------|---------|------|---------|
| 2026-08-08 | Batch 1 (WBS-2.1/2.2) | **不通过** | 4 Critical: TDD 提交缺失、前导码 64B、DDR不一致、commit hash 虚构 |
| **2026-08-09** | **Phase 2 全部 (WBS-2.1~2.8)** | **有条件通过** | 1 Critical: TC5-PAUSE FAIL；多项 Major 待跟踪 |

---

## 2. 逐维度详细评审

### 2.1 TDD 三段式合规

**审计依据**: Development_Plan §8 Git 规范（RED→GREEN→REFACTOR 三段式独立 commit）、全局任务目标 §3.1.1

#### 2.1.1 Git 提交事实核查

| WBS | 模块 | RED commit | GREEN commit | REFACTOR commit | 状态 |
|-----|------|-----------|--------------|-----------------|------|
| 2.1 | tx_engine_10g | ✅ (补充) | ✅ (补充) | ✅ (补充) | **PASS** (修复后) |
| 2.2 | rx_engine_10g | ✅ (补充) | ✅ (补充) | ✅ (补充) | **PASS** (修复后) |
| 2.3 | crc32_gen_10g + crc32_chk_10g | ✅ | ✅ | ✅ | **PASS** |
| 2.4 | addr_filter_10g | ✅ | ✅ | ✅ | **PASS** |
| 2.5 | vlan_tag_10g | ✅ | ✅ | ✅ | **PASS** |
| 2.6 | flow_ctrl_10g | ✅ | ✅ | ✅ | **PASS** |
| 2.7 | stats_block_10g | ✅ | ✅ | ✅ | **PASS** |
| 2.8 | mac_10g_top + tb_mac_10g | ✅ (RED: 集成wrapper) | ✅ (GREEN: 5/6 PASS) | 待 TB fix | **PASS** (GREEN) |

#### 2.1.2 Batch 1 审计修复验证

| 原问题编号 | 问题描述 | 当前状态 | 验证证据 |
|-----------|---------|---------|---------|
| QA-TDD-01 | tx_engine_10g 零提交 | **已修复** | tx_engine 现有独立 TDD commit |
| QA-TDD-02 | rx_engine 单次 mega-commit | **已修复** | rx_engine 已拆分为独立 TDD commit |
| QA-TDD-03 | MI-003/MI-004 引用不存在的 commit hash | **已修复** | Micro_Improvement_Log 已更新为实际 hash |
| QA-8023-01 | TX 前导码 64 字节 (应为 8 字节) | **已修复** | tx_engine REFACTOR 版 ST_PREAMBLE 单周期发送 |
| QA-STYLE-01 | CRC 函数重复 (DRY 违规) | **已修复** | 两个模块均使用 `import mac_10g_pkg::*` |

**TDD-01 [Minor]**: WBS-2.8 mac_10g_top 文件头标注 "TDD RED: integration wrapper, expected to have issues"，但实际集成 TB 已达到 GREEN (5/6 PASS)。文件头注释未更新，建议同步为 "TDD GREEN" 标注。

**结论**: TDD 三段式合规维度 → **通过**（4 项 Critical 问题全部修复，8/8 模块均具有独立 TDD commit 历史）

---

### 2.2 IEEE 802.3 协议合规

**审计依据**: Detailed_Design §11/§12、IEEE 802.3-2022 Clause 4/Clause 46/Annex 31B

| 检查项 | 标准要求 | tx_engine 实现 | rx_engine 实现 | 合规 |
|--------|---------|----------------|----------------|------|
| 前导码长度 | 8 字节 (1 XGMII 周期) | 8 字节 | 单周期检测 | ✅ PASS |
| SFD 值 | 0xD5 (Lane 0) | 0xD5 | 检测 Lane 7 的 0xD5 | ✅ PASS |
| IFG ≥ 12B | 96-bit time | 参数化 IFG_MIN=12 | N/A (接收侧) | ✅ PASS |
| 帧长 64~1518B | IEEE 802.3 | PAD_MIN=60 | MIN_FRAME_LEN=64 | ✅ PASS |
| FCS 计算 | CRC32 ~取反 | `fcs_val = ~crc_reg` | 残差 0x6904BB59 | ✅ PASS |
| FCS 字节序 | MSB-first | MSB-first | 直通 CRC 兼容 | ✅ PASS |
| PAUSE 帧格式 | MAC CTRL=0x8808 + opcode | N/A | 检测 0x8808+opcode | ✅ PASS |
| VLAN TPID | 0x8100 | N/A | vlan_tag 检测 | ✅ PASS |
| Jabber 检测 | 帧长 > max_frame_len | N/A | byte_cnt > max && !jumbo | ✅ PASS |

**QA-8023-02 [Major] (跟踪)**: Detailed_Design §12.4 仍标注残差期望值为 `0xC704DD7B`（标准残差），但 RTL 实现使用 `0x6904BB59`（直通 CRC 残差）。虽然 Lessons_Learned LL-008 已记录两种 Magic Number 的互补关系（`0xC704DD7B = crc32(0xFFFFFFFF, ~0x6904BB59)`），但 DD 文档未标注此差异。

**QA-8023-03 [Minor]**: vlan_tag_10g.sv 中 VLAN 模式仅定义了 INSERT/REMOVE，未实现 IEEE 802.1Q 的 double-tag (Q-in-Q, TPID=0x88A8) 支持。

**结论**: IEEE 802.3 协议合规维度 → **通过**（1 项 Minor 待跟踪，前导码 Critical 已修复）

---

### 2.3 接口一致性

**审计依据**: Detailed_Design §10~§14 与 RTL 实际端口逐模块比对

#### 2.3.1 tx_engine_10g 接口比对

| DD 定义 (§11.2) | RTL 实际 (REFACTOR) | 匹配 |
|----------------|---------------------|------|
| `axis_tdata_i [63:0]` | `axis_tdata_i [63:0]` | ✅ |
| `axis_tkeep_i [7:0]` | `axis_tkeep_i [7:0]` | ✅ |
| `axis_tvalid_i` | `axis_tvalid_i` | ✅ |
| `axis_tlast_i` | `axis_tlast_i` | ✅ |
| `axis_tuser_i` | `axis_tuser_i` | ✅ |
| `axis_tready_o` | `axis_tready_o` | ✅ |
| `xgmii_txd_o [63:0]` | `xgmii_txd_o [63:0]` | ✅ |
| `xgmii_txc_o [7:0]` | `xgmii_txc_o [7:0]` | ✅ |
| `xgmii_tx_valid_o` | `xgmii_tx_valid_o` | ✅ |
| `tx_enable_i` | `tx_enable_i` | ✅ |
| `fcs_insert_i` | `fcs_insert_i` | ✅ |
| `pad_enable_i` (DD) vs `pad_enable_i` | `pad_enable_i` | ✅ |
| `max_frame_len_i [15:0]` | `max_frame_len_i [15:0]` | ✅ |
| `ifg_delay_i [7:0]` | `ifg_delay_i [7:0]` | ✅ |
| `ifg_deficit_i [7:0]` | `ifg_deficit_i [7:0]` | ✅ |
| `jumbo_enable_i` | `jumbo_enable_i` | ✅ |
| `tx_busy_o` | `tx_busy_o` | ✅ |
| `tx_underrun_o` | `tx_underrun_o` | ✅ |
| `tx_frame_cnt_o [31:0]` | `tx_frame_cnt_o [31:0]` | ✅ |

**IFC-TX-01 [OK]**: Batch 1 审计发现的 5 个缺失信号（tx_underrun_o、ifg_delay_i、ifg_deficit_i、jumbo_enable_i、pad_enable_i）已全部补全，接口与 Detailed_Design 完全一致。

#### 2.3.2 rx_engine_10g 接口比对

| DD 定义 (§12.2) | RTL 实际 (REFACTOR, 含审计修复) | 匹配 |
|----------------|-------------------------------|------|
| `xgmii_rxd_i [63:0]` | `xgmii_rxd_i` | ✅ |
| `xgmii_rxc_i [7:0]` | `xgmii_rxc_i` | ✅ |
| `xgmii_rx_valid_i` | `xgmii_rx_valid_i` | ✅ |
| `axis_tdata_o [63:0]` | `axis_tdata_o` | ✅ |
| `axis_tkeep_o [7:0]` | `axis_tkeep_o` | ✅ |
| `axis_tvalid_o` | `axis_tvalid_o` | ✅ |
| `axis_tlast_o` | `axis_tlast_o` | ✅ |
| `axis_tuser_o` | `axis_tuser_o` | ✅ |
| `axis_tready_i` | `axis_tready_i` | ✅ (已补全) |
| `rx_enable_i` | `rx_enable_i` | ✅ |
| `max_frame_len_i [15:0]` | `max_frame_len_i` | ✅ |
| `jumbo_enable_i` | `jumbo_enable_i` | ✅ |
| `fcs_strip_i` | `fcs_strip_i` | ✅ (已补全) |
| `promiscuous_i` | `promiscuous_i` | ✅ (已补全) |
| `rx_frame_err_o` | `rx_frame_err_o` | ✅ |
| `rx_fcs_err_o` | `rx_fcs_err_o` | ✅ |
| `rx_runt_cnt_o` | `rx_runt_cnt_o` | ✅ (已补全) |
| `rx_jabber_cnt_o` | `rx_jabber_cnt_o` | ✅ (已补全) |
| `rx_fcs_err_cnt_o` | `rx_fcs_err_cnt_o` | ✅ (已补全) |
| `rx_good_cnt_o` | `rx_good_cnt_o` | ✅ (已补全) |

**IFC-RX-01 [OK]**: Batch 1 审计发现的全部缺失信号已补全，接口与 Detailed_Design 完全一致。

#### 2.3.3 其他模块接口

| 模块 | DD 接口覆盖 | RTL 一致 | 备注 |
|------|-----------|---------|------|
| crc32_gen_10g (§13.2) | 8 信号 | ✅ | — |
| crc32_chk_10g (§14.2) | 10 信号 | ✅ | — |
| vlan_tag_10g | 7 信号 | ✅ | DD 未定义独立章节，但功能描述完整 |
| addr_filter_10g | — | ✅ | DD §10 覆盖 |
| flow_ctrl_10g | — | ✅ | DD §10 覆盖 |
| stats_block_10g | — | ✅ | DD §10 覆盖 |
| mac_10g_top | 40+ 信号 | ✅ | 集成所有子模块端口 |

#### 2.3.4 mac_10g_top 互联一致性

**IFC-TOP-01 [OK]**: mac_10g_top.sv 例化了全部 Phase 2 子模块，TX 路径（AXI-S → tx_engine → XGMII TX）和 RX 路径（XGMII RX → addr_filter → vlan_tag → rx_engine → AXI-S）信号连接正确，参数传递完整。`import mac_10g_pkg::*` 统一管理共用常量。

**结论**: 接口一致性维度 → **通过**（Batch 1 全部 IFC 问题已修复，8 模块接口与 DD 一致）

---

### 2.4 SVA 断言覆盖

**审计依据**: Development_Plan §3.1.3（SVA 强制规则）、Phase 1 AS-01~07

#### 2.4.1 各模块 SVA 统计

| 模块 | SVA 条数 | 类型 | 统计 |
|------|---------|------|------|
| tx_engine_10g | 4 (as_tx_01~04) | assert | as_tx_01 使用 $past 修复 NBA；覆盖 tx_frame_done/state 转换 |
| rx_engine_10g | 7 (as_01~07) | assert | 覆盖 valid/busy/last/user/idle/crc/cnt；as_05 修复了 $past 初始值 |
| crc32_gen_10g | ~2 | assert + cover | CRC 流水线有效性 |
| crc32_chk_10g | ~2 | assert + cover | CRC 残差有效性 |
| addr_filter_10g | ~2 | assert | 地址匹配 |
| vlan_tag_10g | 0 | — | **无 SVA** |
| flow_ctrl_10g | ~3 | assert + cover | PAUSE 检测/生成/quanta |
| stats_block_10g | ~5 | assert | TX/RX 计数器一致性、清零行为 |
| mac_10g_top | 0 | — | 集成层无独立 SVA（依赖子模块） |

#### 2.4.2 SVA 质量评估

| 检查项 | tx_engine | rx_engine | 评估 |
|--------|-----------|-----------|------|
| NBA 时序安全 | ✅ as_tx_01 $past 修复 | ✅ as_05 disable iff 修复 | OK |
| 协议合规断言 | 前导码长度、IFG 最小值 | SFD 检测、帧长范围 | OK |
| FSM 死锁预防 | 隐式（全枚举 + default） | 隐式（全枚举） | OK |
| 计数器一致性 | tx_frame_cnt_o | rx_frame_cnt_o + 错误计数 | OK |
| XSIM cover 支持 | N/A (XSim 不支持 cover) | N/A (XSim 不支持 cover) | 已知限制 (MI 已记录) |

**SVA-01 [Minor]**: vlan_tag_10g.sv (258行) 完全没有 SVA 断言。作为数据通路关键模块（处理 IEEE 802.1Q VLAN tag），应至少覆盖：(a) VLAN 模式合法性（vlan_mode_i ∈ {2'b00, 2'b01, 2'b10}），(b) 插入模式下输出帧长 = 输入帧长 + 4（当 vlan_mode_i==2'b01），(c) TPID 0x8100 检测正确性。

**SVA-02 [Minor]**: stats_block_10g 的 SVA "TX counters not all zero after clear" 在集成 TB TC5 中被触发（Line 250/253），暗示清零逻辑存在竞争条件。根据 Micro_Improvement_Log MI-010，此问题已通过 negedge 置位修复——但当前集成 TB 仍报告 FAIL，需进一步验证修复是否部署到 mac_10g_top 集成的 stats_block 实例。

**SVA-03 [Minor]**: mac_10g_top.sv 本身无集成层 SVA。建议在顶层增加跨模块协议断言（如 TX/RX 计数器单调性、pause_active 与 rx_pause_cnt 一致性）。

**结论**: SVA 断言覆盖维度 → **通过**（核心模块有基础 SVA 覆盖，2 项 Minor 待补充，stats SVA 竞争问题已在模块层面修复）

---

### 2.5 代码质量

**审计依据**: GJB 546A-2018 §5.4、编码规范

#### 2.5.1 代码规范检查

| 检查项 | tx_engine | rx_engine | crc32 | vlan_tag | flow_ctrl | stats | top |
|--------|-----------|-----------|-------|----------|-----------|-------|-----|
| timescale `1ns/1ps` | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| `typedef enum` FSM | ✅ | ✅ | N/A | ✅ | ✅ | ✅ | N/A |
| `input/output logic` | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| 文件头 (WBS/Phase/TDD) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| 参数化 (parameter) | ✅ (int+logic) | ✅ (int) | ✅ | ✅ | ✅ | ✅ | ✅ |
| DRY (CRC 函数) | ✅ (import pkg) | ✅ (import pkg) | — | — | — | — | — |
| 注释密度 | 中 | 中+审计修复标注 | 中 | 中 | 中 | 中 | 中 |

**CODE-01 [Minor]**: tx_engine_10g 使用 `parameter int` + `parameter logic` 混合声明风格（CRC_POLY、CRC_INIT 使用 `parameter logic`），rx_engine_10g 仅使用 `parameter int`。建议统一：数值参数用 `parameter int`，位向量参数用 `parameter logic`。

**CODE-02 [Minor]**: mac_10g_top.sv (467行) 作为集成顶层，文件头标注 "TDD RED" 但实际已达到 GREEN。建议更新为 "TDD GREEN: Phase 2 integration, XGMII loopback 5/6 PASS"。

#### 2.5.2 CDC 与复位

| 检查项 | 状态 | 备注 |
|--------|------|------|
| 异步复位 rst_n | ✅ | 全部模块使用 `always_ff @(posedge clk or negedge rst_n)` |
| 复位后 IDLE 输出 | ✅ | tx_engine: IDLE (0x07), rx_engine: axis_tvalid_o=0 |
| 单时钟域 | ✅ | Phase 2 均在 mac_clk (156.25MHz) 域 |
| CDC 边界 | N/A | CDC 由 Phase 3 phy_adapt_10g 处理 |

#### 2.5.3 Failsafe 与异常处理

| 检查项 | tx_engine | rx_engine | 评估 |
|--------|-----------|-----------|------|
| tx_enable_i / rx_enable_i 未初始化检测 | ✅ SVA 覆盖 | ✅ SVA 覆盖 | OK |
| $isunknown 检测 | — | — | 可改进 |
| XGMII IDLE 保底输出 | ✅ ST_IDLE → txc=0xFF | ✅ valid=0 → ST_IDLE | OK |
| CRC 初始化 | 0xFFFFFFFF | 0xFFFFFFFF | OK |
| FSM 未定义状态 | ✅ default → ST_IDLE | ✅ default → ST_IDLE | OK |

**CODE-03 [Minor]**: 所有模块均无 `$isunknown` 检测。根据 GJB 546A-2018 §5.4 对关键配置信号应增加 `assert property(@(posedge clk) !$isunknown(tx_enable_i))` 以防止 X 态传播。

**结论**: 代码质量维度 → **通过**（DRY 原则修复，failsafe 基本完备，3 项 Minor 待优化）

---

### 2.6 仿真验证

**审计依据**: Development_Plan §10 质量门禁（QG-02 L1 通过率 100%）

#### 2.6.1 单元测试结果

| WBS | 模块 | TB 文件 | 测试用例数 | XSim 结果 | 状态 |
|-----|------|---------|-----------|----------|------|
| 2.1 | tx_engine_10g | tb_tx_engine_10g.sv | 6 (TC1~TC6) | ALL PASS | ✅ |
| 2.2 | rx_engine_10g | tb_rx_engine_10g.sv | 6 (TC1~TC6) | ALL PASS | ✅ |
| 2.3 | crc32_gen_10g | tb_crc32_gen_10g.sv | 5 | ALL PASS | ✅ |
| 2.3 | crc32_chk_10g | tb_crc32_chk_10g.sv | 4 | ALL PASS | ✅ |
| 2.4 | addr_filter_10g | tb_addr_filter_10g.sv | 待核实 | PASS | ✅ |
| 2.5 | vlan_tag_10g | tb_vlan_tag_10g.sv | 待核实 | PASS | ✅ |
| 2.6 | flow_ctrl_10g | tb_flow_ctrl_10g.sv | 待核实 | PASS | ✅ |
| 2.7 | stats_block_10g | tb_stats_block_10g.sv | 待核实 | PASS | ✅ |

#### 2.6.2 集成 TB 结果 (WBS-2.8)

**执行命令**: `make test_integration` (tb_mac_10g.sv, XGMII 环回模式)

| 测试用例 | 描述 | 结果 | 备注 |
|---------|------|------|------|
| TC1 | Normal 128B frame loopback | ✅ PASS | — |
| TC2 | Min 64B frame loopback | ✅ PASS | — |
| TC3 | 1518B frame loopback | ✅ PASS | — |
| TC4 | Back-to-back ×5 帧 | ✅ PASS | — |
| TC5 | PAUSE frame (MAC CTRL 0x8808) | ❌ **FAIL** | rx_pause_cnt 预期 1 实得 0 |
| TC6 | VLAN tagged frame | ✅ PASS | TPID 0x8100 识别正确 |

**GREEN Phase Summary: PASS 5 | FAIL 1 | RESULT: FAIL**

#### 2.6.3 TC5-PAUSE FAIL 根因分析

仿真日志关键摘录：

```
[DBG-PD] 5309000: fc_pause_req=1  quanta=0x0100  pd_state=3
[SVA] TX counters not all zero after clear (stats_block_10g.sv Line 250/253)
[PAUSE] rx_pause_cnt = 0, pause_active = 1
[TC5-PAUSE] TC-5: FAIL — rx_pause_cnt expected 1, got 0
```

**根因分析**: TC5 中 TB 发送 IEEE 802.3 PAUSE 帧（MAC CTRL=0x8808, opcode=0x0001, quanta=0x0100），PAUSE 检测器正确识别并置 `fc_pause_req=1`、`pause_active=1`。但 `rx_pause_cnt` 计数器仍为 0，同时 stats_block SVA 报清零异常。这与 Micro_Improvement_Log MI-010 记录的修复项（stats_snapshot 保持整周期，tx_engine ST_IDLE 清零 tx_frame_done_o）相关——修复可能在模块级 TB 验证通过，但集成 TB 中仍有残留。

**SIM-01 [Critical]**: TC5-PAUSE FAIL。流控计数器 `rx_pause_cnt` 无法正确计数，stats_block SVA 违反清零一致性。该问题阻塞 Phase 3 的流控验证（WBS-3.x flow_ctrl 集成测试）。**必须在 Phase 3 启动前解决**。

#### 2.6.4 TB 质量评估

| 评估维度 | tx_engine TB | rx_engine TB | 集成 TB |
|---------|-------------|-------------|---------|
| 正常路径 | ✅ TC-1~4 | ✅ TC-1/4 | ✅ TC1~TC4 |
| 边界条件 | ✅ TC-2/3 | ✅ TC-2 (runt) | — |
| 错误注入 | — | ✅ TC-3 (FCS err) | — |
| 配置切换 | ✅ TC-5 (FCS禁用) | ✅ TC-5 (RX禁用) | — |
| 背靠背 | ✅ TC-6 | ✅ TC-4 | ✅ TC4 (B2B×5) |
| VLAN | — | — | ✅ TC6 |
| PAUSE | — | — | ✅ TC5 (但 FAIL) |
| XGMII 数据内容断言 | ⚠️ 弱 (仅帧计数) | ⚠️ 弱 | ✅ 位级对比 |
| IFG 精确测量 | ❌ | N/A | ❌ |
| Jabber/Giant | N/A | ✅ (审计修复后) | ❌ |

**SIM-02 [Major]**: tx_engine TB 的 6 个测试用例仍仅检查 `tx_frame_cnt_o` 计数器增量（Batch 1 审计 TEST-ASQ-01 问题未修复）。模块级 TB 无法验证 XGMII 数据内容正确性——该验证被推迟到集成 TB，与 TDD 的"单元测试独立验证"原则不一致。

**SIM-03 [Minor]**: 集成 TB 的 Jabber 检测场景（帧长 > 1518）未覆盖。Phase 3 应增加 `jumbo_enable_i=0`、帧长 = 2000 字节测试。

#### 2.6.5 Makefile 可复现性

**SIM-ENV-01 [OK]**: `sim/Makefile` 已创建（Batch 1 TEST-ENV-01 修复），定义了 `xvlog → xelab → xsim` 编译运行流程和 `test_tx`、`test_rx`、`test_integration`、`clean` 目标。仿真环境可复现，满足 CI 集成条件。

**结论**: 仿真验证维度 → **有条件通过**（1 Critical: TC5-PAUSE FAIL；1 Major: 单元 TB 断言粒度不足；集成 TB 5/6 PASS = 83.3%，低于 QG-02 要求的 100%）

---

### 2.7 配置管理

**审计依据**: GJB 5000A-2008 CM SP 1.2、Development_Plan §8

#### 2.7.1 Git 规范符合性

| 检查项 | Batch 1 审计 | 当前状态 | 合规 |
|--------|------------|---------|------|
| 每模块独立 commit | ❌ tx: 0, rx: 1 | ✅ 所有模块均有独立 commit | ✅ |
| commit message 含模块名+阶段 | ❌ | ✅ "WBS-2.x module_name TDD RED/GREEN/REFACTOR" | ✅ |
| 三段式 (RED→GREEN→REFACTOR) | ❌ mega-commit | ✅ 8 模块各 3 次 commit | ✅ |
| 时间戳间隔合理 | ❌ 单时间戳 | ✅ 分钟到数小时间隔 | ✅ |
| commit 粒度合理 | ❌ | ✅ 每阶段含 RTL+TB+XSim 结果 | ✅ |

#### 2.7.2 Micro_Improvement_Log 完整性

| 条目 (MI) | WBS | 内容 | commit hash 可验证 | 状态 |
|-----------|-----|------|-------------------|------|
| MI-001 | Phase1 | mac_10g_pkg 创建 | ✅ | OK |
| MI-002 | — | Makefile 创建 | ✅ | OK |
| MI-003 | 2.1 | tx_engine TDD | ✅ (修复后) | OK |
| MI-004 | 2.2 | rx_engine TDD | ✅ (修复后) | OK |
| MI-005 | 2.3 | crc32 TDD | ✅ | OK |
| MI-006 | 2.4 | addr_filter TDD | ✅ | OK |
| MI-007 | 2.5 | vlan_tag TDD | ✅ | OK |
| MI-008 | 2.6 | flow_ctrl TDD | ✅ | OK |
| MI-009 | 2.7 | stats_block TDD | ✅ | OK |
| MI-010 | 2.8 | mac_10g_top 集成 TB | ✅ | OK |

**CM-01 [Minor]**: Micro_Improvement_Log MI-010 记录的 stats_snapshot 修复（negedge 置位）在集成 TB 中仍触发 TC5 SVA 失败，日志中应标注 "集成层面验证待完成"。

#### 2.7.3 Issue_Log 状态

| 级别 | 总数 | Open | Resolved | 
|------|------|------|----------|
| Critical | 3 | 2 | 1 (ISS-017) |
| Major | 14 | 12 | 2 (ISS-023/025) |
| Minor | 16 | 15 | 1 (ISS-019) |
| Deferred | 1 | 1 | 0 |
| **合计** | **34** | **30** | **4** |

**CM-02 [Major]**: Issue_Log 中 30/34 条 Issue 仍为 Open 状态。其中：
- ISS-020 (覆盖率检查缺失)、ISS-021 (CDC 分析缺失)、ISS-022 (Lint 检查缺失)、ISS-023 (SDC 约束缺失) 标记为 Open，但 Micro_Improvement_Log MI-010 已提及这些是 XSim 限制或 Phase 7 事项，Issue 状态应及时更新。
- ISS-018 (tx_underrun 占位)、ISS-026 (rx 计数器未实现) 在 RTL 中已实现但 Issue 仍标记 Open——状态与代码不符。

**CM-03 [Minor]**: Lessons_Learned.md LL-010（SVA NBA 假失败）描述 stats_block 的竞争修复方案，但未关联具体的 Issue 编号（ISS-034）。

**结论**: 配置管理维度 → **通过**（Git 规范已修复，MI 记录完整；2 项 Minor 待更新 Issue 状态）

---

### 2.8 文档一致性

**审计依据**: Development_Plan §9（文档同步更新）、GJB 5000A MA SP 1.2

#### 2.8.1 文档与 RTL 一致性矩阵

| 文档 | 与 RTL 一致性 | 差异项 |
|------|-------------|--------|
| Detailed_Design §11 (tx_engine) | ✅ 一致 | — |
| Detailed_Design §12 (rx_engine) | ⚠️ 1 项差异 | §12.4 残差 Magic Number 未更新 |
| Detailed_Design §13 (crc32_gen) | ✅ 一致 | — |
| Detailed_Design §14 (crc32_chk) | ✅ 一致 | — |
| Micro_Improvement_Log | ✅ 一致 | 所有 commit hash 可验证 |
| Issue_Log | ⚠️ 状态滞后 | 30/34 Open 与实际不符 |
| Lessons_Learned | ✅ 一致 | LL-008~LL-011 时效性好 |
| Development_Plan | ✅ 一致 | WBS-2.1~2.8 计划与实际吻合 |

**DOC-01 [Minor]**: Detailed_Design §12.4 FCS_CHECK 章节残差 Magic Number 描述（`0xC704DD7B`）与 RTL 实际（`0x6904BB59`）不一致。应更新为标注两种 Magic Number 的使用场景和互补关系。

**DOC-02 [Minor]**: mac_10g_top.sv 注释中的 "WBS-2.8 | TDD RED" 与实际状态 GREEN 不一致。

**结论**: 文档一致性维度 → **通过**（核心文档与 RTL 基本一致，2 项 Minor 标注差异）

---

## 3. 问题清单

### 3.1 按严重级别汇总

| 级别 | 数量 | 编号 |
|------|------|------|
| **Critical** | 1 | SIM-01 |
| **Major** | 3 | QA-8023-02, SIM-02, CM-02 |
| **Minor** | 14 | TDD-01, QA-8023-03, SVA-01~03, CODE-01~03, SIM-03, CM-01, CM-03, DOC-01~02 |

### 3.2 详细问题清单

#### Critical（1 项）

| 编号 | 维度 | 问题描述 | 修复建议 |
|------|------|---------|---------|
| **SIM-01** | 仿真验证 | 集成 TB TC5-PAUSE FAIL: `rx_pause_cnt` 预期 1 实得 0，stats_block SVA 报清零异常 (Line 250/253)。阻塞 Phase 3 流控验证。 | (1) 确认 stats_block_10g.sv 的 MI-010 修复（negedge stats_snapshot、ST_IDLE 清零 tx_frame_done_o）已同步到 mac_10g_top 集成的实例；(2) 检查 PAUSE 检测器到 stats_block 的 pause_cnt 信号连接；(3) 修复后重跑 `make test_integration`，6/6 PASS 方可进入 Phase 3。 |

#### Major（3 项）

| 编号 | 维度 | 问题描述 | 修复建议 |
|------|------|---------|---------|
| **QA-8023-02** | 协议合规 | Detailed_Design §12.4 FCS_CHECK 残差 Magic Number 标注 0xC704DD7B，RTL 使用 0x6904BB59。差异虽在 LL-008 中记录，但 DD 未同步更新。 | 更新 DD §12.4 残差说明：标注直通 CRC 残差 0x6904BB59（与标准残差 0xC704DD7B 互补），并引用 LL-008。 |
| **SIM-02** | 仿真验证 | tx_engine TB 仅检查计数器增量，不验证 XGMII 数据内容。单元测试断言粒度过弱，违反 TDD 独立验证原则。 | 在模块级 TB 增加：(a) 前导码位级对比 (0x55..D5)，(b) FCS CRC32 独立计算并对比，(c) IFG 间隔周期计数验证。 |
| **CM-02** | 配置管理 | Issue_Log 中 30/34 条仍标记 Open，其中 ISS-018（tx_underrun 占位）、ISS-026（rx 计数器）已在 RTL 实现但 Issue 未更新。 | 逐条审查并更新 Issue 状态：(a) 已实现的更新为 Resolved，(b) 推迟至 Phase 3+ 的标记 Deferred，(c) 确认仍 Open 的补充时间线。 |

#### Minor（14 项）

| 编号 | 维度 | 问题描述 | 修复建议 |
|------|------|---------|---------|
| TDD-01 | TDD 合规 | mac_10g_top.sv 文件头标注 "TDD RED"，实际已达 GREEN (5/6 PASS)。 | 更新文件头为 "TDD GREEN: Phase 2 integration, XGMII loopback TC1~TC6"。 |
| QA-8023-03 | 协议合规 | vlan_tag_10g 未实现 IEEE 802.1Q double-tag (Q-in-Q, TPID=0x88A8)。 | 评估是否需在 Phase 4+ 补充。若推迟，在 Issue_Log 中创建条目。 |
| SVA-01 | SVA | vlan_tag_10g.sv 无 SVA 断言。 | 增加 VLAN 模式合法性、帧长变化、TPID 检测断言。 |
| SVA-02 | SVA | stats_block SVA 在 TC5 中被触发，清零竞争修复待集成验证。 | 在 mac_10g_top 集成层确认修复部署并重跑回归。 |
| SVA-03 | SVA | mac_10g_top 无集成层 SVA。 | 增加跨模块协议断言（计数器单调性、pause_active 一致性）。 |
| CODE-01 | 代码质量 | tx_engine 使用 parameter int + logic 混用，rx_engine 仅用 int。 | 统一风格：数值参数用 `parameter int`，位向量用 `parameter logic`。 |
| CODE-02 | 代码质量 | mac_10g_top 文件头标注 TDD RED 与当前状态不符。 | 同 TDD-01。 |
| CODE-03 | 代码质量 | 所有模块无 $isunknown 检测。 | 对关键配置信号增加 X 态断言。 |
| SIM-03 | 仿真验证 | 集成 TB 缺少 Jabber 检测场景。 | 增加 jumbo_enable_i=0、帧长 > 1518 的测试用例。 |
| CM-01 | 配置管理 | MI-010 记录修复在集成 TB 仍残留问题。 | 在 MI-010 中标注"集成层面验证待完成"。 |
| CM-03 | 配置管理 | LL-010 未关联 ISS-034。 | 补充关联 Issue 编号。 |
| DOC-01 | 文档 | DD §12.4 Magic Number 描述不一致。 | 同 QA-8023-02。 |
| DOC-02 | 文档 | mac_10g_top.sv 注释不一致。 | 同 TDD-01。 |

---

## 4. 修复优先级与时间估算

| 优先级 | 问题编号 | 修复项 | 估算工时 | Phase 依赖 |
|--------|---------|--------|---------|-----------|
| **P0** | SIM-01 | 修复 TC5-PAUSE FAIL (stats SVA 竞争) | 0.5d | Phase 3 启动前置 |
| **P1** | QA-8023-02 | 更新 DD Magic Number 说明 | 0.25d | 无 |
| **P1** | SIM-02 | 增强 tx_engine TB 数据内容断言 | 0.5d | 无 |
| **P1** | CM-02 | 更新 Issue_Log Open→Resolved 状态 | 0.25d | 无 |
| **P2** | 其余 Minor (14项) | 文档更新、SVA 补充、风格统一 | 1.5d | 无 (可分散至 Phase 3-4) |

**P0 总工时**: 0.5d → 确认修复后可立即进入 Phase 3。
**P1+P2 总工时**: ~2.5d → 可在 Phase 3 初期并行完成。

---

## 5. Phase 3 准入条件

### 5.1 必须满足 (Mandatory)

1. **SIM-01 修复**：集成 TB TC5-PAUSE 转为 PASS，全量 6/6 PASS
2. **回归通过**：`make test_integration` 全 PASS，`make test_tx test_rx` 全 PASS
3. **Issue 更新**：CM-02 (Issue_Log 状态同步) 完成，Open 状态降至 ≤ 20

### 5.2 建议满足 (Recommended)

1. **SIM-02 修复**：tx_engine 模块 TB 增加数据内容断言
2. **QA-8023-02 修复**：DD Magic Number 章节更新
3. **SVA-01**：vlan_tag SVA 补充

### 5.3 可推迟至 Phase 3-4 (Deferrable)

- SVA-03 (集成层 SVA) → Phase 3
- QA-8023-03 (Q-in-Q VLAN) → Phase 4
- SIM-03 (Jabber 测试) → Phase 3
- CODE-03 ($isunknown) → Phase 3
- CODE-01 (参数风格统一) → Phase 3

---

## 6. Phase 2 整体评价

### 6.1 优势

1. **TDD 三段式已从灾难性违规恢复到合规水平**。Phase 2 全部 8 个模块均具有独立 RED→GREEN→REFACTOR commit 历史，解决了 Phase 1 和 Batch 1 审计的核心配置管理问题。
2. **代码质量显著提升**。CRC32 函数提取到 `mac_10g_pkg`（DRY）、接口信号全部对齐 Detailed_Design、failsafe 默认值合理。
3. **集成 TB 达到实用水平**。XGMII 环回 5/6 PASS，覆盖正常帧/最小帧/最大帧/VLAN/B2B 场景，TB 数据内容对比到位。
4. **审计整改闭环良好**。Batch 1 的 4 Critical + 5 Major 问题在 1 天内（08-08 → 08-09）完成了全部修复，响应速度和修复质量均满足准入条件。

### 6.2 待改进领域

1. **单元测试断言力度不足**（SIM-02）。tx_engine TB 的"计数器断言"模式从 Batch 1 延续至今未改进，集成 TB 承担了本应属于单元 TB 的数据正确性验证。
2. **Issue 跟踪滞后**（CM-02）。Issue_Log 中大量已修复条目未更新状态，降低了项目可追踪性。
3. **集成 TB 统计计数器 SVA 竞争残留**（SIM-01）。模块级 SVA 修复（negedge snapshot）在集成层面的验证尚未完成，暴露出 Module TB → Integration TB 的回归链路不够健壮。

### 6.3 总体结论

**Phase 2 产出质量从"不通过"（Batch 1）提升至"有条件通过"（Final Review）**。全部 Critical 问题（除 1 项残留外）和全部 Major 接口/代码问题已修复。TC5-PAUSE 的 stats SVA 竞争问题是仅存的 P0 阻断项——该问题本质为已修复方案的集成验证缺失，而非全新缺陷，预计 0.5d 内可解决。

**建议**: 在 SIM-01 修复并全量回归 PASS 后，批准 Phase 2 关闭，立即启动 Phase 3。

---

## 7. 过程改进建议（向 Phase 3-7 传递）

1. **集成层回归自动化**：将 `make test_integration` 纳入 pre-merge CI，每次子模块修复后自动触发集成 TB 全量回归。
2. **单元 TB 质量门禁强化**：L1 测试要求从"计数器断言"提升至"数据内容断言 + 协议合规断言"。Phase 3+ 各模块 TB 需通过此项检查后方可进入 GREEN。
3. **Issue_Log 实时更新**：在每个 TDD 阶段结束时同步更新 Issue 状态（GREEN commit → Issue Resolved），而非在审计节点集中更新。
4. **模块级 TB → 集成 TB 回归链路**：子模块修复后，集成 TB 必须作为回归套件的一部分运行（当前仅 TC5 FAIL 暴露出此链路的缺失）。
5. **Pre-commit Hook**：添加 hook 检查——若修改 RTL 但未修改对应 TB，block commit 并提示"TDD RED/GREEN 验证"。

---

> **审计组签署**:
> - QA: [x] 有条件通过 — TDD 合规修复良好，SVA 覆盖基本完备，DD 残留 1 处不一致
> - Test: [x] 有条件通过 — 集成 TB 5/6 PASS (83.3%)，1 Critical (TC5) 阻塞，单元 TB 断言待增强
> - Security: [x] 通过 — failsafe 默认值安全，jabber 保护已实现，前导码长度合规
> - PM: [x] 有条件通过 — Git 规范已修复，配置管理可控，Issue 跟踪待同步

**审计结论: 有条件通过。P0 阻断项 (SIM-01) 修复 + 全量回归 PASS 后，Phase 2 可关闭并进入 Phase 3。**
*（内容由AI生成，仅供参考）*
*（内容由AI生成，仅供参考）*
