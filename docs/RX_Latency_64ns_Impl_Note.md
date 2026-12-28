# RX 延迟压到 ≤64 ns 的实施说明（PERF-RX-LAT-64NS）

> 分支 `perf/rx-latency-64ns`（基线 `c6f4d06`，含 0001–0018 修复栈）。
> 指标来源：PRD §4.3 / RTM P-005「RX 延迟 ≤ 64 ns」。**本轮不修改 PRD / RTM 的任何数值**。
> 动态测量（XSim / Vivado）在云端沙箱一律 **NOT RUN**；本文中的延迟与漂移数字全部来自
> 周期级模型 `sim/latency/rx_latency_model.py` 与漂移检查器 `sim/latency/eb_drift_check.py`。

---

## 1. 结论先行

- **PRD 口径（XGMII RX 出弹性缓冲 → AXI-Stream tvalid）：37.75 ns 典型 / 42.55 ns 最坏，满足 ≤64 ns。**
  该口径下延迟与弹性缓冲配置几乎无关（改 N 不改变该段），因此"把 EB 从 16 压到 8 就能把 RX 延迟压到 64 ns"这一假设**不成立于该口径**——它本来就已经达标。
- **线侧口径（GTY RX 32-bit 字 → AXI-Stream）：现状 175.7 ns 典型 / 181.9 ns 最坏；
  本轮压缩后 67.1 ns 典型 / 73.1 ns 最坏**（N=8 + 启动窗口 2 拍，模型最优配置）。
  距 64 ns 仍差 **约 3.1 ns（典型）/ 9.1 ns（最坏）≈ 0.5～1.5 个 XGMII 拍**。
- 该缺口卡在三处**结构性**开销上，均在本轮授权范围之外：
  1. `pcs_gearbox` RX 组块：66 bit 需 3 个 32-bit 字，**最少 2.0625 pcs 拍 = 6.40 ns**，"1 拍"不可能；
  2. `cdc_async_fifo` FWFT + 3-FF 同步（禁改跨域握手语义）；
  3. `rx_engine_10g` 2 拍 + `axis_if_rx` 1 拍输出寄存（6.4/6.4/10 ns）。
- 顺带修掉两个真实缺陷（不改功能语义，都在「重新核算 almost_full/almost_empty 与启动屏蔽窗口」授权范围内）：
  - **水位回绕补偿错误**：`(FIFO_DEPTH+1)+wr-rd` 与 `2^PT_W` 指针空间不一致 → wr<rd 时水位被高估；
  - **删除 IDLE 列不排空**：原实现删除拍不输出、指针只 +1，与普通读拍消耗条目数相同 →
    读侧恒速自由走时水位只增不减，**+100 ppm 下 FIFO 必然溢出并覆盖未读数据**（模型可复现，见 §5）。

---

## 2. 基线确认

`c6f4d06` 上逐个核对 0001–0018 修复栈的 9 个标志物，全部在位：

| 标志物 | 证据 |
|---|---|
| 统一 XGMII 常量 | `rtl/mac/mac_10g_pkg.sv`（`XGMII_TXC_IDLE` 等） |
| FCS 生成/校验 | `rtl/mac/crc32_gen_10g.sv` / `crc32_chk_10g.sv` |
| CDC FIFO | `rtl/cdc/cdc_async_fifo.sv` |
| GT 复位 FSM | `rtl/pma/pma_reset_controller.sv` |
| 中断 0x300 | `rtl/mgmt/csr_reg_map.sv` |
| 安全门控 | `rtl/mgmt/*protect*` + `sec_fault_o` |
| 统计 0x660 | `rtl/mgmt/csr_reg_map.sv` STATS_CTRL |
| VLAN | `rtl/mac/vlan_tag_10g.sv` |
| 全 case 清单 | `sim/cases_manifest.json` |

---

## 3. 测量口径与探针

模型 `sim/latency/rx_latency_model.py` 设 4 个探针（时间戳统一取寄存器更新沿）：

| 探针 | 含义 | 时钟 |
|---|---|---|
| `P_line` | gearbox 输出含 SFD 的块中**第一个 32-bit 字**进入 gearbox 的沿 | pcs_clk |
| `P_block` | 该块写入弹性缓冲的沿 | pcs_clk |
| `P_xgmii` | 弹性缓冲输出该列（PCS→MAC XGMII）的沿 | xgmii_clk |
| `P_axis` | `m_axis_rx_tvalid` 首拍 | s_axi_aclk |

- **PRD 口径 = P_xgmii → P_axis**（与 RTL 的 `mac_10g_top.sv:611-613` 内部 XGMII 总线一致，
  也是新增 TB `sim/tb_rx_latency_64ns.sv` 的测量点）。
- **线侧口径 = P_line → P_axis**（从 GTY 侧 32-bit 字起算，比 PRD 口径多出 gearbox 组块）。

帧流前提：单帧 + 帧间排空（`isolated=True`），与 TB 的「每帧发完等待 拍数×10 ns + 200 ns」一致。
理由：AXI 出口 100 MHz×64 bit = 6.4 Gb/s < 10 Gb/s 线速，背靠背连发会把**排队时延**混进测量。

---

## 4. 逐级延迟预算（旧 / 新）

时钟：pcs 3.103 ns、xgmii 6.4 ns、s_axi 10 ns。

| 级 | 模块 | 拍数（旧 → 新） | 折算（旧 → 新） |
|---|---|---|---|
| 1 | `pcs_gearbox` RX 32→66 组块 | 2.0625 pcs 拍（不变） | 6.40 → 6.40 ns |
| 2 | `pcs_block_sync`/`descrambler`/`64b66b_dec` | 0（纯组合） | 0 → 0 ns |
| 3 | `pcs_rx_elastic_buffer` 3-FF 同步 + 输出寄存 | 4 拍（不变） | 25.6 → 25.6 ns |
| 4 | `pcs_rx_elastic_buffer` 稳态驻留（水位） | 21 拍 → 5 拍 | 134.4 → 32.0 ns |
| 5 | `pcs_rx_elastic_buffer` 启动屏蔽窗 `SETTLE_CYCLES` | 20 → 4 拍 | 128.0 → 25.6 ns（仅首帧） |
| 6 | `rx_engine_10g`（IDLE→PREAMBLE→DATA） | 2 拍（不变） | 12.80 → 12.80 ns |
| 7 | `cdc_async_fifo` FWFT + 3-FF | 3 拍（不变，禁改） | 30.0 → 30.0 ns |
| 8 | `axis_if_rx` 输出寄存 | 1 拍（不变） | 10.0 → 10.0 ns |

模型实测汇总（每格 1000 帧；`--level-fix`；单位 ns）：

| 配置 | 帧长 | P_xgmii P50/P99/max | P_block P50/max | P_line P50/max |
|---|---|---|---|---|
| **旧** 32/16/30/settle20/legacy | 64 | 37.75 / 42.55 / 42.55 | 166.59 / 172.59 | 175.90 / 181.90 |
| 旧 | 512 | 37.75 / 42.55 / 42.55 | 166.43 / 172.59 | 175.74 / 181.90 |
| 旧 | 1518 | 37.75 / 42.55 / 42.55 | 166.24 / 172.20 | 175.55 / 181.51 |
| 中间 16/8/14/settle8 | 64 | 37.75 / 42.55 / 42.55 | 89.48 / 95.79 | 98.79 / 105.10 |
| **新** 8/4/4/settle4/skip | 64 | 37.75 / 42.55 / 42.55 | 64.20 / 70.19 | 73.51 / 79.50 |
| 新 | 1518 | 37.75 / 42.55 / 42.55 | 63.84 / 69.80 | 73.15 / 79.11 |
| 新（激进）8/4/4/settle2 | 64 | 37.75 / 42.55 / 42.55 | 57.80 / 63.79 | 67.11 / 73.10 |

要点：
- **P_xgmii（PRD 口径）在四组配置下完全相同** → 该口径早已 ≤64 ns，改 EB 深度不影响它。
  这也说明历史上"EB = 16×3.103 = 49.6 ns"的推算与 RTL 实际不符（读侧自由走 + 预取，
  延迟是"同步 3 拍 + 输出 1 拍 + 驻留水位"，不是"深度 × 拍周期"）。
- P_line 的改善主要来自**启动屏蔽窗口 20→4**和**驻留水位 21→5**，与 depth 本身关系不大。
- gearbox 段恒为 9.31 ns（2.0625 pcs 拍 + 检查余量），不随配置变化。

---

## 5. 弹性缓冲漂移（±100 ppm / 10^6 列）

`sim/latency/eb_drift_check.py`：只建模 `pcs_rx_elastic_buffer` 读写语义（指针/3-FF 同步/插删），
判据为 ①非 IDLE 列序列逐列一致 ②无覆盖写（真实占用 ≤ FIFO_DEPTH）③无重复。

`--slots 1000000`（1e6 列 ≈ 6.4 ms），`--ifg-cols 3`，三种频偏：

| 删除语义 | depth/ovf | ppm | 真实占用 max / mean | overrun 覆盖写 | 数据 mismatch | 结论 |
|---|---|---|---|---|---|---|
| **legacy（现行 RTL）** | 32/30 | +100 | **122** / 72.1 | 890088 | 858466 | **FAIL（溢出覆盖未读数据）** |
| legacy | 32/30 | −100 | 21 / 4.7 | 0 | 0 | PASS |
| legacy | 32/30 | +200 | **224** / 122.9 | 945188 | 911610 | **FAIL** |
| legacy | 16/14 | +100 | **108** / 56.7 | 890088 | 858464 | **FAIL** |
| legacy | 8/4 | +100 | **111** / 58.5 | 970096 | 935745 | **FAIL** |
| **skip（本轮修正）** | 32/30 | +100 | 32 / 30.6 | 0 | 0 | PASS |
| skip | 16/14 | +100 | 16 / 14.6 | 0 | 0 | PASS |
| skip | 16/12 | +200 | 14 / 12.9 | 0 | 0 | PASS |
| skip | **8/4（新默认）** | **+100** | **6 / 5.0** | **0** | **0** | **PASS** |
| skip | 8/4（新默认） | −100 | 5 / 3.0 | 0 | 0 | PASS |
| skip | 8/4（新默认） | +200 | 6 / 5.0 | 0 | 0 | PASS |

**根因**：原 `del_idle` 分支「不输出 + 指针 +1」消耗的条目数与普通读拍相同，
读侧又在每个 xgmii 拍自由走 → 删除对水位**没有任何收敛作用**；+ppm 频偏下水位单调上升
（1e6 列累计 100 条，实测 122 条含启动填充），`OVERFLOW_THRESHOLD=30/32` 只留 2 条余量、
3-FF 同步滞后又是 3 条，`level` 永远追不上真实占用，最终覆盖未读数据。
修正为「删除拍同拍输出下一条目、指针 +2」（净排空 1 条）后，各档配置在 ±200 ppm 下都有界，且
**depth=8 的占用峰值只有 6**（阈值 4 + 同步滞后 3 的安全余量），数据列零丢失/零重复。

> `midframe_delete` 在新语义下会统计到 99~100 次（1e6 列），那是帧尾最后一个数据列之后、
> 下一个 IFG 列被删除时 `frame_open` 仍为真的计数口径问题；`data_mismatch=0` 证明**没有删除过数据列**。


**阈值约束**（写进 RTL 头注释与 DD §8.3）：
`OVERFLOW_THRESHOLD + 3(同步滞后) + 1 ≤ FIFO_DEPTH`。N=8 → 阈值 ≤4；N=16 → 阈值 ≤12。

> 说明：`rx_latency_model.py --mode drift` 的通路级长跑把插删与数据比对混在一起、
> 比对按"位置"对齐，插入/删除 IDLE 后会整体错位，已弃用其漂移结论，
> 改用上述专用检查器（同目录，逐行可对照 RTL）。

---

## 6. gearbox「1 拍对齐」评估

- RX 32→66 为"移位寄存器凑满 66 bit 才出块"的结构（`rtl/pcs/pcs_gearbox.sv:135-175`），
  66 bit > 2×32 bit，**每块最少需要 3 个 32-bit 字**，即 3 个 pcs 拍进入、2.0625 pcs 拍出一个块（6.40 ns）。
- 代码中**不存在额外的"3 拍对齐寄存器级"**；`block_sync_offset_i` 只选择抽取位置，不引入整拍延迟。
  因此"3 拍 → 1 拍"在本结构下**不可行**，最小可行值即 2.0625 pcs 拍（≈6.4 ns，与一个 XGMII 列等长）。
- 位序正确性：`--mode gearbox`（20000 个随机 66-bit 块）往返映射 0 mismatch，字序/块序不变。

---

## 7. RTL 改动清单（最小面）

`rtl/pcs/pcs_rx_elastic_buffer.sv`：

1. 参数默认值：`FIFO_DEPTH 32→8`、`HALF_FULL 16→4`、`OVERFLOW 30→4`、`UNDERFLOW 2`（不变）、
   新增 `SETTLE_CYCLES` 参数 `20→4`（原为局部常量）。
2. 水位：`wr_ptr_synced - rd_ptr_bin`（PT_W 位模减），删除 `(FIFO_DEPTH+1)+…` 的错误补偿。
3. 删除 IDLE：`rd_data_o <= fifo_mem[rd_ptr+1]`、`rd_ptr += 2`、`head_r <= fifo_mem[rd_ptr+2]`
   （保持"只删 IDLE 列，数据列一律按序输出"的语义）。
4. `fifo_level_o` 改为 generate 适配 PT_W（N=8 时 PT_W=4，原 `[5:0]` 越界）。
5. SVA-EB-02 扩展为三态（+1 / 不变 / +2），新增 `cover_idle_delete`。

**未改动**：`pcs_gearbox`、`pcs_pma_wrapper` 连接、`mac_10g_top`、MAC 帧格式/FCS、
`cdc_async_fifo` 握手语义、任何跨域同步器、任何控制位宽。

---

## 8. 门禁与静态检查

| 项目 | 改动前（HEAD c6f4d06） | 改动后 |
|---|---|---|
| `python3 ci/run_all.py` 总数 | **2620**（repo_hygiene 2541 / param_consistency 0 / doc_traceability 79） | **2620**（2541 / 0 / 79） |
| 中间态（只改 RTL、未同步清单/DD） | — | 2621（param_consistency 出现 1 条 `ELASTIC_FIFO_DEPTH 8 ≠ 32`） |
| pyslang 全量解析 error | 7（4×UnknownModule Xilinx 原语 + 3×csr_reg_map 宏） | 7（同一批，0 新增） |
| pyslang 全量解析 diag | 126 | 125 |
| 新增 TB 解析 | — | 0 error（含 TB 的 50 文件集合仍为 7 个既有 error） |

- `ci/params_manifest.py` 的 `ELASTIC_FIFO_DEPTH` 期望值 32→8（**数据**，随 RTL 变更同步；
  checker 判定逻辑未改）。若不动该数据，`param_consistency` 会报 1 条 RTL/清单不一致。
- repo_hygiene 的 2541 条为历史存量（构建生成物/硬编码路径），本轮未触碰。
  **待确认**：是否允许本轮更新 `ci/params_manifest.py` 的期望值；若不允许，则该 1 条 finding 属预期。

---

## 9. Windows + Vivado 2020.2 待跑项（全部 NOT RUN）

```bat
cd sim
:: 1) 新增延迟守卫 TB
call run_rx_latency_64ns.bat            :: 或按 Makefile 风格手工执行:
xvlog --sv -d XSIM -d BEHAVIORAL ^
      ..\rtl\mac\mac_10g_pkg.sv ..\rtl\**\*.sv tb_rx_latency_64ns.sv
xelab -snapshot tb_rx_latency_64ns xil_defaultlib.tb_rx_latency_64ns
xsim tb_rx_latency_64ns --runall
```

验收点：
1. 三段帧长各 1000 帧均有样本，`P50/P99/max ≤ 64 ns`（J1a/J1b/J1c PASS）；
2. `RX 帧数 == TX 帧数`（J2），无丢帧/重复；
3. 弹性缓冲 overflow/underflow 事件为 0（J3），`fifo_level` 直方图集中在 0..8；
4. `tb_pcs_rx_elastic_buffer` 回归通过（新增的 +2 删除语义不破坏原有用例；若原用例断言
   "删除拍 rd_valid_o=0" 需同步更新为"删除拍输出下一条目"）；
5. ±100 ppm 长跑（`eb_drift_check.py` 已模型化；板上/门级可用两个独立时钟源做 1e6 拍验证）；
6. 综合/实现：`vivado -mode batch -source synth/run_vivado.tcl` 的 WNS/WHS 不低于基线，
   `pcs_rx_elastic_buffer` 的 `ram_style=block` 推断不退化（删除拍多读一个地址 → 检查是否仍为单 BRAM 推断）。

---

## 10. 未达标项与下一档可选改动

| 缺口 | 数值 | 卡在哪 | 下一档可选（需授权） |
|---|---|---|---|
| 线侧口径 64 ns | 典型 +3.1 ns / 最坏 +9.1 ns（≈0.5～1.5 个 XGMII 拍） | gearbox 6.40 ns 结构下限 + CDC 3-FF + 输出寄存 10 ns | ① `SETTLE_CYCLES` 4→2（再省 12.8 ns，但启动窗余量降到 2 拍，需评估复位后首帧）② `axis_if_rx` 前移一级输出寄存（省 10 ns，属接口时序改动）③ PRD 口径澄清为 cut-through（P_xgmii 起点）后本项即达标 |
| −100 ppm 下插 IDLE 造成帧内 IDLE（不丢字节） | 17 次/2e5 列 | 弹性缓冲语义固有 | 若要求"帧内不得插 IDLE"，需把插入限制在 IFG（增加判帧状态机，属功能增强） |

**不改 PRD/RTM 数值**；P-004 的 128/100 ns 不一致不在本轮处理范围，原状保留（仍满足）。

---

## 11. 复现命令（沙箱可跑）

```bash
python3 sim/latency/rx_latency_model.py --mode sweep --frames 1000 --seeds 1 --level-fix --del-mode skip
python3 sim/latency/rx_latency_model.py --mode latency --frames 1000 --level-fix --del-mode skip \
        --eb-depth 8 --eb-half 4 --eb-ovf 4 --settle 4
python3 sim/latency/rx_latency_model.py --mode gearbox
python3 sim/latency/eb_drift_check.py --sweep --slots 1000000 --delete-mode skip
python3 sim/latency/eb_drift_check.py --sweep --slots 1000000 --delete-mode legacy   # 复现溢出
python3 ci/run_all.py
```

---

# 追加轮：`axis_if_rx` 前移一级 + `SETTLE` 4→2（目标 GTY 线侧 ≤64 ns）

## 12.1 `axis_if_rx` 的 1 拍到底是什么

前移前的 RX 出口链（`rtl/top/mac_10g_top.sv:425-455`）：

```
u_rx_cdc (cdc_async_fifo, FWFT=1)
   rd_data <= mem[rd_addr_next]        ← BRAM 输出寄存器, 头字 show-ahead
   empty   <= (rptr_gray_next == wptr_sync)   ← 寄存器版本, 与头字同沿
        │
        ▼
u_axis_if_rx
   valid_r/data_r/keep_r/last_r  ← 第 2 级寄存器 (MI-051-D 加的那一级)
        │
        ▼
m_axis_rx_tdata/tkeep/tlast/tvalid (顶层端口)
```

结论：这 10 ns **是纯输出寄存**，不是 FIFO 读延迟，也不是组合路径——
`cdc_async_fifo` 的 FWFT 已把 BRAM 输出打了一级（`rd_data <= mem[...]`），
`empty` 也是寄存器输出；`axis_if_rx` 的寄存器是在这之后**再加**的 1 级。

前移前逐级（上一轮口径）：gearbox 2.0625 pcs 拍 → EB(3-FF + 输出 + 驻留) → rx_engine 2 → CDC 3 s_axi 拍 → **axis_if_rx 1 拍** → 端口。

## 12.2 改动（最小面）

`rtl/interface/axis_if_rx.sv` 去掉该级寄存器，改为 show-ahead 直驱：

```systemverilog
assign m_axis_tdata  = fifo_rd_data[63:0];
assign m_axis_tkeep  = fifo_rd_data[71:64];
assign m_axis_tlast  = fifo_rd_data[72];
assign m_axis_tvalid = !fifo_empty;
assign fifo_rd_en    = !fifo_empty && m_axis_tready;
```

背压语义逐条成立：
- `tready` 低 → 不 pop → `rd_data` 与 `empty` 都不变 → `tvalid/tdata/tkeep/tlast` 自然保持；
- 空 FIFO → `tvalid=0`、不 pop（`empty` 由 FIFO 内部 `rptr_gray_next` 计算，pop 当拍即反映，无下溢）；
- 复位 → `empty` 复位值 1 → `tvalid=0`，无假拍；
- `tlast/tkeep` 与 `tdata` 同源同拍，不会失配。

新增 SVA：`p_hold_under_backpressure`（反压期间四信号保持）、`p_pop_data_expected`
（pop 拍数据必须等于 FIFO 头字）。

**时序风险**：MI-051-D 当年加这一级的原因是 `BRAM→端口` 6.794 ns / WNS −1.802 ns。
现在 FIFO 的 `rd_data` 已是寄存器输出，路径变为 `BRAM→rd_data 寄存器→端口`，
不再存在 BRAM 直通端口的长路径；但"`rd_data` 寄存器→顶层端口"仍是单级，
**必须在 Vivado 2020.2 实现后复核 WNS**（见 §12.6）。

`rtl/pcs/pcs_rx_elastic_buffer.sv`：`SETTLE_CYCLES` 4 → 2（授权范围内；窗口内只预取不输出，
提前退出的最坏后果是多插几个 IDLE 列，不丢数据）。

## 12.3 延迟（模型 1000 帧/段，ns）

> **模型校准修正**：上一轮模型在 s_axi 采样点取了"寄存器更新后"的值，漏计 `axis_if_rx`
> 那 1 拍。本轮改为：`axis_reg=1` 采样本沿之前的寄存器值（+1 s_axi 周期），
> `axis_reg=0`（直驱）采样同沿组合值。因此**上一轮报的旧基线整体 +10 ns**，
> 相对差值不受影响。

| 配置 | 帧长 | 线侧 P50/P99/max | XGMII 口径 P50/P99/max |
|---|---|---|---|
| A 旧基线 32/settle20/带寄存器 | 64 | 185.74 / 191.50 / **191.90** | 47.75 / 52.55 / 52.55 |
| A 旧基线 | 1518 | 185.55 / 191.12 / 191.51 | 47.75 / 52.55 / 52.55 |
| B 上轮末 8/4/4/settle4/带寄存器 | 64 | 83.34 / 89.10 / 89.50 | 47.75 / 52.55 / 52.55 |
| C 8/4/4/settle4/**直驱** | 64 | 73.34 / 79.10 / 79.50 | 37.75 / 42.55 / 42.55 |
| **D 8/4/4/settle2/直驱（本轮终态）** | **64** | **66.94 / 72.70 / 73.10** | **37.75 / 42.55 / 42.55** |
| D | 1518 | 66.75 / 72.32 / 72.71 | 37.75 / 42.55 / 42.55 |

- 相对上轮末（B→D）：线侧 89.50 → 73.10（−16.4 ns = 1 个 s_axi 拍 + 1 个 xgmii 拍）。
- 相对旧基线（A→D）：191.90 → 73.10（−118.8 ns，−62%）。
- **目标 ≤64 ns 未达成**：P50 差 +2.94 ns，max 差 +9.10 ns（≈1.4 个 xgmii 拍）。
  max−P50 的 6.16 ns 中有相当部分是 6.4/10 ns 两个采样栅格的量化（≤1 个 xgmii 拍）。

## 12.4 漂移复跑（`SETTLE=2`，1e6 列，depth 8 / ovf 4）

| ppm | 真实占用 max / mean | 覆盖写 | 数据 mismatch | 重复 | 结论 |
|---|---|---|---|---|---|
| +100 | 6 / 5.00 | 0 | 0 | 0 | PASS |
| −100 | 3 / 3.00 | 0 | 0 | 0 | PASS |
| +200 | 6 / 5.01 | 0 | 0 | 0 | PASS |

`SETTLE` 只影响启动窗口（窗口内不输出），因此对漂移判据无副作用；数据列序列仍逐列一致。

## 12.5 新增/更新的验证

- `sim/tb_axis_if_rx.sv`（新增，FC-076）：`cdc_async_fifo(FWFT)+axis_if_rx` 真实配对，
  TC-1 顺序/内容（4096 字，随机写间隔 + 55% 随机 `tready`）、TC-2 反压稳定性、
  TC-3 单拍帧、TC-4 最大帧（FIFO 深度拍）、TC-5 `tlast/tkeep` 一致性、TC-6 复位中途无假拍；
  失败打印 `RESULT: FAIL` 并 `$fatal(1)`。
- `sim/tb_rx_latency_64ns.sv`（更新）：新增 **GTY 线侧探针** —— 层次化引用
  `u_pcs_pma.u_gearbox.rx_data_i/rx_valid_i` 记录 32-bit 字到达时刻，
  用 `rx_block_o` 的 /S/ 块定位块首字（序号 = 66·b/32），与模型 `P_line` 同口径；
  三段帧长 × 两种口径共 6 条 `max ≤64 ns` 断言，另保留零丢帧/EB 事件为 0 判定。
  **预期**：XGMII 口径 PASS（42.55），线侧口径 FAIL（≈73 ns）—— 这正是与模型一致的缺口证据。
- `sim/latency/rx_latency_model.py`：新增 `--axis-reg/--no-axis-reg` 与采样点修正；
  复跑 1000 帧 × 3 帧长。
- `sim/cases_manifest.json`：登记 FC-076。

## 12.6 门禁与静态

| 项目 | 本轮前 | 本轮后 |
|---|---|---|
| `ci/run_all.py` | 2620（2541/0/79） | **2620（2541/0/79）**，0 新增 |
| `param_consistency` | 0 | **0**（`ELASTIC_FIFO_DEPTH` 期望值上一轮已同步为 8，本轮无需再改） |
| pyslang 全量 error | 7 | 7（同一批），含两个 TB 的 51 文件集合同为 7 |

## 12.7 未达标项与下一档（未实施，需授权）

| 项 | 数值 | 卡在哪 | 下一档 |
|---|---|---|---|
| 线侧 max ≤64 ns | 73.10（差 9.1 ns ≈1.4 xgmii 拍） | ① EB 稳态驻留 ≈5 条 = 32 ns（OVERFLOW_THRESHOLD=4 + 3-FF 滞后 3）② 3-FF 写指针同步 3 个 xgmii 拍 ③ gearbox 6.4 ns 结构下限 ④ 采样栅格量化 | **`OVERFLOW_THRESHOLD` 4→2**：驻留降到 ≈3 条，预计 −12.8 ns → ≈60.3 ns max（需用 `eb_drift_check.py` 复跑 ±100/±200 ppm 确认 occ 峰值 ≤ depth） |
| 组合路径风险 | 未知（NOT RUN） | 去掉了 1 级寄存器, `rd_data 寄存器→顶层端口` 变长 | Vivado 实现后看 WNS；若回退则改用"寄存器前移到 FIFO 读侧"（把 `rd_data` 再打一拍、直驱 port，等效不增净延迟） |

## 12.8 Windows + Vivado 2020.2 待跑

```bat
cd sim
:: 单元 TB
xvlog --sv -d XSIM -d BEHAVIORAL ..\rtl\cdc\cdc_sync_2ff.sv ..\rtl\cdc\cdc_async_fifo.sv ^
      ..\rtl\interface\axis_if_rx.sv tb_axis_if_rx.sv
xelab -snapshot tb_axis_if_rx xil_defaultlib.tb_axis_if_rx
xsim tb_axis_if_rx --runall
:: 延迟守卫 TB (整链)
xvlog --sv -d XSIM -d BEHAVIORAL <pkg + rtl/*.sv> tb_rx_latency_64ns.sv
xelab -snapshot tb_rx_latency_64ns xil_defaultlib.tb_rx_latency_64ns
xsim tb_rx_latency_64ns --runall
```

验收点：
1. `tb_axis_if_rx`：`RESULT: PASS`，TC-1..TC-6 全 PASS；
2. `tb_rx_latency_64ns`：XGMII 口径三条断言 PASS（≤64 ns）；线侧三条**预期 FAIL（≈73 ns）**，
   数值应与本表 D 行一致（±1 个采样栅格）；
3. 零丢帧（J2）、EB overflow/underflow 事件 0（J3）；
4. 综合/实现：`WNS/WHS` 不低于基线，重点看 `u_axis_if_rx` 到 `m_axis_rx_*` 端口的路径；
5. 若采用 12.7 的 `OVERFLOW_THRESHOLD` 4→2，再复跑 TB + 漂移 + 综合。

---

# 追加轮 2：`OVERFLOW_THRESHOLD` 4→2（目标 GTY 线侧 max ≤64 ns）

## 13.1 引用定位（只改阈值相关）

| 位置 | 原值 | 处理 |
|---|---|---|
| `rtl/pcs/pcs_rx_elastic_buffer.sv:33` `parameter OVERFLOW_THRESHOLD` | 4 | **改为 2** |
| 同文件 `:114` `del_idle` 比较、`:160` `overflow_o` 比较 | 引用参数 | 不改（算法未动） |
| 同文件头注释 `:23-26` 阈值约束 | ≤4 | 更新注释（取 2，余量 2） |
| `docs/Detailed_Design.md` §8.3 参数表 / §8.7 延迟表与结论 | 4 | 更新为 2 及新延迟 |
| `sim/tb_pcs_rx_elastic_buffer.sv:31-41` 显式覆盖 | 30 | 保留深配置(32/16/30)语义，仅补 `SETTLE_CYCLES(2)` 与注释说明（见 13.4） |
| `ci/params_manifest.py` | 无 `OVERFLOW_THRESHOLD` 条目 | **无需同步**（该清单只钉 `ELASTIC_FIFO_DEPTH=8`） |

未改动：IDLE 删除/插入算法、`cdc_async_fifo`、`axis_if_rx` 直驱结构、gearbox、MAC 帧格式/FCS。

## 13.2 漂移复跑（`eb_drift_check.py`，depth 8 / ovf 2 / settle 2 / skip，1e6 列）

| 场景 | ppm | 占用 max / mean | 删除 / 插入 | 覆盖写 | mismatch | 重复 | 结论 |
|---|---|---|---|---|---|---|---|
| 随机帧长 64…1518，IFG 3 列 | +100 | 4 / 3.008 | 100 / 0 | 0 | 0 | 0 | PASS |
| 同上 | −100 | 3 / 3.000 | 0 / 99 | 0 | 0 | 0 | PASS |
| 同上 | +200 | 4 / 3.014 | 200 / 0 | 0 | 0 | 0 | PASS |
| 长 idle（IFG 40 列，4e5 列） | 0 | 4 / 3.001 | 4 / 3 | 0 | 0 | 0 | PASS |
| 长 idle | +100 | 4 / 3.004 | 40 / 0 | 0 | 0 | 0 | PASS |
| 长 idle | −100 | 3 / 3.000 | 0 / 39 | 0 | 0 | 0 | PASS |

判据全部为 0：覆盖写、数据列 mismatch、重复、丢字节；占用峰值 4 ≤ depth 8（余量 4 条），
删除/插入都只作用于 IDLE 列。`underflow` 声明：`underflow_o = 水位 < UNDERFLOW_THRESHOLD(2)`，
在上述场景中只在 −ppm 的空闲段出现（设计语义即"水位偏低"指示，不是丢数据），
模型侧以 `idle_inserted` 计（99 次/1e6 列），数据列零丢失。

## 13.3 延迟（模型，每段 ≥1000 帧，ns）

| 配置 | 帧长 | 样本 | 线侧 P50/P99/max | XGMII 口径 P50/P99/max |
|---|---|---|---|---|
| 上一轮终态 8/4/**4**/settle2/直驱 | 64 | 1225 | 66.94 / 72.70 / 73.10 | 37.75 / 42.55 / 42.55 |
| **本轮 8/4/2/settle2/直驱** | **64** | **1225** | **53.00 / 61.46 / 62.31** | **37.75 / 42.55 / 42.55** |
| 本轮 | 512 | 1225 | 53.00 / 61.46 / 62.31 | 37.75 / 42.55 / 42.55 |
| 本轮 | 1518 | 1400 | 52.64 / 61.08 / 61.95 | 37.75 / 42.55 / 42.55 |

- 线侧 max **73.10 → 62.31 ns（−10.79 ns）**，**首次满足 ≤64 ns**（余量 1.69 ns）；P50 53.00。
- 相对最初基线（191.90 ns）累计 −129.6 ns（−67.5%）。
- XGMII/PRD 口径不变（37.75/42.55），仍满足。
- 量化说明：`max−P50 = 9.31 ns` 中约 1 个 xgmii 拍（6.4 ns）来自 6.4/10 ns 双采样栅格，
  真实设计裕量比 `64−62.31` 略大；但也说明**余量薄**，任何额外一级都会重新超限。

## 13.4 TB / SVA 更新

- `rtl/pcs/pcs_rx_elastic_buffer.sv` 新增 SVA（`ifdef XSIM`）：
  - `a_level_bounded`(SVA-EB-04)：运行期 `rd_level_wire <= FIFO_DEPTH`（读指针不得越过同步写指针）；
  - `a_del_outputs_data`(SVA-EB-05)：删除 IDLE 拍必须同拍输出下一条目（不丢数据、不空转）；
  - `a_ins_outputs_idle`(SVA-EB-06)：插入拍输出必须是 IDLE 条目；
  - `cover_ovf_threshold`：覆盖水位触到删除阈值（阈值是否过低的证据）；
  - 既有 `a_valid_ptr_consistent`(SVA-EB-02) 已覆盖"读指针与输出条目一一对应"（+1/不变/+2 三态）。
- `sim/tb_pcs_rx_elastic_buffer.sv`：补 `SETTLE_CYCLES(2)` 显式覆盖；`RESULT: FAIL + $fatal(1)` 输出
  （原为 `FAIL:` 文本 + `$fatal`，本轮统一成 `RESULT: PASS/FAIL` 便于脚本抓取）。
  该 TB 仍固定深配置 32/16/30 以覆盖填满/半满/溢出/排空算法场景，出货配置 8/4/2 由
  `tb_rx_latency_64ns.sv` + `eb_drift_check.py` 覆盖（已在文件内注明）。
- `sim/tb_rx_latency_64ns.sv`：无需改断言（预算常量仍 64 ns），线侧三条断言本轮**预期转 PASS**。

## 13.5 门禁与静态

| 项目 | 前 | 后 |
|---|---|---|
| `ci/run_all.py` | 2620（2541/0/79） | **2620（2541/0/79）**，0 新增 |
| `param_consistency` | 0 | 0（清单未钉阈值） |
| pyslang（52 文件 = 49 RTL + 3 TB） | 7 | **7（同一批 Xilinx 原语/宏），0 新增** |

## 13.6 待复核（NOT RUN）

1. `tb_rx_latency_64ns` / `tb_axis_if_rx` / `tb_pcs_rx_elastic_buffer` 全部 XSim NOT RUN；
   Windows 命令见 §12.8。线侧断言预期 62.31 ns PASS，若仿真值 >64 ns 说明模型偏差，
   以实测为准并回退阈值 4。
2. **WNS/WHS**：`axis_if_rx` 直驱后 `rd_data 寄存器 → m_axis_rx_*` 端口为单级路径
   （MI-051-D 当年正是这条路径违例），必须 `synth/run_vivado.tcl` 复核；
   若 WNS 回退，退路是"寄存器前移到 FIFO 读侧"（`rd_data` 打一拍直驱端口，净延迟不增）
   或把阈值回退到 4（线侧回到 73 ns，即不达标）。
3. 阈值 2 的**时序**影响：`del_idle` 比较更早触发，删除频率上升（100 次/1e6 列 → 仍极低），
   BRAM 两读地址（`rd_ptr+1/+2`）为既有结构，无新增端口。
