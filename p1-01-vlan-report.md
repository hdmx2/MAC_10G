# P1-01 VLAN 插入丢字节 — 修复报告

| 项目 | 内容 |
|---|---|
| Finding ID | **P1-01**（TR-10G-MAC-2026-002 / RTM AC-003「位宽截断 P1-01 未修」） |
| 仓库 / 基线 | MAC_10G @ `64b02cc`，应用 `remediation-base.patch`（sha256 `2f9d245b…d8d9557`，应用后 tree `ba7ce8f0…cbc00b`，对应 f427c77） |
| 工作分支 | `fix/p1-01-vlan`（本地提交 `47a1252`，未推送、未打 tag、master 未动） |
| 补丁 | `/trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-remediation/p1-01-vlan.patch`，sha256 `cf34b85f…80600935` |
| 补丁可用性 | 在 `64b02cc` + 基线补丁的干净树上 `git apply` 通过，应用后 tree = `03015c02…5091c70b7`，与本分支 `47a1252` 的 tree **完全一致** |
| 提交内容 | 仅 2 个源文件：`rtl/mac/vlan_tag_10g.sv`、`sim/tb_vlan_tag_10g.sv`；无 `dist/`、`patches/`、`*.wdb/*.jou/*.log`、`xsim.dir/` 等构建产物 |
| XSim 状态 | **NOT RUN**（本沙箱无 Vivado/XSim；下文 Verilator/Icarus 结果不得视作 XSim 通过） |

---

## 1. 根因（F-P1-01-A：位宽截断）

`rtl/mac/vlan_tag_10g.sv:185`（修复前行号）

```systemverilog
wire [2:0]  nb3    = (r0_nb >= 5'd8) ? 3'd8 : r0_nb[2:0];
```

`3'd8` 在 3 bit 上下文被截断为 `3'b000` = 0，于是 `carry_mode`（后转态，上一拍被挤出的 4 字节在 `r0_ff`）下：

- `tot = 5'd4 + 0 = 4`（真实有效字节 12 → 窗口 8）
- `sh = 4`
- `m_keep = mask8(4) = 0x0F`
- 但 `m_data = b0 = {r0_data[31:0], r0_ff}` 是高 4 lane（`r0_data[63:32]`）+ 低 4 lane 全有效

即 **keep 比数据窄 4 字节**，`tx_engine`/下游按 `tkeep` 取字节 → 每个后转拍丢 4 字节。

触发条件：插入点在帧内（帧 > 20 B，且第 2 拍起 `r0_nb == 8`）。
- 20 B 帧只有 1 个后转拍且该拍 `r0_nb=4`（末拍），`tot=4+4=8` 恰好正确 → **不触发**；
- 24 B 帧起 `r0_nb=8` 的后转拍出现 → 每拍丢 4 B；
- 1500 B 帧实测丢 **740 B**（修复前输出 764 B，应为 1504 B）。

---

## 2. 逐项核对（tot / sh / m_keep / data mux / carry_mode）

| 项 | 位置（修复后行号） | 核对结论 |
|---|---|---|
| `nb3` | L196 `wire [4:0] nb3 = r0_nb;` | `r0_nb = popc8(r0_keep)` 天然 ∈[0,8]，5 bit 可表示 8；原三元式既多余又截断。**已改** |
| `tot` | L203-205 | `ins_fire`=8（4 原始 + 4 tag，恒定满拍）；`str_here`=4（删除 4 B tag 后剩低半拍）；`carry_mode`=4+`nb3`（4 B 来自 `r0_ff` + 本拍有效字节）；其余=`nb3`。**逻辑正确**，仅去掉冗余 `{2'b0, nb3}` 扩展（L205）。 |
| `sh` | L209 `sh = (tot>8)?8:tot` | 窗口上限 8，`carry_mode` 且 `nb3=8` 时 `tot=12 → sh=8`。**正确** |
| `m_keep` | L250/L276（`ins_fire`/`carry_mode`） | `sh>=8 ? 0xFF : mask8(sh)`。修复后 `nb3=8 → tot=12 → sh=8 → 0xFF`，与 8 字节有效数据一致。**正确** |
| data mux | L197-203 `b0/b1/sliced` | `b0={r0_data[31:0], r0_ff}`：低 lane=r0_ff（前 4 B 顺延）、高 lane=本拍字节 0..3，与 `tot/sh` 语义一致；`b1` 为 `{81 00 TCI}` 置于 lane4..7（帧内字节 12..15），lane0..3 为原字节 8..11。**正确** |
| `ov` / `spill` | L208-211 | `ov = r0_nb-4`（≤4，与 `r0_ff` 32 bit 匹配）；`spill = r0_data >> ((r0_nb-ov)*8)`，满拍时即 `r0_data[63:32]`。**正确**（未改） |
| `m_last` | L251/L277 | `r0_last && (ov==0)`，帧尾仍溢出时由 `tail` 拍收尾（`tail_keep=mask8(ov)`）。**正确**（未改） |
| carry 链末尾 | L351-357 | 帧尾在 carry 态、`ov!=0` 时生成 1 拍 tail，帧内不留半拍。**正确**（未改） |

结论：除 `nb3` 位宽外，`tot/sh/m_keep/data mux/carry_mode` 的其余逻辑经逐项核对与仿真确认无需改动。

---

## 3. 改动清单

### 3.1 `rtl/mac/vlan_tag_10g.sv`

| 行 | 改动 | 为什么 |
|---|---|---|
| L192-196 | `[2:0] nb3 = (r0_nb>=8)?3'd8:r0_nb[2:0]` → `[4:0] nb3 = r0_nb` | 修 P1-01 本体：`3'd8` 截断为 0 导致 keep 偏窄、每拍丢 4 B |
| L203-205 | `tot` 分支去掉 `{2'b0, nb3}` 冗余扩展 | `nb3` 已是 5 bit；消除 Verilator WIDTHEXPAND，语义不变 |
| L479-484 | `p_s_full_beat` 增加 `ins_mode` 限定 | 见 §6 P1-01-R1：RX 上游 `rx_engine_10g` 帧首拍恒为 4 B（`keep=0x0F, tlast=0`），该前提只对 TX 插入路径成立，否则每个 RX 帧误报 SVA |
| L486-493 | `p_m_full_beat` 增加 `ins_mode` 限定 | 同上；TX 插入路径的「无气泡」不变量仍然生效 |
| L42-46, L48-51 | 头注释补充 RX 侧前提偏离与验证状态（XSim NOT RUN） | 避免文档声称比事实更强的结论 |

> 说明：两条 SVA 只是**放宽到 TX 插入模式**，未删除；TX 插入路径（本 finding 的故障域）仍受「帧内输入/输出满拍」约束，修复前基线在该断言下即触发 `SVA FAIL`（见 §4.2）。

### 3.2 `sim/tb_vlan_tag_10g.sv`

| 行 | 改动 | 为什么 |
|---|---|---|
| L18-30 | 头注释新增 TC11~TC13 与判定说明 | 用例与判据可追溯 |
| L133, L150-157 | 新增 `bad_keep_total`：统计 keep 是否"连续低位掩码"（`keep & (keep+1) == 0`） | keep 掩码合法性检查（keep 必须与有效字节严格一致的必要条件） |
| L227-247 | `cmp_bytes` 改为按**本用例错误基线** `err0` 判定并打印 got 前 24 B | 原实现依赖全局 `err_cnt`，前面用例失败后后续用例不再打印现场，定位困难 |
| L443-466 | **TC11 插入 24 B**：断言 28 B / 4 拍 / ins_cnt=1 / 1 帧 + 逐字节比对 | 最短的「插入点在帧中」帧，1 个后转拍即可命中 P1-01（修复前 24 B→24 B） |
| L468-488 | **TC12 插入 128 B**：断言 132 B / 17 拍 + 逐字节比对 | 长 carry 链（14 拍），覆盖连续后转不丢字节 |
| L490-511 | **TC13 插入 1500 B**：断言 1504 B / 188 拍 + 逐字节比对 | 标准最大帧、186 个后转拍；修复前丢 740 B，是最直观的放大样本 |
| L513-520 | TC10 汇总检查加入 `bad_keep_total` | 全测试期气泡 + keep 掩码双判据 |
| L522-533 | PASS 判据收紧为 `err_cnt==0 && bad_total==0 && bad_keep_total==0`，否则 `$fatal(1)`（非零退出）并打印三项计数 | 「禁 `check()` 后无条件 PASS」；不存在打印 FAIL 仍 PASS 的路径 |
| L535-539 | 全局超时 `#2_000_000` → `#5_000_000`（5 ms） | 容纳新增 1500 B 用例（实跑 3 µs 级，留足余量） |

用例数 10 → 13。`sim/Makefile`（`test_vlan` 目标、`FAIL_PAT`）与 `sim/cases_manifest.json`（FC-010 无 TC 计数）无需改动。

---

## 4. 验证结果

### 4.1 静态

| 检查 | 工具 | 结果 |
|---|---|---|
| SV 语法/结构解析 | pyslang 9.1.0（RTL、TB） | 0 error / 0 diagnostic |
| 位宽/可综合性 lint | Verilator 5.055 `--lint-only -DXSIM -Wall` | 修复前 `vlan_tag_10g.sv:185 WIDTHTRUNC: Value too large for 3 bit number: 8`；**修复后该条消失**，仅剩 1 条既有 `WIDTHEXPAND`（L202 `{16'h0, r0_data[31:0]}` 48→64 bit 零扩展，功能正确，本次不动） |
| 人工逐项核对 | — |  §2 表格 |

### 4.2 模型实跑（**替代仿真器**，不等于 XSim）

沙箱无 Vivado，使用等价的 SV 事件仿真/模型编译做前后对比：

- Verilator 5.055（`--binary --timing`，g++ 16.2，**带 `-DXSIM` 编译断言**）直接编译 `sim/tb_vlan_tag_10g.sv` + DUT；
- Icarus Verilog 14.0 跑自写 scratch TB（不入库，含逐字节比对 + keep 连续性 + 帧内整拍检查）。

| 场景 | 修复前 | 修复后 |
|---|---|---|
| 仓库 TB `tb_vlan_tag_10g`（无 SVA） | **FAIL**：TC2 exp=64 got=44、TC3 exp=68 got=44、TC9 exp=68 got=44、TC11 exp=28 got=24、TC12 exp=132 got=76、TC13 exp=1504 got=**764**；TC10 气泡 217 拍；`RESULT: FAIL (errors=18, bad_beats=217, bad_keep=0)`，`$fatal(1)`，**exit=1** | **PASS**：`RESULT: PASS (tb_vlan_tag_10g: 13 TC)`，**exit=0** |
| 仓库 TB + `-DXSIM`（SVA） | `[202000] %Error: … SVA FAIL: 帧内输出拍 tkeep 非全 1 (半拍气泡)`，abort，**exit=1** | 无 SVA 失败，exit=0 |
| scratch 逐字节比对 | 20 B 通过；24 B 28→24；60 B 64→44；64 B 68→44；128 B 132→76；1500 B 1504→764；背压同 | 20/24/60/64/68/128/1500/**4096**/**9000** B 与背压（50% `m_tready`）全部逐字节一致（4096→4100 B/513 拍，9000→9004 B/1126 拍）；透传、passthru(已带标签)、剥离 64/60/68 B 全部一致 |
| keep 一致性 | 半拍（`!tlast && keep!=0xFF`）217 拍 | 0 拍；keep 全为连续低位掩码 |

**结论（仅限上述模型实跑）**：P1-01 根因已消除，插入模式输出字节流与 keep 严格一致，无回归到透传/剥离/passthru 路径。

### 4.3 未做的验证（不得视为通过）

| 项 | 状态 |
|---|---|
| XSim 2020.2 仿真（`make test_vlan`） | **NOT RUN** |
| Vivado 综合/实现、时序 | **NOT RUN**（未改端口/结构，仅位宽与常量，预期资源与时序不变，但未实测） |
| 顶层 `tb_mac_10g_top_integ` / `tb_mac_pcs_loopback` 回归 | **NOT RUN**（VLAN 与 `mac_core_10g` 接口未变） |

---

## 5. Windows + Vivado 2020.2 复跑命令与验收点

环境：Vivado 2020.2、器件 `xczu15eg-ffvb1156-2-i`，仓库根 `C:/work/MAC_10G`（Makefile 已按 Windows 语义硬编码）。

```bat
cd C:\work\MAC_10G\sim
make test_vlan
```

等价的显式三步（便于抓取单步日志）：

```bat
cd C:\work\MAC_10G\sim
xvlog --sv -work xil_defaultlib -d XSIM -d BEHAVIORAL ^
      ..\rtl\mac\mac_10g_pkg.sv ..\rtl\mac\vlan_tag_10g.sv tb_vlan_tag_10g.sv
xelab -L xil_defaultlib --debug typical -snapshot tb_vlan_tag_10g xil_defaultlib.tb_vlan_tag_10g
xsim tb_vlan_tag_10g --runall
```

验收点（全部满足才算 PASS）：

1. `xsim` 日志出现 `RESULT: PASS (tb_vlan_tag_10g: 13 TC)`，且**不出现** `RESULT: FAIL` / `[FAIL]` / `ERROR:`；
2. 不出现 `SVA FAIL`（`p_s_full_beat` / `p_m_full_beat` / `p_mode_onehot` / `p_ins_cnt_inc`）；
3. TC13 打印的字节数 1504、拍数 188；TC12 132 B/17 拍；TC11 28 B/4 拍；
4. `make test_vlan` 退出码 0（Makefile 的 `FAIL_PAT` 未命中）；
5. 建议同时确认 `--runall` 结束时 `xsim` 进程返回码为 0（`$fatal(1)` 路径应返回非 0，可用「故意把 nb3 改回 3 bit」做反向验证，预期 TC2/TC3/TC9/TC11~TC13 失败且退出码非 0）。

---

## 6. 遗留项 / BLOCKED

### P1-01-R1（**BLOCKED，需架构决策**）：RX 剥离路径的 lane 偏移假设与 `rx_engine_10g` 4 B FCS 尾缓冲冲突

- 位置：`rtl/mac/vlan_tag_10g.sv` 剥离判定 `str_here = str_mode && r0_at_tag && …`，其中 `r0_at_tag = r0_v && (r0_pos == VLAN_BEAT)`（`VLAN_BEAT=8`，L92/L169/L179 区域），隐含前提「帧内字节 12..15 恒位于某拍 lane 4..7」。
- 事实（代码 + 仿真佐证）：`rtl/mac/rx_engine_10g.sv:130-147` 在 `fcs_strip_i=1` 时用 4 字节尾缓冲，`pre_emit = pre_n-4`，因此 **帧首拍恒输出 4 字节、`keep=0x0F`、`tlast=0`**，之后各拍 8 字节。AXI-S 拍边界相对帧首整体偏移 4 字节。
  实测（`rx_engine_10g` → `vlan_tag_10g(strip_en=1)` 串接，64 B 带 `81 00 20 37` 标签帧）：
  - rx_engine 首个 AXI-S 拍：`data=0302ffffffffffff keep=0f last=0`（帧内非满拍）；
  - vlan 输出 `strip_cnt=0`、`rx_vlan_detected=0`、`TCI` 未捕获 → **剥离未触发**（`r0_pos` 序列 0,4,12,20…，永不等于 8）。
- 影响：真实 RX 流上 VLAN 剥离功能实际不生效（单元 TB 因输入 8 字节对齐而未暴露）。这也正是本次将两条整拍 SVA 限定 `ins_mode` 的原因：若保持原样，集成环境会每个 RX 帧报 `SVA FAIL`，属误报。
- 为什么不在本批修：修法有两条互斥路线，都超出 P1-01 的位宽修复范围，且影响面不同：
  1. **在 `rx_engine_10g` 侧**：FCS 尾缓冲改为"帧首不扣 4 字节"（或对 `fcs_strip` 输出补齐到 8 字节对齐），使 RX AXI-S 恢复 AXI-Stream 整拍语义 —— 影响所有 RX 下游（`addr_filter`、`stats`、DMA 接口），需重跑 `tb_rx_engine_10g`、`tb_mac_10g_top_integ`、`tb_mac_pcs_loopback`；
  2. **在 `vlan_tag_10g` 侧**：剥离/检测改为按 `r0_pos` 逐字节窗口（支持任意 lane 偏移，需跨拍字节拼接寄存器），相当于重写剥离数据通路 —— 需 DD §5.2 更新与新的 SVA/TB 设计。
- 缺失（解除 BLOCKED 所需）：架构师在 PRD/HLD/DD 层确认由哪一级负责 AXI-S 拍对齐，并给出该级的验收点；同时确认 `vlan_strip_en` 当前在实机上的预期行为（若剥离自始未生效，需评估是否已随版本发布）。

### 其他待办（非阻塞）

- `docs/RTM_10G_MAC_2026-002.md:226` 的 AC-003 备注「位宽截断 P1-01 未修」需在合并后由文档负责人更新为已修 + 证据指向本补丁与 TC11~TC13；`docs/Test_Report_2026-12-21.md` 中 VLAN 用例数（如记录 10 TC）需同步为 13 TC。
- `rtl/mac/mac_core_10g.sv:288-291` 仍留有「0011: VLAN 数据通路未接入」的过期注释（实际 `u_vlan_tx` 已串入 TX 通路）。属注释清理，未在本次改动范围内。

---

## 7. 验证状态矩阵（据实标注）

| Finding / 改动 | 静态审查 | 模型实跑（Verilator/Icarus） | XSim 2020.2 | 综合 |
|---|---|---|---|---|
| P1-01 根因（`nb3` 位宽 + tot/sh/keep 一致性） | 已审查 | 已跑：13 TC PASS，修复前 FAIL(exit 1) | **NOT RUN** | **NOT RUN** |
| TB 增强（TC11~TC13、keep 校验、PASS 判据） | 已审查 | 已跑：基线 FAIL / 修复后 PASS | **NOT RUN** | — |
| 整拍 SVA 限定 `ins_mode` | 已审查 | 已跑：修复后无 SVA 失败；基线仍能触发 | **NOT RUN** | — |
| P1-01-R1（RX 剥离 lane 偏移） | 已定位（含失败仿真证据） | 已跑：`strip_cnt=0` 复现 | **NOT RUN** | — |
