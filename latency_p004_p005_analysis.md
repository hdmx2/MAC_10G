# P-004 / P-005 延迟阈值冲突分析与方案

> 分支/HEAD：沙箱本轮开始时已被重置，工作区只有 `master`（`64b02cc`）与 `fullcase-regression`（`0240f46`），
> 上一轮分支 `chore/repo-hygiene-2026-12-21` 已不存在。本文基于当前检出树 `0240f46` 做**只读**分析，
> 未修改任何被跟踪文件；本文件为新增未跟踪文件。
> 所有延迟数值均为**按 RTL 拍数 × 时钟周期的静态推导**，**未运行任何仿真**（见 §8 NOT RUN）。

---

## 0. 结论摘要

1. **关键更正**：RTM 里的 100 ns / 150 ns 不是实测值，而是**指标本身**，且状态明确写着「待精确测量」。
   仓库内**不存在** P-004/P-005 的任何延迟测量结果。此前的登记文字把 RTM 指标误当成实测，本文更正。
2. **P-004（TX ≤100 ns）**：按 PRD 口径（AXI-Stream tvalid → XGMII 首字节）静态预算约 **29–36 ns**，
   对 100 ns 有 ≥64 ns 裕量，对 128 ns 有 ≥92 ns 裕量。**两个数字都能满足**，冲突不是"实现不达标"，
   而是 RTM 自设了一个比 PRD 更严的数字且互不对齐。
3. **P-005（RX ≤64 ns）**：预算强依赖 RX 弹性缓冲稳态水位 N。N=16（半满阈值）时约 **78–86 ns**，
   **超 64 ns 约 14–22 ns（≈5–7 个 pcs 拍）**；只有 N ≤ 8 时才可能进 64 ns。
   N 的稳态值由插入/删除 idle 逻辑动态决定，**静态无法定案，必须实测**。
4. RTM 的 150 ns 与"弹性缓冲接近上溢阈值 30 拍"的最坏值吻合（预算上限约 144 ns），
   说明 **100/150 更可能是"最坏值上限"，而 PRD 的 128/64 是"cut-through 典型值"**——**口径不一致是冲突主因**。
5. 建议优先级：**C（先统一测量口径）→ D（按模式拆分指标）→ B（按实测走 CR 放宽）→ A（优化 RTL 只作为兜底）**。

---

## 1. 文档原文与测量口径

### 1.1 PRD §4.3（`docs/PRD_10G_MAC_IP.md:408-415`）

| 延迟指标 | Cut-Through | Store-and-Forward | 说明（原文） |
|---|---|---|---|
| TX 延迟（MAC 层） | ≤ 128 ns | ≤ 帧传输时间 + 128 ns | **从 AXI-Stream tvalid 到 XGMII 首字节输出** |
| RX 延迟（MAC 层） | ≤ 64 ns | ≤ 帧传输时间 + 64 ns | **从 XGMII SFD 检测到 AXI-Stream tvalid** |

- 口径要点：① 都按 **cut-through 首字节**，不含整帧传输时间；② RX 起点是 **SFD 检测**，不是 PMA 串行入口；
  ③ TX 起点是 **AXI-Stream tvalid**，不是 XGMII 输入。
- 时钟（`docs/PRD_10G_MAC_IP.md:399-406`）：`xgmii_clk` 156.25 MHz / 6.40 ns；
  `pcs_clk` 322.265625 MHz / 3.103 ns；`usr_clk` 156.25 MHz / 6.40 ns；`s_axi_aclk` 100 MHz / 10.00 ns。

### 1.2 RTM（`docs/RTM_10G_MAC_2026-002.md:112-113`、`:194`）

| 行 | 原文 |
|---|---|
| 112 | `P-004: TX 延迟 ≤ 100ns | HLD §4.3 | DD §11 | tx_engine_10g.sv | 仿真测量 | ⚠️ | 待精确测量` |
| 113 | `P-005: RX 延迟 ≤ 150ns | HLD §4.3 | DD §12 | rx_engine_10g.sv | 仿真测量 | ⚠️ | 待精确测量` |
| 194 | `P-004/P-005 延迟 | 待精确测量 | ✅ MI-047-D 边界TB已补充 | D3` |

### 1.3 冲突定性

| 项 | PRD | RTM | 差异 |
|---|---|---|---|
| TX | ≤128 ns | ≤100 ns | RTM **收紧 28 ns**（更严） |
| RX | ≤64 ns | ≤150 ns | RTM **放宽 86 ns**（更松） |
| 依据 | 无实测 | 「仿真测量」+「待精确测量」 | **两侧都没有测量数据** |

→ 不是"实测 100/150 与 PRD 冲突"，而是**两处文档各自写了一个数字，测量方法都没落地**。
RTM 的"仿真测量"栏是方法声明，不是结果。

---

## 2. 时钟与预算假设

| 假设 | 值 | 依据 |
|---|---|---|
| XGMII 每拍 | 6.40 ns（8 字节/拍） | PRD §4.2；`rtl/mac/tx_engine_10g.sv:75-91` 的 lane 填充 |
| PCS 每拍 | 3.103 ns（66 bit/拍） | PRD §4.2；`rtl/pcs/pcs_gearbox.sv` |
| s_axi 每拍 | 10.00 ns | PRD §4.2；`rtl/top/mac_10g_top.sv:385`（`axis_if_tx .clk(s_axi_aclk)`） |
| TX CDC | 深度 8192 × 73 bit，FWFT=1 | `rtl/mac/mac_10g_pkg.sv:21`；`rtl/cdc/cdc_async_fifo.sv:17` |
| RX CDC | 深度 16384 × 73 bit，FWFT=1 | `rtl/mac/mac_10g_pkg.sv:22`；`rtl/top/mac_10g_top.sv:424` |
| 前提 | FIFO 空、无背压、无 IFG 等待、单帧 | cut-through 指标的常规前提 |

---

## 3. TX 逐级延迟预算（PRD 口径：AXI-Stream tvalid → XGMII 首字节）

| # | 级 | 证据 | 拍数 | 时钟 | ns |
|---|---|---|---|---|---|
| 0 | `axis_if_tx` 打包 | `rtl/interface/axis_if_tx.sv:38-43`（全组合，0 寄存器） | 0 | — | 0 |
| 1 | tvalid 采样写入 TX CDC | `rtl/top/mac_10g_top.sv:397-401`（写侧 `s_axi_aclk`） | 1 | s_axi | 10.0 |
| 2 | CDC 写→读可见（Gray 指针 2FF 同步 + FWFT） | `rtl/cdc/cdc_async_fifo.sv:162-175` | 2–3 | xgmii | 12.8–19.2 |
| 3 | `tx_engine` IDLE→PREAMBLE，首字节（前导码）输出 | `rtl/mac/tx_engine_10g.sv:58-65, 200-205` | 1 | xgmii | 6.4 |
| **合计** | | | **4–5 拍混合域** | | **29.2–35.6** |

补充说明：
- FCS 不额外增加首字节延迟：`tx_engine` 用 `crc_reg` + 组合 `next_crc` 逐拍累加，到 `ST_TAIL` 直接装拍
  （`rtl/mac/tx_engine_10g.sv:97, 147-152`）；`crc32_gen_10g` 未接入 TX 通路（其文件头注释已说明）。
- `ST_IFG`（`IFG_MIN=12` 字节）只在**帧间**生效，cut-through 首字节指标不计。

---

## 4. RX 逐级延迟预算（PRD 口径：XGMII SFD 检测 → AXI-Stream tvalid）

| # | 级 | 证据 | 拍数 | 时钟 | ns |
|---|---|---|---|---|---|
| 0 | block_sync / descrambler / 64b66b_dec | `rtl/pcs/pcs_block_sync.sv`、`pcs_descrambler.sv`、`pcs_64b66b_dec.sv`（均 0 个 `always_ff`，纯组合） | 0（稳态） | — | 0 |
| 0b | 块锁定 | `rtl/pcs/pcs_block_sync.sv` `LOCK_THRESHOLD=64` | 64 块 | pcs | 仅**启动**一次性 ≈198 ns，不计入稳态 |
| 1 | RX gearbox 对齐（FIFO 33 深） | `rtl/pcs/pcs_gearbox.sv` `RX_FIFO_DEPTH=33` | 1–3 | pcs | 3.1–9.3 |
| 2 | RX 弹性缓冲填充水位 N | `rtl/pcs/pcs_rx_elastic_buffer.sv:15, 96-98, 134-137`（`FIFO_DEPTH=32`、`HALF_FULL=16`、`OVERFLOW=30`，读不等待半满） | **N** | pcs | **3.103×N** |
| 3 | RX CDC 写→读可见 + s_axi 侧采样 | `rtl/top/mac_10g_top.sv:424-436`（`FWFT=1`） | 2–3 + 1 | xgmii / s_axi | 12.8–19.2 + 10.0 |
| 4 | `rx_engine` SFD→DATA→tvalid | `rtl/mac/rx_engine_10g.sv:61-66`（`ST_PREAMBLE`→`ST_DATA`） | 1–2 | xgmii | 6.4–12.8 |
| **合计** | | | | | **N=16 时 78–86；N=8 时 53–61；N=4 时 41–49** |

补充说明：
- FCS 不阻塞首字节：`fcs_strip_i` 只用 `fcs_buf[31:0]` 缓存**末 4 字节**（`rtl/mac/rx_engine_10g.sv:90-93`），
  首字节照常 cut-through；整帧 store-and-forward 才会追加 帧传输时间。
- 弹性缓冲是**补偿式**：水位到 `OVERFLOW_THRESHOLD=30` 删 idle、到 0 插 idle（`:96-98`），
  因此 N 是动态量，**不能静态锁定**；N=16 只是"半满"参考点。

---

## 5. 与 100 ns / 150 ns 对账

| 指标 | 文档值 | 静态预算（典型） | 静态预算（最坏） | 差值（典型 − 文档） | 结论 |
|---|---|---|---|---|---|
| P-004 TX | 100 ns | 29.2–35.6 ns | ≈36 ns（FIFO 有积压时随占用线性增加） | **−64 ~ −71 ns（≈ −10 ~ −11 个 xgmii 拍）** | 满足，裕量大 |
| P-004 TX | 128 ns（PRD） | 29.2–35.6 ns | 同上 | −92 ~ −99 ns | 满足 |
| P-005 RX | 150 ns | 78–86 ns（N=16） | N=30：≈122–135 ns | −64 ~ −72 ns | 满足（150 像是按最坏水位定的） |
| P-005 RX | 64 ns（PRD） | 78–86 ns | 122–135 ns | **+14 ~ +22 ns（≈ +5 ~ +7 pcs 拍）** | **不满足**（N≥12 即超） |

对账要点：
- **典型 vs 最坏**：RTM 的 150 ns 与 N→30 的最坏值吻合，PRD 的 64 ns 只对应 N≤8 的乐观值。
- **起算点**：两者都按"首字节"，未含整帧传输时间；若改成 store-and-forward，两侧都要加 帧长/线速。
- **是否含 FIFO 占满**：PRD 数字隐含"FIFO 空"；一旦 TX CDC（8192 深）有积压，TX 延迟线性增加，
  同理 RX CDC（16384 深）。
- **是否含空闲插入**：弹性缓冲插入 idle 会给 N 加水位，直接抬高 RX 延迟（每拍 +3.103 ns）。

---

## 6. P-004 / P-005 可达性判定

### P-004（TX ≤100 ns）：**可达，且有大裕量**
- 预算 29–36 ns，需再劣化 2.8 倍才会触碰 100 ns。
- 结论：无需改 RTL。要解决的是**文档数字对齐**（100 vs 128 选一个），以及把"仿真测量/待精确测量"改成可执行口径。

### P-005（RX ≤64 ns）：**当前配置下大概率不可达，缺 5–7 个 pcs 拍**
- 卡点排序：**弹性缓冲水位 N（占 49.6 ns / 78 %）> RX CDC 同步（12.8–19.2 ns）> s_axi 采样（10 ns）> rx_engine（6.4–12.8 ns）> gearbox（3.1–9.3 ns）**。
- 若要把 64 ns 做成：N 必须压到 ≤8 拍。可动的地方与预计节省：

| 手段 | 具体模块 | 预计节省 | 代价/风险 |
|---|---|---|---|
| 降低弹性缓冲稳态水位（把半满/插入删除目标从 16 调到 8） | `rtl/pcs/pcs_rx_elastic_buffer.sv:15,96-98` | **≈25 ns（8 拍）** | 抗 ±100 ppm 漂移余量减半，长帧可能 underflow/overflow |
| gearbox 对齐从 3 拍压到 1 拍 | `rtl/pcs/pcs_gearbox.sv`（`RX_FIFO_DEPTH=33`） | ≈6 ns（2 拍） | 需改对齐 FSM，回归面大 |
| RX CDC 改组合直通（同频 156.25 两侧时可行） | `rtl/top/mac_10g_top.sv:424` | ≈9–16 ns | 破坏 CDC 约束，跨时钟安全风险高，不建议 |
| s_axi 侧改 FWFT 直出（已 FWFT，仅采样域影响） | `rtl/interface/axis_if_rx.sv` | ≤10 ns | 受 AXI-Stream 协议约束，收益不确定 |

- 现实建议：**不要为了 64 ns 去动弹性缓冲**（会牺牲 ±100 ppm 漂移吸收能力，PRD §4.1 丢包率 0% 依赖它），
  优先改口径/拆指标。

---

## 7. 四个选项评估

| 选项 | 内容 | 影响 | 工作量 | 风险 | 需 Windows+Vivado |
|---|---|---|---|---|---|
| **A. 保 PRD 指标，优化 RTL** | 压弹性缓冲水位 + gearbox 对齐，把 RX 做到 ≤64 ns | PRD 不变；RTL/约束改动，需全量回归 | 大（2 个 PCS 模块 + 回归 + 时序） | **高**：±100 ppm 漂移余量下降，可能引入 underflow/丢帧；需重新验证 CDC 与长帧 | **必须**（综合/时序/仿真） |
| **B. 按实测放宽 PRD，走 CR** | 实测后把 RX 指标改为实测值（如 ≤96 ns） | PRD 与 RTM 一致；对外指标放松 | 小（文档 + CR） | 中：指标对客户/国军标承诺变化，需产品签字 | 需要（先有实测） |
| **C. 重新定义测量点并写清口径** | 明确"cut-through 首字节 / store-and-forward 整帧"两套口径、起算点、FIFO 前提、典型/最坏 | 消除歧义；P-004/P-005 变成可测可判 | **小**（文档 + 一条 TB 探针） | 低：不动 RTL | 部分（探针需 Vivado 跑） |
| **D. 按模式拆分指标** | cut-through：TX ≤128 / RX ≤96（实测校准）；S&F：帧时间 + 上述 | 最贴合实际两种工作模式；PRD 表已预留两列 | 中（改 PRD §4.3 表 + RTM 2 行 + 口径说明） | 低-中：需产品确认两套数字 | 部分 |

**推荐路径：C → D →（若产品坚持 64 ns）A，B 作为实测后的兜底。**
理由：当前冲突 80 % 来自口径不清（典型/最坏、首字节/整帧、FIFO 前提），先 C 花最小代价把问题变成"可测量"；
再用 D 把两套工作模式的指标分开，避免用 cut-through 数字约束 store-and-forward 路径；A 只有在产品明确要求 64 ns 时才做。

---

## 8. 未验证项（NOT RUN）

| 项 | 状态 | 原因 | 需要什么才能定案 |
|---|---|---|---|
| P-004/P-005 实测延迟 | **NOT RUN** | 沙箱无 `xvlog/xelab/xsim/vivado`；仓库内也没有任何延迟测量日志 | Windows + Vivado 2020.2 跑探针 TB（见下） |
| RX 弹性缓冲稳态水位 N | **NOT RUN** | N 由运行时插入/删除 idle 决定，静态不可判定 | 仿真中记录 `rd_level_wire` 直方图（`rtl/pcs/pcs_rx_elastic_buffer.sv:78-79,137`） |
| RX gearbox 对齐拍数 | **NOT RUN** | 取决于输入相位与 idle 对齐 | 仿真记录对齐 FSM 计数 |
| 综合/时序对 64 ns 方案的影响 | **NOT RUN** | 无 Vivado | `synth/run_vivado.tcl` + `report_timing` |

建议的最小测量方案（回 Windows 执行）：

```powershell
# 1) 在 MI-047-D 边界 TB 或 tb_mac_10g.sv 中加时间戳探针（不改 RTL）
#    TX: s_axis_tvalid & s_axis_tready → 首个 xgmii_txc!=IDLE 拍
#    RX: xgmii_rxc 首字节==SFD(0xFB) → s_axis_tvalid 且 tlast=0
#    同时每拍记录 u_pcs_rx_eb.fifo_level_o

cd <repo-root>\sim
xvlog --sv -d XSIM -d BEHAVIORAL ..\rtl\**\*.sv tb\tb_mac_10g_top.sv
xelab -debug typical tb_mac_10g_top -s latency_probe
xsim latency_probe -runall
```

验收点：≥1000 帧、三种帧长（64/512/1518）、记录 P50/P99/max，且 N 的直方图同时输出。

---

## 9. 证据索引

| 主题 | 位置 |
|---|---|
| PRD 延迟指标表 | `docs/PRD_10G_MAC_IP.md:408-415` |
| PRD 时钟表 | `docs/PRD_10G_MAC_IP.md:399-406` |
| RTM P-004/P-005 行 | `docs/RTM_10G_MAC_2026-002.md:112-113` |
| RTM 缺口表「待精确测量」 | `docs/RTM_10G_MAC_2026-002.md:194` |
| TX CDC 深度 8192 / RX 16384 | `rtl/mac/mac_10g_pkg.sv:21-22` |
| `axis_if_tx` 全组合、时钟 s_axi | `rtl/interface/axis_if_tx.sv:38-43`；`rtl/top/mac_10g_top.sv:385` |
| TX/RX CDC 例化与 FWFT | `rtl/top/mac_10g_top.sv:397-407, 424-436`；`rtl/cdc/cdc_async_fifo.sv:17,162-175` |
| `tx_engine` 状态机与首字节 | `rtl/mac/tx_engine_10g.sv:58-65, 97, 147-152, 200-205` |
| `rx_engine` 状态机与 FCS 尾缓冲 | `rtl/mac/rx_engine_10g.sv:61-66, 90-93` |
| PCS 组合级（0 寄存器） | `rtl/pcs/pcs_block_sync.sv`、`pcs_descrambler.sv`、`pcs_64b66b_dec.sv`、`pcs_64b66b_enc.sv`、`pcs_scrambler.sv` |
| gearbox FIFO 深度 16/33 | `rtl/pcs/pcs_gearbox.sv` 参数区 |
| 弹性缓冲 32/16/30 与补偿逻辑 | `rtl/pcs/pcs_rx_elastic_buffer.sv:15, 78-79, 96-98, 134-137` |
| PMA TX FIFO 深度 16 | `rtl/pcs/pcs_pma_wrapper.sv:111` |

---

## 10. 待产品/架构确认

1. **指标口径**：cut-through 首字节还是 store-and-forward 整帧？典型值还是最坏值？FIFO 前提（空/有积压）？
2. **RX 64 ns 是否必须**：若必须，需接受弹性缓冲水位下调带来的 ±100 ppm 漂移余量下降（PRD §4.1 丢包率 0% 前提）。
3. **P-004 数字统一**：PRD 128 ns 与 RTM 100 ns 保留哪个（当前两者都能满足）。
4. **是否补充"启动/锁定延迟"指标**：block_sync 的 64 块 ≈198 ns 只在启动一次性发生，现无任何指标覆盖。
