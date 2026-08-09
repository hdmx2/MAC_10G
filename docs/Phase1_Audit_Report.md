---
AIGC:
    Label: "1"
    ContentProducer: 001191440300708461136T1XGW3
    ProduceID: 6a1e3309750f109eb8339dada8fda70b_f34c9de6920711f18e22525400f8a581
    ReservedCode1: 4RzhbrZiCUlAIFpB76inspHFCENJoGyHPXtbko2uw8pI8g/GLLH55yR6PfjgmnG+0apc70IHyn2ABonYRD6EUzoY3RlCnrBSNffv07gfJB1ZdMf0v7GV7m9ql6DIZHwnAAtSUNnVzar0zMZGoDlLtmUQ0wA0T4G/S0owd50uBHf1DBRjkE1nXAsmhVg=
    ContentPropagator: 001191440300708461136T1XGW3
    PropagateID: 6a1e3309750f109eb8339dada8fda70b_f34c9de6920711f18e22525400f8a581
    ReservedCode2: 4RzhbrZiCUlAIFpB76inspHFCENJoGyHPXtbko2uw8pI8g/GLLH55yR6PfjgmnG+0apc70IHyn2ABonYRD6EUzoY3RlCnrBSNffv07gfJB1ZdMf0v7GV7m9ql6DIZHwnAAtSUNnVzar0zMZGoDlLtmUQ0wA0T4G/S0owd50uBHf1DBRjkE1nXAsmhVg=
---

# MAC_10G Phase 1 全过程审计报告

> **审计编号**: MAC_10G-AUDIT-001
> **审计日期**: 2026-08-07
> **审计范围**: Phase 1「基础框架开发」全部产出物
> **审计依据**: Dev_Plan §3.1.3 (SVA 强制规则)、Dev_Plan §3.2.2 (微改进四步法)、Dev_Plan §8 (Git 提交规范)、HLD §4.3 (CDC 策略矩阵)、GJB 2786A-2009
> **审计组**: 独立监督专家组（QA / Test / Security / PM 四角色联合审计）

---

## 1. 审计概述

### 1.1 审计范围

| 类别 | 文件数 | 路径 |
|------|--------|------|
| CDC RTL | 5 | `C:\work\MAC_10G\rtl\cdc\*.sv` |
| 接口 RTL | 4 | `C:\work\MAC_10G\rtl\interface\*.sv` |
| 顶层 RTL | 2 | `C:\work\MAC_10G\rtl\top\*.sv` |
| 测试代码 | 11 | `C:\work\MAC_10G\sim\*.py` |
| 微改进日志 | 1 | `C:\work\MAC_10G\docs\Micro_Improvement_Log.md` |
| Git 历史 | 全部 | `git log` (7 commits, 其中 Phase 1 占 3) |

### 1.2 审计结论

**综合结论：不通过**

Phase 1 产出物在 RTL 设计质量上基本达标，但 TDD 开发过程存在严重的形式化问题——Git 提交历史无法证明 RED→GREEN 循环真实执行，所有模块以 mega-commit 方式一次性提交，时间戳间隔仅 3 分钟。仿真环境缺失导致全部 11 个测试用例从未运行。这些问题使 Phase 1 的质量基线不可采信。建议在仿真环境就绪后，逐模块重新执行完整 TDD 循环并记录独立 commit 后重新审计。

---

## 2. QA 审计结果

### 2.1 SVA 断言同步编写检查（对照 Dev_Plan §3.1.3 强制规则）

Dev_Plan §3.1.3 强制要求：**"SVA 断言与 RTL 代码同步编写，不得后补。代码评审时同步检查 SVA 覆盖情况。"**

| 模块 | SVA 断言数 | 覆盖范围 | 判定 |
|------|-----------|---------|------|
| cdc_async_fifo | 4 property | overflow / underflow / gray single-bit / reset empty | 合格 |
| cdc_sync_2ff | 2 property | output stable / reset zero | 合格 |
| cdc_handshake_sync | 2 property | handshake closed / data stable | 合格 |
| reset_sync | 1 property | sync release timing | 合格 |
| clk_gen | 1 property (未assert) | reset out low | **不合格** |
| xgmii_if | 2 property | tx/rx data valid | 合格（弱断言） |
| axis_if_tx | 3 property | valid-ready / tkeep non-zero / no overflow | 合格 |
| axis_if_rx | 3 property | valid-ready / no underflow / tkeep non-zero | 合格 |
| axi_lite_if | 2 property | write/read handshake complete | 合格 |
| mac_10g_top | 1 property | reset sync stable | 合格 |

由于 SVA 与 RTL 在同一文件中，但无法通过 git 历史确认「同步编写」——见 AQ-02。

### 2.2 代码风格一致性

| 检查项 | 结果 |
|--------|------|
| 信号命名规范（snake_case） | 一致 |
| 缩进风格（4空格） | 一致 |
| 文件头注释模板 | 一致 |
| 模块参数化风格 | 一致（`parameter int`） |
| 复位极性（低有效 `_n` 后缀） | **不一致**：cdc_async_fifo / axis_if_tx / axis_if_rx 使用 `_rst_n`，clk_gen / xgmii_if / mac_10g_top 使用 `rst_n`（后缀 `_n` 有歧义），reset_sync 使用 `async_rst_n_in`（正确） |

### 2.3 TDD RED→GREEN→REFACTOR 循环真实性

**核心问题**：Git 历史中 Phase 1 提交时间线为：

```
2026-08-07 10:14:26  b65dabd  feat(phase1): axi_lite_if   (17 files, +1457 lines)
2026-08-07 10:16:21  880571f  feat(phase1): mac_10g_top   (4 files, +425 lines)
2026-08-07 10:16:55  028eece  feat(phase1): axis_if_rx    (2 files, +106 lines)
```

- 提交 `b65dabd` 包含 **10 个 RTL 模块 + 10 个测试文件**，一次性提交。
- 三笔提交总间隔 **2 分 29 秒**，不足以完成 11 个模块的 RED（运行测试确认失败）→ GREEN（编写 RTL 使测试通过）→ 提交 的完整循环。
- 无任何提交展示 RED 阶段（先 TB 后 RTL 的分步提交）。
- Dev_Plan §8 规定："每完成一个模块的 GREEN 阶段立即提交"，实际执行严重偏离。

### 2.4 微改进日志 MI-001 质量

对照 Dev_Plan §3.2.2 四步法要求：

| 步骤 | 要求 | 实际 | 判定 |
|------|------|------|------|
| Step 1: 选择改进点 | 从 Issue Log / 技术债务清单选择 | "启动 Phase 1 全部模块 TDD 开发"——过于宽泛，非单点改进 | 不合格 |
| Step 2: 编写增量测试 | 针对改进点编写/修改测试 | 未体现增量测试的增量特性 | 不合格 |
| Step 3: 实施改进 | 修改最少 RTL，全量回归 | 未执行（仿真不可用） | 不合格 |
| Step 4: 记录与审查 | git commit + Issue Log + 代码评审 | git commit 不合规（见 AQ-02） | 不合格 |

MI-001 仅为一个汇总清单表格，未按四步法展开每次微改进的详细过程。

### 2.5 QA 问题清单

| 编号 | 严重级别 | 文件 | 问题描述 |
|------|---------|------|---------|
| **AQ-01** | **Critical** | Git 历史 `b65dabd` | TDD RED→GREEN 循环未在 git 历史中体现。10 个 RTL 模块 + 10 个 TB 在同一 commit 中提交，无法区分"先 TB 后 RTL"的 RED→GREEN 顺序。违反 Dev_Plan §8 每模块独立提交规则。 |
| **AQ-02** | **Critical** | 全部 Phase 1 commits | 三笔提交时间间隔总计 2 分 29 秒（10:14:26 → 10:16:55），在物理上不可能完成 11 个模块的 RED（仿真运行确认失败）→ GREEN（编写/修改 RTL）→ git commit 循环。 |
| **AQ-03** | **Major** | `rtl/cdc/cdc_async_fifo.sv` L264-270 | SVA property `reset_empty_holds` 已定义但未实例化 assert。虽然定义了 property，但没有 `assert property(reset_empty_holds)` 语句，该断言不会在仿真中生效。 |
| **AQ-04** | **Major** | `rtl/cdc/clk_gen.sv` L84 | SVA property `reset_out_low` 已定义但未 assert。与 AQ-03 同类问题。 |
| **AQ-05** | **Minor** | `docs/Micro_Improvement_Log.md` | MI-001 未遵循 Dev_Plan §3.2.2 四步法格式，仅记录为汇总清单。缺 Step 1-4 详细过程、Issue ID 关联、以及每步审查结果。 |
| **AQ-06** | **Minor** | 多个 RTL 文件 | 复位信号命名不一致：`cdc_async_fifo` 使用 `wr_rst_n`，`clk_gen` 使用 `rst_n_in`，`xgmii_if` 使用 `rst_n`。缺乏统一的复位命名规范（如全部采用 `_rst_n` 后缀）。 |
| **AQ-07** | **Minor** | `rtl/interface/xgmii_if.sv` L81-88 | SVA 断言仅检查 `$isunknown`，覆盖深度不足。缺少：tkeep 与 txc 映射一致性验证、valid-ready 握手合规检查。 |
| **AQ-08** | **Minor** | `rtl/top/mac_10g_top.sv` | 顶层 `cdc_async_fifo` 实例化使用 `#(.WIDTH(72), .DEPTH(4096))` 但模块参数的正式名为 `DATA_WIDTH` 和 `FIFO_DEPTH`，此处使用了未定义的参数名缩写（`.WIDTH` / `.DEPTH`），在仿真中可能被忽略而使用默认值。 |

---

## 3. 测试审计结果

### 3.1 测试用例覆盖度分析

| 模块 TB | 用例数 | 正常路径 | 异常路径 | 边界条件 | pass/fail 判定 |
|---------|--------|---------|---------|---------|---------------|
| tb_cdc_async_fifo | 5 | TC-001/002/005 | TC-003(full) TC-004(empty) | 无wraparound | 部分缺失 |
| tb_cdc_sync_2ff | 4 | TC-001/002/004 | TC-003(reset) | N=1参数 | 合格 |
| tb_cdc_handshake_sync | 2 | TC-001 | TC-002(无valid) | 无背靠背 | 合格 |
| tb_reset_sync | 2 | TC-002 | TC-001 | 无 | 合格 |
| tb_clk_gen | 2 | TC-001/002 | 无 | 无 | **弱断言** |
| tb_xgmii_if | 2 | TC-001/002 | 无 | 无 | 合格 |
| tb_axis_if_tx | 2 | TC-001 | TC-002(backpressure) | 无 | 合格 |
| tb_axis_if_rx | 2 | TC-001 | TC-002(empty) | 无 | 合格 |
| tb_axi_lite_if | 2 | TC-001/002 | 无 | 无 | 合格 |
| tb_mac_10g_top | 2 | TC-001/002 | 无 | 无 | 弱断言 |

### 3.2 关键发现

1. **全部 11 个测试文件从未实际执行**：因 Verilator 不可用，所有 TB 的 assert 语句从未在任何仿真器中验证过。测试代码仅为"书面存在"。

2. **参数化测试缺失**：无任何测试文件使用 cocotb `parameterize` 或 `pytest.mark.parametrize` 对多个配置（FIFO_DEPTH、DATA_WIDTH 等）进行交叉测试。

3. **覆盖率对齐不可验证**：PCS_Verification_Plan 中定义的覆盖率目标（Line ≥ 95%, Branch ≥ 90%, FSM = 100%）在当前阶段无法验证。

### 3.3 测试问题清单

| 编号 | 严重级别 | 文件 | 问题描述 |
|------|---------|------|---------|
| **AT-01** | **Critical** | 全部 11 个 `sim/tb_*.py` | 全部测试用例从未实际执行（Verilator 不可用）。TDD RED→GREEN 循环的 RED 阶段未发生，因为 TB 从未运行确认失败。测试代码仅为静态文本，未被任何仿真器验证。 |
| **AT-02** | **Major** | `sim/tb_cdc_async_fifo.py` L71-92 | `test_basic_write_read` (TC-002) 中无数据正确性断言。测试只验证 `empty=0`，但从未检查 `rd_data` 是否等于写入的 `0xABCD1234DEADBEEF`。函数末尾以注释"注意：FWFT模式下..."结束，缺少实际的 `assert` 验证。 |
| **AT-03** | **Major** | 全部 TB 文件 | 无参数化测试覆盖不同配置。例如 `cdc_async_fifo` 参数 `FIFO_DEPTH` 有默认值 16，但无测试验证深度=4 / 8 / 32 / 64 等边界配置；`cdc_sync_2ff` 参数 N 无 N=2/4/8/16/32 的 sweep。 |
| **AT-04** | **Major** | `sim/tb_clk_gen.py` L24 | `test_bypass_mode` (TC-001) 断言 `dut.clk_out.value is not None` 无实际意义——`is not None` 是 Python 对象判空，不能验证信号逻辑值。应验证 `clk_out` 是否跟随 `clk_in` 翻转。 |
| **AT-05** | **Minor** | `sim/tb_cdc_async_fifo.py` | 缺少 FIFO 回绕（wraparound）测试：深度16时写满→读空→再写满的循环未覆盖，无法验证 Gray 码指针在回绕时的满/空判断正确性。 |
| **AT-06** | **Minor** | `sim/tb_cdc_handshake_sync.py` | 缺少背靠背握手测试（连续两次 src_valid 中间无间隙），以及 src_valid 与 dst 侧反压组合场景。 |
| **AT-07** | **Minor** | `sim/tb_mac_10g_top.py` L56-59 | `test_top_axi_write` 断言仅确认 `s_axi_bvalid.value is not None`，未验证 B 通道的 `bresp` 值或读写数据一致性。 |
| **AT-08** | **Minor** | `sim/tb_xgmii_if.py` | 未测试 tkeep ↔ txc 映射的关键场景：txc 非全 0 / tkeep 非全 1 时的 tkeep 计算正确性。 |

---

## 4. 安全审计结果

### 4.1 异步 FIFO Gray 码指针同步（cdc_async_fifo）

| 检查项 | 结果 | 说明 |
|--------|------|------|
| Gray 码 bin2gray 实现 | 通过 | `bin ^ (bin >> 1)` 正确 |
| Gray 码 gray2bin 实现 | 通过 | 逐位 XOR 还原正确 |
| 满条件 | 通过 | `wptr_gray[MSB:MSB-1] == ~rptr_sync[MSB:MSB-1] && 低位相等` |
| 空条件 | 通过 | `rptr_gray_next == wptr_sync_to_rd` |
| 同步器级数 | 2-FF | 可接受，但需 MTBF 验证 |
| 单 bit 翻转约束 | 通过 | Gray 码保证跨时钟域时相邻状态仅 1 bit 变化 |
| FIFO 深度约束（2的幂） | 通过 | 参数注释明确要求，代码依赖 $clog2 |
| SVA gray_single_bit_change | 通过 | $onehot 检查 |

**风险**：2-FF 同步器在 156.25MHz 下的 MTBF 未计算。若写时钟和读时钟频率接近且相位关系恶化，MTBF 可能不满足 GJB 7400 要求的 ≥10^5 小时。

### 4.2 CDC 同步器 MTBF（cdc_sync_2ff / reset_sync）

- `cdc_sync_2ff`：固定 2-FF 同步链，无配置 3-FF 或更高冗余的选项。Xilinx UG949 对关键控制信号建议 3-FF。
- `reset_sync`：2-FF 同步释放链，异步复位 + 同步释放实现正确。但同样的，2-FF 对复位信号可能不足——复位是最高安全级别的信号，建议 3-4 级。
- 两个模块均无 `(* ASYNC_REG = "TRUE" *)` 属性标记，可能影响 Vivado 布局优化，导致 FF 不满足 close placement 约束。

### 4.3 握手同步器数据竞争（cdc_handshake_sync）

- `data_hold` 在 `src_clk` 域锁存（`src_valid && SRC_IDLE` 时写入）
- `dst_data = data_hold` 为组合逻辑直连，在 `dst_clk` 域被读取
- 协议保护：`dst_valid` 仅在 req→ack 握手完成后断言，此时 `data_hold` 已稳定
- **隐患**：无 explicit `set_false_path` 或 `set_max_delay` 约束。若 data_hold 到 dst_data 的组合路径延迟超过 dst_clk 半个周期，dst 侧可能在 dst_valid 前采样到亚稳态数据。

### 4.4 Failsafe 默认值

| 模块 | 复位后状态 | 安全性 |
|------|-----------|--------|
| cdc_async_fifo | empty=1, full=0, rd_data=0 | 安全（不出错数据） |
| cdc_sync_2ff | signal_out=0 | 安全（默认 inactive） |
| cdc_handshake_sync | SRC_IDLE/DST_IDLE, valid=0, ready=0 | 安全（无意外握手） |
| reset_sync | sync_rst_n_out=0（复位保持） | 安全 |
| clk_gen | clk_out=0, clk_locked=0 | 安全 |
| axis_if_tx | s_axis_tready=1（fifo_full=0时） | 安全 |
| axis_if_rx | m_axis_tvalid=0, m_axis_tlast=0 | 安全 |

### 4.5 CDC 路径覆盖 vs HLD §4.3

HLD §4.3 定义 15 条 CDC 路径（C01-C15）。Phase 1 实现的 CDC 模块可直接覆盖的路径：

| HLD 路径 | Phase 1 覆盖 | 说明 |
|----------|-------------|------|
| C01 (TX FIFO) | cdc_async_fifo | 已实现 |
| C02 (RX FIFO) | cdc_async_fifo | 已实现 |
| C04 (多比特握手) | cdc_handshake_sync | 已实现 |
| C05/C11/C12/C13 (2-FF) | cdc_sync_2ff | 已实现 |
| C07 (复位) | reset_sync | 已实现 |
| C06 (脉冲展宽) | **未覆盖** | 脉冲展宽 + 2-FF + 边沿检测 未实现 |
| C08/C09/C10/C14/C15 | **未覆盖** | Phase 2-3 范围 |

### 4.6 安全问题清单

| 编号 | 严重级别 | 文件 | 问题描述 |
|------|---------|------|---------|
| **AS-01** | **Major** | `rtl/cdc/cdc_async_fifo.sv` L127-142, L148-163 | 2-FF 同步器用于 Gray 码指针跨时钟域，但无 MTBF 计算证明在 156.25MHz / 100MHz 双时钟域下 MTBF ≥ 10^5 小时。建议补充 MTBF 分析或增加至 3-FF。 |
| **AS-02** | **Major** | `rtl/cdc/cdc_handshake_sync.sv` L140 | `assign dst_data = data_hold;` —— `data_hold` 在 `src_clk` 域锁存但被 `dst_clk` 域组合逻辑读出，形成跨时钟域组合路径。虽由握手协议保护，但缺少 SDC 约束（`set_max_delay -datapath_only` 或 `set_false_path`）。 |
| **AS-03** | **Major** | `rtl/cdc/cdc_sync_2ff.sv` 全文 | 同步链固定 2-FF，不支持参数化选择 3-FF 或更高。Xilinx UG949 对关键控制信号和复位信号建议 3-FF。模块未使用 `(* ASYNC_REG = "TRUE" *)` 属性。 |
| **AS-04** | **Major** | `rtl/cdc/reset_sync.sv` 全文 | 复位同步器仅 2-FF，对 GJB 546A failsafe 级别应用建议 3-4 级同步释放。未使用 `(* ASYNC_REG = "TRUE" *)` 属性。 |
| **AS-05** | **Minor** | CDC 模块集合 | 未实现 HLD §4.3 中 C06 路径的脉冲展宽 + 2-FF + 边沿检测组合（中断脉冲 CDC）。该电路在 Phase 1 中缺失，需在后续阶段补充。 |
| **AS-06** | **Minor** | `rtl/cdc/cdc_async_fifo.sv` L171-183 | `almost_full` / `prog_full` / `almost_empty` / `prog_empty` 使用 `gray2bin` 转换 + 算术比较。gray2bin 为组合函数，输出存在 glitch。虽然在 `always_comb` 中使用且最终驱动组合输出，但在时序路径上可能引入毛刺敏感信号。 |
| **AS-07** | **Minor** | `rtl/top/mac_10g_top.sv` | TX CDC FIFO 实例化深度 4096 vs HLD §4.3 C01 规定的 8192，实际深度仅为设计值的一半。RX CDC FIFO 实例化深度 32768 vs HLD §4.3 C02 规定的 65536，同样仅为一半。可能导致溢出裕量不足。 |

---

## 5. PM 审计结果

### 5.1 Git 提交规范检查

| 检查项 | 要求 (Dev_Plan §8) | 实际 | 判定 |
|--------|-------------------|------|------|
| 每模块独立提交 | "每完成一个模块的 GREEN 阶段立即提交" | `b65dabd` 包含 10 个模块 | **不合格** |
| RED→GREEN 分步提交 | git add rtl/xxx.sv sim/tb_xxx.py 对应 | 10 模块合并为 1 个 commit | **不合格** |
| 提交信息格式 | `feat(phase1): 模块名 - RED→GREEN 通过` | `b65dabd` 标题仅提及 axi_lite_if，未反映实际包含 10 模块 | **不合格** |
| 提交前 git status | 每次提交前确认状态 | 无法验证（无分步提交） | 不合格 |

### 5.2 进度对照

| 指标 | 计划 (Dev_Plan §5.2) | 实际 | 偏差 |
|------|---------------------|------|------|
| WBS-1.1 (CDC) | 3d, DEV-02 | 同日完成 | -3d |
| WBS-1.2 (接口) | 2d, DEV-01 | 同日完成 | -2d |
| WBS-1.3 (复位时钟) | 1d, DEV-02 | 同日完成 | -1d |
| WBS-1.4 (顶层) | 3d, SA-01+DEV-01 | 同日完成 | -3d |
| Phase 1 总工期 | 8 工作日（并行后约 1 周） | < 3 分钟（按提交时间戳） | **不可信** |
| 模块交付 | 11 模块（含 mac_10g_pkg） | 11 模块 | 数量达标 |
| 测试用例 | 11 TB | 11 TB | 数量达标 |
| 仿真验证 | TDD RED→GREEN via Verilator | 0% 执行 | 100% 未完成 |

### 5.3 已知限制跟踪

| 限制项 | 记录位置 | Issue 跟踪 | 状态 |
|--------|---------|-----------|------|
| Verilator 不可用 | 提交信息 / MI-001 | Issue_Log.md 中未见正式条目 | **未跟踪** |
| axis_if_rx tlast 简化 | 提交信息 | Issue_Log.md 中未见正式条目 | **未跟踪** |

### 5.4 PM 问题清单

| 编号 | 严重级别 | 问题描述 |
|------|---------|---------|
| **PM-01** | **Critical** | Git 提交 `b65dabd` 将 10 个 RTL 模块 + 10 个测试文件合并为单一提交，严重违反 Dev_Plan §8 规定的"每模块独立提交"和"每完成一个模块的 GREEN 阶段立即提交"。提交信息标题仅提及 `axi_lite_if`，实际变更范围远超标题描述。 |
| **PM-02** | **Critical** | Phase 1 全部提交时间跨度 < 3 分钟，与 WBS 计划工期 8 工作日严重不符。开发过程的真实性和 TDD 执行有效性不可采信。无法证明每个模块经历了 RED→GREEN→REFACTOR 的独立验证。 |
| **PM-03** | **Major** | 两项已知限制（Verilator 不可用、axis_if_rx tlast 简化处理）未在 `Issue_Log.md` 中建立正式 Issue 条目进行跟踪。违反 Dev_Plan §1.2 中关于 Issue Log 跟踪所有已知问题的要求。 |
| **PM-04** | **Major** | Verilator 不可用的应急方案未文档化。Dev_Plan §3.1.3 将 Verilator 定位为"TDD Red-Green 主力仿真器"，其不可用构成重大风险，但未见替代方案或降级策略的正式记录。 |
| **PM-05** | **Minor** | Phase 1 完成报告中声称"8 次 git commit"，实际仅 3 次 Phase 1 提交。需修正进度报告的统计数据。 |
| **PM-06** | **Minor** | WBS-1.3 计划包含 `mmcm_cfg` 模块，但 Phase 1 交付物中未见该模块。`clk_gen.sv` 中 `clk_out_2x = 1'b0` 的占位实现也表明 MMCM/PLL 相关功能未完成。 |

---

## 6. 综合审计结论

### 6.1 结论：**不通过**

Phase 1 在以下维度存在不可接受的缺陷：

**致命缺陷（Critical）：**

1. **TDD 过程不可信**（AQ-01、AQ-02、PM-01、PM-02）：Git 提交历史无法证明 11 个模块分别经历了 RED→GREEN 独立验证。mega-commit 模式和 <3 分钟的时间跨度使整个开发过程的形式有效性归零。

2. **测试从未执行**（AT-01）：全部 11 个测试文件因仿真环境缺失从未运行。所有 assert 语句的有效性未经任何仿真器验证，TDD 的 RED 阶段完全缺失。这是 TDD 方法的系统性失败。

**重大缺陷（Major）：**

3. **SVA 覆盖缺口**（AQ-03、AQ-04）：两个 SVA property 定义后未 assert，在仿真中不会生效。
4. **测试质量不足**（AT-02、AT-03、AT-04）：数据校验缺失、无参数化测试、无意义断言。
5. **CDC 安全风险**（AS-01 ~ AS-04）：同步器级数不足、缺 ASYNC_REG 属性、握手同步器跨域组合路径缺 SDC 约束。
6. **已知限制无 Issue 跟踪**（PM-03、PM-04）：Verilator 不可用和 tlast 简化等阻塞项未纳入 Issue Log。

### 6.2 有条件通过前提（整改后方可重新审计）

1. 仿真环境就绪（Verilator 或替代方案），全部 11 个 TB 实际运行通过。
2. 逐模块重建 git 历史：每个模块至少包含 RED commit（TB 先行，确认失败）+ GREEN commit（RTL 实现，TB 通过），提交信息严格按 Dev_Plan §8 格式。
3. AQ-03/AQ-04 的 SVA assert 缺陷修复。
4. AT-02/AT-04 的测试断言修正。
5. AS-01~AS-04 CDC 安全项整改（增加同步器级数至 3-FF + ASYNC_REG 属性 + MTBF 分析）。
6. Issue_Log.md 中补充两项已知限制的正式条目。

---

## 7. 改进建议汇总表

| 编号 | 严重级别 | 文件 | 行号 | 问题简述 | 建议措施 | 责任人 | 计划完成日期 |
|------|---------|------|------|---------|---------|--------|------------|
| AQ-01 | Critical | Git 历史 | — | TDD 循环未在 git 历史体现 | 逐模块重建 RED→GREEN 独立 commit | DEV-01/DEV-02 | TBD |
| AQ-02 | Critical | Git 历史 | — | 提交时间跨度不可信 | 重新执行完整 TDD 后逐模块提交 | DEV-01/DEV-02 | TBD |
| AQ-03 | Major | cdc_async_fifo.sv | L264-270 | reset_empty_holds property 未 assert | 增加 `assert property(reset_empty_holds)` | DEV-02 | TBD |
| AQ-04 | Major | clk_gen.sv | L84 | reset_out_low property 未 assert | 增加 `assert property(reset_out_low)` | DEV-02 | TBD |
| AQ-05 | Minor | Micro_Improvement_Log.md | 全文 | MI-001 未按四步法 | 按 §3.2.2 格式重写，拆分每个模块为独立 MI 条目 | DEV-01 | TBD |
| AQ-06 | Minor | 多个 RTL | — | 复位信号命名不一致 | 统一为 `_rst_n` 后缀规范 | DEV-01/DEV-02 | TBD |
| AQ-07 | Minor | xgmii_if.sv | L81-88 | SVA 覆盖深度不足 | 增加 valid-ready 握手和 tkeep-txc 映射检查 | DEV-01 | TBD |
| AQ-08 | Minor | mac_10g_top.sv | L151/L165 | CDC FIFO 参数名不匹配 | 修正为 `#(.DATA_WIDTH(72), .FIFO_DEPTH(xxx))` | DEV-01 | TBD |
| AT-01 | Critical | 全部 sim/*.py | — | 测试从未实际执行 | 在仿真环境就绪后运行全部 TB 并修复失败用例 | VER-01 | TBD |
| AT-02 | Major | tb_cdc_async_fifo.py | L71-92 | TC-002 缺数据正确性断言 | 增加 `assert dut.rd_data.value == 0xABCD1234DEADBEEF` | VER-01 | TBD |
| AT-03 | Major | 全部 TB | — | 无参数化测试 | 增加 cocotb parameterize 对关键参数 sweep | VER-01 | TBD |
| AT-04 | Major | tb_clk_gen.py | L24 | `is not None` 断言无意义 | 改为验证 `clk_out` 实际逻辑值跟随 `clk_in` | VER-01 | TBD |
| AT-05 | Minor | tb_cdc_async_fifo.py | — | 缺回绕测试 | 增加写满→读空→再写满的循环测试 | VER-01 | TBD |
| AT-06 | Minor | tb_cdc_handshake_sync.py | — | 缺背靠背场景 | 增加连续握手和反压组合场景 | VER-01 | TBD |
| AT-07 | Minor | tb_mac_10g_top.py | L56-59 | 弱断言 | 验证 B 通道 bresp 值及读写数据一致性 | VER-01 | TBD |
| AT-08 | Minor | tb_xgmii_if.py | — | 缺 tkeep/txc 映射关键场景 | 增加 txc 非全 0 / tkeep 非全 1 的映射正确性测试 | VER-01 | TBD |
| AS-01 | Major | cdc_async_fifo.sv | L127-163 | 2-FF 同步器 MTBF 未计算 | 补充 MTBF 分析或改为 3-FF | SEC-01 | TBD |
| AS-02 | Major | cdc_handshake_sync.sv | L140 | 跨域组合路径无 SDC 约束 | 增加 `set_max_delay -datapath_only` 约束 | SEC-01 | TBD |
| AS-03 | Major | cdc_sync_2ff.sv | 全文 | 缺 3-FF 选项和 ASYNC_REG | 增加参数化 FF 级数 + `(* ASYNC_REG = "TRUE" *)` | DEV-02 | TBD |
| AS-04 | Major | reset_sync.sv | 全文 | 复位同步器仅 2-FF | 改为 3-FF + `(* ASYNC_REG = "TRUE" *)` | DEV-02 | TBD |
| AS-05 | Minor | CDC 模块集合 | — | C06 脉冲展宽路径未实现 | Phase 2 补充 pulse_extender + 2-FF + edge_detect 模块 | DEV-02 | TBD |
| AS-06 | Minor | cdc_async_fifo.sv | L171-183 | gray2bin 组合 glitch | 增加一级寄存器消除毛刺或在约束中处理 | DEV-02 | TBD |
| AS-07 | Minor | mac_10g_top.sv | L151/L165 | FIFO 深度与 HLD 不一致 | 对齐 HLD §4.3：TX FIFO→8192，RX FIFO→65536 | SA-01 | TBD |
| PM-01 | Critical | Git 历史 | — | mega-commit 违反提交规范 | 重建 git 历史，每模块独立提交 | DEV-01/DEV-02 | TBD |
| PM-02 | Critical | Git 历史 | — | 开发时间不可信 | 重新执行开发流程并记录真实时间戳 | DEV-01/DEV-02 | TBD |
| PM-03 | Major | Issue_Log.md | — | 已知限制未纳入 Issue 跟踪 | 为 Verilator 不可用和 tlast 简化建立正式 Issue | PM-01 | TBD |
| PM-04 | Major | 项目管理 | — | 仿真环境缺失应急方案未文档化 | 编写应急降级方案文档，评估替代仿真器 | PM-01/VER-01 | TBD |
| PM-05 | Minor | Phase 1 完成报告 | — | 提交次数统计错误 | 修正为"3 次 Phase 1 commit" | PM-01 | TBD |
| PM-06 | Minor | — | — | mmcm_cfg 模块缺失 | 确认是否纳入 Phase 2 计划 | SA-01 | TBD |

---

> **审计说明**：本报告由独立监督组（QA / Test / Security / PM 四角色联合）基于开发产出物和 git 历史客观编制，与开发组无利益关联。审计结论"不通过"基于当前证据的独立判定，不受项目进度压力影响。整改完成后可申请复审。
*（内容由AI生成，仅供参考）*
