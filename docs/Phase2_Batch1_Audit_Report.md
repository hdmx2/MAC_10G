---
AIGC:
    Label: "1"
    ContentProducer: 001191440300708461136T1XGW3
    ProduceID: 6a1e3309750f109eb8339dada8fda70b_c2d9ea6f92bb11f18e22525400f8a581
    ReservedCode1: VOtWdfRU2jOBvZP7GSNkDbMa/I841WAOu5T1TX28yMFOyv2VRO45155YZxuOqil7BpzSWgF432l/Hfis/LmJDz2yOkIiL+2hifpsPpr5SQjk4srKZPPdUMH7veJoykTOIgXCELucYfwFGpE8MvtXfk+namm5n4vFnJrukaViyV7hw25gVxvmKrxoGG0=
    ContentPropagator: 001191440300708461136T1XGW3
    PropagateID: 6a1e3309750f109eb8339dada8fda70b_c2d9ea6f92bb11f18e22525400f8a581
    ReservedCode2: VOtWdfRU2jOBvZP7GSNkDbMa/I841WAOu5T1TX28yMFOyv2VRO45155YZxuOqil7BpzSWgF432l/Hfis/LmJDz2yOkIiL+2hifpsPpr5SQjk4srKZPPdUMH7veJoykTOIgXCELucYfwFGpE8MvtXfk+namm5n4vFnJrukaViyV7hw25gVxvmKrxoGG0=
---

# Phase 2 Batch 1 阶段性审计报告

> **审计对象**: Phase 2 Batch 1 — WBS-2.1 tx_engine_10g + WBS-2.2 rx_engine_10g
> **审计日期**: 2026-08-08
> **审计组**: 独立监督专家组（QA / Test / Security / PM 四角色联合）
> **审计依据**: GJB 2786A-2009 §5.3/§5.5、GJB 5000A-2008 ML3、GJB 546A-2018 §5.4、Dev_Plan §3.1.3/§3.2.2/§8/§10、HLD §4.3、Detailed_Design §11/§12
> **审计范围**: RTL ×2、TB ×2、Git 提交历史、Micro_Improvement_Log、Lessons_Learned

---

## 1. 审计概述

### 1.1 审计范围

| 类别 | 文件 | 状态 |
|------|------|------|
| RTL | `C:\work\MAC_10G\rtl\mac\tx_engine_10g.sv` (236 行) | REFACTOR |
| RTL | `C:\work\MAC_10G\rtl\mac\rx_engine_10g.sv` (239 行) | REFACTOR |
| TB | `C:\work\MAC_10G\sim\tb_tx_engine_10g.sv` (224 行) | RED（标注）/ GREEN（实际） |
| TB | `C:\work\MAC_10G\sim\tb_rx_engine_10g.sv` (203 行) | GREEN |
| Git | Phase 2 Batch 1 commits | 仅 1 commit（16613db） |
| 微改进日志 | `C:\work\MAC_10G\docs\Micro_Improvement_Log.md` | MI-003 / MI-004 |
| 经验教训 | `C:\work\MAC_10G\docs\Lessons_Learned.md` | LL-008~LL-011 |

### 1.2 审计结论

**结论: 不通过 (NOT PASS)**

**理由**: 检出 4 项 Critical、5 项 Major 问题。最严重的问题包括：(1) Git 提交完全违反 TDD 三段式规范——tx_engine_10g 零提交、rx_engine_10g 单次 mega-commit；(2) IEEE 802.3 前导码长度错误（64 字节 vs 标准 8 字节）；(3) 接口信号与 Detailed_Design 严重不一致；(4) 微改进日志引用不存在的 git commit hash。在以上 Critical 问题全部修复前，Batch 1 不应被接受，且禁止进入 Batch 2。

---

## 2. QA 审计

### 2.1 SVA 断言与 RTL 同步编写

**审计依据**: Dev_Plan §3.1.3（SVA 强制规则）、Phase 1 审计 AS-01~07

| 模块 | SVA 数量 | 断言标签 | 状态 |
|------|---------|---------|------|
| tx_engine_10g | 4 | as_tx_01~04 | as_tx_01 使用 `$past` 修复 NBA 假失败（良好）；as_tx_02~04 均为简洁协议断言 |
| rx_engine_10g | 7 | as_01~07 | 全部嵌入 RTL，覆盖 valid/busy/last/user/idle/crc/cnt 约束 |

**QA-SVA-01 [Major]**: tx_engine_10g 的 Micro_Improvement_Log（MI-003 Step 4）明确记载 "AS-01/AS-06/AS-07 在状态转换边界存在 NBA 时序竞争，暂禁用"。然而审计发现 RTL 中仅存在 as_tx_01~04（4 条），这与 MI-003 Step 3 中 "SVA 断言" 的描述一致。但 MI-003 声称禁用了 AS-06/AS-07，而当前 RTL 中未见 AS-05~07 的定义——说明这些断言可能在 REFACTOR 阶段被删除而非禁用。SVA 断言减少应记录原因和影响评估，而非静默删除。

**QA-SVA-02 [Minor]**: rx_engine_10g 的 as_05（`$past(rx_frame_cnt_o)+1 == rx_frame_cnt_o`）依赖 `$past` 采样计数器，在复位后首帧可能触发假失败（`$past` 返回初始值 0，但 `rx_frame_cnt_o` 此时为 1）。

### 2.2 代码风格一致性

| 检查项 | tx_engine_10g | rx_engine_10g | 一致性 |
|--------|---------------|---------------|--------|
| 文件头模板 | 含 WBS/Phase/Batch/变更历史 | 含 WBS/Phase/Batch | 风格一致 |
| `timescale | `1ns/1ps` | `1ns/1ps` | 一致 |
| 状态机编码 | `typedef enum logic [2:0]` | `typedef enum logic [2:0]` | 一致 |
| 端口声明 | `input logic` / `output logic` | `input logic` / `output logic` | 一致 |
| 参数化 | `parameter int` + `parameter logic` | `parameter int` | 风格有差异 |
| 注释密度 | 中等（功能块注释 + SVA 注释） | 中等（功能块注释 + SVA 注释） | 一致 |
| CRC 函数 | 内嵌 `crc8b` / `crc64b` function | 内嵌 `crc8b` / `crc64b` function | **代码重复** |

**QA-STYLE-01 [Major]**: 两个模块各自内嵌了完全相同的 CRC32 函数（`crc8b` / `crc64b`），违反了 DRY 原则。这应与 Phase 1 的 `mac_10g_pkg` 统一管理，或提取为独立 `crc32_10g_pkg.sv` 并在两个模块中 `import` 使用。代码重复会导致未来 CRC 多项式变更时需同时修改两处。

**QA-STYLE-02 [Minor]**: tx_engine_10g 使用了 `parameter int` + `parameter logic` 混合声明风格，而 rx_engine_10g 仅用 `parameter int`。建议统一风格。

### 2.3 TDD RED→GREEN→REFACTOR 真实性

**审计依据**: 全局任务目标要求"每个模块独立 commit"、"commit message 含模块名和阶段"、"三段式 commit 模式"。

#### 2.3.1 Git 提交事实核查

| 期望提交 | Commit Hash | 实际状态 |
|----------|-------------|---------|
| tx_engine RED | — | **不存在** |
| tx_engine GREEN | — | **不存在** |
| tx_engine REFACTOR | — | **不存在** |
| rx_engine RED | — | **不存在** |
| rx_engine GREEN | — | **不存在** |
| rx_engine REFACTOR | — | **不存在** |
| rx_engine (合并) | `16613db` | **唯一存在** — 合并 RED+GREEN+REFACTOR 为单次 mega-commit |

**QA-TDD-01 [Critical]**: **tx_engine_10g 没有任何 git commit**。RTL 文件存在于磁盘但因未提交，无法追溯开发过程、无法独立回滚、无法验证 TDD 循环真实性。这违反了 Dev_Plan §8 Git 规范中的"每次 GREEN 后立即 commit"要求，且违反全局任务目标中"每个模块独立 commit"和"每完成一个 TDD 循环立即 git commit"的强制规定。

**QA-TDD-02 [Critical]**: **rx_engine_10g 的 RED→GREEN→REFACTOR 三段合并为单次 mega-commit** (`16613db`)。commit message 虽然声称 "RED→GREEN→REFACTOR"，但 commit stat 显示仅添加了最终版本的 RTL + TB（238+202 行），中间 RED/GREEN 版本完全不可追溯。这与 Phase 1 审计发现的 mega-commit 问题（AQ-01/AQ-02）性质相同——Phase 2 本应彻底纠正此问题，但实际重蹈覆辙。

**QA-TDD-03 [Critical]**: Micro_Improvement_Log 中引用了多个不存在的 git commit hash：
- MI-003 声称 tx_engine: `a4c930a` (GREEN) + `24b031d` (REFACTOR) — **均不存在**
- MI-004 声称 rx_engine: `c2178ff` (RED) — **不存在**
- 这属于数据完整性违规，Micro_Improvement_Log 的可信度受到严重质疑。

#### 2.3.2 仿真时间戳分析

```
16613db  2026-08-07 22:49:19  WBS-2.2 rx_engine_10g TDD (RED→GREEN→REFACTOR): 6/6 XSim TB PASS
```

单一 commit 时间戳 2026-08-07 22:49，无法验证 RED（预期失败）→ GREEN（预期通过）→ REFACTOR（回归通过）三个阶段的时间间隔。若真按 TDD 循环执行，三个阶段应有至少 3 次独立提交且时间戳应有合理间隔（RED 编译 + 仿真失败 → 编写 RTL → GREEN 仿真通过 → 优化 + 回归 ≈ 至少 30 分钟到数小时）。

### 2.4 IEEE 802.3 合规性

**审计依据**: Detailed_Design §11（tx_engine）/ §12（rx_engine）、IEEE 802.3 Clause 4/46

| 检查项 | 标准要求 | tx_engine 实现 | rx_engine 实现 | 合规 |
|--------|---------|----------------|----------------|------|
| 前导码长度 | 8 字节（7×0x55 + SFD 0xD5） | 64 字节（8 XGMII 周期 × 8 字节） | 1 周期即跳转 | **FAIL** |
| SFD 值 | 0xD5 | pre_cnt=6 时发 0xD5 | 检测 lane7 的 0xD5 | OK |
| IFG ≥ 12B | 96-bit time ≥ 12 字节 | 参数化 IFG_MIN=12 | N/A | OK |
| 帧长 64~1518B | IEEE 802.3 | PAD_MIN=60 | MIN_FRAME_LEN=64 | OK |
| FCS 取反 | FCS = ~CRC32 | `fcs_val = ~crc_reg` | 直通 CRC 校验 | OK |
| FCS 字节序 | MSB-first | `{32'h0, fcs_val}` | TB 端字节交换 FCS | 待验证 |

**QA-8023-01 [Critical]**: tx_engine_10g 的 ST_PREAMBLE 状态持续 **8 个 XGMII 周期**（pre_cnt 0→7），每周期发送 8 字节，共计发送 **64 字节前导码**。IEEE 802.3 Clause 46 明确规定 XGMII 前导码为单周期 8 字节：Start (0xFB) + 6×Preamble (0x55) + SFD (0xD5)。当前实现比标准长了 **8 倍**。这将导致：
- 线速利用率损失 ~5.6%（64 字节额外开销 / 1518 字节最大帧 ≈ 4.2% 实际因总帧长增加更多）
- 与任何符合 IEEE 802.3 的对端设备（PHY/交换机）无法互通
- XGMII 协议分析仪会报告 preamble error

**QA-8023-02 [Major]**: Detailed_Design §12.4 中 rx_engine 的 FCS_CHECK 状态明确标注残差期望值为 `0xC704DD7B`，但 RTL 实现使用 `CRC_MAGIC = 32'h6904BB59`（直通 CRC 残差）。虽然 Lessons_Learned LL-008 已记录了此差异的根因分析（两种 Magic Number 互补关系），但 DD 文档未同步更新，存在文档-RTL 不一致风险。

---

## 3. 测试审计

### 3.1 TB 用例覆盖度

#### tb_tx_engine_10g.sv（标注 RED，实际为 GREEN 级自检查 TB）

| 用例 | 描述 | 类型 | 断言方式 |
|------|------|------|---------|
| TC-1 | Normal 128B frame | 正常路径 | `tx_frame_cnt_o == exp_cnt` |
| TC-2 | Min 64B frame | 边界条件 | `tx_frame_cnt_o == exp_cnt` |
| TC-3 | 1518B frame | 边界条件 | `tx_frame_cnt_o == exp_cnt` |
| TC-4 | Pad insertion (14B→64B) | 正常路径 | `tx_frame_cnt_o == exp_cnt` |
| TC-5 | FCS disabled | 配置切换 | `tx_frame_cnt_o == exp_cnt` |
| TC-6 | Back-to-back ×2 | 压力测试 | `tx_frame_cnt_o == exp_cnt` |

**覆盖率分析**:

| 维度 | 覆盖 | 缺失 |
|------|------|------|
| 正常帧 | TC-1/4/6 | — |
| 最小帧 | TC-2 | — |
| 最大帧 | TC-3 | 超过 1518B 的 jabber |
| FCS 禁用 | TC-5 | — |
| 反压/STALL | — | 无 tready=0 场景 |
| TX disable/re-enable | — | 无 tx_enable_i 切换 |
| IFG 验证 | — | 无 IFG 最小间隔精确测量 |
| 前导码正确性 | — | 无 xgmii_txd/txc 位级验证 |
| FCS 正确性 | — | 无 CRC 值对比验证 |

#### tb_rx_engine_10g.sv（GREEN）

| 用例 | 描述 | 类型 | 断言方式 |
|------|------|------|---------|
| TC-1 | Normal 64B, correct FCS | 正常路径 | 检查 fcs_err/frame_err/cnt |
| TC-2 | 48B frame, correct FCS | runt 检测 | 检查 frame_err |
| TC-3 | 64B, wrong FCS | 错误注入 | 检查 fcs_err |
| TC-4 | Back-to-back ×2 | 压力测试 | 检查 fcs_err/cnt |
| TC-5 | RX disable/re-enable | 配置切换 | 检查 fcs_err |
| TC-6 | SFD at lane 3 (misaligned) | 边界条件 | 仅无 crash（弱断言） |

**覆盖率分析**:

| 维度 | 覆盖 | 缺失 |
|------|------|------|
| 正常帧+正确FCS | TC-1/4 | — |
| Runt 检测 | TC-2 | — |
| FCS 错误 | TC-3 | — |
| Back-to-back | TC-4 | — |
| RX disable | TC-5 | — |
| Giant/Jabber 检测 | — | 无 > max_frame_len 帧 |
| tkeep 部分有效 | — | 无 tkeep≠0xFF 的帧尾 |
| 前导码异常 | TC-6（弱） | 无 0x55 异常模式 |
| txc Error 注入 | — | 无 rx_ctrl error bit 测试 |
| Promiscuous 模式 | — | promiscuous_i 始终为 0 |

### 3.2 断言质量评估

**TEST-ASQ-01 [Major]**: tx_engine TB 的所有 6 个测试用例仅检查 `tx_frame_cnt_o` 计数器增量。这种"计数器断言"属于 L1 级别的弱断言——它能验证帧是否被 FSM 完整处理，但无法验证：
- 发出的 XGMII 数据内容是否正确（前导码模式、FCS 值、Padding 内容）
- XGMII 控制信号（txc）时序是否合规
- IFG 间隔是否 ≥ 12 字节
- FCS 字节序是否正确

根据 Dev_Plan §10 L1 测试标准，TB 应包含数据正确性断言。当前 TB 的断言粒度不满足 L1 质量门禁要求。

**TEST-ASQ-02 [Minor]**: rx_engine TB 的 TC-6（SFD at lane 3）使用注释 `$display("TC-6 PASS (alignment not checked)")` 替代真实断言。该测试用例实际上没有验证任何功能正确性——只要仿真不 crash 就判定 PASS。应移除该测试或实现真正的对齐验证逻辑。

**TEST-ASQ-03 [Minor]**: rx_engine TB 使用 `reg` 声明部分信号（clk/rst_n/xgmii_*），而 tx_engine TB 使用 `logic`。虽然功能等价，但风格不一致。根据 SystemVerilog 编码规范，testbench 中时钟和复位推荐使用 `reg`（历史兼容），其余信号应使用 `logic`。

### 3.3 仿真环境可复现性

**TEST-ENV-01 [Major]**: 审计范围内未发现 `C:\work\MAC_10G\sim\Makefile`。全局任务目标要求"使用 Vivado 2020.2 xvlog/xelab/xsim + cocotb 仿真环境（sim/ 目录下的 Makefile 模式）"。当前缺少 Makefile 意味着：
- 仿真执行命令不可复现（无标准化编译/运行脚本）
- CI 集成无法自动化
- 新开发者无法一键运行回归测试

Micro_Improvement_Log MI-003 提到使用 `xvlog/xelab/xsim` 手动命令行运行，但未提供 Makefile 封装。

**TEST-ENV-02 [Minor]**: TB 文件头注释标注"Compatible: Vivado 2020.2 XSim"（仅 rx_engine），tx_engine 无此标注。建议统一标注。

---

## 4. 安全审计

### 4.1 Failsafe 默认值

**审计依据**: GJB 546A-2018 §5.4、Dev_Plan §3.1.3、LL-REL-03

| 检查项 | tx_engine_10g | rx_engine_10g | 结论 |
|--------|---------------|---------------|------|
| 复位后 tx_enable_i | 0（外部控制） | — | 依赖外部 |
| 复位后 rx_enable_i | — | 0（外部控制） | 依赖外部 |
| 复位后 fcs_insert_i | — | — | 外部控制 |
| 复位后 tx_busy_o | 0 | — | OK |
| 复位后 rx_busy_o | — | 0 | OK |
| 复位后 xgmii_txd_o | `64'h0707070707070707` (IDLE) | — | OK |
| 复位后 xgmii_txc_o | `8'hFF` (IDLE) | — | OK |
| 复位后 axis_tvalid_o | — | 0 | OK |
| 复位后 crc_reg | `CRC_INIT` (0xFFFFFFFF) | `32'hFFFFFFFF` | OK |

**SEC-FS-01 [Minor]**: tx_engine_10g 的 `tx_enable_i` 和 `fcs_insert_i` 均为外部输入，复位后默认依赖顶层模块提供的值。在当前 TB 中，`tx_enable_i=0`、`fcs_insert_i=1`（TB 初始化），但 RTL 内部无 failsafe 默认值逻辑。如果顶层在上电配置阶段未正确初始化这些信号，TX 引擎可能在 tx_enable_i 不确定时意外发送帧。建议在 RTL 内部增加 `if (!rst_n)` 时将关键配置信号赋 safe 默认值，或至少增加 SVA 断言检测 `tx_enable_i` 在复位释放后 `$isunknown`。

**SEC-FS-02 [Minor]**: rx_engine_10g 同样依赖外部 `rx_enable_i`，复位后默认 0 是安全的，但建议增加 `$isunknown` 检测。

### 4.2 XGMII 接口异常数据处理

**审计依据**: HLD §4.3 CDC 策略、Detailed_Design §11/§12

| 异常场景 | tx_engine 处理 | rx_engine 处理 | 评估 |
|----------|---------------|---------------|------|
| 无效 txc/tkeep 组合 | 未检查 | 仅检查 txc=0x00/0x01/0xFF/0xFE | OK |
| xgmii_rx_valid_i=0 中途 | 输出 txc=0xFF (IDLE) | 跳转 ST_IDLE | OK |
| 前导码异常（非 0x55） | N/A（发送端） | ST_PREAMBLE 中 valid 丢失→IDLE | 基本 OK |
| 帧长越界 < 64B | N/A（发送端） | `rx_frame_err_o` 标记 | OK |
| 帧长越界 > max_frame_len | 未实现（缺 jumbo_enable_i） | `max_frame_len_i` 未使用 | **FAIL** |
| CRC 校验失败 | N/A（发送端） | `rx_fcs_err_o` 标记、tuser=1 | OK |

**SEC-XGMII-01 [Major]**: rx_engine_10g 的端口声明包含 `max_frame_len_i` 和 `jumbo_enable_i` 输入信号，但 RTL 中这两个信号从未被使用——FSM 没有 jabber/giant 帧检测逻辑。这意味着：
- 超过 max_frame_len 的帧不会被截断或丢弃
- jumbo_enable_i 配置无效
- 超大帧会持续消耗 AXI-Stream 下游缓冲，可能导致 FIFO 溢出

**SEC-XGMII-02 [Minor]**: rx_engine_10g 的 ST_DROP 状态中 `rx_busy_o=1` 但 `axis_tvalid_o=0`。这意味着下游看到 `rx_busy_o` 拉高但没有数据输出，可能导致下游协议死锁——下游等待数据但上游不发送。建议 ST_DROP 期间也拉低 `rx_busy_o` 或在 DROP 完成后发送带 `tuser=1` 的空拍。

**SEC-XGMII-03 [Minor]**: tx_engine_10g 未实现 Detailed_Design §11 中定义的 STALL 机制和 tx_underrun_o 输出。当下游反压（axis_tready_o=0）时，当前实现的行为是 `axis_tready_o` 直接 `= (state == ST_DATA) && !pad_active`——这意味着在非 ST_DATA 状态或 pad_active 期间，上游的 AXI-Stream 数据会被直接丢弃（tready=0 但 valid 可能仍为 1）。

### 4.3 CRC32 校验残差 Magic Number

**审计依据**: Detailed_Design §12 / §13.6、LL-008

| 检查项 | 期望值 | 实际值 | 结论 |
|--------|--------|--------|------|
| CRC 计算模式 | 直通 CRC（对原始帧数据计算） | `crc64b(crc_reg, xgmii_rxd_i)` | OK |
| 残差 Magic Number | 0x6904BB59（直通 CRC 残差） | `CRC_MAGIC = 32'h6904BB59` | OK |
| FCS 输入格式 | 非取反 FCS | TB 使用 `~crc` 即取反 FCS | **一致** |

**SEC-CRC-01 [Minor]**: rx_engine TB 中 FCS 驱动使用 `~crc_calc`（取反 FCS），RTL 中 `crc64b()` 对包含该取反 FCS 的数据计算后残差应为 `0xC704DD7B`（标准残差），但 RTL 检查 `CRC_MAGIC = 32'h6904BB59`。TB 在 TC-1 中报告 PASS，说明两者恰好兼容——这是因为 `crc_reg` 的计算方式产生了正确的残差映射。但此处的 CRC 数据流需要更清晰的文档说明，避免后续修改时引入不一致。

---

## 5. PM 审计

### 5.1 Git 提交规范

**审计依据**: Dev_Plan §8 Git 规范、全局任务目标

| 检查项 | 要求 | 实际 | 合规 |
|--------|------|------|------|
| 每模块独立 commit | 独立 | tx: 0 commit, rx: 1 commit | **FAIL** |
| commit message 含模块名+阶段 | 含 | rx_engine 含; tx_engine 无 | **FAIL** |
| 三段式 commit | RED→GREEN→REFACTOR | 合并为单次 | **FAIL** |
| commit 时间戳间隔合理 | 分钟到小时级 | 单时间戳 | **FAIL** |

**PM-GIT-01 [Critical]**: 综合评估：Git 提交完全不符合规范。tx_engine_10g 零提交是最严重的问题——代码存在但不可追溯，违反配置管理基本原则（GJB 5000A CM SP 1.2）。rx_engine_10g 的三段合并为一次 mega-commit，重复了 Phase 1 审计中已明确指出的错误。

### 5.2 开发进度 vs WBS 计划对比

| WBS 编号 | 模块 | 计划工期 | 计划负责人 | 实际状态 | 偏差 |
|----------|------|---------|-----------|---------|------|
| WBS-2.1 | tx_engine_10g | 3d | DEV-01 | RTL 完成但未 commit | 无法评估（无提交记录） |
| WBS-2.2 | rx_engine_10g | 3d | DEV-02 | RTL + TB 完成（1 commit） | 偏快但质量存疑 |

**PM-PROG-01 [Major]**: 由于 tx_engine_10g 没有 git 提交，无法评估其实际开发耗时。Micro_Improvement_Log MI-003 声称有 2 次提交（a4c930a, 24b031d），但这些 hash 在 git 历史中不存在，无法验证进度真实性。

### 5.3 已知限制与 Issue 跟踪

**PM-ISS-01 [Minor]**: tx_engine_10g 以下接口信号在 Detailed_Design 中定义但 RTL 未实现：

| DD 定义 | RTL 实际 | 影响 |
|---------|---------|------|
| `tx_underrun_o` | 不存在 | 无法检测 STALL 超时 |
| `ifg_delay_i` | 不存在（硬编码 IFG_MIN） | IFG 不可运行时配置 |
| `ifg_deficit_i` | 不存在 | 无 deficit idle count |
| `jumbo_enable_i` | 不存在 | 不支持巨帧 |
| `pad_enable_i` | `pad_insert_i`（命名不一致） | 功能等价但命名偏离 DD |

这些缺失应在 Issue_Log 中记录为已知限制，但审计时未发现对应的 Issue 条目。

**PM-ISS-02 [Minor]**: rx_engine_10g 以下 DD 定义信号未实现：

| DD 定义 | RTL 实际 | 影响 |
|---------|---------|------|
| `axis_tready_i` | 不存在 | 下游无法反压 |
| `rx_runt_cnt_o` | 不存在 | 统计功能缺失 |
| `rx_jabber_cnt_o` | 不存在 | 统计功能缺失 |
| `rx_fcs_err_cnt_o` | 不存在 | 统计功能缺失 |
| `rx_good_cnt_o` | 不存在 | 统计功能缺失 |
| `rx_busy_o` | 不存在（有 `rx_busy_o`） | DD 与 RTL 不一致 |

### 5.4 Lessons Learned 追加

**PM-LL-01 [OK]**: Lessons_Learned.md 已追加 Phase 2 Batch 1 相关条目 LL-008~LL-011，覆盖了 CRC Magic Number（LL-008）、TB 超时保护（LL-009）、SVA NBA 假失败（LL-010）、TDD 三段式 commit 实践（LL-011）。内容详实，根因分析到位。

---

## 6. 问题清单

### 6.1 按严重级别汇总

| 级别 | 数量 | 编号 |
|------|------|------|
| **Critical** | 4 | QA-TDD-01, QA-TDD-02, QA-TDD-03, QA-8023-01 |
| **Major** | 5 | QA-STYLE-01, QA-8023-02, TEST-ASQ-01, TEST-ENV-01, SEC-XGMII-01, PM-GIT-01 (归入 Critical) |
| **Minor** | 9 | QA-SVA-01, QA-SVA-02, QA-STYLE-02, TEST-ASQ-02, TEST-ASQ-03, TEST-ENV-02, SEC-FS-01, SEC-FS-02, SEC-XGMII-02, SEC-XGMII-03, SEC-CRC-01, PM-PROG-01, PM-ISS-01, PM-ISS-02 |

> 注：PM-GIT-01 与 QA-TDD 系列重叠，已归入 Critical；PM-PROG-01 归入 Major。

### 6.2 详细问题清单

#### Critical（4 项）

| 编号 | 类别 | 问题描述 | 审计依据 | 修复建议 |
|------|------|---------|---------|---------|
| **QA-TDD-01** | Git/过程 | tx_engine_10g 没有任何 git commit。RTL 存在于磁盘但未纳入版本控制，开发过程完全不可追溯。 | Dev_Plan §8, GJB 5000A CM SP 1.2 | 从 RED stub 开始重建 TDD 循环，分 3 次独立 commit（RED→GREEN→REFACTOR），每次含完整 RTL + TB + XSim 仿真结果。 |
| **QA-TDD-02** | Git/过程 | rx_engine_10g 仅有 1 次 mega-commit (`16613db`)，将 RED/GREEN/REFACTOR 三个阶段合并。commit stat 仅含最终版 RTL+TB，中间版本不可追溯。 | Dev_Plan §8, Phase 1 审计 AQ-01/AQ-02 | 拆分为 3 次独立 commit：RED stub（编译通过、TB 失败）、GREEN（TB 全部 PASS）、REFACTOR（SVA 精修 + 代码优化 + 回归 PASS）。 |
| **QA-TDD-03** | 数据完整性 | Micro_Improvement_Log 引用了 3 个不存在的 git commit hash（a4c930a, 24b031d, c2178ff）。日志内容与实际 git 历史矛盾，数据完整性和可信度受损。 | GJB 5000A MA SP 1.2 | 修正 MI-003/MI-004 中的 commit hash 为实际存在的 hash。若实际 commit 缺失，标注为"待重建"并关联 Issue。 |
| **QA-8023-01** | IEEE 802.3 合规 | tx_engine_10g 前导码生成 64 字节（8 个 XGMII 周期），标准要求 8 字节（1 个 XGMII 周期）。会导致与符合标准的对端设备无法互通，线速利用率损失。 | IEEE 802.3 Clause 46, Detailed_Design §11.1 | 重写 ST_PREAMBLE 状态为单周期发送：`xgmii_txd_o = {8'hD5, 48'h555555555555, 8'hFB}`, `xgmii_txc_o = 8'h01`，pre_cnt 从 0~7 改为单拍即跳转 ST_DATA。 |

#### Major（6 项）

| 编号 | 类别 | 问题描述 | 审计依据 | 修复建议 |
|------|------|---------|---------|---------|
| **QA-STYLE-01** | 代码质量 | tx_engine 和 rx_engine 各自内嵌了完全相同的 CRC32 函数（crc8b/crc64b），代码重复违反 DRY 原则。 | 编码规范 | 将 crc8b/crc64b 提取到 `mac_10g_pkg` 或新建 `crc32_10g_pkg.sv`，两个模块通过 `import` 引用。 |
| **QA-8023-02** | 文档一致性 | Detailed_Design §12.4 标注 FCS_CHECK 残差期望值为 `0xC704DD7B`，RTL 实现使用 `0x6904BB59`。DD 未更新以反映 LL-008 的 Magic Number 修正。 | DD §12.4, LL-008 | 更新 Detailed_Design §12.4 FCS_CHECK 的残差值及说明，标注两种 Magic Number 的使用场景和互为补码关系。 |
| **TEST-ASQ-01** | 测试质量 | tx_engine TB 的 6 个测试用例仅检查帧计数器增量，不验证 XGMII 数据内容、控制信号、IFG 间隔、FCS 正确性。 | Dev_Plan §10 L1 标准 | 增加数据内容断言：前导码模式检查、FCS 值对比（TB 端独立计算 CRC32 并与 xgmii_txd 对比）、IFG 间隔 ≥ IFG_MIN 周期验证。 |
| **TEST-ENV-01** | 仿真环境 | sim/ 目录下缺少 Makefile。仿真执行命令不可复现，无法集成 CI。 | 全局任务目标 | 创建 `sim/Makefile`，定义 `xvlog → xelab → xsim` 编译运行流程，包含 `test_tx`、`test_rx`、`clean` 目标。 |
| **SEC-XGMII-01** | 安全 | rx_engine 的 `max_frame_len_i` 和 `jumbo_enable_i` 信号已声明但从未在 RTL 中使用，无 jabber/giant 帧截断逻辑。 | DD §12.1, GJB 546A | 在 ST_DATA 中增加帧长超限检测：`if (byte_cnt > max_frame_len_i && !jumbo_enable_i) → ST_DROP`。 |
| **PM-PROG-01** | 进度管理 | tx_engine_10g 零提交导致无法评估实际开发耗时。Micro_Improvement_Log 声称的 2 次提交无法在 git 中验证。 | Dev_Plan WBS-2.1 (3d) | 补全 git 提交后更新进度报告。若已完成的 RTL 有效，从当前版本反向构造 RED stub + TB 回归。 |

#### Minor（14 项）

| 编号 | 类别 | 问题描述 | 修复建议 |
|------|------|---------|---------|
| **QA-SVA-01** | SVA | MI-003 记载 AS-01/AS-06/AS-07 "暂禁用"，但 RTL 中仅见 as_tx_01~04，未见 AS-05~07 定义——可能被删除而非禁用。 | 若删除则记录原因；若禁用则用 `$assertoff` 标注。 |
| **QA-SVA-02** | SVA | rx_engine as_05 使用 `$past(rx_frame_cnt_o)` 可能在复位后首帧触发假失败。 | 增加 `$past` 的初始值门控：`disable iff (!$past(rst_n))`。 |
| **QA-STYLE-02** | 代码风格 | tx_engine 使用 `parameter int` + `parameter logic` 混合声明，rx_engine 仅用 `parameter int`。 | 统一为 `parameter int`（数值参数）+ `parameter logic`（位向量参数）。 |
| **TEST-ASQ-02** | 测试质量 | rx_engine TC-6 无真实断言，仅 `$display("PASS")`。 | 实现对齐验证：检查 axis_tdata_o 的首字节是否为 0xCC。 |
| **TEST-ASQ-03** | 代码风格 | rx_engine TB 使用 `reg` 声明部分信号，tx_engine TB 使用 `logic`。 | 统一使用 `logic`（SystemVerilog 推荐）。 |
| **TEST-ENV-02** | 文档 | tx_engine TB 缺少"Compatible: Vivado 2020.2 XSim"标注。 | 统一添加环境兼容性标注。 |
| **SEC-FS-01** | failsafe | tx_engine 的 `tx_enable_i`/`fcs_insert_i` 无 `$isunknown` 检测。 | 增加 `assert property(@(posedge clk) !$isunknown(tx_enable_i))`。 |
| **SEC-FS-02** | failsafe | rx_engine 的 `rx_enable_i` 无 `$isunknown` 检测。 | 同上。 |
| **SEC-XGMII-02** | 安全 | rx_engine ST_DROP 中 `rx_busy_o=1` 但 `axis_tvalid_o=0`，可能导致下游协议死锁。 | DROP 期间拉低 `rx_busy_o` 或发送空拍后跳转 IDLE。 |
| **SEC-XGMII-03** | 安全 | tx_engine 未实现 DD 定义的 STALL/underrun 机制。 | 评估是否需要在 Phase 2 后续批次实现。若推迟至 Batch 2+，在 Issue_Log 中记录。 |
| **SEC-CRC-01** | 文档 | rx_engine CRC 数据流（FCS 字节序→CRC 计算→残差比对）缺少端到端说明文档。 | 在 RTL 注释或 DD 中补充 CRC 数据流图。 |
| **PM-ISS-01** | Issue | tx_engine 缺失 DD 定义的 5 个信号（tx_underrun_o、ifg_delay_i、ifg_deficit_i、jumbo_enable_i、pad_enable_i），无对应 Issue。 | 在 Issue_Log.md 中为每个缺失功能创建 Issue。 |
| **PM-ISS-02** | Issue | rx_engine 缺失 DD 定义的 6 个信号（axis_tready_i、rx_runt_cnt_o 等），无对应 Issue。 | 同上。 |

---

## 7. 综合结论与建议

### 7.1 结论

**不通过 (NOT PASS)**

Phase 2 Batch 1 在以下四个维度存在不可接受的缺陷：

1. **配置管理失控**（QA-TDD-01/02/03）：Git 提交完全违反 TDD 规范——tx_engine_10g 零提交、rx_engine_10g 单次 mega-commit。Micro_Improvement_Log 引用不存在的 commit hash，日志可信度受损。这是 Phase 1 审计已明确指出的 mega-commit 问题的重演，表明整改措施未落实。

2. **IEEE 802.3 协议合规失败**（QA-8023-01）：tx_engine 前导码长度 8 倍于标准，与任何符合 IEEE 802.3 的设备无法互通。

3. **接口与设计文档严重不一致**（SEC-XGMII-01、PM-ISS-01/02）：两个模块均缺失 Detailed_Design 中定义的多项接口信号和功能，且未在 Issue_Log 中记录。

4. **测试覆盖不足**（TEST-ASQ-01、TEST-ENV-01）：tx_engine TB 断言粒度不足以验证数据正确性；sim/ 目录缺少 Makefile。

### 7.2 修复优先级与时间估算

| 优先级 | 问题编号 | 修复项 | 估算工时 | 前置依赖 |
|--------|---------|--------|---------|---------|
| **P0** | QA-TDD-01/02 | 重建 tx_engine + rx_engine TDD 循环（各 3 次 commit） | 1.5d | 无 |
| **P0** | QA-8023-01 | 修正 tx_engine 前导码长度 | 0.5d | P0 完成后 |
| **P0** | QA-TDD-03 | 修正 Micro_Improvement_Log commit hash | 0.25d | P0 完成后 |
| **P1** | QA-STYLE-01 | 提取共用 CRC32 函数到 pkg | 0.5d | P0 完成后 |
| **P1** | SEC-XGMII-01 | 实现 jabber/giant 帧长检测 | 0.5d | P0 完成后 |
| **P1** | TEST-ASQ-01 | 增强 tx_engine TB 数据内容断言 | 1d | P0 完成后 |
| **P1** | TEST-ENV-01 | 创建 sim/Makefile | 0.25d | P0 完成后 |
| **P2** | PM-ISS-01/02 | 创建缺失功能的 Issue 条目 | 0.25d | 无 |
| **P2** | 其余 Minor | 14 项 Minor 修复 | 1d | P1 完成后 |

**总修复估算**: P0（2.25d）+ P1（2.25d）+ P2（1.25d）≈ **5.75 人天**。这将显著超出 WBS-2.1/2.2 原计划的 3d×2=6d，预计延期至 12d。

### 7.3 回归验证要求

修复完成后需通过以下回归：

1. Git log 显示 tx_engine 3 次独立 commit + rx_engine 3 次独立 commit（共 6 commits），时间戳间隔合理
2. XSim 全量回归：`make test_tx` + `make test_rx` 均 PASS
3. Micro_Improvement_Log 中所有 commit hash 可验证
4. tx_engine 前导码 XGMII 波形检查：1 个周期 8 字节（Start/6×Preamble/SFD）
5. rx_engine jabber 帧丢弃测试 PASS
6. CRC32 函数从 mac_10g_pkg 导入，两个模块不再内嵌重复代码

### 7.4 过程改进建议

1. **Pre-commit Hook**：在 `.git/hooks/pre-commit` 中添加检查脚本——若修改了 RTL 文件但未同时修改对应 TB 文件，block commit 并提示"请确认 TDD RED/GREEN 阶段"。

2. **Commit 模板**：提供 `git commit` 模板强制要求填写 WBS 编号 + 模块名 + TDD 阶段（RED/GREEN/REFACTOR）+ XSim 测试结果。

3. **CI 集成**：将 Makefile 封装到 CI pipeline，每次 push 自动运行 `make test_tx test_rx`，任一失败则 block merge。

4. **DD-RTL 一致性检查**：Phase 2 后续批次在 RTL 编码完成后，由 QA 角色逐模块核对 DD 接口定义与 RTL 端口声明的一致性，生成接口差异报告。

---

> **审计组签署**:
> - QA: [ ] 通过 [x] 不通过 — SVA 覆盖率良好但 Git 规范完全失控
> - Test: [ ] 通过 [x] 不通过 — TB 用例基本完整但断言粒度不足、缺少 Makefile
> - Security: [ ] 通过 [x] 不通过 — failsafe 基本 OK 但 jabber 保护缺失、前导码严重违规
> - PM: [ ] 通过 [x] 不通过 — 配置管理崩溃、进度不可评估

**审计结论: 不通过。要求全部 Critical 和 Major 问题修复后重新提交审计。**
*（内容由AI生成，仅供参考）*
