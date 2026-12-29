# RUNBOOK — perf/rx-latency-64ns 复跑清单（Windows + Vivado 2020.2）

> 适用 HEAD：`3a7ad7e`（分支 `perf/rx-latency-64ns`，基线 `0c5ed74`）
> **沙箱无 XSim/Vivado，本清单所有项当前状态均为 NOT RUN。**
> 历史被截断（原 `c6f4d06` 不可达），见 `docs/HANDOFF.md` §1.1。

---

## 0. 环境前提

- Vivado 2020.2（`%VIVADO_HOME%\bin`）、器件 `xczu15eg-ffvb1156-2-i`
- 编译宏统一：`-d XSIM -d BEHAVIORAL`（`XSIM` 打开 SVA/cover，`BEHAVIORAL` 让 PMA 走行为模型）
- `mac_10g_pkg.sv` **必须最先编译**（其余文件 `import mac_10g_pkg::*`）
- 仓库根假设为 `%MAC_10G_ROOT%`（脚本已改为可移植推导，可用环境变量覆盖）

```bat
set MAC_10G_ROOT=<repo-root>
cd /d %MAC_10G_ROOT%
```

## 1. 从 `0c5ed74` 应用 3 个补丁（+ 0004 文档）

```bat
git checkout -b perf/rx-latency-64ns-replay 0c5ed74
git -c am.keepcr=true am ^
    %HANDOFF%\patches\0001-test-sim-EB-TB-SETTLE-2-RESULT-8-4-2-2.patch ^
    %HANDOFF%\patches\0002-feat-pcs-OVERFLOW_THRESHOLD-4-2-SVA.patch ^
    %HANDOFF%\patches\0003-docs-dd-OVERFLOW_THRESHOLD-4-2-64ns.patch ^
    %HANDOFF%\patches\0004-docs-handoff-runbook.patch
```
`%HANDOFF%` = `/home/trae/mac10g-rx-latency-64ns`（Windows 侧请换成实际拷贝路径，如 `D:\handoff\mac10g-rx-latency-64ns`）。

**验收**：`git log --oneline -4` 出现 4 个提交；`git status` 干净；
`rtl/pcs/pcs_rx_elastic_buffer.sv` 的 `parameter OVERFLOW_THRESHOLD` = 2。

> 若无法访问 `0c5ed74`（历史被截断的环境），替代方案：把 `files/` 快照按原相对路径覆盖到工作树，
> 效果等价（内容快照见 `/home/trae/mac10g-rx-latency-64ns/files/`）。

## 2. 三个 TB 的编译与运行

### 2.1 `tb_pcs_rx_elastic_buffer`（EB 单元，含 SVA-EB-01..06）

```bat
cd /d %MAC_10G_ROOT%\sim
xvlog --sv -d XSIM -d BEHAVIORAL ^
      ..\rtl\mac\mac_10g_pkg.sv ^
      ..\rtl\pcs\pcs_rx_elastic_buffer.sv ^
      tb_pcs_rx_elastic_buffer.sv
xelab -debug typical -snapshot tb_pcs_rx_elastic_buffer xil_defaultlib.tb_pcs_rx_elastic_buffer
xsim tb_pcs_rx_elastic_buffer --runall
```
**验收**：`RESULT: PASS (n/n)`；SVA-EB-02/04/05/06 无 `$error`；
`cover_ovf_threshold`、`cover_idle_delete`、`cover_idle_insert` 至少各命中 1 次（用 `-testplusarg` 或 `report_property` 查看覆盖率）。

### 2.2 `tb_axis_if_rx`（直驱 + 背压语义）

```bat
cd /d %MAC_10G_ROOT%\sim
xvlog --sv -d XSIM -d BEHAVIORAL ^
      ..\rtl\cdc\cdc_sync_2ff.sv ..\rtl\cdc\cdc_async_fifo.sv ^
      ..\rtl\interface\axis_if_rx.sv tb_axis_if_rx.sv
xelab -debug typical -snapshot tb_axis_if_rx xil_defaultlib.tb_axis_if_rx
xsim tb_axis_if_rx --runall
```
**验收**：`RESULT: PASS`；TC-1 逐字一致、TC-2 反压期间四信号保持、TC-3 单拍帧、
TC-4 最大帧、TC-5 tlast/tkeep 一致、TC-6 复位中途无假拍。
失败会打印 `RESULT: FAIL` 并 `$fatal(1)`（xsim 退出码非 0）。

### 2.3 `tb_rx_latency_64ns`（整链延迟守卫，两种口径）

```bat
cd /d %MAC_10G_ROOT%\sim
:: 49 个 RTL 文件 + 包文件, 包最先
xvlog --sv -d XSIM -d BEHAVIORAL ^
      ..\rtl\mac\mac_10g_pkg.sv ^
      ..\rtl\**\*.sv ^
      tb_rx_latency_64ns.sv
xelab -debug typical -snapshot tb_rx_latency_64ns xil_defaultlib.tb_rx_latency_64ns
xsim tb_rx_latency_64ns --runall
```
（若 shell 不支持 `**`，用 `xvlog --sv -d XSIM -d BEHAVIORAL -f rtl_files.f` 或 `sim\Makefile` 的 `RTL_SRCS` 展开方式。）

**验收点（全部必须 PASS）**：

| # | 判据 | 期望值（模型预测） |
|---|---|---|
| J1a/b/c | GTY 线侧 64B/512B/1518B `max ≤ 64 ns` | 62.31 / 62.31 / 61.95 |
| J1a/b/c | XGMII（PRD）口径 `max ≤ 64 ns` | 42.55 |
| J1 | P50 / P99 | 线侧 53.00 / 61.46；XGMII 37.75 / 42.55 |
| J2 | RX 帧数 == TX 帧数（零丢帧/重复） | 3000 == 3000 |
| J3 | EB overflow / underflow 事件计数 == 0 | 0 / 0 |
| — | `fifo_level` 直方图 | 集中在 0…6 |

**若线侧实测 > 64 ns**：先确认测量口径（是否从 GTY 字起算、帧间是否排空），
再按 §4 回退，**不要**靠放宽断言凑结论。

## 3. 综合/实现与时序

```bat
cd /d %MAC_10G_ROOT%
vivado -mode batch -source synth/run_vivado.tcl
```

**重点路径（必须逐条看）**：
1. `u_axis_if_rx/fifo_rd_data_reg[*] → m_axis_rx_tdata[*]`：本轮取消了
   `axis_if_rx` 的输出寄存器，`rd_data` 寄存器直驱顶层端口，是**唯一新增风险路径**
   （MI-051-D 当年此路径 6.794 ns / WNS −1.802 ns，当时 BRAM 是直出；现 BRAM 已寄存器化）。
2. `u_pcs_pma/u_elastic_buf/... → rx_engine` 的 XGMII 输出路径（未改，应无变化）。
3. `u_axis_if_rx → m_axis_rx_tvalid`（`!empty` 组合）：检查 `empty` 到端口的扇出延迟。

**验收**：`WNS ≥ 0`（且不低于基线）、`WHS ≥ 0`、`pcs_rx_elastic_buffer` 的 BRAM 推断数量不增加
（删除拍要读 `rd_ptr+1/+2` 两个地址，确认仍是单 BRAM 双读端口而非复制存储）。

## 4. 回退步骤（按触发条件选一条）

### 4.1 线侧实测 > 64 ns → 阈值回退

```bat
:: rtl/pcs/pcs_rx_elastic_buffer.sv:33
-    parameter OVERFLOW_THRESHOLD    = 2,
+    parameter OVERFLOW_THRESHOLD    = 4,
```
然后重跑 §2.3（线侧预期回到 ≈73 ns）与 `eb_drift_check.py`（仍应 PASS，占用峰值 6）。
**注意**：回退后线侧**不达标**，需另开决策（放宽 PRD 口径或继续结构优化）。

### 4.2 WNS 违例 → 寄存器前移到 FIFO 读侧（净延迟不增）

```systemverilog
// rtl/interface/axis_if_rx.sv: 恢复 1 级寄存器, 但把它视作"FIFO 读侧寄存器"
// 语义与 show-ahead 等价: pop 当拍锁存, 下一拍即为端口值
always @(posedge clk or negedge rst_n)
  if (!rst_n) {m_axis_tvalid, m_axis_tdata, m_axis_tkeep, m_axis_tlast} <= '0;
  else if (!fifo_empty && (!m_axis_tvalid || m_axis_tready)) begin
      m_axis_tvalid <= 1'b1;
      {m_axis_tlast, m_axis_tkeep, m_axis_tdata} <= fifo_rd_data[72:0];
  end else if (m_axis_tvalid && m_axis_tready) m_axis_tvalid <= 1'b0;
assign fifo_rd_en = !fifo_empty && (!m_axis_tvalid || m_axis_tready);
```
说明：这是"绕过 BRAM→端口长路径"的等价结构，**净延迟与取消寄存器前相同（+1 s_axi 拍）**，
所以线侧会回到 ≈72.3 ns（不达标）；若必须同时满足 64 ns 与 WNS，需要重新评估
`OVERFLOW_THRESHOLD`/`SETTLE` 的余量（当前仅 1.69 ns，已无空间）。

### 4.3 全部回退

阈值回 4 且 `axis_if_rx` 恢复为一轮前的寄存器实现（`files/` 快照中为 `axis_if_rx.sv` 的当前版，
如需更早版本请用 `patches/` 的 0003 反向应用）。

## 5. 记录要求

复跑后请在 `docs/HANDOFF.md` §5 把对应项从 NOT RUN 改为实测值 + 证据路径
（日志、`xsim.log`、`impl/reports/*.rpt`），并保留原始日志到
`/home/trae/mac10g-rx-latency-64ns/logs/windows/`。
