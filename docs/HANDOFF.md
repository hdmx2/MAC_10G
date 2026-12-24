# HANDOFF — RX 延迟收口（perf/rx-latency-64ns）

> 本文件是交接单。**重要前提：仓库历史被沙箱重置截断，不是完整的 9 提交链。**
> 下面所有"未验证"项都必须在 Windows + Vivado 2020.2 上复跑，云端沙箱没有 XSim/Vivado。

生成时间：2026-12-24（Asia/Shanghai）

---

## 1. 仓库与版本

| 项 | 值 |
|---|---|
| 仓库 | MAC_10G（GitHub `hdmx2/MAC_10G`） |
| 分支 | `perf/rx-latency-64ns`（本地，**未推送、未打 tag、master 未动**） |
| HEAD | `3a7ad7e`（代码/设计文档内容态）+ 其后的 `docs(handoff)` 提交（即本文件所在提交；实际 SHA 用 `git log -1 --format=%h` 读） |
| 工作树 | `git status` 干净 |
| 可达历史 | **只有 2 个提交**：`docs(handoff)`（本文件）→ `3a7ad7e`（docs: 阈值 4→2 与线侧 64 ns 结论） |
| 内容态基线 | 上一轮收口后的树（`axis_if_rx` 直驱 + SETTLE=2 + 阈值 4），原提交 `0c5ed74` |

### 1.1 历史截断声明（必读）

- 沙箱在本轮开始前被重置，仓库由远端重新 clone 且为 **shallow（depth=1）**，
  本地可达历史只剩 `198f83a` → `3a7ad7e`。
- 本轮工作的 3 个 logical commit 中，只有 `3a7ad7e`（docs）可达；
  `918594f`(test) 与 `3461dbd`(feat pcs) 已不可达 —— **但它们的改动内容都在当前树中**
  （`git status` 干净即证明树本身自洽），并已用补丁 0001/0002 完整承载。
- **原基线 `c6f4d06` 不可达**（`git cat-file -t c6f4d06` → `Not a valid object name`），
  上一轮基线 `0c5ed74` 同样不在本地对象库。
  因此：**这不是完整的 9 提交链**；上一轮导出的 `patches/0001–0006`（相对 `c6f4d06`）也在重置中丢失。
- 现存 `patches/0001–0004` 是**相对"内容态基线"**的增量（0001/0002/0003 复现最后一轮三处改动，
  0004 是本交接文档）。只要基线内容可用（`0c5ed74` 或 `files/` 快照），即可重建当前树。
- `files/` 下有全部改动文件的**内容快照**，即使补丁链缺失也能直接覆盖还原。

## 2. 产物路径（持久盘）

根目录：**`/home/trae/mac10g-rx-latency-64ns/`**

| 子目录/文件 | 内容 |
|---|---|
| `patches/0001-test-sim-EB-TB-SETTLE-2-RESULT-8-4-2-2.patch` | EB 单元 TB：补 `SETTLE_CYCLES(2)`、`RESULT: PASS/FAIL` + `$fatal`；模型扫描表加入 8/4/2/2 |
| `patches/0002-feat-pcs-OVERFLOW_THRESHOLD-4-2-SVA.patch` | `OVERFLOW_THRESHOLD` 4→2 + SVA-EB-04/05/06 + 覆盖点 |
| `patches/0003-docs-dd-OVERFLOW_THRESHOLD-4-2-64ns.patch` | DD §8.3/§8.7 + 实施说明 §13 |
| `patches/0004-docs-handoff-runbook.patch` | 本文件 + RUNBOOK（仅文档） |
| `files/` | 11 个改动文件的内容快照（rtl/sim/docs/ci，保持原相对路径） |
| `tb/` | `tb_rx_latency_64ns.sv`、`tb_axis_if_rx.sv`、`tb_pcs_rx_elastic_buffer.sv` |
| `model/` | `rx_latency_model.py`、`eb_drift_check.py` |
| `summary/RX_Latency_64ns_Impl_Note.md` | 实施说明（含追加轮 §12、§13） |
| `logs/` | 模型/漂移的 JSON + 文本结果（`drift_ovf2_ppm*.json`、`drift_ovf2_idle_ppm*.json`、`lat_ovf2_1400.json`、`sweep_1000f_axis_direct.*` 等） |

工作区内对应文档：
`docs/RX_Latency_64ns_Impl_Note.md`、`docs/Detailed_Design.md` §8.3/§8.7、
`docs/HANDOFF.md`、`docs/RUNBOOK-current-branch.md`。

### 2.1 补丁完整性验证（本次实测）

由于 `0c5ed74` 已不在本地对象库，无法再做"apply 到 `0c5ed74`"的直接验证（上一轮曾验证
`AM_OK` + 6 文件逐一 `diff` 一致）。本轮改用**可逆往返（round-trip）**证明 4 个补丁与 HEAD 严格对应：

```bash
cd /workspace/MAC_10G-w40lwmka
git worktree add --detach -q /tmp/vfy5 HEAD
cd /tmp/vfy5
git apply --check -R <patches>/000{1,2,3,4}-*.patch   # → REV_CHECK_OK
git apply -R          <patches>/000{1,2,3,4}-*.patch  # 树回到"内容态基线"(阈值=4, 无 HANDOFF)
git apply             <patches>/000{1,2,3,4}-*.patch  # → FWD_OK
git status --porcelain      # → 空
git diff --stat HEAD        # → 空   (树与 HEAD 完全一致)
```

（反向应用后 `rtl/pcs/pcs_rx_elastic_buffer.sv:33` 回到 `parameter OVERFLOW_THRESHOLD = 4,`，
可据此确认基线态。）

结论：0001–0004 是 HEAD 相对基线的**无损、可逆**表示。

## 3. 关键结果（全部为模型/静态结果，动态测量 NOT RUN）

### 3.1 延迟（周期级模型，每段 ≥1000 帧）

| 口径 | 帧长 | 样本 | P50 / P99 / max (ns) | 64 ns |
|---|---|---|---|---|
| GTY 线侧（GTY 32-bit 字 → AXI-Stream） | 64 | 1225 | 53.00 / 61.46 / **62.31** | PASS（余量 1.69） |
| 同上 | 512 | 1225 | 53.00 / 61.46 / 62.31 | PASS |
| 同上 | 1518 | 1400 | 52.64 / 61.08 / 61.95 | PASS |
| XGMII / PRD 口径（PCS→MAC XGMII → AXI-Stream） | 64/512/1518 | — | 37.75 / 42.55 / **42.55** | PASS |

相对旧基线（N=32/settle20/带输出寄存）线侧 191.90 ns → 62.31 ns，累计 −67.5%。
`max−P50 = 9.31 ns` 中约 6.4 ns 是 6.4/10 ns 双采样栅格量化，**真实裕量比 1.69 ns 略大，但很薄**。

### 3.2 弹性缓冲漂移（`eb_drift_check.py`，depth 8 / ovf 2 / settle 2，1e6 列）

| 场景 | ppm | 占用 max/mean | 删/插 | 覆盖写 | mismatch | 重复 | 结论 |
|---|---|---|---|---|---|---|---|
| 随机帧长 64…1518，IFG 3 列 | +100 | 4 / 3.008 | 100 / 0 | 0 | 0 | 0 | PASS |
| 同上 | −100 | 3 / 3.000 | 0 / 99 | 0 | 0 | 0 | PASS |
| 同上 | +200 | 4 / 3.014 | 200 / 0 | 0 | 0 | 0 | PASS |
| 长 idle（IFG 40 列） | 0 / ±100 | 3~4 / 3.00 | 4~40 / 0~39 | 0 | 0 | 0 | PASS |

阈值安全性约束：`OVERFLOW_THRESHOLD(2) + 3-FF 滞后(3) + 1 = 6 ≤ FIFO_DEPTH(8)`。

### 3.3 门禁与静态

| 项 | 值 |
|---|---|
| `python3 ci/run_all.py` | **2620 findings = repo_hygiene 2541 / param_consistency 0 / doc_traceability 79**（与改动前一致，0 新增） |
| `ci/params_manifest.py` | 无 `OVERFLOW_THRESHOLD` 条目（只钉 `ELASTIC_FIFO_DEPTH=8`），**无需同步** |
| PySlang | 52 文件（49 RTL + 3 TB）**7 error，全部为既有**（4×Xilinx 原语 UnknownModule + 3×`csr_reg_map` 宏），0 新增 |

## 4. `underflow_o` 消费端结论（全仓 grep）

链路：`pcs_rx_elastic_buffer.underflow_o` → `pcs_pma_wrapper.eb_underflow_o`
（`rtl/pcs/pcs_pma_wrapper.sv:444`）→ `mac_10g_top` 3-FF 同步
（`rtl/top/mac_10g_top.sv:896-903`）→ 顶层**状态引脚** `pcs_eb_underflow_o`（`:106`）。

- **没有接中断、没有接 `stats_collector`、没有错误计数**；`rtl/mgmt/` 下无任何引用。
- 语义是"水位电平指示"：`underflow_o = startup_done && rd_level_wire < UNDERFLOW_THRESHOLD(2)`。
  因此在 **−100 ppm 且线路空闲**时会长时间为 1（模型：插入 IDLE 99 次/1e6 列），
  这是"水位偏低"的**正常指示**，不代表丢数据。
- 建议（本轮**未改 RTL**）：若要给软件用，应在 DD/接口手册里注明"`pcs_eb_underflow_o` 为电平告警，
  仅在帧间空闲段有效，需与 `fifo_level` 联合判读"；或后续把该信号改成"上溢/欠载事件脉冲"（需另开需求）。
- 若将来把它接到中断，必须加"仅在帧内（rx_active）采样"的掩码，否则空闲期会持续触发。

## 5. 未验证项（NOT RUN，必须在 Windows + Vivado 2020.2 复跑）

1. **XSim 三个 TB**：`tb_rx_latency_64ns`（线侧三条断言预期 PASS≈62.31 ns、XGMII PASS 42.55）、
   `tb_axis_if_rx`（TC-1..TC-6）、`tb_pcs_rx_elastic_buffer`（含新 SVA-EB-04/05/06）。
   命令见 `docs/RUNBOOK-current-branch.md`。
2. **Vivado 综合/实现**：`WNS/WHS` 未复核。重点路径 `u_axis_if_rx → m_axis_rx_*`
   （取消输出寄存后由单级 `rd_data` 寄存器直驱端口；MI-051-D 当年此路径 6.794 ns / WNS −1.802 ns）。
3. **`axis_if_rx` 直驱组合路径**：功能语义已由 SVA + 单元 TB 覆盖，但**时序未验证**。
4. **`underflow_o` 消费端**：仅引脚，无中断/统计；若上层软件轮询，需按 §4 的语义说明处理。

## 6. 回退路径（若实测不达标或 WNS 违例）

| 触发条件 | 回退动作 | 结果 |
|---|---|---|
| 线侧实测 max > 64 ns | `OVERFLOW_THRESHOLD` 2→4 | 线侧回到 ≈73.10 ns（不达标），但保留其余优化 |
| WNS 违例（`u_axis_if_rx → m_axis_rx_*`） | 把寄存器**前移到 FIFO 读侧**：`cdc_async_fifo` 输出后再打一拍直驱端口（净延迟不增，但 `m_axis_tvalid` 变回寄存器输出，需恢复 `axis_reg=1` 建模） | 线侧 +0 ns（等价），时序改善 |
| 两处都要退 | 阈值回 4 且 `axis_if_rx` 恢复寄存器 | 线侧 ≈73 ns，回到"未达标"状态并重新评估 |

回退只需改 `rtl/pcs/pcs_rx_elastic_buffer.sv` 的 `OVERFLOW_THRESHOLD` 默认值（单行），
或 `rtl/interface/axis_if_rx.sv` 的整体实现（该文件是上一轮 `958c1bb` 改的，`files/` 中有快照）。
