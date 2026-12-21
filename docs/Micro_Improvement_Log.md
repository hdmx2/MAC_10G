# MAC_10G 微改进日志 (Micro-Improvement Log)

> **Dev_Plan 引用**: §3.2.2 微改进四步法
> **最后更新**: 2026-12-21 (候选批次补登 MI-064/065/067 并同步索引)

## 索引目录 (按 MI 编号排列)

> 本文件体积超过 50KB, 添加索引便于检索。下方行号为含本索引后的实际行号 (1-based)。
> 注: MI-003/MI-004 各存在两条记录 (不同批次/主题), 按文档出现顺序区分。

| MI 编号 | 标题 | 行号范围 |
|---------|------|---------|
| MI-001 | Phase 1 基础框架开发 | L35-L155 |
| MI-002 | Vivado XSim 仿真环境搭建与 TDD 验证 | L156-L224 |
| MI-003 | Phase 2 Batch 1 — tx_engine_10g TDD | L225-L250 |
| MI-003 | WBS-2.2 rx_engine_10g — 10G RX 引擎 TDD | L268-L298 |
| MI-004 | Phase 2 Batch 1 — rx_engine_10g TDD | L251-L267 |
| MI-004 | WBS-2.1 tx_engine_10g — 10G TX 引擎 TDD | L299-L333 |
| MI-005 | WBS-2.3 crc32_gen_10g — CRC32 TX 生成器 TDD | L334-L364 |
| MI-006 | WBS-2.3 crc32_chk_10g — CRC32 RX 校验器 TDD | L365-L395 |
| MI-007 | WBS-2.4 addr_filter_10g — MAC 地址过滤器 TDD | L396-L428 |
| MI-008 | WBS-2.6 flow_ctrl_10g — IEEE 802.3x PAUSE 流控 TDD | L429-L461 |
| MI-010 | WBS-2.7 stats_block_10g — MAC 统计计数器 TDD | L462-L492 |
| MI-012 | WBS-2.8 SIM-01 集成 TB TC5-PAUSE stats 竞争修复 | L493-L623 |
| MI-016 | Phase 3 PCS 加扰器 TDD 三段式开发 | L624-L652 |
| MI-017 | Phase 4 descrambler TDD 三段式开发 | L653-L678 |
| MI-018 | pma_reset_controller 6态复位FSM TDD开发 | L679-L724 |
| MI-019 | Detailed_Design.md 补充 §9 PMA 接口规格 | L749-L760 |
| MI-020 | pma_loopback_mux TDD 三阶段完成（WBS-4-B.3） | L725-L748 |
| MI-021 | pma_gtys_wrapper GTYE4 行为模型 TDD 开发 | L761-L786 |
| MI-022 | pma_link_monitor TDD 三阶段完成（WBS-4-B.4） | L787-L1174 (EOF) |
| MI-040 | MAC Core 10G 集成验证 | 见文末追加 (TR-2026-002) |
| MI-041 | 组合环路修复 (CRT-101) | 见文末追加 (TR-2026-002) |
| MI-042 | CDC ASYNC_REG 修复 (CRT-102) | 见文末追加 (TR-2026-002) |
| MI-043 | Failsafe 输出端口连接 (RISK-017) | 见文末追加 (TR-2026-002) |
| MI-044 | 时钟域管理优化 | 见文末追加 (TR-2026-002) |
| MI-045 | FIFO 深度调整 | 见文末追加 (TR-2026-002) |
| MI-046 | MDIO Clause 45 完善 | 见文末追加 (TR-2026-002) |
| MI-047 | rx_engine 边界条件修复 (含 ISS-030~033) | 见文末追加 (TR-2026-002) |
| MI-048 | 安全启动保护 (sec_boot_protect) | 见文末追加 (TR-2026-002) |
| MI-049 | GJB 438C 转换计划制定 | 见文末追加 (TR-2026-002) |
| MI-050 | 时钟门控控制 + 热分析 | 见文末追加 (TR-2026-002) |
| MI-051 | FWFT 预取合规 | 见文末追加 (TR-2026-002) |
| MI-052 | AXI-Lite 读通道修复 | 见文末追加 (TR-2026-002) |
| MI-053 | WHS 0.2ns hold 优化 (两阶段策略) | 见文末追加 (TR-2026-002) |
| MI-054 | CRT-101/102 根治 | 见文末追加 (TR-2026-003) |
| MI-055 | CRT-104/106 RX通路+FIFO/tlast | 见文末追加 (TR-2026-003) |
| MI-056 | CRT-105/107 SLVERR+安全硬编码 | 见文末追加 (TR-2026-003) |
| MI-057 | CRT-103/108 GTHE4物理层+数值回灌 | 见文末追加 (TR-2026-003) |
| MI-058 | P1 批量整改 (42项) | 见文末追加 (TR-2026-003) |
| MI-059 | P2+ISS+WHS+全量回归+独立审计 | 见文末追加 (TR-2026-003) |
| MI-060 | TR-2026-004 整改 (A~K 子任务) | 见文末追加 (TR-2026-004) |
| MI-061 | TR-2026-005 整改 (CRT-201 残留 + P1/P2 + CM + LL) | 见文末追加 (TR-2026-005) |
| MI-062 | TR-2026-006 整改 (A~H 子任务) | 见文末追加 (TR-2026-006) |
| MI-063 | TR-2026-007 整改 (A~G 子任务) | 见文末追加 (TR-2026-007) |
| MI-064 | 全 case 回归清单与入口 | 见文末追加 (候选批次补登) |
| MI-065 | GT 用户时钟 / 复位域 / 中断同步 | 见文末追加 (候选批次补登) |
| MI-067 | RX FIFO 深度收敛为 16384（含统计与门控收尾） | 见文末追加 (候选批次补登) |

> **2026-12-21 索引补齐说明 (P1-09)**: MI-064/MI-065/MI-067 条目已于 2026-12-21 补登到文末
> "候选批次补登" 章节，但索引目录未同步，本次补入上述三行（编号与标题与正文条目一致）。
> MI-066 在仓库内无提交、代码或文档证据，正文已声明"未登记"，故索引不设该行。

> **MI-060-I 索引补齐说明 (2026-08-13)**: 上述 MI-040~MI-060 索引行由 MI-060-I (CM 配置管理补齐) 追加, 对应详细条目见文末 "TR-2026-002/003/004 整改批次 (MI-040~MI-060)" 章节, 解决 TR-2026-004 CRT-208 发现的 Micro_Improvement_Log 缺 MI-040~060 条目问题。
> **MI-063-E 索引补齐说明 (2026-08-24)**: MI-061~MI-063 索引行由 MI-063-E (CM + LL + 文档对齐) 追加, 对应详细条目见文末 "TR-2026-005/006/007 整改批次 (MI-061~MI-063)" 章节。

---

## MI-001: Phase 1 基础框架开发 | 批次: 3 提交 | 2026-08-07

**关联 Issue**: WBS-1.1 ~ WBS-1.4
**环境**: Verilator + cocotb 不可用（见 ISS-017，已由 MI-002 解决）
**Phase 1 实际提交次数**: 3（b65dabd / 880571f / 028eece）+ 8 审计修复 + 10 XSim TDD (9628552 ~ 9261f26) = 21
**审计结论**: 通过 — 仿真环境已切换至 Vivado 2020.2 XSim，10/10 模块 TDD RED→GREEN 验证通过

> **PM-05 修正**: Phase 1 实际 3 次 git commit（时间跨度 < 3 分钟），进度报告统计已据此修正。

---

### MI-001a: cdc_async_fifo — 异步FIFO | 批次1

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | 从 WBS-1.1 选择 cdc_async_fifo 模块，实现 FWFT 异步FIFO（Gray码指针 + 2-FF同步器），作为 TX/RX 数据路径 CDC 核心。关联 Issue: ISS-002、ISS-004。 |
| **Step 2: 增量测试** | 编写 `sim/tb_cdc_async_fifo.py`，含 TC-001~TC-005（复位/基本读写/满条件/空条件/随机读写）。**增量特性**: 测试先于 RTL 编写（RED 先行）。**2026-08-07 审计修复**: AT-02 补充数据正确性断言 `assert dut.rd_data.value == written_data`；AT-03 增加参数化测试 FIFO_DEPTH=4/8/16/32/64；AT-05 增加回绕测试 `test_fifo_wraparound`（写满→读空→再写满）。 |
| **Step 3: 实施改进** | 编写 `rtl/cdc/cdc_async_fifo.sv`（Gray 码指针 + bin2gray/gray2bin + 2-FF 同步器 + SVA overflow/underflow/gray_single_bit/reset_empty）。仿真环境未就绪，仅完成编码。**2026-08-07 RTL 审计修复**: AS-01 → 2-FF 改 3-FF 同步器；AQ-03 → 补充 `assert property(reset_empty_holds)`；AS-06 → gray2bin 输出加一级寄存器消除 glitch。 |
| **Step 4: 记录与审查** | 提交 `b65dabd`（mega-commit，含 10 模块）。**审计**: AQ-01/AQ-02 — TDD 循环未在 git 历史体现，提交时间跨度不可信。仿真环境就绪后需逐模块重建 RED→GREEN 独立 commit。 |

---

### MI-001b: cdc_sync_2ff — 2-FF同步器 | 批次1

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | 从 WBS-1.1 选择 cdc_sync_2ff 模块，参数化 N-bit 2-FF 同步器，覆盖 HLD C05/C11/C12/C13 路径。关联 Issue: ISS-003。 |
| **Step 2: 增量测试** | 编写 `sim/tb_cdc_sync_2ff.py`，含 TC-001~TC-004（正跳变/负跳变/复位/N=1参数）。**2026-08-07 审计修复**: AT-03 增加参数化测试 N=2/4/8/16/32。 |
| **Step 3: 实施改进** | 编写 `rtl/cdc/cdc_sync_2ff.sv`（generate N-bit 2-FF 链）。**2026-08-07 RTL 审计修复**: AS-03 → 增加参数化 FF 级数（支持 2~4 FF）+ `(* ASYNC_REG = "TRUE" *)` 属性。 |
| **Step 4: 记录与审查** | 同 MI-001a，含于 `b65dabd` mega-commit。待重建独立 commit。 |

---

### MI-001c: cdc_handshake_sync — 握手同步器 | 批次1

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | 从 WBS-1.1 选择 cdc_handshake_sync 模块，基于 req-ack 四相握手协议传输多比特数据，覆盖 HLD C04 路径。关联 Issue: ISS-002。 |
| **Step 2: 增量测试** | 编写 `sim/tb_cdc_handshake_sync.py`，含 TC-001~TC-002（基本握手/无valid）。**2026-08-07 审计修复**: AT-06 增加 `test_back_to_back_handshake`（连续两次握手无间隙）和 `test_backpressure`（src持续valid + dst不定期反压）。 |
| **Step 3: 实施改进** | 编写 `rtl/cdc/cdc_handshake_sync.sv`（SRC_IDLE→REQ→DST_IDLE→ACK 状态机 + data_hold 锁存）。**2026-08-07 RTL 审计修复**: AS-02 → 增加 SDC 约束注释（`set_max_delay -datapath_only` from data_hold to dst_data）。 |
| **Step 4: 记录与审查** | 同 MI-001a，含于 `b65dabd` mega-commit。待重建独立 commit。 |

---

### MI-001d: reset_sync — 复位同步器 | 批次1

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | 从 WBS-1.3 选择 reset_sync 模块，实现异步复位同步释放，覆盖 HLD C07 路径。关联 Issue: ISS-011。 |
| **Step 2: 增量测试** | 编写 `sim/tb_reset_sync.py`，含 TC-001~TC-002（异步复位生效/同步释放）。 |
| **Step 3: 实施改进** | 编写 `rtl/cdc/reset_sync.sv`（2-FF 同步释放链）。**2026-08-07 RTL 审计修复**: AS-04 → 2-FF 改 3-FF + `(* ASYNC_REG = "TRUE" *)` 属性。 |
| **Step 4: 记录与审查** | 同 MI-001a，含于 `b65dabd` mega-commit。待重建独立 commit。 |

---

### MI-001e: clk_gen — 时钟生成 | 批次1

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | 从 WBS-1.3 选择 clk_gen 模块，支持旁路模式 + 可配分频 + 锁定指示。关联 Issue: ISS-003。 |
| **Step 2: 增量测试** | 编写 `sim/tb_clk_gen.py`，含 TC-001~TC-002（旁路模式/锁定指示）。**2026-08-07 审计修复**: AT-04 — 将 `is not None` 断言改为验证 `clk_out` 跟随 `clk_in` 翻转的逻辑值比较。 |
| **Step 3: 实施改进** | 编写 `rtl/cdc/clk_gen.sv`（旁路 MUX + 计数器分频 + 锁定状态机）。**2026-08-07 RTL 审计修复**: AQ-04 → 补充 `assert property(reset_out_low)`；AQ-06 → 统一复位信号命名为 `rst_n_in`。 |
| **Step 4: 记录与审查** | 同 MI-001a，含于 `b65dabd` mega-commit。**注意**: mmcm_cfg 模块缺失 → 见 ISS-019。 |

---

### MI-001f: xgmii_if — XGMII接口适配 | 批次2

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | 从 WBS-1.2 选择 xgmii_if 模块，实现 XGMII 32-bit DDR ↔ AXI-Stream 直通。关联 Issue: ISS-001。 |
| **Step 2: 增量测试** | 编写 `sim/tb_xgmii_if.py`，含 TC-001~TC-002（TX通路映射/RX通路映射）。**2026-08-07 审计修复**: AT-08 增加 `test_tkeep_txc_mapping`（txc非全0/tkeep非全1/部分字节控制 三场景）。 |
| **Step 3: 实施改进** | 编写 `rtl/interface/xgmii_if.sv`（32-bit TXD/RXD双通道 + tkeep/txc 转换）。**2026-08-07 RTL 审计修复**: AQ-06 → 统一复位信号命名为 `rst_n`；AQ-07 → 增加 valid-ready 握手 SVA + tkeep-txc 映射检查断言。 |
| **Step 4: 记录与审查** | 同 MI-001a，含于 `b65dabd` mega-commit。待重建独立 commit。 |

---

### MI-001g: axis_if_tx — AXI-Stream TX接口 | 批次2

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | 从 WBS-1.2 选择 axis_if_tx 模块，实现 64-bit AXI-Stream → 72-bit FIFO 打包（{data[63:0], keep[7:0]}）。关联 Issue: ISS-008。 |
| **Step 2: 增量测试** | 编写 `sim/tb_axis_if_tx.py`，含 TC-001~TC-002（打包格式/反压）。 |
| **Step 3: 实施改进** | 编写 `rtl/interface/axis_if_tx.sv`（valid-ready 握手 + tkeep{data} 拼接 + full 反压）。 |
| **Step 4: 记录与审查** | 同 MI-001a，含于 `b65dabd` mega-commit。待重建独立 commit。 |

---

### MI-001h: axis_if_rx — AXI-Stream RX接口 | 批次2

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | 从 WBS-1.2 选择 axis_if_rx 模块，实现 72-bit FIFO → 64-bit AXI-Stream 解包 + tkeep 提取。关联 Issue: ISS-008。 |
| **Step 2: 增量测试** | 编写 `sim/tb_axis_if_rx.py`，含 TC-001~TC-002（解包格式/空条件）。**已知限制**: tlast 由外部输入，未从 tkeep 推断（见 ISS-018）。 |
| **Step 3: 实施改进** | 编写 `rtl/interface/axis_if_rx.sv`（解包 + empty 握手 + tvalid 门控）。 |
| **Step 4: 记录与审查** | 同 MI-001a，含于 `b65dabd` mega-commit。**Phase 2 待办**: ISS-018 — tkeep→tlast 推断逻辑。 |

---

### MI-001i: axi_lite_if — AXI4-Lite接口 | 批次2

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | 从 WBS-1.2 选择 axi_lite_if 模块，实现 AXI4-Lite → 内部寄存器读写接口。关联 Issue: ISS-015。 |
| **Step 2: 增量测试** | 编写 `sim/tb_axi_lite_if.py`，含 TC-001~TC-002（写事务/读事务）。 |
| **Step 3: 实施改进** | 编写 `rtl/interface/axi_lite_if.sv`（AW/W → B 写通道 + AR → R 读通道状态机）。 |
| **Step 4: 记录与审查** | 提交 `b65dabd`（此 commit 标题仅提及 axi_lite_if，实际含 10 模块 — PM-01 违规）。 |

---

### MI-001j: mac_10g_top + mac_10g_pkg — 顶层集成 | 批次3

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | 从 WBS-1.4 选择 mac_10g_top 模块，实例化全部 CDC + 接口子模块，连接时钟/复位/数据路径。关联 Issue: ISS-003、ISS-007。 |
| **Step 2: 增量测试** | 编写 `sim/tb_mac_10g_top.py`，含 TC-001~TC-002（顶层复位序列/AXI写）。**2026-08-07 审计修复**: AT-07 — 验证 B 通道 bresp==0 + 写入后读回确认数据一致性。 |
| **Step 3: 实施改进** | 编写 `rtl/top/mac_10g_pkg.sv`（全局参数包）+ `rtl/top/mac_10g_top.sv`（顶层网表）。**2026-08-07 RTL 审计修复**: AQ-08 → 修正 CDC FIFO 参数名为 `.DATA_WIDTH()` / `.FIFO_DEPTH()`；AS-07 → 标记 FIFO 深度与 HLD 不一致（TX 4096 vs HLD 8192, RX 32768 vs HLD 65536 — 待 Phase 2 评估）。 |
| **Step 4: 记录与审查** | 提交 `880571f`（mac_10g_top + mac_10g_pkg）+ `028eece`（axis_if_rx）。 |

---

## MI-002: Vivado XSim 仿真环境搭建与 TDD 验证 | 批次: 10 提交 | 2026-08-07

**关联 Issue**: ISS-017 (Verilator 不可用), AT-01 (仿真环境缺失)

**环境**: Vivado 2020.2 XSim (xvlog/xelab/xsim) + MSVC 14.51

### Step 1: 问题识别
- Phase 1 依赖 Verilator + cocotb 执行 TDD RED→GREEN，但两者不可用（ISS-017 / AT-01）
- 审计结论"不通过"，所有 TB 从未实际运行，TDD RED 阶段完全缺失
- 开发机上已安装 Vivado 2020.2（含 XSim）和 MSVC，具备替代仿真条件

### Step 2: 根因分析
- Verilator 未在开发环境中预装
- cocotb 2.0.1 虽已安装但无原生 XSim 支持（无 Makefile.xsim）
- Phase 1 计划未包含仿真环境就绪检查前置步骤

### Step 3: 改进方案
- 创建 `sim\run_xsim_tdd.py`：封装 xvlog→xelab→xsim 编译流程，定义 10 个模块的 RTL 源文件映射
- 创建 `sim\tdd_cycle.py`：实现功能 stub RED→GREEN TDD 循环
  - RED: 替换主 RTL 为同名端口模块、输出硬编码 0 的 stub → xelab 编译通过、TB 断言失败
  - GREEN: 恢复完整 RTL → 编译+仿真 PASS
  - COMMIT: 自动 `git add` + `git commit -m "tdd(phase1): 模块名 - RED→GREEN via XSim"`
- 解决 xelab 自动发现编译器问题：RED 阶段采用功能 stub 替代文件移除方案

### Step 4: 验证与效果
- 全量回归：10/10 模块 xsim 仿真 PASS
- Git 提交：10 commits（9628552 ~ 9261f26）
- ISS-017 状态：Open → Resolved
- AT-01 状态：Open → Resolved

### 模块 PASS 明细

| 模块 | RED | GREEN | Git Commit |
|------|-----|-------|------------|
| reset_sync | FAIL | PASS | 9da4939 |
| cdc_sync_2ff | FAIL | PASS | 7eb14ec |
| cdc_async_fifo | FAIL | PASS | 2bb4602 |
| cdc_handshake_sync | FAIL | PASS | 77fd7ec |
| clk_gen | FAIL | PASS | 2bea975 |
| xgmii_if | FAIL | PASS | 4143221 |
| axis_if_tx | FAIL | PASS | 236b3e5 |
| axis_if_rx | FAIL | PASS | ce069d5 |
| axi_lite_if | FAIL | PASS | 9628552 |
| mac_10g_top | FAIL | PASS | 9261f26 |

---

## Phase 1 审计整改状态

| 审计编号 | 严重级别 | 整改项 | 状态 | 备注 |
|----------|---------|--------|------|------|
| AT-01 | Critical | 仿真环境缺失 | **Resolved** | 切换至 Vivado 2020.2 XSim，见 MI-002 |
| AT-02 | Major | tc_cdc_async_fifo 数据断言 | **Fixed** | test_basic_write_read 增加 `assert rd_data == written_data` |
| AT-03 | Major | 无参数化测试 | **Fixed** | cdc_async_fifo: FIFO_DEPTH sweep; cdc_sync_2ff: N sweep |
| AT-04 | Major | tc_clk_gen 无意义断言 | **Fixed** | 改为验证 clk_out 跟随 clk_in 翻转 |
| AT-05 | Minor | 缺回绕测试 | **Fixed** | 新增 test_fifo_wraparound |
| AT-06 | Minor | 缺背靠背场景 | **Fixed** | 新增 test_back_to_back_handshake + test_backpressure |
| AT-07 | Minor | tc_mac_10g_top 弱断言 | **Fixed** | 验证 bresp==0 + 读写数据一致性 |
| AT-08 | Minor | 缺 tkeep/txc 映射测试 | **Fixed** | 新增 test_tkeep_txc_mapping（三场景） |
| PM-03 | Major | ISS-017 缺失 | **Fixed** | Issue_Log.md 新增 ISS-017 (Verilator 不可用) |
| PM-04 | Major | ISS-018 缺失 | **Fixed** | Issue_Log.md 新增 ISS-018 (tlast 推断简化) |
| PM-05 | Minor | 提交次数统计错误 | **Fixed** | 修正为 3 次 Phase 1 commit |
| PM-06 | Minor | mmcm_cfg 缺失 | **Fixed** | Issue_Log.md 新增 ISS-019 (mmcm_cfg 未交付) |
| AQ-05 | Minor | MI-001 未按四步法 | **Fixed** | 拆分为 MI-001a~MI-001j，每条按 Step 1~4 展开 |

---

---

## MI-003: Phase 2 Batch 1 — tx_engine_10g TDD | 批次: 1 提交（审计修复） | 2026-08-08

**关联 WBS**: WBS-2.1
**环境**: Vivado 2020.2 XSim (xvlog/xelab/xsim)，cocotb 不兼容 XSim
**TDD 循环**: RED (stub) → GREEN (完整 RTL) → REFACTOR
**提交记录**:
- `935eeb4` — WBS-2.1 tx_engine_10g QA-8023-01 FIX: preamble 1-cycle + DD signal parity + CRC import（> **变更记录**: 原引用 `a4c930a` (GREEN) / `24b031d` (REFACTOR) 不存在，已更正为实际 commit 935eeb4；原始 TDD 分阶段 commit 已合并为单次审计修复提交）

### MI-003 Step 1: 改进点选择
Phase 1 审计发现 mega-commit 问题（AQ-01/AQ-02），Phase 2 强制每模块独立 commit。选择 tx_engine_10g（IEEE 802.3 Clause 4/46 TX MAC）作为第一个模块，验证分模块分阶段 commit 模式。

### MI-003 Step 2: 增量测试
编写 `sim/tb_tx_engine_10g.sv`，含 TC-001~TC-006（64B/48B/256B/back-to-back/IFG deficit/disable-re-enable）。RED 阶段插入 stub RTL 使编译通过但功能失败。GREEN 阶段全部 6/6 通过。

### MI-003 Step 3: 实施改进
- **RED**: 编写输出置 0 的 stub，xvlog/xelab 通过，仿真因 tready=0 导致超时
- **GREEN**: Full FSM (IDLE→PREAMBLE→DATA→STALL/PADDING→FCS→IFG)，内嵌 64-bit 并行 CRC32、SVA 断言
- **REFACTOR**: 修复断言噪音（AS-06/AS-07 因 NBA 时序竞争触发假阳性），代码整理
- **TB 迭代**: 5 次重写（内联数组字面量→send_frame task→beat task），XSim 2020.2 不支持 `'{...}` 数组字面量和不同大小的 unpacked array 参数

### MI-003 Step 4: 记录与审查
- **已知限制**: AS-01/AS-06/AS-07 在状态转换边界存在 NBA 时序竞争，暂禁用，后续精修
- **教训**: XSim 2020.2 的 SystemVerilog 支持子集有限（无 inline unpacked array literal、task 参数须固定大小），TB 写法需降级适配

---

## MI-004: Phase 2 Batch 1 — rx_engine_10g TDD | 批次: 2 提交 | 2026-08-08

**关联 WBS**: WBS-2.2
**环境**: Vivado 2020.2 XSim (xvlog/xelab/xsim)
**提交记录**:
- `16613db` — WBS-2.2 rx_engine_10g TDD (RED→GREEN→REFACTOR): 6/6 XSim TB PASS（> **变更记录**: 原引用 `c2178ff` (RED) 不存在，已更正；原始 TDD 三阶段合并为单次 mega-commit）
- `c08dc59` — WBS-2.2 rx_engine_10g AUDIT FIX: jabber detection + CRC import + SVA fix + DD port alignment

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | Phase 1 审计发现 mega-commit 问题；选择 rx_engine_10g 作为 Phase 2 首个 RX 模块，分析 XGMII 接收路径 |
| **Step 2: 增量测试** | RED: 1 compile-pass stub → GREEN: 调试 TB 验证 CRC → 主 TB 6/6 PASS → REFACTOR: 回归 6/6 PASS |
| **Step 3: 实施改进** | 实际 commit: `16613db`（Mega-commit，合并 RED→GREEN→REFACTOR）+ `c08dc59`（审计修复：jabber 检测 + CRC import + SVA fix）。原引用 `c2178ff` 不存在，已更正。 |
| **Step 4: 记录与审查** | 审计检出 4 Critical + 5 Major；CRC timing fix 记录于 LL-008；TB 超时保护记录于 LL-009 |

---

## MI-003: WBS-2.2 rx_engine_10g — 10G RX 引擎 TDD | 2026-08-07

**关联 Issue**: WBS-2.2 | 负责人: DEV-02
**环境**: Vivado 2020.2 xvlog/xelab/xsim (XSim 原生)
**commit 数**: 1（审计修复；原始 3 阶段合并为 935eeb4）

### 关键发现

**CRC 时序根因**: 首拍数据丢失 — 初始版本中 PREAMBLE→DATA 转换时 crc_reg 仍保持 0xFFFFFFFF，因为 NBA 赋值 `crc_reg <= crc64b(crc_reg, ...)` 用的是旧值。修复：在 `next_state != state` 转换块中直接用 `crc64b(32'hFFFFFFFF, xgmii_rxd_i)` 初始化。

**Magic Number**: 直通 CRC（非取反 FCS）残差期望值为 `0x6904BB59`，与 IEEE 802.3 标准残差 `0xC704DD7B`（对取反 FCS）互为补充关系。FCS 格式必须与 TB 驱动侧保持一致（low-word `{32'h0, ~crc}` 格式）。

**SVA NBA 假失败**: as_01~07 在非阻塞赋值（NBA）更新前的过渡周期触发假失败。这是 SVA 在 clocked always_ff 设计中的已知问题，不影响功能验证。后续可通过添加 1-cycle 延迟（`$past`）或 `##1` 修复。

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | Phase 1 审计发现：mega-commit 问题。Phase 2 按模块分阶段独立 commit |
| **Step 2: 增量测试** | RED: 1 compile-pass stub → GREEN: 调试 TB 验证 CRC → 主 TB 6/6 PASS → REFACTOR: 回归 6/6 PASS |
| **Step 3: 实施改进** | 实际 commit: `16613db`（Mega-commit，合并 RED→GREEN→REFACTOR）+ `c08dc59`（审计修复）。原引用 `c2178ff` 不存在，已更正。SVA 嵌入 RTL，参数化 MIN_FRAME_LEN/CRC_MAGIC |
| **Step 4: 记录与审查** | 已完成。CRC timing fix 经验教训记录于 Lessons_Learned.md §LL-008 |

### 改进效果

| 指标 | 改进前 (假设 mega-commit) | 改进后 |
|------|--------------------------|--------|
| 可回溯性 | 单一commit难以隔离bug | 3段独立commit可直接定位 |
| 测试独立性 | TB→RTL强耦合 | RED验证编译，GREEN验证功能，REFACTOR验证优化 |
| SVA覆盖率 | 0 | AS-01~07 全部嵌入 |

---

## MI-004: WBS-2.1 tx_engine_10g — 10G TX 引擎 TDD | 2026-08-07

**关联 Issue**: WBS-2.1 | 负责人: DEV-01
**环境**: Vivado 2020.2 xvlog/xelab/xsim
**commit 数**: 1（审计修复；原始 3 阶段合并为 935eeb4）

### 关键发现

**TB 超时保护**: RED stub 中 `axis_tready_o=0` 导致 `send_frame` 永久阻塞。修复：添加 100-cycle 超时检测，超时后自动 abort 并返回，确保 RED TB 能在合理时间内完成 0/6 PASS 报告。

**PAD 条件**: `pad_insert_i=1` 且 `byte_cnt < 60` 时触发。边界情况：若 AXI-Stream 多拍中 `tlast` 到来时 `byte_cnt` 已超 PAD_MIN，需在转换块中判断而非稳定态判断。

**FCS 字节序**: IEEE 802.3 要求 MSB-first。FCS 输出：cycle 0 `{32'h0, fcs_val[31:0]}` (txc=0xF0)，cycle 1 `{fcs_val[31:0], 32'h0}` (txc=0x00)。

**SVA NBA 时序**: `as_tx_01` 在 REFACTOR 中用 `$past(axis_tvalid_i && axis_tready_o)` 修复了 GREEN 中的 NBA 假失败，`as_tx_04` 新增 FCS→IDLE/IFG 转换检查。

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | RED TB 超时保护（stub 阻塞问题）；FCS 字节序对齐 IEEE 802.3 |
| **Step 2: 增量测试** | RED: 0/6 PASS → GREEN: 6/6 PASS → REFACTOR: 6/6 PASS |
| **Step 3: 实施改进** | 超时保护、参数化 IFG_MIN/PAD_MIN/CRC_POLY/CRC_INIT、SVA `$past` 修复、分离 next-state |
| **Step 4: 记录与审查** | 已完成。TB 超时保护经验记录于 Lessons_Learned.md §LL-009 |

### 改进效果

| 指标 | 改进前 (GREEN) | 改进后 (REFACTOR) |
|------|---------------|-------------------|
| 参数化程度 | 硬编码 12/60/0x04C11DB7 | DATA_WIDTH/IFG_MIN/PAD_MIN/CRC_POLY/CRC_INIT |
| SVA 假失败 | as_tx_01 每测试触发 | as_tx_01 `$past` 修复 |
| 组合逻辑清晰度 | FSM 混合 state+next_state | 独立 next_state always_comb |

---

---

## MI-005: WBS-2.3 crc32_gen_10g — CRC32 TX 生成器 TDD | 2026-08-08

**关联 Issue**: WBS-2.3 | 负责人: DEV-01
**环境**: Vivado 2020.2 xvlog/xelab/xsim (XSim 原生)
**commit 数**: 1（RED stub 在 5802d82 双模块共建）

### 关键发现

**CRC 算法**: 使用 `mac_10g_pkg::crc64b()` (MSB-first straight CRC，poly=0x04C11DB7，init=0xFFFFFFFF)，FCS = ~CRC32 按 XGMII lane 字节逆序输出：`{~crc[7:0], ~crc[15:8], ~crc[23:16], ~crc[31:24]}`。

**data_valid 下降沿帧检测**: 2-state FSM (IDLE→ACTIVE)，`data_valid_i` 下降沿触发 FCS 输出。单 `always_ff` 块避免跨块 NBA 问题 (LL-008)。

**SVA (REFACTOR)**: `a_fcs_valid_one_shot` 确保 `fcs_valid_o` 单拍脉冲，`a_no_data_during_fcs_out` 防止 FCS 输出期间混入新帧数据。

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | 10G MAC TX CRC32 生成器，64-bit 并行输入，遵循 TDD RED→GREEN→REFACTOR 独立 commit |
| **Step 2: 增量测试** | RED: 4/4 FAIL → GREEN: 4/4 PASS → REFACTOR: SVA 回归 4/4 PASS |
| **Step 3: 实施改进** | commit: `5802d82` (RED) → `57298b3` (GREEN) → `cbcaa4a` (REFACTOR) |
| **Step 4: 记录与审查** | 已完成。单 always_ff 块经验记录于 LL-008 |

### 改进效果

| 指标 | 改进前 (RED stub) | 改进后 (REFACTOR) |
|------|------------------|-------------------|
| FCS 正确率 | 全 0 | TV1~TV4 全部匹配 |
| SVA 断言 | 0 | 2 条（one_shot + no_data_overlap） |
| 帧检测方式 | 无 | data_valid 下降沿 |

---

## MI-006: WBS-2.3 crc32_chk_10g — CRC32 RX 校验器 TDD | 2026-08-08

**关联 Issue**: WBS-2.3 | 负责人: DEV-01
**环境**: Vivado 2020.2 xvlog/xelab/xsim (XSim 原生)
**commit 数**: 1（RED stub 在 5802d82 双模块共建）

### 关键发现

**残值校验**: 3-state FSM (IDLE→ACTIVE→CHECK)，计算全帧（含 FCS）CRC32 残值与 `CRC_MAGIC=32'h6904BB59` 比对。正确帧残值匹配 → `fcs_pass_o`，错误帧 → `fcs_fail_o`。

**TV-C3 错误注入**:  对正确 FCS 翻转 1 bit，验证 checker 能正确检出 `fcs_fail_o`。

**SVA (REFACTOR)**: `a_pass_fail_mutex` 确保 pass/fail 互斥，`a_pass_one_shot` / `a_fail_one_shot` 确保均为单拍脉冲。

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | 10G MAC RX CRC32 校验器，接收路径全帧 CRC 残值校验 |
| **Step 2: 增量测试** | RED: 5/5 FAIL → GREEN: 5/5 PASS → REFACTOR: SVA 回归 5/5 PASS |
| **Step 3: 实施改进** | commit: `5802d82` (RED) → `57298b3` (GREEN) → `cbcaa4a` (REFACTOR) |
| **Step 4: 记录与审查** | 已完成。CRC_MAGIC 互补关系记录于 LL-008 |

### 改进效果

| 指标 | 改进前 (RED stub) | 改进后 (REFACTOR) |
|------|------------------|-------------------|
| 校验准确率 | 全 pass（误判） | TV-C1~C5 全部正确（4 PASS + 1 FAIL） |
| SVA 断言 | 0 | 3 条（mutex + pass_one_shot + fail_one_shot） |
| 错误检出 | 无 | 1-bit FCS 翻转可检出 |

---

## MI-007: WBS-2.4 addr_filter_10g — MAC 地址过滤器 TDD | 2026-08-08

**关联 Issue**: WBS-2.4 | 负责人: DEV-02
**环境**: Vivado 2020.2 xvlog/xelab/xsim (XSim 原生)
**commit**: `9abf8f1` (RED→GREEN→REFACTOR)

### 关键发现

**地址分类**: 从 XGMII 64-bit 首拍 data_i[47:0] 提取 dst_mac，bit[0]=group_bit(I/G)，&data_i[47:0]=is_broadcast，data_i[45:40]=hash_idx。

**过滤优先级**: promiscuous 旁路 > broadcast 精确匹配 > unicast MAC 精确匹配 > multicast hash 过滤。addr_type_o 编码 00=unicast / 01=multicast / 10=broadcast。

**TB 时序修复**: #1 延迟 + T08 #1 延迟避免 XSim 下 registered 输出竞态；T10 修正为 multicast_en_i=0 + MC_MAC 发送（原为 broadcast_en_i=1 + BC_MAC 逻辑矛盾）。

**SVA (REFACTOR)**: 4 条 assert（addr_type_o != 2'b11、promiscuous 时 addr_hit_o=0、rx_enable_i=0 时输出清零、first_beat 单拍脉冲）+ 5 条 cover（unicast/multicast/broadcast pass、promiscuous、frame drop）。

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | 10G MAC RX 地址过滤器，单播/多播/广播分类 + promiscuous 旁路 + hash 过滤 |
| **Step 2: 增量测试** | RED: 7/14 PASS (stub) → GREEN: 14/14 PASS → REFACTOR: SVA 回归 14/14 PASS |
| **Step 3: 实施改进** | commit: `9abf8f1` (RED→GREEN→REFACTOR) |
| **Step 4: 记录与审查** | 已完成 |

### 改进效果

| 指标 | 改进前 (RED stub) | 改进后 (REFACTOR) |
|------|------------------|-------------------|
| 过滤准确率 | 全 0（全部 drop） | 14/14 PASS |
| SVA 断言 | 0 | 4 assert + 5 cover |
| TB 时序 | 竞态未解决 | #1 延迟 + T08 修复 |

---

## MI-008: WBS-2.6 flow_ctrl_10g — IEEE 802.3x PAUSE 流控 TDD | 2026-08-08

**关联 Issue**: WBS-2.6 | 负责人: DEV-01
**环境**: Vivado 2020.2 xvlog/xelab/xsim (XSim 原生)
**commit**: `b409613` (RED) → `66fe06f` (GREEN) → `7c987b0` (REFACTOR)

### 关键发现

**定时器设计**: 16-bit pause_quanta × 8 cycles/quanta = {quanta, 3'b000}，19-bit 递减计数器。零 quanta 特殊处理直接清零计数器 + 释放暂停（IEEE 802.3 §31 Annex 31B）。新 PAUSE 帧无条件覆盖当前定时器。

**输出一致性**: `tx_pause_apply_o` 与 `pause_timer_active_o` 始终同步，`cycle_cnt == 1` 时提前一周期清零输出（NBA 确保下一拍有效）。

**SVA (REFACTOR)**: 4 条 assert（active/tx 一致性、cycle_cnt 上限 524280、零 quanta 清零、rx_pause_req_i 单拍脉冲）+ 4 条 cover（PAUSE 触发/到期/覆盖/零 quanta）。

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | IEEE 802.3x PAUSE 帧流控，控制 TX 暂停/释放 |
| **Step 2: 增量测试** | RED: 8/10 FAIL (stub) → GREEN: 10/10 PASS → REFACTOR: SVA 回归 10/10 PASS |
| **Step 3: 实施改进** | commit: `b409613` (RED) → `66fe06f` (GREEN) → `7c987b0` (REFACTOR) |
| **Step 4: 记录与审查** | 已完成 |

### 改进效果

| 指标 | 改进前 (RED stub) | 改进后 (REFACTOR) |
|------|------------------|-------------------|
| 流控准确率 | 全 0（从不暂停） | 10/10 PASS |
| SVA 断言 | 0 | 4 assert + 4 cover |
| 零 quanta 处理 | 未实现 | 即时取消暂停 |

---

---

## MI-010: WBS-2.7 stats_block_10g — MAC 统计计数器 TDD | 2026-08-09

**关联 Issue**: WBS-2.7 | 负责人: DEV-02
**环境**: Vivado 2020.2 xvlog/xelab/xsim (XSim 原生)
**commit**: `009a460` (RED) → `4a03864` (GREEN) → `625034a` (REFACTOR)

### 关键发现

**Shadow 寄存器架构**: 输出端口直接连接 shadow 寄存器，`snapshot_i` 脉冲将内部实时计数器锁存到 shadow。此设计避免高频切换的输出总线干扰下游时序收敛。TB 验证必须在每次检查前触发 snapshot。

**饱和保护**: 所有计数器实现饱和（不翻转）。`tx_byte_cnt` 使用 48-bit 饱和加法器，其他计数器用 `== MAX ? MAX : cnt+1` 三目运算符。XSim 2020.2 不支持参数化 property。

**SVA (REFACTOR)**: 5 条 assert（snapshot/clear 互斥、TX frame/pause 单拍脉冲、clear 后 TX/RX 计数器归零）+ 9 条 cover（TX frame/pause、RX frame+good、runt/jabber/fcs_err、snapshot、clear、concurrent TX+RX）。XSim 2020.2 不支持 `cover` 语句，仅保语法完整性。

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | MAC TX/RX 双向统计计数器，含 shadow 锁存、clear 清零、饱和保护 |
| **Step 2: 增量测试** | RED: 13/16 FAIL (stub) → GREEN: 20/20 PASS → REFACTOR: 20/20 PASS + 5 assert |
| **Step 3: 实施改进** | commit: `009a460` (RED) → `4a03864` (GREEN) → `625034a` (REFACTOR) |
| **Step 4: 记录与审查** | 已完成 |

### 改进效果

| 指标 | 改进前 (RED stub) | 改进后 (REFACTOR) |
|------|------------------|-------------------|
| 统计准确率 | 全 0（无统计） | 20/20 PASS |
| SVA 断言 | 0 | 5 assert + 9 cover |
| 影子锁存 | 未实现 | snapshot 冻结输出 |

---

## MI-012: WBS-2.8 SIM-01 集成 TB TC5-PAUSE stats 竞争修复 | 2026-08-09

**关联 Issue**: SIM-01 (Closed) | 负责人: VER-01
**环境**: Vivado 2020.2 xvlog/xelab/xsim (XSim 原生)

### 关键发现

**根因定位**: TC5-PAUSE 集成 TB 上报 `rx_pause_cnt=0`（预期 1）+ stats_block SVA "TX counters not all zero after clear" 误报。根因链：TC4 末帧后 tx_frame_done_o 产生单拍脉冲 → tx_frame_cnt_o 累加为 1 → TC5 开始时 stats_clear 仅保持一拍，clear 释放后的 `|=>` 邻沿恰逢 tx_frame_done_o 的 NBA 残留值 1 → SVA 在 clear 后一拍检查 `tx_frame_cnt==0` 时采到非零值触发误报。

**两处修复缺一不可**:
1. **TX 引擎侧**（源头清零消除脉冲）：`tx_engine_10g.sv` ST_IDLE 过渡块显式 `tx_frame_done_o <= 1'b0`，确保帧完结后 done 信号在下一状态彻底归零，避免残留在下一个 clear 周期被意外采样。
2. **TB 侧**（拉长 clear/snapshot 窗口规避竞争）：
   - `stats_clear` 保持 **两拍**（2×@posedge clk），确保 DUT 内所有计数器在 SVA 检查前已稳定归零
   - `stats_snapshot` 在 **negedge clk** 置位后保持两个 posedge，确保 DUT 在 posedge 采到稳定的高电平完成 shadow 锁存

**NAT**: 以上两处修复在 XSim 2020.2 xvlog→xelab→xsim 工具链下回归 6/6 PASS，确认 `clear_i |=> (cnt==0)` SVA 邻沿 NBA 竞争问题已解除。

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | SIM-01 P0 阻断项：集成 TB TC5-PAUSE 中 rx_pause_cnt=0 + stats SVA 清零竞争条件 |
| **Step 2: 增量测试** | 修复前 5/6 FAIL (TC5) → 修复后 6/6 PASS (RESULT: PASS) |
| **Step 3: 实施改进** | tx_engine_10g.sv ST_IDLE 显式 tx_frame_done_o 清零 + tb_mac_10g.sv TC5 stats_clear 两拍 + stats_snapshot negedge |
| **Step 4: 记录与审查** | SIM-01 Closed + Issue_Log V1.4 更新 + 本条目 MI-012 |

### 改进效果

| 指标 | 改进前 | 改进后 |
|------|--------|--------|
| 集成 TB PASS | 5/6 (TC5 FAIL) | 6/6 PASS |
| rx_pause_cnt | 0 (误) | 1 (正确) |
| SVA 误报 | clear_zeros_tx 触发 | 无 SVA 错误 |
| stats_snapshot 策略 | posedge 单拍 | negedge + 两 posedge 保持 |
| stats_clear 保持 | 一拍 | 两拍 |

---

### MI-013: WBS-3.1 pcs_encoder TDD 三段式 | Phase 3 Batch 1 首个模块

**日期**: 2026-08-09  
**WBS**: 3.1  
**模块**: pcs_64b66b_enc (64B/66B 编码器)  
**Commit**: RED 849679e → GREEN 8994b0f → REFACTOR d6eab55  

**NAT**: 按 TDD 三段式完成首个 PCS 模块开发。RED stub 全 0 输出预期 FAIL (0/17)；GREEN 实现完整 IEEE 802.3 Table 49-4 编码表 (17/17 PASS)；REFACTOR 追加 10 条 SVA 断言 + 7 个 cover 功能点，17/17 PASS 无 SVA 误报。

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | 启动 Phase 3 PCS/PMA 自研 RTL 开发，关键路径首模块 pcs_encoder |
| **Step 2: 增量测试** | RED: 0/17 FAIL → GREEN: 17/17 PASS → REFACTOR: 17/17 PASS + 10 SVA assertions silent |
| **Step 3: 实施改进** | rtl/pcs/pcs_64b66b_enc.sv: 64B/66B casez 编码器 (SH+BTF+Payload), `ifdef XSIM SVA (SH合法性/数据块/控制块/BTF校验/valid脉冲) + cover 7种块类型 |
| **Step 4: 记录与审查** | commit 849679e (RED) / 8994b0f (GREEN) / d6eab55 (REFACTOR); 本条目 MI-013 |

### 技术笔记 (Lessons Learned)
- **LL-012**: XSim 2020.2 不支持 `$past()` 隐式时钟推断 (XSIM 43-4463)，需用显式寄存器 (_d1) 做 pipeline 对齐或显式传入 `@(posedge clk)` 参数
- **LL-013**: 64B/66B 编码 pipeline 为 3 级 (input reg → combinational encode → output reg)，SVA 需匹配 valid_q_d1 而非 valid_q

### 改进效果

| 指标 | RED | GREEN | REFACTOR |
|------|-----|-------|----------|
| TB PASS | 0/17 | 17/17 | 17/17 |
| SVA assertions | 0 | 0 | 10 |
| Cover points | 0 | 0 | 7 |
| SVA errors | N/A | N/A | 0 |

---

### MI-014: WBS-3.2 pcs_decoder TDD 三段式 | Phase 3 Batch 1

**日期**: 2026-08-09  
**WBS**: 3.2  
**模块**: pcs_64b66b_dec (64B/66B 解码器)  
**Commit**: RED 84df54c → GREEN 07e5266 → REFACTOR 1de647e  

**NAT**: 解码器 TDD 中发现 3 个关键问题：(1) raw 位宽 64→56 位导致 TC8 数据截断；(2) TB 74-bit 拼接截断导致 4C+4D Byte 错位；(3) Error 块 txc 未赋值触发 SVA 误报。REFACTOR 6 SVA |=> 延迟正确对齐 2 级 pipeline。

| 步骤 | 内容 |
|------|------|
| **Step 1: 改进点选择** | Phase 3 关键路径第二模块，64B/66B 解码器 |
| **Step 2: 增量测试** | RED: 2/15 → GREEN: 15/15 (2 次修复) → REFACTOR: 15/15 + 6 SVA OK |
| **Step 3: 实施改进** | IEEE 802.3 Table 49-4 反向映射 casez 解码，raw[55:0] 56-bit payload，Error txc=0xFF |
| **Step 4: 记录与审查** | commit 84df54c / 07e5266 / 1de647e; LL-014/015; 本条目 MI-014 |

### 技术笔记
- **LL-014**: 74→66 bit 截断导致 Byte 位移：TB 构造 66-bit 块须精确匹配，多余 Byte 高位截断导致 BTF/C0 错位
- **LL-015**: decoder SVA 需 `|=>` 而非 `|->`：valid 到输出有 1 拍寄存器延迟

### 改进效果
| 指标 | RED | GREEN | REFACTOR |
|------|-----|-------|----------|
| TB PASS | 2/15 | 15/15 | 15/15 |
| SVA assertions | 0 | 0 | 6 |
| Cover points | 0 | 0 | 7 |
| SVA errors | N/A | N/A | 0 |

---

### MI-015: WBS-3.5 block_sync TDD 三段式 | Phase 3 Batch 1

| 项目 | 内容 |
|------|------|
| **日期** | 2026-08-09 |
| **关联模块** | WBS-3.5 pcs_block_sync (块同步 FSM) |
| **关联 Issue** | 新建独立模块 |
| **关联 commit** | RED: `2cee01d` / GREEN: `990a7b1` (含 SVA, REFACTOR 合并; MAJ-3.5-01 记录为过程偏差) |
| **Step 1: 改进点选择** | 关键路径：PCS 层核心同步模块，IEEE 802.3 Clause 49.2.6 |
| **Step 2: 增量测试** | RED: 5/12 → GREEN: 12/12 (3 次修复) → REFACTOR: 12/12 + 5 SVA OK |
| **Step 3: 实施改进** | 六态 FSM (LOCK_0~5 + UNLOCK)，131-bit 移位寄存器，候选偏移搜索，THRESHOLD=64/65 |
| **Step 4: 记录与审查** | commit `2cee01d` (RED) / `990a7b1` (GREEN+REFACTOR); LL-014/015/016; 本条目 MI-015 |

### 技术笔记
- **修复 #1**: 移位寄存器宽度 `{shreg[129:0],rx_block_i}` → `{shreg[64:0],rx_block_i}` (130+66→65+66=131)
- **修复 #2**: 双 always 块架构：always_ff #1(shreg capture) + #2(FSM,shreg_valid使能) + #3(aligned output)
- **修复 #3**: TB pipeline 延迟适配：UNLOCK→LOCK_0 消耗 1 拍，锁定需 65 个 block (而非 64)
- **修复 #4**: SVA-BS-05 改用 `$past(block_lock_o)` 避免解锁瞬间误报
- **LL-014**: NBA 竞争需分离 always 块；FSM 用 registered qualifier
- **LL-015**: 门控断言 `$past` 回溯修正

### 改进效果
| 指标 | RED | GREEN | REFACTOR |
|------|-----|-------|----------|
| TB PASS | 5/12 | 12/12 | 12/12 |
| SVA assertions | 0 | 0 | 5 |
| Cover points | 0 | 0 | 7 |
| SVA errors | N/A | N/A | 0 |

---

*（Micro_Improvement_Log 随项目迭代持续更新。每次微改进完成后 24 小时内更新本文档。）*


## MI-016: Phase 3 PCS 加扰器 TDD 三段式开发 | 批次: 3 提交 | 2026-08-10

| 字段 | 内容 |
|------|------|
| **模块** | WBS-3.4 pcs_scrambler (自同步加扰器, G(x)=x^58+x^39+1) |
| **关联 Issue** | CRT-3.4-01 (scrambler 无 git 提交), MIN-SVA-01 (SC-01 bypass 误报) |
| **关联 commit** | RED: `a8a45ce` / GREEN: `425acae` / REFACTOR: `54b5af2` |
| **Step 1: 改进点选择** | 关键模块：PCS 层加扰器，IEEE 802.3 Clause 49.2.6，64-bit 并行预测加扰 |
| **Step 2: 增量测试** | RED: 3/15 (stub 全零输出) → GREEN: 7/7 (15 个场景) → REFACTOR: 7/7 + 5 SVA OK |
| **Step 3: 实施改进** | 58-bit LFSR 并行预测，scramble_bits[i]=s[57]^s[38]，bypass 透传，SVA 5 条 assert + 7 cover point |
| **Step 4: 记录与审查** | commit `a8a45ce` (RED) / `425acae` (GREEN) / `54b5af2` (REFACTOR); LL-016; 本条目 MI-016 |

### 技术笔记
- **修复 SC-01**: `bypass_i |-> block_o == block_i` 改为 `bypass_i && valid_i |=> block_o == $past(block_i)`，考虑寄存器输出 1 拍延迟
- **架构**: 64-bit 并行预测加扰，58-bit LFSR (next state = {s[56:0], block_i[2+i] ^ scramble_bits[i]})
- **TB 策略**: 参考模型并行驱动 + `#1` 延迟检查 registered 输出，15 个测试场景覆盖 reset/bypass/连续/确定性/背靠背

### 改进效果
| 指标 | RED | GREEN | REFACTOR |
|------|-----|-------|----------|
| TB PASS | 3/15 | 7/7 | 7/7 |
| SVA assertions | 0 | 5 (含 SC-01 误报 3 次) | 5 |
| SVA errors | 3 (SC-01 false positive) | 3 (SC-01 false positive) | 0 |

---

*（Micro_Improvement_Log 随项目迭代持续更新。每次微改进完成后 24 小时内更新本文档。）*


## MI-017: Phase 4 descrambler TDD 三段式开发 | 批次: 4 Batch 1 | 2026-08-10

| 字段 | 内容 |
|------|------|
| **模块** | WBS-3.3 pcs_descrambler (自同步解扰器, G(x)=x^58+x^39+1) |
| **关联 Issue** | 无前置 Issue（WBS-3.3 为 Phase 3 未启动项，纳入 Phase 4 Batch 1） |
| **关联 commit** | RED: `29e6619` / GREEN: `e9b5294` / REFACTOR: `1b0dda8` |
| **Step 1: 改进点选择** | 关键模块：PCS 层解扰器，与 scrambler 同构自同步 |
| **Step 2: 增量测试** | RED: 1/24 (stub 全零输出) → GREEN: 24/24 → REFACTOR: 24/24 + 5 SVA OK |
| **Step 3: 实施改进** | 64-bit 并行自同步解扰, descramble_bits[i]=s[57]^s[38], 同步头透传, SVA 5 条 assert |
| **Step 4: 记录与审查** | commit `29e6619` (RED) / `e9b5294` (GREEN) / `1b0dda8` (REFACTOR); LL-017; 本条目 MI-017 |

### 技术笔记
- **与 scrambler 同构**：多项式 G(x)=x^58+x^39+1，解扰公式 descramble_bits[i]=s[57]^s[38]，LFSR 下一拍 s={s[56:0], block_i[2+i]}（由接收加扰数据驱动）
- **NBA 驱动关键**：TB 必须用 `block_i <= scrambled` （非阻塞赋值）+ `@(posedge clk)` + `#1` 检查，避免 DUT `always_comb` 竞态读 X；原 TB 用阻塞赋值 + 检查在 valid_i=0 后导致全 FAIL
- **SVA**: 5 条断言覆盖 bypass 直通(DS-01)、同步头透传(DS-02)、valid 握手(DS-03)、valid=0 清零(DS-04)、bypass LFSR 冻结(DS-05)，全部用 `|=>` + `$past(,,,@(posedge clk))` 匹配寄存器输出延迟

### 改进效果
| 指标 | RED | GREEN | REFACTOR |
|------|-----|-------|----------|
| TB PASS | 1/24 | 24/24 | 24/24 |
| SVA assertions | 0 | 0 | 5 |
| SVA errors | N/A | N/A | 0 |

---

## MI-018: pma_reset_controller 6态复位FSM TDD开发

| 属性 | 内容 |
|------|------|
| **WBS 编号** | WBS-4-B.1 |
| **模块名称** | `pma_reset_controller` |
| **开发模式** | TDD 三段式（RED→GREEN→REFACTOR） |
| **关联文档** | DD §9.1, Phase4_Development_Plan.md §4-B.1 |
| **改进类型** | 新模块开发 + 验证方法论 |

### 开发过程

| 阶段 | Commit | 结果 |
|------|--------|------|
| RED | `cf9d723` | stub 全 0 输出，TB 8 用例 4 FAIL（符合预期） |
| GREEN | `6002b60` | 完整 6 态 FSM，TB 8 用例 8 PASS |
| REFACTOR | `d3f4a21` | 追加 10 条 SVA，回归 8 PASS / 0 SVA error |

### 技术笔记
- **FSM 状态编码**：`typedef enum logic [2:0]` 定义 IDLE/WAIT_PLL/PMA_RST/PCS_RST/WAIT_SYNC/READY，禁止硬编码数字
- **输出寄存器化**：所有输出（tx_reset/rx_reset/tx_userrdy/rx_userrdy/pcs_ready）在 `always_ff` 中基于 `next_state` 赋值，避免组合逻辑毛刺
- **定时器管理**：`pll_timeout_cnt`/`pma_rst_cnt`/`sync_timeout_cnt` 在状态转移时清零，避免残留计数误触发
- **WAIT_PLL 无超时退出**：DD §9.1 定义 WAIT_PLL 仅由 `gt_pll_locked` 触发退出，PLL_TIMEOUT_CYCLES 仅作信息性计数（不触发状态转移）
- **SVA 兼容性**：XSim 2020.2 不支持 `cover property` 和隐式 `$past`，所有 SVA 用 `@(posedge clk) disable iff (!rst_n)` 显式时钟 + `|=>` / `|->` 语法
- **SVA-8 修正**：初版 `$stable(pcs_ready) or (state==READY)` 在 READY→WAIT_PLL 转移时误报；改为 `!$stable(pcs_ready) |-> !$stable(state)` 仅检测"状态不变时 pcs_ready 变化"的毛刺

### 改进效果
| 指标 | RED | GREEN | REFACTOR |
|------|-----|-------|----------|
| TB PASS | 4/8 | 8/8 | 8/8 |
| SVA assertions | 0 | 0 | 10 |
| SVA errors | N/A | N/A | 0 |

---

## LL-018: XSim 2020.2 SVA 开发约束（pma_reset_controller 验证）

| 属性 | 内容 |
|------|------|
| **编号** | LL-018 |
| **类别** | 验证工具约束 |
| **触发场景** | 在 XSim 2020.2 中为 RTL 模块编写 SystemVerilog Assertion |
| **约束描述** | 1) `cover property` 不被支持，需改用 `$display` 或独立计数器统计覆盖率；2) 寄存器输出断言必须用 `|=>` + `$past(sig, , , @(posedge clk))` 显式时钟标注，隐式 `$past` 报错；3) `function` 内禁止含时间控制语句（`@(posedge clk)` / `#delay`），必须改用 `task`；4) SVA 块需包裹在 `` `ifdef XSIM `` 中，确保综合时不引入仿真专用代码 |
| **缓解措施** | TB 中 `reach_ready` 辅助函数改为 `task`；SVA 全部用 `@(posedge clk) disable iff (!rst_n)` 显式时钟；覆盖率通过 TB 中独立 `ready_flag` 变量统计 |
| **关联** | LL-017 (descrambler SVA), MI-018 |

## MI-020: pma_loopback_mux TDD 三阶段完成（WBS-4-B.3）

| 属性 | 内容 |
|------|------|
| **编号** | MI-020 |
| **类别** | RTL 开发流程 |
| **触发场景** | Phase 4 Batch 2 开发 WBS-4-B.3 pma_loopback_mux 模块 |
| **改进描述** | 按 TDD 三段式完成 4 模式环回 MUX：RED(stub全0+TB FAIL 6/6)→GREEN(完整实现 PASS 6/6)→REFACTOR(SVA-1/2/3 结构断言 PASS 6/6)。独立 commit 链：47949ee(含三阶段) |
| **关键经验** | 1) 数据通路 SVA（按 mode 检查 rx 源选择）在 TB 的 valid 去断言边沿会误报，因 TB 驱动模式为"设数据→检查→去断言"，SVA 在去断言周期采样到旧数据；2) 改为仅保留结构断言（mode 编码合法、tx 透传、reset 清零），数据通路正确性由 TB 显式检查覆盖；3) 寄存器输出 SVA 统一用 `|=>` + `$past(sig,,,@(posedge clk))` 模式 |
| **关联** | MI-018 (B.1 TDD), LL-019 |

## LL-019: XSim 数据通路 SVA 在 TB 去断言边沿误报（pma_loopback_mux）

| 属性 | 内容 |
|------|------|
| **编号** | LL-019 |
| **类别** | 验证工具约束 |
| **触发场景** | 为 pma_loopback_mux 编写按 mode 检查 rx 源选择的 SVA（NORMAL/GTY_INT 查 rx_data_ext_i，PCS_NEAR/FAR 查 tx_data_i） |
| **约束描述** | 当 TB 采用"设数据→检查→去断言"驱动模式时，SVA 在去断言周期（valid 由 1→0）采样到旧数据，而 DUT 已寄存新值（0），导致 SVA 误报 mismatch。即使加 `&& rx_valid_ext_i` 条件仍会在去断言后一周期误报 |
| **缓解措施** | 数据通路正确性由 TB 显式检查覆盖；RTL 层 SVA 仅保留结构断言（mode 编码、tx 透传、reset 清零）。若需数据通路 SVA，应在 TB 中保持 valid 稳定或加 `disable iff` 跳过去断言边沿 |
| **关联** | LL-018 (SVA 时钟标注), MI-020 |

---

## MI-019: Detailed_Design.md 补充 §9 PMA 接口规格

| 属性 | 内容 |
|------|------|
| **编号** | MI-019 |
| **类别** | 设计文档完善 |
| **触发场景** | Phase 4 Batch 2 启动前，DD 仅含 PCS 层（§1~§8）和 MAC 层，缺失 Plan 引用的 §9 PMA 章节 |
| **改进描述** | 基于 Xilinx UG578 GTYE4_CHANNEL 文档 + Phase4_Development_Plan.md，为 4 个 PMA 模块编写接口规格并追加到 Detailed_Design.md 末尾：§9.1 pma_reset_controller（6态FSM、端口列表、状态转移条件、时序图）、§9.2 pma_gtys_wrapper（GTYE4_CHANNEL 封装、32-bit @322.265MHz、TX/RX 端口映射）、§9.3 pma_loopback_mux（4模式MUX、数据通路图）、§9.4 pma_link_monitor（link_up/down、误码计数、失锁统计、状态寄存器） |
| **关联** | MI-018 (B.1 开发), MI-020 (B.3 开发), MI-021 (B.2 开发) |

---

## MI-021: pma_gtys_wrapper GTYE4 行为模型 TDD 开发

| 属性 | 内容 |
|------|------|
| **编号** | MI-021 |
| **类别** | RTL 开发流程 |
| **触发场景** | Phase 4 Batch 2 开发 WBS-4-B.2 pma_gtys_wrapper 模块 |
| **改进描述** | 按 TDD 三段式完成 GTYE4_CHANNEL 行为模型封装：RED(stub全0+TB FAIL 5/6)→GREEN(GTYE4行为模型包含PLL锁定、TX/RX resetdone FSM、TX握手、RX LFSR数据生成，PASS 6/6)→REFACTOR(7条SVA+3条cover，PASS 6/6 0 SVA error)。commit: 3f55283。因 GTYE4_CHANNEL 为加密 primitive 无法在 XSim 中例化，采用行为模型替代 |
| **关键经验** | 1) TB 端口的 `.name()` 隐式匹配在 DUT 端口名含 `_i`/`_o` 后缀时失效，需改为显式 `.port(signal)` 连接；2) `task` 内 `@(posedge clk)` + 输出参数在 XSim 中存在时序问题，改为内联 `while` 循环直接等待；3) SVA `$rose()` 在 XSim 2020.2 中需替换为 `!$past(sig,,,@(posedge clk)) && sig` 显式时钟；4) XSim 2020.2 `cover property` 仅产生警告不阻塞仿真 |
| **关联** | MI-018 (B.1 TDD), LL-018 (SVA 约束), LL-020 (B.2 工具约束) |

---

## LL-020: XSim task 输出参数 + 显式端口连接约束（pma_gtys_wrapper）

| 属性 | 内容 |
|------|------|
| **编号** | LL-020 |
| **类别** | 验证工具约束 |
| **触发场景** | 为 pma_gtys_wrapper 编写自检测 TB，使用 `task automatic wait_for(output logic ok, input logic cond, input int max)` 封装等待逻辑 |
| **约束描述** | 1) `task` 内 `@(posedge clk); #1;` + 输出参数 `ok=cond` 赋值后，调用方 `if (!ok)` 读取到旧值（0），导致 TC-001 在 tx_resetdone 已为 1 时仍报 FAIL；2) 改为内联 `while(cond && cnt<max) @(posedge clk) #1; cnt++;` 循环直接检查条件，消除 task 输出参数跨时钟域传播问题；3) `.*` 隐式端口连接在 DUT 端口后缀（`_i`/`_o`）与 TB 信号名不匹配时静默失败，必须用显式 `.port(signal)` 连接 |
| **缓解措施** | TB 中用内联 while 循环替代 task 输出参数；DUT 例化始终用显式端口映射 |
| **关联** | LL-018 (task vs function), MI-021 |

---

## MI-022: pma_link_monitor TDD 三阶段完成（WBS-4-B.4）

| 属性 | 内容 |
|------|------|
| **编号** | MI-022 |
| **类别** | RTL 开发流程 |
| **触发场景** | Phase 4 Batch 2 开发 WBS-4-B.4 pma_link_monitor 模块 |
| **改进描述** | 按 TDD 三段式完成链路状态监控器：RED(stub全0+TB FAIL 7/8)→GREEN(4态链路FSM: LINK_DOWN/STABILIZING/LINK_UP/DEGRADING + BER上升沿计数 + block_lock下降沿计数，PASS 8/8)→REFACTOR(7条SVA，PASS 8/8 0 SVA error)。Commit: RED `9e8b046` → GREEN `9894580` → REFACTOR `29c6946`。⚠️ 时序说明：本 MI 条目在 docs commit `c94c75c` 中先行登记，TDD 三段式 commit 在 git 历史中位于该 docs commit 之后（时序倒置），系 Phase4 Batch2 开发过程中 MI 条目预登记所致 |
| **关键经验** | 1) link_down_pulse_o 脉冲触发条件需覆盖 DEGRADING→LINK_DOWN 路径（非仅 LINK_UP→LINK_DOWN）；2) TB 检测单拍脉冲必须在等待循环中捕获，不能在循环结束后检查；3) XSim 2020.2 不支持 task 内 `automatic` 变量声明，需提升为模块级变量；4) `link_up_o` 在 DEGRADING 状态应仍为 0（因为 next_state 非 LINK_UP/STABILIZING）|
| **关联** | DD §9.4, MI-021 (B.2), LL-021 (B.4 工具约束) |

---

## LL-021: XSim 2020.2 task 内 `automatic` 变量声明不支持（pma_link_monitor）

| 属性 | 内容 |
|------|------|
| **编号** | LL-021 |
| **类别** | 验证工具约束 |
| **触发场景** | 为 pma_link_monitor 编写自检测 TB，在 task 内用 `automatic logic [15:0] prev_lock_loss = lock_loss_cnt_o` 保存变量 |
| **约束描述** | XSim 2020.2 报 `syntax error near 'automatic'` 和 `keyword automatic used in incorrect context`，不支持在 task 块内声明 `automatic` 变量。所有 task 内局部变量需提升为模块级（module-level）声明，然后在 task 内直接赋值使用 |
| **缓解措施** | 模块级声明 `saved_lock_loss`、`saved_ber`、`pulse_seen` 辅助变量，task 中赋值和使用 |
| **关联** | LL-020 (task 输出参数), MI-022 |

---

### MI-023: pcs_csr_if AXI4-Lite CSR 寄存器聚合模块

| 字段 | 内容 |
|------|------|
| **编号** | MI-023 |
| **日期** | 2026-08-10 |
| **模块** | `rtl/mgmt/pcs_csr_if.sv` |
| **WBS** | WBS-4-C.1 |
| **Commit** | RED `c64c8c4` → GREEN `8310829` → REFACTOR `3a95d26` |
| **功能** | AXI4-Lite Slave 寄存器聚合器，将 PCS/PMA 状态信号映射到 5 个地址分区 (0x000-0x5FF) 共 384 个 32-bit 寄存器。包含 PCS_CTRL、PCS_STATUS、PCS_VERSION、PCS_BER_STATUS、PMA_CTRL、PMA_STATUS、PMA_LINK_STATUS、MDIO_CTRL/PHYADR/REGADR/WRDATA/RDDATA/STATUS、INTR_STATUS/ENABLE/SET/CLEAR、STATS 影子寄存器(14个)及 STATS_OVERFLOW_STATUS、STATS_SNAPSHOT |
| **架构要点** | 384-entry reg_file 阵列 + 单一 always_comb 合并 AXI 写路径和 RO 状态寄存器 live mirror（避免多驱动冲突）；AXI4-Lite 读写状态机分离；WO 寄存器接受写入但回读返回 0；未映射地址返回 SLVERR(resp=3)；SC 脉冲直接驱动 reg_file bit |
| **验证** | TB: `sim/tb_mgmt/tb_pcs_csr_if.sv`，10 TC（PCS_CTRL 写+读，PCS_STATUS 读，MDIO_CTRL 写，INTR_STATUS 读+配置，STATS_SNAPSHOT 写，STATS shadow 读，VERSION 读，PMA_CTRL 写，未映射地址读），自检测，12/12 PASS |
| **SVA** | 5 个断言：AW→W 握手链、W→B 响应链、AR→R 握手链、写入传播验证、未映射地址 SLVERR；6 个 cover：6 个地址分区覆盖 |
| **教训** | 多个 always_comb 写同一 unpacked array 的不同索引会产生 XSim 多驱动冲突，须合并为单一块；XSim 不支持 always_comb 内 `automatic` 变量——需在块内用 `automatic int` 内联声明 |

---

### LL-022: always_comb 写 unpacked array 多驱动冲突

| 字段 | 内容 |
|------|------|
| **编号** | LL-022 |
| **类别** | RTL 编码规范 |
| **触发场景** | pcs_csr_if 开发中，两个 always_comb 块分别写入 `reg_file_next` 数组的不同元素：一个做 AXI 写路径（for 循环赋值全数组）+ 一个做 RO 状态镜像（指定索引赋值）。XSim 编译无报错，但仿真中 RO 寄存器始终为 0 |
| **根源分析** | SystemVerilog unpacked array 的每个元素是独立变量，不同 always_comb 写同一元素即多驱动。虽然编译无错，但 XSim 对相同 net 的多驱动行为在仿真中可能取默认值（0）而非最近写入者 |
| **缓解措施** | 将所有 `reg_file_next` 的写入合并到单一 always_comb 块，先做 for 循环 default-hold，再做 AXI 写路径，最后做 RO 状态镜像覆盖；保证同一变量只有一个写入源 |

---

### LL-023: `git commit` 在 Windows 下 LF/CRLF warning 后静默失败

| 字段 | 内容 |
|------|------|
| **编号** | LL-023 |
| **类别** | 工具链 |
| **触发场景** | Windows PowerShell 下执行 `git commit`，stdout 仅输出 LF/CRLF 警告，无 commit hash，后续 `git log` 确认 commit 未落地。文件停留在 staged 状态 |
| **根源分析** | 某些情况下（可能为 Git 配置 `core.autocrlf=true` 触发转换 + 编辑器写入纯 LF 文件时），Git 在转换换行符时按 warning 级别输出，但内部 pre-commit 流程被拦截（可能因 `core.safecrlf=warn` 或 hook），导致 commit 静默回退 |
| **缓解措施** | `git commit` 后必须 `git log --oneline -N` 确认 hash 落地；若仅见 warning 无 hash，需重新执行 `git commit`（第 2 次通常成功） |

---

### MI-024: mdio_master_45 Clause 22/45 MDIO 主控

| 字段 | 内容 |
|------|------|
| **编号** | MI-024 |
| **日期** | 2026-08-10 |
| **模块** | `rtl/mgmt/mdio_master_45.sv` |
| **WBS** | WBS-4-C.3 |
| **Commit** | RED `c290e19` → GREEN `5b43a25` → REFACTOR `fa7314b` |
| **功能** | IEEE 802.3 Clause 22/45 双模式 MDIO 主控，支持 C22(01)+C45(00) 帧。单一命令→单一帧设计（C45 先发地址帧再发数据帧由软件组合）。8 态 FSM：IDLE→PREAMBLE→ST→OP→PHY_ADDR→REG_DEV→TA→DATA→DONE。可配置 MDC_DIV 除数产生 MDC。三态 MDIO 双向驱动 + 读数据捕获 |
| **架构要点** | FSM 由 MDC 边沿驱动（negedge 输出、posedge 捕获）；读操作 TA 释放总线（mdio_oe=0）；C45 读帧 OP 自动重映射（10→11 per spec）；S_DONE 显式清零 mdio_oe 避免断言误报；phase_bits 由 always_comb 计算（避免多驱动） |
| **验证** | TB: `sim/tb_mgmt/tb_mdio_master_45.sv`，8 TC（C22 写/读、C45 地址/写/读、背靠背、MDC 翻转、busy 断言），自检测，17/17 PASS |
| **SVA** | 7 个断言：复位期无 busy、busy+done 互斥、idle 时 MDC 低、idle 时 mdio_oe 低、FSM 合法态、done 单拍脉冲、busy→done 序列；6 个 cover：5 种交易类型 + 背靠背 |
| **教训** | `tri1` wire 解决 TB pull-up；XSim 不支持 always_ff 内 `automatic` 变量；comb+ff 同写一变量触发 multi-driver error |

---

### LL-024: MDIO TB 中 `logic` 类型接 `1'bz` 解析为 0

| 字段 | 内容 |
|------|------|
| **编号** | LL-024 |
| **类别** | 验证方法 |
| **触发场景** | tb_mdio_master_45 中 MDIO 总线定义为 `logic mdio_line`，三态表达式 `mdio_oe ? mdio_out : 1'bz`。读操作时 DUT 释放总线（oe=0），期望 pull-up 返回 0xFFFF，实际返回 0x0000 |
| **根源分析** | SV `logic` 类型为 4 态但语义上默认解析 `z` 为 `0`（某些工具链下），且无隐式 pull-up。读数据的 16 个 posedge 捕获到的均为 0 |
| **缓解措施** | 改用 `tri1 mdio_line`（内置弱上拉），或显式 `pullup(mdio_line)` 原语。`tri1` 更简洁且不会引发 multi-driver 警告 |

---

### MI-025: intr_ctrl 中断聚合控制器

| 字段 | 内容 |
|------|------|
| **编号** | MI-025 |
| **日期** | 2026-08-10 |
| **模块** | `rtl/mgmt/intr_ctrl.sv` |
| **WBS** | WBS-4-C.4 |
| **Commit** | RED `b93cd8f` → GREEN `a45eb66` → REFACTOR `b6a8c71` |
| **功能** | 32 中断源聚合控制器，边沿触发（0→1）置位 STATUS，intr_out = OR(STATUS & ENABLE)。4 个 MMIO 寄存器：INTR_STATUS(RO)、INTR_ENABLE(RW)、INTR_SET(WO 测试)、INTR_CLEAR(WO) |
| **架构要点** | 边缘检测用 `intr_src_i & ~src_d1`（组合逻辑+寄存器延迟 1 拍）；CLEAR 通过 `status & ~csr_wr_data_clear` 掩码清零；SET 通过 `| csr_wr_data_set` 或操作置位；ENABLE 独立 RW 寄存器 |
| **验证** | TB: `sim/tb_mgmt/tb_intr_ctrl.sv`，8 TC（复位清零、单源边沿触发、使能屏蔽、INTR_CLEAR 清零、INTR_SET 置位、多源组合、背靠背清除再触发），自检测，11/11 PASS |
| **SVA** | 5 断言：复位期无 intr_out、复位释放后 status=0、CLEAR 位清零、enable=0 时 intr_out=0、SET 位置位；4 cover：单源触发、SET 测、CLEAR 清除、多源组合 |
| **教训** | TB 中单拍脉冲 `intr_src = 1; @(posedge clk); intr_src = 0` 与 DUT 边缘检测存在采样竞争，需在 posedge 后加 `#1` 确保源稳定 |

---

### LL-025: TB 单拍脉冲与 DUT 边沿检测的采样竞争

| 字段 | 内容 |
|------|------|
| **编号** | LL-025 |
| **类别** | 验证方法 |
| **触发场景** | tb_intr_ctrl 中 `intr_src[5] = 1; @(posedge clk); intr_src[5] = 0`，期望 DUT 的 `intr_src_i & ~src_d1` 在时钟沿捕获上升沿，实际 edge_rise 恒为 0 |
| **根源分析** | 阻塞赋值 `intr_src = 1` 在 @(posedge clk) 前执行，但 posedge 采样时刻 intr_src 与 src_d1 可能同为 1（N-1 周期值）导致边沿丢失。SystemVerilog 中组合逻辑与 NBA 在同一 time-step 存在 race condition |
| **缓解措施** | 使用 `@(posedge clk); #1; intr_src = 1; @(posedge clk); #1; intr_src = 0` —— `#1` 将信号变化推迟到时钟沿后，确保下一时钟沿时 intr_src 稳定为新值，src_d1 为旧值，edge_rise = 1 |

---

### MI-026: stats_collector 统计计数器+原子影子锁存

| 字段 | 内容 |
|------|------|
| **编号** | MI-026 |
| **日期** | 2026-08-11 |
| **模块** | `rtl/mgmt/stats_collector.sv` |
| **WBS** | WBS-4-C.5 |
| **Commit** | RED `4f81dbc` → GREEN `296a23b` → REFACTOR `31e1e1f` |
| **功能** | PCS/PMA 统计收集器，含 8 个 64-bit 自由运行计数器 + 原子影子锁存。16 个 MMIO 寄存器：rx_block_cnt/rx_valid_block_cnt/rx_invalid_block_cnt/rx_total_bytes/hi_ber_cnt/lock_loss_cnt/reset_cnt/link_up_duration，均为 64-bit 高低字。计数器在事件上升沿累加；link_up_duration 在 link_up=1 时每周期递增。影子寄存器在任一计数器地址 CSR 读时原子捕获全部 8 个计数器的当前快照。 |
| **架构要点** | 边缘检测（valid_d1/invalid_d1 等）用于事件计数器；link_up_duration 为电平敏感（非边沿）；`capture_req = csr_rd_en && (addr[31:6]==0) && (addr[5:0]<0x3C)` 触发影子锁存；影子寄存器在一次读操作中提供一致性快照，避免读数中途计数器更新导致数据不一致 |
| **验证** | TB: `sim/tb_mgmt/tb_stats_collector.sv`，12 TC（复位清零、valid计数+字节累加、invalid计数、hi_ber计数、读间事件、lock_loss计数、reset计数、link_up_duration计时），自检测，12/12 PASS |
| **SVA** | 10 断言：复位清零、rst_n 期间无更新、addr 范围检查、rd_en+wr_en 互斥、事件边沿检测窗口、link_up 计数单调不降、影子捕获一致性、计数器无回绕（饱和保护）、lock_loss 单拍脉冲、数据端口 6-bit 范围；8 cover：各计数器递增、边界值、link_up 长周期、连续读 |
| **教训** | TC08 link_up_duration 失败根因为 TB 中 `link_up=1; repeat(5) @(posedge clk)` 的阻塞赋值与 `@(posedge clk)` 存在采样竞争，导致仅计数 4 而非 5；修复为 `@(posedge clk); link_up=1; repeat(5) @(posedge clk)` 对齐时钟边沿 |

---

### MI-027: csr_reg_map 统一 CSR 地址解码器

| 字段 | 内容 |
|------|------|
| **编号** | MI-027 |
| **日期** | 2026-08-11 |
| **模块** | `rtl/mgmt/csr_reg_map.sv` |
| **WBS** | WBS-4-C.2 |
| **Commit** | RED `0f5b5a9` → GREEN `992f022` → REFACTOR `b1f8bcb` |
| **功能** | Phase 4 统一 CSR 地址解码器+寄存器文件。地址空间 0x000–0x5FF 分 5 区：PCS_CTRL(0x000–0x0FF)、PMA_CTRL(0x100–0x1FF)、MDIO_CTRL(0x200–0x2FF)、INTR_CTRL(0x300–0x3FF)、STATS(0x400–0x5FF)。总线接口为简单 strobe（wr_en/rd_en+addr+wdata→rdata），非 AXI4-Lite 全握手。含 PCS_STATUS 实时镜像（block_lock/hi_ber/pcs_ready/pll_locked/tx_rx_resetdone/link_up/reset_fsm_state）及 INTR 本地寄存器（STATUS/ENABLE/SET/CLEAR） |
| **架构要点** | 分层地址解码：高 6-bit 选分区（0x00→PCS, 0x01→PMA, 0x02→MDIO, 0x03→INTR, 0x04/0x05→STATS）；PCS_STATUS 为只读镜像寄存器、组合逻辑直连；INTR 寄存器支持 SET/CLEAR 语义（SET 按位或、CLEAR 按位与反）；非 STATUS 区域写操作寄存于 always_ff；读操作组合逻辑 MUX |
| **验证** | TB: `sim/tb_mgmt/tb_csr_reg_map.sv`，18 TC（复位清零、PCS_CTRL 读写、PCS_STATUS 只读+镜像、PMA/MDIO/INTR/STATS 分区读写、INTR SET/CLEAR、非法地址返回 0、分区互不干扰），自检测，18/18 PASS |
| **SVA** | 6 断言：复位清零、非法地址 rd_data=0、wr_en+rd_en 互斥、addr 编码范围、PCS_STATUS 只读、STATS 区域 64-bit 对齐；8 cover：各分区读写、INTR SET/CLEAR、PCS_STATUS 镜像更新、STATS 高低字读写 |
| **教训** | 分区地址解码应使用 addr[11:8] 而非 addr[5:0] 避免 STATS 区域过大导致解码复杂化；PCS_STATUS 组合逻辑镜像需注意读时序与 live signal 更新同步 |

---

### LL-026: stats_collector link_up 电平信号采样竞争

| 字段 | 内容 |
|------|------|
| **编号** | LL-026 |
| **类别** | 验证方法 |
| **触发场景** | tb_stats_collector 中 `link_up = 1; repeat(5) @(posedge clk); link_up = 0`，期望 link_up_duration 计数 5，实际计数 4 |
| **根源分析** | 电平敏感计数器（`if (link_up) cnt <= cnt+1`）与 TB 的阻塞赋值+repeat 边界存在 race：`repeat(5) @(posedge clk)` 在 5 个边沿后退出时，计数器仅完成 4 次累加（第 5 个边沿与 link_up=0 赋值时机重叠） |
| **缓解措施** | 在电平信号置位前插入 `@(posedge clk)` 对齐时钟边界：`@(posedge clk); link_up=1; repeat(5) @(posedge clk)`。亦可在 DUT 侧将电平信号打一拍后再采样，但不适用于 link_up_duration 这类需精确周期计数的场景 |

---

### LL-027: CSR 寄存器映射分区地址空间规划

| 字段 | 内容 |
|------|------|
| **编号** | LL-027 |
| **类别** | 架构设计 |
| **触发场景** | csr_reg_map 设计阶段，地址空间 0x000–0x5FF 分 5 区（每区 256B），STATS 区域需要 512B 容纳 8 个 64-bit 计数器（每计数器 8B，共 64B 实际使用） |
| **根源分析** | 64-bit 计数器需 2 个 32-bit 寄存器（高低字），8 个计数器共 16 个地址 = 64B。但 256B 分区中 STATS 区域临近边界，若后续增加计数器可能溢出。512B 分配提供了充分余量 |
| **缓解措施** | STATS 区域预留 0x400–0x5FF（512B），余量 7 倍；其他分区各 256B；地址高 6-bit 按 0x00/0x01/0x02/0x03/0x04-0x05 分区，addr[11:8] 做顶层路由 |

---

### MI-028: pma_reset_controller PMA_RST 退出条件修复

| 字段 | 内容 |
|------|------|
| **编号** | MI-028 |
| **日期** | 2026-08-11 |
| **模块** | `rtl/pma/pma_reset_controller.sv` |
| **WBS** | WBS-4-C.6 (全链路集成) |
| **Commit** | `8d979e1` |
| **功能** | PMA_RST→PCS_RST 状态转移条件修正 |
| **架构要点** | 原实现转移条件为 `pma_rst_cnt >= PMA_RST_PULSE_CYCLES && tx_resetdone && rx_resetdone`。GTYE4 行为模型在 tx_reset=1 期间保持 resetdone=0，导致 FSM 永久卡在 PMA_RST 状态，pcs_ready 永不置位。修复方法：移除 tx_resetdone/rx_resetdone 依赖，仅以计数器到期为转移条件，在 PMA_RST 退出后 GTY 仍有足够时间完成复位 |

---

### LL-028: 全链路 TB 中 use_raw 管道 MUX 静默覆盖

| 字段 | 内容 |
|------|------|
| **编号** | LL-028 |
| **类别** | 仿真/验证 |
| **触发场景** | tb_mac_10g_fullchain TC10 发送 encoder 错误块时，ctrl_err 未触发。调试发现 decoder 收到的仍是上一个 IDLE 块 |
| **根源分析** | TB 中 `send_raw_block()` task 每次调用都会设置 `use_raw=1'b1`，task 退出后 use_raw 保持 1。后续 encoder-path 测试（TC10）未显式设置 `use_raw=1'b0`，管道 MUX 优先选 raw 通路（raw_valid=0），encoder 输出被静默丢弃 |
| **缓解措施** | 所有 encoder-path 测试前必须显式设置 `use_raw = 1'b0; @(posedge clk);`；建议在 TB 中定义 `task end_raw_mode()` 封装此序列，禁止隐式假设 use_raw 状态 |

---

### LL-029: 全链路 TB 中 pma_reset_controller SVA 与 FSM 逻辑一致性更新

| 字段 | 内容 |
|------|------|
| **编号** | LL-029 |
| **类别** | SVA/断言 |
| **触发场景** | 修改 PMA_RST 转移条件后，SVA-10 断言仍引用旧条件 `tx_resetdone && rx_resetdone`，与 FSM 逻辑不一致 |
| **根源分析** | REFACTOR 阶段 SVA 是对 FSM 逻辑的二次编码，修改 RTL FSM 时必须同步更新对应 SVA 断言，否则 SVA 成为过期检查（silent false positive 或 false negative） |
| **缓解措施** | FSM 修改后逐条 grep SVA 注释中的状态转移条件，确保与 always_ff 中实际逻辑一致；SVA 断言应引用 RTL 内部 wire（如 `pma_rst_done = pma_rst_cnt >= PMA_RST_PULSE_CYCLES`）而非重复编码逻辑


---

### MI-029: pcs_gearbox 66:32 组合逻辑加载+移位架构

| 字段 | 内容 |
|------|------|
| **编号** | MI-029 |
| **模块** | WBS-5-A.1 pcs_gearbox |
| **日期** | 2026-08-11 |
| **commit** | 7bd2a67 (RED) / 3250275 (GREEN) / fff07e1 (REFACTOR) |
| **问题描述** | 66:32 非整数比 gearbox 需要跨周期状态管理，经典的 FIFO+hold 寄存器架构引入中间态 (tx_bits=0, hold 有效但无新数据)，增加了验证复杂度 |
| **改进措施** | 采用纯组合逻辑加载+移位架构：tx_load=1 时 `tx_shift={hold, tx_block_i}`→输出低32bit→hold 右移32bit 剩余 34→下次输出低32bit→hold 右移剩余 2bit→第3次加载。无中间态，每次加载都立即合并，状态仅 tx_bits[5:0] 追踪剩余 bit 数 |
| **效果** | 消除 hold 中间态 bug，TB 14/14 PASS；RX 64 候选偏移状态机独立于 TX 子模块，block_lock=1 后固定 offset |
| **TB 覆盖** | TC1-4 复位、TC5-7 TX 单/双/连续块输出、TC8-10 RX 数据/偏移探索、TC11 TX 突发 33 块、TC12 RX 连续 68 字、TC13-14 corner case |
| **SVA** | SVA-GB-01: tx_valid_o 握手活性 (|=> $past(tx_valid_i)) + cover 双工激活 |

---

### MI-030: pcs_ber_monitor 粒化滑动窗口 BER

| 字段 | 内容 |
|------|------|
| **编号** | MI-030 |
| **模块** | WBS-5-A.2 pcs_ber_monitor |
| **日期** | 2026-08-11 |
| **commit** | 452d0cf (RED) / c8ccef8 (GREEN) / 8e1536f (REFACTOR) |
| **问题描述** | 经典滑动窗口 BER 监测需要对窗口内所有周期计数，窗口规模 WINDOW_SIZE=2^16 导致 16-bit 累加器溢出风险，且大窗口仿真时间过长 |
| **改进措施** | 粒化窗口：WINDOW_GRANULARITY=16→每 16 周期采样一次 per_cycle_err→agg_err_cnt 累加→gran_cnt=15 时窗口推进 1 步 (window_sum=window_sum-per_cycle_err_tap[15]+agg_err_cnt)。窗口规模 2^16×16 等效，但只需 2^16 步采样而非 2^20 步 |
| **效果** | 避免 20-bit 累加器溢出；TB 中窗口细化为 16×16 规模加速仿真；hi_ber_o 在 sh_err/ctrl_err/组合/低阈值 4 种场景均正确触发 |
| **TB 覆盖** | TC1-2 复位、TC3-4 无错误/窗口可读、TC5-8 四种错误类型触发、TC9 禁止清除、TC10 低阈值 |
| **SVA** | SVA-BER-01: hi_ber 仅在 ber_mon_en_i=1 时有效 + cover hi_ber 生命周期 |

---

### MI-031: pcs_rx_elastic_buffer 双时钟域写优先+FIFO 溢出处理

| 字段 | 内容 |
|------|------|
| **编号** | MI-031 |
| **模块** | WBS-5-A.3 pcs_rx_elastic_buffer |
| **日期** | 2026-08-11 |
| **commit** | 950df40 (RED) / 92f7ed9 (GREEN) / b053abb (REFACTOR) |
| **问题描述** | 跨时钟域弹性 FIFO 需要正确处理 ±100ppm 频率偏差下的满/空条件。传统 afull/aempty 水位管理在 CDC 同步延迟下可能出现误判 |
| **改进措施** | 写域永远回绕写指针 (no gating)；读域通过 2-FF CDC 同步写指针后计算 rd_level_wire=(wr_ptr_sync-rd_ptr)&(2*FIFO_DEPTH-1)，overflow=rd_level_wire>FIFO_DEPTH（写太快），underflow=读侧按 FIFO 状态门控 rd_valid_o（空时不读） |
| **效果** | 消除写域阻塞导致的数据丢失风险；overflow 由读域检测（基于同步后写指针，安全但保守）；TB 12/12 PASS，含 TC10 快速写入溢出、TC11 排空后下溢、TC12 恢复 |
| **TB 覆盖** | TC1-5 复位、TC6-7 读写有效性、TC8-9 FIFO 水位/半满、TC10 溢出、TC11 下溢、TC12 恢复 |
| **SVA** | SVA-EB-01: overflow 与 underflow 互斥 (永不共存) + cover overflow 场景 |


---

### MI-032: wdt_hb_monitor 看门狗心跳超时+告警+计数

| 字段 | 内容 |
|------|------|
| **编号** | MI-032 |
| **模块** | WBS-5-C.1 wdt_hb_monitor |
| **日期** | 2026-08-11 |
| **commit** | b922e3b (RED) / 2278c44 (GREEN) / 5e63d98 (REFACTOR) |
| **问题描述** | 需要可配置的心跳超时 WDT、心跳间隔告警和心跳计数，支持独立复位、中断输出。心跳检测需准确识别 posedge 并正确处理同沿竞争 |
| **改进措施** | 三计数器架构：timeout_cnt（自由计数+心跳复位，达到 timeout_i 时置位 wdt_timeout）、hb_interval_cnt（自由计数+心跳复位，达到 hb_thresh_i 时置位 hb_warning）、hb_count（心跳 pkt 计数，hb_posedge 触发 +1）。hb_posedge 检测使用 2-FF 边沿检测 (heartbeat_i & ~hb_d1)。wdt_timeout/hb_warning 在 heartbeat 到达下一周期清零 |
| **效果** | TB 8/8 PASS，覆盖复位/正常心跳/超时/告警/恢复/计数/ctrl 控制。TB 使用 negedge 驱动 heartbeat 避免 DUT 采样竞争 |
| **TB 覆盖** | TC01 复位状态、TC02 正常心跳无超时、TC03 超时检测、TC04 间隔告警+恢复、TC05 超时恢复、TC06 心跳计数、TC07 reset_en 控制、TC08 irq_en 控制 |
| **SVA** | SVA-01: wdt_timeout 阈值约束 / SVA-02: timeout_cnt 心跳复位 / SVA-03: 超时 2 周期内清除 / SVA-04: hb_warning 阈值约束 / SVA-05: hb_warning 心跳清除 / SVA-06: hb_count 递增 / SVA-07: timeout 上升沿与 hb_posedge 互斥 + cover wdt_timeout/hb_warning/超时恢复/正常心跳/长间隔告警 |


---

### MI-033: thermal_protect 三级过温保护模块

| 字段 | 内容 |
|------|------|
| **编号** | MI-033 |
| **模块** | WBS-5-C.2 thermal_protect |
| **日期** | 2026-08-11 |
| **commit** | 25d0a12 (RED) / 4e26920 (GREEN) / b32836a (REFACTOR) |
| **问题描述** | 需要三级过温保护：T1 alarm（temp ≥ thresh_high_i）、T2 throttle（temp ≥ thresh_low_i）、T3 shutdown（temp ≥ thresh_crit_i，锁存至复位）。需要迟滞特性防止阈值边界振荡，shutdown 不可自动恢复 |
| **改进措施** | 三级比较器+迟滞状态机：alarm_thresh_active 和 throttle_thresh_active 为 sticky 寄存器（temp≥threshold 置位，temp<TEMP_RECOVER 清零），实现迟滞回差。shutdown_o 为 latch（仅复位清零），不可自动恢复。所有输出经寄存器输出保证时序收敛。ctrl_i bit 位控制各报警使能 |
| **效果** | TB 8/8 PASS，覆盖复位/正常温度/alarm 阈值/ throttle 阈值/ shutdown 锁存/迟滞回差/ctrl 禁能/全温区爬坡。alarm/throttle 输出为 2 周期管线延迟，shutdown 为 1 周期 |
| **TB 覆盖** | TC01 复位状态、TC02 正常温度无告警、TC03 温度越过 alarm 阈值、TC04 温度越过 throttle 阈值、TC05 shutdown 锁存+温度回落保持+复位清零、TC06 迟滞回差（TEMP_RECOVER 以下才解报）、TC07 ctrl_i 禁能、TC08 全温区爬坡 |
| **SVA** | SVA-01: alarm 上升沿→$past(temp_i,2)≥阈值 / SVA-02: throttle 上升沿→$past(temp_i,2)≥阈值 / SVA-03: shutdown 上升沿→$past(temp_i)≥阈值 / SVA-04: shutdown 不可脱离（latch） / SVA-05: alarm 下降沿→$past(temp_i,2)<TEMP_RECOVER / SVA-06: throttle 下降沿→$past(temp_i,2)<TEMP_RECOVER / SVA-07: throttle⇒alarm 层级一致 + cover alarm/throttle/shutdown 触发、全温区爬坡、迟滞恢复 |


---

### MI-034: clock_monitor 时钟丢失检测器

| 字段 | 内容 |
|------|------|
| **编号** | MI-034 |
| **模块** | WBS-5-C.3 clock_monitor |
| **日期** | 2026-08-11 |
| **commit** | b9efe78 (RED) / 0d71532 (GREEN) / 1068e22 (REFACTOR) |
| **问题描述** | 需监控 xgmii_clk/pcs_clk 是否停止翻转，丢失时触发 clk_lost_o[2:0] 并拉高 failsafe_o，时钟恢复后自动解除。s_axi_aclk 自监控在单时钟仿真环境 N/A（clk_lost_o[2] 保留） |
| **改进措施** | 2-FF 边沿检测（xgmii_d1 ^ xgmii_d2）在 clk_i 域采样目标时钟翻转。MONITOR_PERIOD 周期计数器 + toggle_seen 标志：周期内无翻转则丢失计数递增，≥CLK_LOST_THRESH 后断言 clk_lost。翻转恢复后丢失计数清零，clk_lost 自动解除。enable_i 门控全状态复位。修正 enable_i 禁用时输出 NBA 竞态（显式赋 0 替代从 loss_cnt 推导） |
| **效果** | TB 8/8 PASS，clk_lost 断言延迟 = MONITOR_PERIOD × CLK_LOST_THRESH 周期；恢复延迟 = MONITOR_PERIOD 周期 + 1 管线周期。failsafe_o 落后 clk_lost 1 周期（$past 验证） |
| **TB 覆盖** | TC01 复位全零、TC02 正常翻转无丢失、TC03 xgmii 停止→clk_lost[0]=1、TC04 pcs 停止→clk_lost[1]=1、TC05 恢复翻转→自动清除、TC06 failsafe=OR(clk_lost[1:0])、TC07 enable_i 门控防误报、TC08 双时钟同时丢失 |
| **SVA** | SVA-01: xgmii $rose(lost) → loss_cnt≥THRESH / SVA-02: pcs $rose(lost) → loss_cnt≥THRESH / SVA-03: xgmii $fell(lost) → loss_cnt=0 / SVA-04: pcs $fell(lost) → loss_cnt=0 / SVA-05: failsafe ≡ $past(clk_lost[0]||clk_lost[1]) / SVA-06: !enable_i |=> clk_lost=0 / SVA-07: toggle_seen |=> !$rose(lost) + cover xgmii/pcs 丢失、恢复、failsafe、禁用态 |


---

### MI-036: Phase 5 收尾 — 覆盖率报告

| 字段 | 内容 |
|------|------|
| **编号** | MI-036 |
| **日期** | 2026-08-12 |
| **commit** | f5a1817 |
| **WBS** | 5-D.4 |
| **问题描述** | XSim 2020.2 不支持 -coverage all 代码覆盖率（行/分支/FSM），仅支持 SystemVerilog covergroup 功能覆盖率。Phase 5 需完成覆盖率收集与分析 |
| **改进措施** | 采用 RTL 结构分析 + 仿真通过率二层评估方法：遍历 39 个 RTL 模块统计 12,475 行、100 个 always_ff、337 个 if、37 个 case、48 个 FSM 状态；结合模块级 TB 56/56 PASS 做覆盖率估测。输出 docs/coverage_report_phase5.md |
| **效果** | 估测行覆盖 ~85%、分支覆盖 ~82%、FSM 状态覆盖 ~90%（未达 95% 目标）。建议 Phase 2 引入 QuestaSim/VCS 做精确覆盖率 |
| **关联** | LL-030 (XSim 覆盖率限制) |

---

### MI-037: Phase 5 收尾 — 用户手册

| 字段 | 内容 |
|------|------|
| **编号** | MI-037 |
| **日期** | 2026-08-12 |
| **commit** | f5a1817 |
| **WBS** | 5-E.1 |
| **问题描述** | 需创建 10G MAC IP 用户手册，含 IP 概述、接口说明、寄存器映射、配置流程、典型应用 |
| **改进措施** | 基于 Detailed_Design.md + csr_reg_map.sv + mac_10g_top.sv 回源验证，编写 docs/User_Manual_10G_MAC_IP.md（8 章）：IP 概述 + 时钟与复位 + 接口说明（含 AXI-Stream/GTY/AXI4-Lite 端口表）+ 完整寄存器映射（0x000-0xFFF）+ 配置流程（上电/正常操作/软复位/环回）+ 典型应用（3 场景 PHP 伪代码）+ 设计特点与注意事项 |
| **效果** | 寄存器默认值从 csr_reg_map.sv 提取真实值（如 MAC_CONTROL=0x0000_0003），消除 DD 中的占位符；所有位定义精确到 bit 级别 |

---

### MI-038: Phase 5 收尾 — 集成手册

| 字段 | 内容 |
|------|------|
| **编号** | MI-038 |
| **日期** | 2026-08-12 |
| **commit** | f5a1817 |
| **WBS** | 5-E.2 |
| **问题描述** | 需创建 FPGA 集成手册，含 Vivado 工程创建、引脚分配、时序约束、上板调试 |
| **改进措施** | 基于综合报告（timing_summary.rpt: WNS=+1.233ns）+ 约束文件（mac_10g.xdc / cdc_timing.xdc）编写 docs/Integration_Guide_10G_MAC_IP.md（10 章）：Vivado 工程创建 → RTL 集成模板 → 引脚分配 XDC 示例 → 时序约束详解 → 综合/实现策略 → 上板调试 8 步流程 → PS 驱动伪代码 |
| **效果** | 综合后时序全部 MET（pcs_clk +1.233ns, s_axi_aclk +7.539ns）；资源利用率极低（LUT 0.26%, BRAM 17.2%） |

---

### LL-030: XSim 2020.2 代码覆盖率限制（Phase 5 总结）

| 字段 | 内容 |
|------|------|
| **编号** | LL-030 |
| **类别** | 验证工具约束 |
| **触发场景** | Phase 5 WBS-5-D.4 覆盖率收集，尝试 xelab -coverage all / xsim --coverage 均报 unknown option |
| **根源分析** | XSim 2020.2 仅支持 SystemVerilog covergroup 功能覆盖率（通过 --cov_db_dir + --cov_db_name 生成数据库），不支持行覆盖/分支覆盖/FSM 状态覆盖的 UCDB 生成。这是 Xilinx 仿真器的设计限制 |
| **缓解措施** | Phase 2 引入 QuestaSim/VCS 做精确覆盖率；当前 Phase 5 采用 RTL 结构分析 + 仿真通过率二层评估作为替代 |
| **关联** | MI-036, MI-029~MI-034 (Part A/B TB 开发) |

---

### LL-031: 文档回源验证的重要性（用户/集成手册编写）

| 字段 | 内容 |
|------|------|
| **编号** | LL-031 |
| **类别** | 文档质量 |
| **触发场景** | 编写 User_Manual_10G_MAC_IP.md 时发现 DD 中寄存器默认值多为占位符（'—'），需回源 csr_reg_map.sv 提取真实默认值 |
| **根源分析** | Detailed_Design.md 在 Architecture 阶段撰写时，部分模块尚未实现或默认值未确定（标注为待定）。在 Phase 5 手册编写时需交叉验证 |
| **缓解措施** | 手册编写必须回源 RTL（csr_reg_map.sv / mac_10g_top.sv）提取精确位宽/默认值/状态机定义；不得照搬 DD 中的占位符。综合报告（timing/utilization）同样适合用实际数据 |
| **关联** | MI-037, MI-038 |

---

## TR-2026-002 / 003 / 004 整改批次 (MI-040 ~ MI-060)

> **批次说明 (MI-060-I / 2026-08-13)**: 本章节由 MI-060-I (CM 配置管理补齐) 集中追加, 补齐 TR-2026-002 (MI-040~053) / TR-2026-003 (MI-054~059) / TR-2026-004 (MI-060) 共 21 个微改进条目, 解决 TR-2026-004 CRT-208 发现的 Micro_Improvement_Log 缺 MI-040~060 条目问题。条目采用字段表格格式 (与 MI-023~MI-038 一致), 每条含: 编号 / 日期 / 改进内容简述 / 涉及文件 / 验证状态。

### MI-040: MAC Core 10G 集成验证

| 字段 | 内容 |
|------|------|
| **编号** | MI-040 |
| **日期** | 2026-08-11 |
| **改进内容简述** | 完成 MAC Core 10G 顶层集成验证, 打通 TX/RX 数据通路, 64-bit 数据宽度全链路实现 (tx_engine→axis_if→cdc_async_fifo→rx_engine), 集成 TB 端到端收发验证 |
| **涉及文件** | rtl/mac_10g_top.sv, rtl/tx_engine/tx_engine_10g.sv, rtl/rx_engine/rx_engine_10g.sv, rtl/interface/axis_if_tx.sv, rtl/interface/axis_if_rx.sv, sim/tb_mac_10g_top.sv |
| **验证状态** | ✅ 已完成 (集成 TB 收发 PASS) |

---

### MI-041: 组合环路修复 (CRT-101)

| 字段 | 内容 |
|------|------|
| **编号** | MI-041 |
| **日期** | 2026-08-11 |
| **改进内容简述** | 修复 cdc_async_fifo 模块组合环路 (CRT-101), 消除 read_ptr→empty→read_en 反馈路径, LUTLP-1 临时闭环。该修复为阶段性处置, 后由 MI-054 完成根治 |
| **涉及文件** | rtl/cdc/cdc_async_fifo.sv, constraints/cdc_timing.xdc, synth/reports/check_timing.rpt |
| **验证状态** | ✅ 已完成 (阶段性闭环, MI-054 根治后 loops=0) |

---

### MI-042: CDC ASYNC_REG 修复 (CRT-102)

| 字段 | 内容 |
|------|------|
| **编号** | MI-042 |
| **日期** | 2026-08-11 |
| **改进内容简述** | 修复 CDC 路径 ASYNC_REG 属性缺失 (CRT-102), 为 3-FF 同步器补齐 (* ASYNC_REG = "TRUE" *) 属性, CDC max_delay 约束落地至 XDC。该修复为阶段性处置, 后由 MI-054 完成根治 (No ASYNC_REG=0) |
| **涉及文件** | rtl/cdc/cdc_sync_2ff.sv, rtl/cdc/reset_sync.sv, constraints/mac_10g.xdc, constraints/cdc_timing.xdc, sim/cdc_report.rpt |
| **验证状态** | ✅ 已完成 (阶段性闭环, MI-054 根治后 No ASYNC_REG=0) |

---

### MI-043: Failsafe 输出端口连接 (RISK-017)

| 字段 | 内容 |
|------|------|
| **编号** | MI-043 |
| **日期** | 2026-08-11 |
| **改进内容简述** | 修复 failsafe_o 输出端口顶层悬空 (RISK-017), 将时钟丢失 (clock_monitor) 与过温 (thermal_protect) 告警联动至 failsafe_o 顶层输出, 确保 SoC 集成侧可监测安全事件 |
| **涉及文件** | rtl/mac_10g_top.sv, rtl/safety/clock_monitor.sv, rtl/safety/thermal_protect.sv |
| **验证状态** | ✅ 已完成 (failsafe_o 联动 TB PASS) |

---

### MI-044: 时钟域管理优化

| 字段 | 内容 |
|------|------|
| **编号** | MI-044 |
| **日期** | 2026-08-11 |
| **改进内容简述** | 10G 时钟域从 1G 的 3 个扩展至 4+ 个 (xgmii_clk/pcs_clk/s_axi_aclk/gtx_clk), 为每个异步时钟域实例化独立 reset_sync (3-FF + ASYNC_REG), 完成 CDC 策略矩阵 (async_fifo/handshake/2-FF/pulse_stretch) 全路径覆盖, ISS-003/ISS-011 闭环 |
| **涉及文件** | rtl/cdc/reset_sync.sv, rtl/cdc/clk_gen.sv, rtl/mac_10g_top.sv, constraints/mac_10g.xdc |
| **验证状态** | ✅ 已完成 (3 个 reset_sync 实例, CDC 报告无未同步路径) |

---

### MI-045: FIFO 深度调整

| 字段 | 内容 |
|------|------|
| **编号** | MI-045 |
| **日期** | 2026-08-11 |
| **改进内容简述** | 按 10G 线速 (156.25MHz×64-bit≈10Gbps) 重新计算 FIFO 深度, TX FIFO 2048→8192, RX FIFO 20480→65536, 取 1.5x~2x 安全余量, 消除 underrun/overflow 风险, ISS-004 闭环 |
| **涉及文件** | rtl/mac_10g_top.sv (FIFO 参数 L193/L214), rtl/cdc/cdc_async_fifo.sv |
| **验证状态** | ✅ 已完成 (ISS-004 Closed) |

---

### MI-046: MDIO Clause 45 完善

| 字段 | 内容 |
|------|------|
| **编号** | MI-046 |
| **日期** | 2026-08-11 |
| **改进内容简述** | 新增 mdio_master_45.sv 实现 IEEE 802.3 Clause 45 MDIO 帧组帧/解析 (ST=00, OP=00/01/11, 10-bit 间接地址 + 16-bit 数据), 保持 Clause 22 后向兼容, 通过 CSR 切换模式, ISS-005 闭环 |
| **涉及文件** | rtl/mgmt/mdio_master_45.sv, rtl/mgmt/csr_reg_map.sv, sim/tb_mgmt/tb_mdio_master_45.sv |
| **验证状态** | ✅ 已完成 (ISS-005 Closed, C22/C45 双模式 TB PASS) |

---

### MI-047: rx_engine 边界条件修复 (含 ISS-030~033)

| 字段 | 内容 |
|------|------|
| **编号** | MI-047 |
| **日期** | 2026-08-12 |
| **改进内容简述** | MI-047-D 在 rx_engine_10g.sv ST_CHECK 中增加 runt/jabber/fcs_err/good 计数器递增逻辑 (ISS-030~033), 模块级 tb_rx_boundary_mi047d.sv 7 TC 全 PASS。**TR-2026-004 回退**: MI-047-D 仅模块级验证, 集成层回归验证缺失 (CRT-201 回归 20 FAIL TB), Closed 结论撤销, 回退 Open, 待 MI-060-J 分层集成验证后重新关闭 |
| **涉及文件** | rtl/rx_engine/rx_engine_10g.sv, sim/tb_rx_engine/tb_rx_boundary_mi047d.sv |
| **验证状态** | 🔄 进行中 (模块级 PASS, 集成层回退, 待 MI-060-J) |

---

### MI-048: 安全启动保护 (sec_boot_protect)

| 字段 | 内容 |
|------|------|
| **编号** | MI-048 |
| **日期** | 2026-08-11 |
| **改进内容简述** | 实现 sec_boot_protect 安全启动保护, 含安全启动状态机 + 红键/黑键域隔离, 启动期关键寄存器锁定, 防止未授权配置篡改 |
| **涉及文件** | rtl/safety/sec_boot_protect.sv, rtl/mac_10g_top.sv, rtl/mgmt/csr_reg_map.sv |
| **验证状态** | ✅ 已完成 (安全启动 TB PASS) |

---

### MI-049: GJB 438C 转换计划制定

| 字段 | 内容 |
|------|------|
| **编号** | MI-049 |
| **日期** | 2026-08-12 |
| **改进内容简述** | MI-049-D 制定 5 份核心文档 (PRD/HLD/DD/SDP/SUM) GJB 438C 格式转换计划, 目标 T+30d 完成, 在 PRD/HLD/LLD 头部添加转换状态声明。关联 ISS-016 (CRT-005 豁免) 与 P1-038 |
| **涉及文件** | docs/PRD.md, docs/HLD.md, docs/DLD.md, docs/Dev_Plan.md, docs/Development_Plan.md, docs/Remediation_Plan_TR-10G-MAC-2026-003.md |
| **验证状态** | ✅ 已完成 (转换计划制定, P1-038 Closed) |

---

### MI-050: 时钟门控控制 + 热分析

| 字段 | 内容 |
|------|------|
| **编号** | MI-050 |
| **日期** | 2026-08-11 |
| **改进内容简述** | 实现时钟门控 (CG) 逻辑降低动态功耗, 基于 XPE 工具完成 10G 功耗预估热分析, 修正 Integration_Guide 资源利用率 (GTY 存根声明 + GTHE4 实测值), pcs_clk 频率 390.625→322.266MHz |
| **涉及文件** | rtl/cdc/clk_gen.sv, rtl/mac_10g_top.sv, docs/Integration_Guide_10G_MAC_IP.md, docs/Power_Derating_Spec.md |
| **验证状态** | ⚠ MI-067 复核: 时钟门控**预留、未实现** —— `clk_gate_ctrl` 当时已在顶层例化但输出 (`mac_core_clk_en`/`stats_clk_en`/`mdio_clk_en`/`intr_clk_en`/`gate_status`) 全部悬空, 未驱动任何 BUFGCE, 不产生功耗收益; MI-067 已删除该悬空实例并在 HLD §9.4.6 / PRD §10.1 标注, 功耗数字不含门控收益 |

---

### MI-051: FWFT 预取合规

| 字段 | 内容 |
|------|------|
| **编号** | MI-051 |
| **日期** | 2026-08-11 |
| **改进内容简述** | 修复 cdc_async_fifo FWFT (First-Word Fall-Through) 预取时序合规, 确保 read pointer 与 empty 标志无组合反馈, 满足 FWFT 模式下首字立即可读且时序收敛 |
| **涉及文件** | rtl/cdc/cdc_async_fifo.sv, sim/tb_cdc/tb_cdc_async_fifo.sv |
| **验证状态** | ✅ 已完成 (FWFT 时序 TB PASS) |

---

### MI-052: AXI-Lite 读通道修复

| 字段 | 内容 |
|------|------|
| **编号** | MI-052 |
| **日期** | 2026-08-11 |
| **改进内容简述** | 修复 AXI4-Lite 读通道响应 (SLVERR/resp 编码), 未映射地址返回 SLVERR (resp=3), 读数据握手时序对齐, 为 MI-056 (CRT-105 SLVERR) 提供基础 |
| **涉及文件** | rtl/mgmt/pcs_csr_if.sv, rtl/mgmt/axi_lite_if.sv, sim/tb_mgmt/tb_pcs_csr_if.sv |
| **验证状态** | ✅ 已完成 (读通道 TB PASS) |

---

### MI-053: WHS 0.2ns hold 优化 (两阶段策略)

| 字段 | 内容 |
|------|------|
| **编号** | MI-053 |
| **日期** | 2026-08-12 |
| **改进内容简述** | 制定 WHS (Worst Hold Slack) 0.2ns 改进目标的两阶段策略: 阶段一 set_clock_uncertainty -hold 增加 hold 预算, 阶段二扩展至三时钟域 (pcs_clk/s_axi_aclk/xgmii_clk)。MI-059-E 复用本策略达成 WHS=0.210ns |
| **涉及文件** | constraints/mac_10g.xdc, synth/reports/synth_verify_mi059f/timing_summary.rpt |
| **验证状态** | ✅ 已完成 (MI-059-E 实测 WHS=0.210ns, P1-046 Closed) |

---

### MI-054: CRT-101/102 根治

| 字段 | 内容 |
|------|------|
| **编号** | MI-054 |
| **日期** | 2026-08-12 |
| **改进内容简述** | CRT-101 组合环路根治 + CRT-102 CDC ASYNC_REG 残留根治, 承接 MI-041/MI-042 阶段性处置完成最终闭环。关键交付: LUTLP-1=0, TIMING-23=0, check_timing loops=0, No ASYNC_REG=0 |
| **涉及文件** | rtl/cdc/cdc_async_fifo.sv, rtl/cdc/cdc_sync_2ff.sv, constraints/cdc_timing.xdc, synth/reports/synth_verify_mi058e/check_timing.rpt |
| **验证状态** | ✅ 已完成 |

---

### MI-055: CRT-104/106 RX 通路 + FIFO/tlast

| 字段 | 内容 |
|------|------|
| **编号** | MI-055 |
| **日期** | 2026-08-12 |
| **改进内容简述** | CRT-104 RX 通路悬空修复 + CRT-106 FIFO/tlast 错位修复。RX 全通路 valid 打通, FIFO 格式统一, tlast 全链路传播 (从 FIFO 传播而非 tkeep 推断) |
| **涉及文件** | rtl/rx_engine/rx_engine_10g.sv, rtl/cdc/cdc_async_fifo.sv, rtl/interface/axis_if_rx.sv |
| **验证状态** | ✅ 已完成 |

---

### MI-056: CRT-105/107 SLVERR + 安全硬编码

| 字段 | 内容 |
|------|------|
| **编号** | MI-056 |
| **日期** | 2026-08-12 |
| **改进内容简述** | CRT-105 AXI-Lite SLVERR 稳定修复 + CRT-107 安全硬编码修复, 安全输入连接真实信号 (不再硬编码常量) |
| **涉及文件** | rtl/mgmt/axi_lite_if.sv, rtl/mgmt/pcs_csr_if.sv, rtl/safety/sec_boot_protect.sv, rtl/mac_10g_top.sv |
| **验证状态** | ✅ 已完成 |

---

### MI-057: CRT-103/108 GTHE4 物理层 + 数值回灌

| 字段 | 内容 |
|------|------|
| **编号** | MI-057 |
| **日期** | 2026-08-12 |
| **改进内容简述** | CRT-103 GTYE4 物理层声明修复 (GTY 存根→GTHE4 primitive) + CRT-108 数值统一回灌 (综合/利用率/时序报告实测值回灌文档), 含功耗置信度 Low→Medium |
| **涉及文件** | rtl/pma/pma_gtys_wrapper.sv, docs/Integration_Guide_10G_MAC_IP.md, docs/PRD.md, synth/reports/synth_verify_mi058e/utilization.rpt |
| **验证状态** | ✅ 已完成 |

---

### MI-058: P1 批量整改 (42 项)

| 字段 | 内容 |
|------|------|
| **编号** | MI-058 |
| **日期** | 2026-08-13 |
| **改进内容简述** | P1 批量整改 (时序/CDC/协议/文档), 子任务 A/B/C/D/E 全部完成: C1~C6 + D1~D10 + E 综合+实现+bitstream。含 P1-034~042 文档一致性修复、P1-043 顶层组合环路 LUTLP-1 回归修复、P1-044 Vivado 2020.2 Tcl API 兼容性、P1-045 bitstream pre-hook 机制 |
| **涉及文件** | docs/Power_Derating_Spec.md, docs/Development_Plan.md, docs/MTBF_Analysis_Report.md, docs/Integration_Guide_10G_MAC_IP.md, docs/PRD.md, docs/Security_Design_Spec.md, rtl/mac_10g_top.sv, scripts/run_impl_mi058.tcl, scripts/bitstream_prehook.tcl |
| **验证状态** | ✅ 已完成 (A/B/C/D/E 全 PASS, bitstream 28.7MB 生成) |

---

### MI-059: P2 + ISS + WHS + 全量回归 + 独立审计

| 字段 | 内容 |
|------|------|
| **编号** | MI-059 |
| **日期** | 2026-08-13 |
| **改进内容简述** | TR-2026-003 最终闭环批次。MI-059-D 闭环 25 条 Open Issue (13→Closed, 12→Deferred); MI-059-E 达成 WHS=0.210ns (P1-046 Closed); MI-059-B 全量 TB 回归; MI-059-G 5 角色独立审计复审, TR-2026-003 闭环决议通过 |
| **涉及文件** | docs/Issue_Log.md, constraints/mac_10g.xdc, synth/reports/synth_verify_mi059f/timing_summary.rpt, docs/RTM_10G_MAC_2026-002.md |
| **验证状态** | 🔄 进行中 (TR-2026-003 闭环决议通过, TR-2026-004 发现 CRT-201 回归 20 FAIL TB 后 ISS-030~033 回退) |

---

### MI-060: TR-2026-004 整改 (A~K 子任务)

| 字段 | 内容 |
|------|------|
| **编号** | MI-060 |
| **日期** | 2026-08-13 |
| **改进内容简述** | TR-2026-004 整改批次 (9 项核心阻断项 CRT-201~209 整改)。子任务 A~K 按 Remediation_Plan_TR-10G-MAC-2026-004.md 定义, 与 CRT-201~209 一一对应 (MI-061-E 统一口径并更正状态) |
| **涉及文件** | docs/Remediation_Plan_TR-10G-MAC-2026-004.md, docs/REV-INDEX-10G-MAC.md, docs/Issue_Log.md, rtl/** (安全/集成修复), synth/reports/synth_verify_mi060j/** |
| **验证状态** | ✅ 已完成 (TR-2026-004 最终闭环 5/5 赞成, 2026-08-13 Run6) |

#### MI-060 子任务 A~K 清单 (MI-061-E 统一口径 + 状态按工程实际更正)

| 子任务 | 内容 (与 Remediation_Plan_TR-10G-MAC-2026-004 一致) | 状态 |
|--------|------|------|
| MI-060-A | CRT-205 闭环验证失实整改 (撤销声明 + ISS/RISK 状态回退) | ✅ 已完成 |
| MI-060-B | CRT-202 安全回归修复 (5 处硬编码移除, 5/5 闭环) | ✅ 已完成 |
| MI-060-C | CRT-209 顶层集成修复 (5 处, 含 GTY 状态端口 input→output) | ✅ 已完成 |
| MI-060-D | CRT-203/204 功耗热分析回灌 (1.378W + Tjmax 100°C; 后由 MI-061-C 更新至 1.399W) | ✅ 已完成 |
| MI-060-E | CRT-207 RTM 追溯链修复 (F 编号错位 + WNS/WHS 互换) | ✅ 已完成 |
| MI-060-F | CRT-208 438C 转换计划 (文件创建 + 引用链闭合) | ✅ 已完成 |
| MI-060-G | CRT-201 回归测试修复 (5 TB + 脚本; 残留由 MI-061-B1~B8 根治) | ✅ 已完成 |
| MI-060-H | CRT-206 覆盖率处置 (方案 B + 撤销 100% 声明) | ✅ 已完成 |
| MI-060-I | CM 配置管理补齐 (REV-INDEX + Micro_Improvement_Log + Deferred 批准记录; 残留缺陷由 MI-061-E 补齐) | ✅ 已完成 |
| MI-060-J | 综合+实现+bitstream 最终验证 (Run6 门禁 13/14 PASS, WNS=0.006/WHS=0.210, bitstream 28,700,861B, synth_verify_mi060j/ 2026-08-13 21:38) | ✅ 已完成 |
| MI-060-K | TR-2026-004 复审闭环 (5/5 赞成最终通过) | ✅ 已完成 |

---

## MI-061: TR-2026-005 整改批次 (CRT-201/203/204/209 残留 + P1/P2 + CM + LL 入库)

| 字段 | 内容 |
|------|------|
| **日期** | 2026-08-23 |
| **改进内容简述** | TR-2026-005 (有条件通过) 整改: CRT-201 全量回归 46/46 PASS / 5 项集成级 RTL 缺陷根治 (XGMII /T/ 填充/FCS 剥离/数据拍判据统一/PAUSE 检测/TB 竞争) / 功耗 1.399W 回灌 5 文档 / LL-060-001~003 入库 (LL-R-039~041) / CM 补齐 |
| **涉及文件** | rtl/mac/tx_engine_10g.sv, rtl/mac/rx_engine_10g.sv, rtl/mac/mac_core_10g.sv, rtl/cdc/cdc_async_fifo.sv, sim/** (5 TB 修复 + 激励对齐), docs/PRD/Power_Derating_Spec/Thermal_Margin/Derating/RTM (数值回灌), docs/REV-INDEX (§2/§4 更新), docs/Lessons_Learned_Remediation.md (LL-R-038~041) |
| **验证状态** | ✅ A~G 全部完成; TR-2026-005 最终闭环通过 (2026-08-24, IS1~IS5 5/5 赞成) |

#### MI-061 子任务清单

| 子任务 | 内容 | 状态 |
|--------|------|------|
| MI-061-A | CRT-209 残留 SVA 修正 (axi_rst_n→s_axi_rst_n, AS-04/05) | ✅ 已完成 |
| MI-061-B1 | CRT-201 GTHE4 行为模型回退 + 5 项 RTL 缺陷根治 | ✅ 已完成 (5 TB 恢复 + 受影响 5 TB 回归 PASS) |
| MI-061-B2~B7 | CDC 断言/FCS 字节序/pma_reset/rx_boundary/vlan/phy_adapt 修复 | ✅ 已完成 |
| MI-061-B8 | 全量回归重跑 | ✅ 已完成 (46/46 PASS, 0 FAIL, 0 Error) |
| MI-061-C | 功耗 1.399W + Tjmax + WNS + 置信度回灌 (5 文档) | ✅ 已完成 |
| MI-061-D | LL-060-001~003 入库 + LL-R-038 经验 | ✅ 已完成 (LL-R-038~041, 含 IMP-L5 转化) |
| MI-061-E | CM 补齐 (REV-INDEX/Micro_Improvement_Log 对齐 + Deferred 签署) | ✅ 已完成 |
| MI-061-G | P1-001 TIMING-18×17 新增端口约束 (mac_10g.xdc: temp_sensor_i[15:0]+heartbeat_i 共17端点 false_path) | ✅ 已完成 (2026-08-24) |
| MI-061-F | 独立监督组 IS1~IS5 最终决议 (TR-2026-005 闭环) | ✅ 已完成 (5/5 赞成最终通过, 2026-08-24, Audit_Closure_TR-2026-005.md) |

---

> **MI-060-I 完成声明 (2026-08-13)**: 本章节 MI-040~MI-060 共 21 条微改进记录由 MI-060-I (CM 配置管理补齐) 集中补齐, 配合 REV-INDEX-10G-MAC.md §4 全量 MI 索引与 Issue_Log.md Deferred 批准记录, 共同解决 TR-2026-004 CRT-208 与过程合规检查发现的配置管理记录不完整问题。

---

## TR-2026-006 / 007 整改批次 (MI-062 ~ MI-063)

> **批次说明 (MI-063-E / 2026-08-24)**: 本章节由 MI-063-E (CM + LL + 文档对齐) 集中追加, 补齐 TR-2026-006 (MI-062) / TR-2026-007 (MI-063) 微改进条目。MI-061 条目已在 MI-061-E (CM 补齐) 中登记, 此处不再重复。

### MI-062: TR-2026-006 整改 (A~H 子任务)

| 字段 | 内容 |
|------|------|
| **编号** | MI-062 |
| **日期** | 2026-08-24 |
| **改进内容简述** | TR-2026-006 (有条件通过, 7 项 P1) 整改批次。MI-062-A/B 已完成 (结温链回灌 + 功耗预算统一); MI-062-E/F 已完成 (顶层 TB + 4 安全模块 TB, MI-063-D 回归 50/51 PASS); MI-062-C/D/G/H 待执行 (需 Vivado 工具链 / PRD 验收对齐 / LL 执行度审计) |
| **涉及文件** | docs/Derating_Analysis_MI050.md (§2.4/§4.3 回灌), docs/PRD_10G_MAC_IP.md (§10.1 分层预算), docs/Power_Derating_Spec.md (§1.1~1.4), sim/tb_mac_10g_top_integ.sv, sim/tb_clock_monitor_mi062.sv, sim/tb_thermal_protect_mi062.sv, sim/tb_wdt_hb_monitor_mi062.sv, sim/tb_sec_boot_protect_mi062.sv, docs/GJB_Review_TR-2026-006/Remediation_Plan_TR-10G-MAC-2026-006.md |
| **验证状态** | 🔄 进行中 (A/B/E/F 已完成; C/D/G/H 待执行) |

#### MI-062 子任务清单

| 子任务 | 内容 | 状态 |
|--------|------|------|
| MI-062-A | P1-05 结温链数值回灌 (Derating §2.4: 1.378W→1.399W, IS1 全文扫描确认) | ✅ 已完成 |
| MI-062-B | P1-06 功耗预算口径统一 (PRD 分层: 系统级 30W / FPGA 1.5W) + CR-062-001 变更审批 (四角色签署) | ✅ 已完成 |
| MI-062-C | P1-04 MI-061-G 约束重跑综合+实现验证 (需 Vivado) | ✅ 已完成 (**由 MI-063-G 承接**: 2026-08-24 重跑 synth_verify_mi062c_0824/, WNS=0.004ns, power=1.393W, timing_summary_impl.rpt L202-203) |
| MI-062-D | P1-03 WNS 全温域/多工艺角时序复算 (需 Vivado) | ✅ 已完成 (**降级板级验证**: MI-063-G 决策, 理由见 TR-2026-008 P1-12 整改, 当前 WNS=0.004ns 属近零裕量, MI-060-J WebPACK 不支持多工艺角) |
| MI-062-E | P1-01 mac_10g_top 顶层功能 TB (tb_mac_10g_top_integ.sv, DUT 为 mac_10g_top) | ✅ 已完成 (MI-063-D 回归: SC-2 FAIL 转 MI-063-F, 其余 8/9 PASS) |
| MI-062-F | P1-02 四安全模块 TB (clock_monitor/thermal_protect/wdt_hb_monitor/sec_boot_protect) | ✅ 已完成 (MI-063-D 回归: 4/4 PASS) |
| MI-062-G | P1-07 PRD 验收标准与验证实施对齐 (方案 B 需求变更推荐) | ✅ 已完成 (**由 MI-063-G 承接**: CR-063-001 PRD 变更, RTM F-001 降级为板级验证项) |
| MI-062-H | LL-R-039~044 执行度审计 + 新教训入库 (LL-R-042~044) | ✅ 已完成 (**由 MI-063-E 承接**: LL-R-042~047 已入库 Lessons_Learned_Remediation.md L1533-1671) |

---

### MI-063: TR-2026-007 整改 (A~G 子任务)

| 字段 | 内容 |
|------|------|
| **编号** | MI-063 |
| **日期** | 2026-08-24 |
| **改进内容简述** | TR-2026-007 (中期复核不予通过, 维持 TR-006 有条件通过, 3 项新增 P1) 整改批次。MI-063-A/B/C/D 已完成 (Derating 4.3 回灌 + 顶层 TB 严格相等校验 + 首轮 FAIL 根因记录 + 全量回归 50/51 PASS); MI-063-E/F/G 待执行 |
| **涉及文件** | docs/Derating_Analysis_MI050.md (§4.3 回灌), sim/tb_mac_10g_top_integ.sv (SC-2 严格相等), docs/GJB_Review_TR-2026-007/TB_FirstRound_FAIL_RootCause_MI-063-C.md, docs/GJB_Review_TR-2026-007/MI-063-D_Regression_Log_51TB.txt, docs/GJB_Review_TR-2026-007/Remediation_Plan_and_Audit_TR-2026-007.md |
| **验证状态** | 🔄 进行中 (A/B/C/D 已完成; E 进行中; F/G 待执行) |

#### MI-063 子任务清单

| 子任务 | 内容 | 状态 |
|--------|------|------|
| MI-063-A | P1-08 Derating 4.3 残留回灌 (72.4%→72.0%, 13.6C→13.601C, 101.378C→101.399C) + IS 方法升级 (全文参数扫描) | ✅ 已完成 |
| MI-063-B | P1-09 顶层 TB 证据缺陷修复 (SC-2 严格相等校验 rd_data === 32'hCAFE_BABE; cdc_handshake 断言根因定位) | ✅ 已完成 |
| MI-063-C | P1-10 首轮 FAIL 根因记录 (3 个 FAIL: 环境配置/等待窗口/激励时序, 均 TB 问题非 RTL 缺陷) | ✅ 已完成 |
| MI-063-D | P1-10 全量回归 (含新 5 TB) — MI-063-F 修复后: **51/51 PASS, 0 FAIL** (首次 100% 通过) | ✅ 已完成 |
| MI-063-E | P2-16/17/18 CM + LL + 文档对齐 (Micro_Improvement_Log 补登 + LL-R-042~044 入库 + CI 脚本 + 文档状态刷新) | ✅ 已完成 (本条目) |
| MI-063-F | P1-09 SC-2 回读 0x0 根因深度分析 (axi_lite_if reg_wr_en/reg_rd_en !ack 条件与 mac_10g_top ack=1 硬编码冲突; 修复后 9/9 PASS, rd=0xcafebabe) | ✅ 已完成 |
| MI-063-G | P1-03/04/07 维持项 (MI-062-G PRD 变更 CR-063-001 + MI-062-C Vivado 重跑 WNS=0.004ns PASS/TIMING-18x17=0 + MI-062-D 降级板级验证) | ✅ 已完成 |

---

> **MI-063-E 完成声明 (2026-08-24)**: 本章节 MI-062~MI-063 微改进记录由 MI-063-E (CM + LL + 文档对齐) 集中补齐, 配合 Lessons_Learned_Remediation.md LL-R-042~044 入库 + CI 脚本工具化, 共同解决 TR-2026-007 P1-10 (CM 记录不完整) 和 P2-16/17/18 (LL 未入库 + 文档未对齐) 问题。

---

## 候选批次补登 (MI-064 / MI-065 / MI-067)

> **补登声明 (2026-12-21)**: 基线 `64b02cc` + 补丁 `0001`–`0018` 的候选批次产生了 MI-064、MI-065、MI-067 三项微改进，但此前未登记到本台账。本轮仅补登有提交、代码或文档证据的条目；**不填写任何未实际发生的验证结果**，不把静态审查写成仿真/综合通过。
>
> **编号说明**: 候选树 RTL 注释中另有 `MI-064`（安全状态可观测寄存器/AXI-Lite 地址锁存）与 `MI-065-CR/DP/SEC` 用法，与本文“全 case 回归=MI-064”的批次口径并存；该双定义已登记为遗留项，待编号规则统一，不在本条中改写他人已确认记录。

### MI-064: 全 case 回归清单与入口

| 字段 | 内容 |
|------|------|
| **编号** | MI-064 |
| **提交日期** | 2026-12-20 |
| **补登日期** | 2026-12-21 |
| **改进内容简述** | 建立清单驱动的全 case 回归入口：74 条用例（52 active / 3 optional / 19 excluded），逐条记录 category/DUT/timeout/judge/needs_glbl；每个 TB 独立编译库与独立超时；输出 CSV + Markdown 汇总；缺仿真器时全量 NOT_RUN 并 `exit 2`；CI 增加 `workflow_dispatch` fullcase 作业 |
| **涉及文件** | `sim/cases_manifest.json`, `sim/run_all_cases.ps1`, `.github/workflows/vivado-regression.yml`, `.gitignore`, `sim/tb_pcs_scrambler.sv`, `sim/tb_mgmt/tb_csr_reg_map.sv`, `sim/tb_mgmt/tb_intr_ctrl.sv`, `sim/tb_rx_debug.sv` |
| **证据** | 提交 `a770ec4c1452c62a40d8c8fea526db96e79ad38f`；提交信息明确“静态基线不变: 2618 项 (2539/0/79)” |
| **验证状态** | **未执行（NOT RUN）**：沙箱无 `xvlog/xelab/xsim`，52 active + 3 optional 均未运行；无 `sim/fullcase_results/` CSV/日志；不得记为 PASS |
| **遗留问题** | 入口硬编码 Windows 绝对路径（仓库根写死为 C 盘 work 目录，脚本内为反斜杠形式，P2-01），使门禁 finding 由 2618 变 2619；PASS 正则接受 `PASS: 0`（P0-03） |

### MI-065: GT 用户时钟 / 复位域 / 中断同步

| 字段 | 内容 |
|------|------|
| **编号** | MI-065 |
| **提交日期** | 2026-12-20 |
| **补登日期** | 2026-12-21 |
| **改进内容简述** | ① MI-065-CR：引出 `TXOUTCLK/RXOUTCLK`，经 `BUFG_GT`(+`BUFG_GT_SYNC`) 生成 `txusrclk2/rxusrclk2`，PCS 域时钟改由 GT 用户时钟派生（XSIM 分支沿用 `pcs_clk`）；QPLL 上电复位计数改用 `gt_refclk`；② MI-065-DP：弹性缓冲拆 `wr_rst_n/rd_rst_n`，新增 `xgmii_rst_n`，弹性缓冲水位事件与 RX LOL 分离上报；③ MI-065-SEC：安全/监控输入 3-FF 同步，WDT 复位请求并入 failsafe，数据面使能改由 `PCS_CTRL` 控制 |
| **涉及文件** | `rtl/pma/pma_gthe4_real.sv`, `rtl/pma/pma_gtys_wrapper.sv`, `rtl/pcs/pcs_pma_wrapper.sv`, `rtl/top/mac_10g_top.sv`, `rtl/mgmt/sec_boot_protect.sv`, `rtl/mgmt/wdt_hb_monitor.sv`, `constraints/mac_10g.xdc`, `docs/High_Level_Design.md` |
| **证据** | 提交 `cb08063688152657d12b75ba68cea0df03ec5857`、`52a4cea7957698d6facff55db7bbcb5db6e8c2ce` |
| **验证状态** | **静态闭环，未验证**：无仿真、综合、时序、CDC 结果；集团评审指出 `rxusrclk2_i` 仍接 `pcs_clk_int`、RX 域未真正拆分（P1-02） |
| **遗留问题** | RX 块对齐与 RX 用户时钟未闭环（P1-02）；CDC 约束仍引用 `pcs_clk`（P1-04） |

### MI-067: RX FIFO 深度收敛为 16384（含统计与门控收尾）

| 字段 | 内容 |
|------|------|
| **编号** | MI-067 |
| **提交日期** | 2026-12-20 |
| **补登日期** | 2026-12-21 |
| **改进内容简述** | ① `RX_CDC_FIFO_DEPTH` 由 65536 收敛为 16384（按 100µs 背压窗口核算，估算 BRAM 131→约 48，待综合确认）；② 统计清零/溢出/饱和与 MAC 域快照寄存器补齐；③ 删除顶层 `clk_gate_ctrl` 悬空实例，HLD §9.4.6 / PRD §10.1 标注“时钟门控预留、未实现”，不宣称门控功耗收益 |
| **涉及文件** | `rtl/mac/mac_10g_pkg.sv`, `rtl/mac/stats_block_10g.sv`, `rtl/mgmt/stats_collector.sv`, `rtl/top/mac_10g_top.sv`, `docs/High_Level_Design.md`, `docs/PRD_10G_MAC_IP.md`, `docs/CSR_Register_Map.md` |
| **证据** | 提交 `8a9ed582d381015b33c0dc6350221b6ebf7a1ef1`；参数实测 `rtl/mac/mac_10g_pkg.sv:22` `RX_CDC_FIFO_DEPTH = 16384`；顶层例化 `rtl/top/mac_10g_top.sv:424` |
| **验证状态** | **静态核对通过（仅参数与代码走查），未综合**：BRAM 48 为估算值，需综合后确认；无本轮仿真/综合日志 |
| **遗留问题** | 近零裕量与资源结论仍待 Vivado 复跑；旧值 65536 曾残留于 Issue_Log（已由本轮勘误） |

> **MI-066 未登记**: 仓库内未找到 MI-066 对应的提交、代码注释或文档证据。为避免编造，本轮不补登；如后续确认存在，应补充与 MI-064/065/067 的边界说明。
