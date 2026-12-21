# 阻塞项决策选项文档 — 交付报告

| 项目 | 内容 |
|---|---|
| 任务 | 产出"待用户决策"的选项文档（只分析、不改实现） |
| 仓库 | `MAC_10G`（默认分支 `master`） |
| 基线提交 | `64b02cc`（tree `87108dd96fdaa5cfbc55f89833bed3a09298761a`） |
| 基线补丁 | `remediation-tree-2f414c5.patch`（共享目录 `mac10g-remediation/`） |
| 复现后 tree | **`c934c7741e186cc4b212ae6990efab61146f4fe4`**（= 整改分支 HEAD `2f414c5` 的树，实测一致） |
| 工作分支 | `fix/blocked-options`（本地；**未推送、未打 tag、未动 master**） |
| 提交 1（复现基线） | `11fc798`（tree `c934c774…`，仅复现，无新增改动） |
| 提交 2（本次交付） | **`7fa7dbf`**（tree `c4bd62212d7b4405bde7b868c1d91181d5f0720d`，仅 +1 文件） |
| 新增文件 | `docs/Decision_Options_2026-12-21.md`（544 行） |
| 补丁 | `blocked-decision-options.patch`（550 行，1 文件 +544/−0），sha256 `c949df3f524da9951be09bb2085e794009a45d6aee850c320bb13b2893cba6a2` |
| 补丁可应用性 | 在复现树 `c934c774…` 上 `git apply --check` 通过；应用后 `git write-tree` = `c4bd622…`，与提交 2 的树**完全一致**（已用临时 worktree 实测，已清理） |
| 门禁计数 | `ci/run_all.py`：**加文件前 2539/0/57 = 2596；加文件后 2539/0/57 = 2596（未变）** |
| 动态验证 | XSim / Vivado 全部 **NOT RUN**（沙箱无 `vivado`/`xvlog`/`xelab`/`xsim`/`iverilog`/`verilator`） |
| 边界 | 未改 RTL / 约束 / TB / `ci/` / PRD / HLD / RTM；未删产物；未签批 |

---

## 1. 交付物

| 文件 | 位置 | 说明 |
|---|---|---|
| 决策选项文档（正文） | `docs/Decision_Options_2026-12-21.md`（仓库内，已提交到 `fix/blocked-options`） | 5 项决策，全部 `AWAITING_USER`，需 Vivado 的标 `NOT RUN` |
| 补丁 | `blocked-decision-options.patch`（共享目录） | 相对复现树 `c934c774…` 的单文件补丁 |
| 本报告 | `blocked-decision-options-report.md`（共享目录） | 依据清单、静态核对结果、门禁计数证据 |
| 分支 | `fix/blocked-options`（本地） | 2 个提交：复现 + 文档；用于评审，不推送 |

补丁内容只有一件事：新增决策文档。**没有**新增/删除任何 RTL、约束、TB、CI 脚本、构建产物。

---

## 2. 决策文档覆盖项与依据（文件:行）

文档结构：每项均给出「阻塞原因分类 → 2~3 个方案（做法 + RTL/文档/TB/时序/资源/合同 影响）→ 推荐 → 决策角色 → 还需什么证据」，并统一标 `AWAITING_USER`。

### DC-01 / `P1-01-R1`（RX VLAN 剥离对齐）

| 依据 | 文件:行 | 核对结论 |
|---|---|---|
| 4 B FCS 尾缓冲使数据流整体后移 4 字节 | `rtl/mac/rx_engine_10g.sv:98-140`（`dl_emit=dl_total-4`、`pre_emit=pre_n-4`） | 静态确认 |
| 帧首拍恒 4 字节、`keep=0x0F`、`tlast=0` | `rtl/mac/rx_engine_10g.sv:143-153`、`:251-263` | 静态推导：`pre_n=8 → pre_emit=4 → mask(4)=0x0F` |
| 帧内数据拍 `tlast` 恒 0；唯一 `tlast=1` 为 0 字节空尾拍 | `rtl/mac/rx_engine_10g.sv:276-288`、`:302-320` | 静态确认 |
| 剥离要求 `pos==8` 且 lane 4..5 命中 TPID | `rtl/mac/vlan_tag_10g.sv:99`、`:169-179` | 静态确认 |
| 拍内偏移累加 | `rtl/mac/vlan_tag_10g.sv:365`（`s_pos_d = s_pos + s_nb`）、`:391` | 推出 `r0_pos` 序列 `0,4,12,20,…`，永不等于 8 → **剥离恒不触发** |
| DD 侧矛盾（"帧内恒满拍"/"EtherType 在拍 1 或 2"） | `docs/Detailed_Design.md:2344`、`:2329-2330` | 与 RTL 冲突，已并入方案 A/B 的文档影响 |
| 用户可见面 | `rtl/mac/vlan_tag_10g.sv:60-86` + `strip_en` 复位默认 0 | 当前交付的 RX AXI-S 流**就是**帧首半拍形状 → 方案 A 属对外契约变更 |
| 仿真佐证（他人产出） | `p1-01-vlan-report.md` §6（`strip_cnt=0`） | 与本文件静态推导一致 |

方案：**A** 改 `rx_engine` 输出对齐（帧尾裁剪）/ **B** 让 `vlan_tag_10g` 支持任意 lane 偏移 / **C** 暂缓 RX 剥离。
推荐：**B（近期）+ A（Phase-2，含接口变更单）**；理由与影响见正文 §2.3~2.4。

### DC-02 / `P1-02a`（RX 用户时钟）

| 依据 | 文件:行 | 核对结论 |
|---|---|---|
| 统一用户时钟（`RXBUF_EN="TRUE"`，TXUSRCLK2=RXUSRCLK2=txusrclk2） | `rtl/top/mac_10g_top.sv:162-210`、`:780-792`；`rtl/pma/pma_gtye4_real.sv:129-138` | 静态确认 |
| XDC 已删 `rxusrclk2` 生成时钟/时钟组，保留 `gt_txoutclk→txusrclk2` | `constraints/mac_10g.xdc:19-56` | 静态确认 |
| `gt_refclk` = 156.25 MHz（`-period 6.400`） | `constraints/mac_10g.xdc:19` | 静态确认 |
| 注释写参考时钟 322.265625 MHz | `rtl/pma/pma_gtye4_real.sv:8`、`rtl/pma/pma_qpll_wrapper.sv:8,61,66` | **注释组内部矛盾**：`156.25×66 = 10.3125 GHz`（自洽），`322.265625×66 = 21.26953125 GHz`（= 2× 线速率，不成立） |
| `TXOUT_DIV=4`/`RXOUT_DIV=4` + `BUFG_GT DIV=1` 是否得 322.265625 MHz | `rtl/pma/pma_gtye4_real.sv:129-138`、`rtl/top/mac_10g_top.sv:190-197` | **不能静态判定**：按两种 VCO 口径分别为 1.2890625 GHz / 2.578125 GHz；需 `report_clocks`（**NOT RUN**） |
| 10.3125 Gbps ÷ 32 bit = 322.265625 MHz | 算术 | 与 32-bit 用户位宽自洽（可静态确认的部分） |

方案：**A** 统一时钟（现状）/ **B** 独立 RX 用户时钟（RXOUTCLK+BUFG_GT、gearbox 双时钟、loopback mux 拆分，跨 6 模块重构）/ **C** 调整 GT 位宽/分频。
推荐：**A + 先做分频参数与板级参考时钟核对**；DRC 否定统一时钟时才转 B。
必查清单（正文 §3.6）：`report_clocks`（`txusrclk2`=3.103 ns、master=`gt_txoutclk`、无 `rxusrclk2`、GT `TXOUTCLK` 实际频率）、`report_drc`（RXBUF 同源合法性、`RXOUTCLK` 未用、`TX_DATA_WIDTH=32` 与 USRCLK 连接）、`report_cdc`（3 条 Max Delay、灰码同步器识别）、`report_clock_networks`/`report_utilization`（BUFG_GT=1）、`report_timing_summary`（WNS 不退化）。

### DC-03 / `P1-05`（RX 丢帧策略与 tuser）

| 依据 | 文件:行 | 核对结论 |
|---|---|---|
| 上游不背压：`mac_rx_axis_tready = 1'b1` | `rtl/top/mac_10g_top.sv:481-496` | 静态确认 |
| 唯一丢弃点在 CDC 写级；`almost_full` 门限；界标 `{tuser=1,tlast=1,tkeep=0,tdata=0}` | `rtl/top/mac_10g_top.sv:496-532` | 静态确认 |
| `rx_drop_cnt` 每帧 +1、饱和置 `rx_drop_ovf` | `rtl/top/mac_10g_top.sv:536-560` | 静态确认 |
| FIFO 74 bit / 深度 16384 / `ALMOST_FULL_THRESH=64` | `rtl/top/mac_10g_top.sv:406-424`、`rtl/mac/mac_10g_pkg.sv:22` | 静态确认 |
| `axis_if_rx` tuser 与 data/keep/last 同拍 | `rtl/interface/axis_if_rx.sv:13,28,43,65,80` | 静态确认 |
| FCS 错误 tuser 产生处 | `rtl/mac/rx_engine_10g.sv:302-320`（`tuser = FCS错 | bp_err`） | 静态确认 |
| **FCS 错误 tuser 未上送** | `rtl/top/mac_10g_top.sv:654`（`.axis_tuser_o()` 悬空）+ `rtl/mac/vlan_tag_10g.sv:60-86`（无 tuser 端口） | 静态确认：仅 CSR 统计（`rx_fcs_err_cnt`） |
| 系统吞吐上限 | `docs/High_Level_Design.md:1061-1101`（读侧 100 MHz×64=6.4 Gbps < 写侧 10 Gbps） | 持续线速**必然**溢出，FIFO 深度只改变"何时开始丢" |

方案：**A** 维持整帧丢弃 + tuser + 计数 / **B** 恢复 `almost_full` 上游背压 / **C** 可配置策略 + 更大 FIFO（+PAUSE）。
FCS tuser 子决策：**F-1** 仅 CSR（HLD 现状）/ **F-2** tuser 编码多类错误（宽度/CSR/文档/TB 全变）/ **F-3** 单比特"任意错误"（语义回退）。
推荐：**A + 系统层 PAUSE 为主手段 + F-1**；B 在线速源上会退化为"更早、更隐蔽地丢"，与整改目标相反。
另发现契约文本缺口：`p1-clock-cdc-report.md` §4 契约表第 2 行（"正常帧最后数据拍 tlast=1, tkeep≠0"）与 RTL 不符（帧内数据拍 `tlast` 恒 0，唯一 `tlast=1` 为 0 字节空尾拍）——已在正文 §9 登记为"合并前更正文本，不改 RTL"。

### DC-04 / `P0-05` / `repo_hygiene 2539`

本沙箱实跑 `ci/repo_hygiene.py` + 逐文件规则分类：

| 类别 | 数量 |
|---|---:|
| `artifact-tracked-unignored` | 2115 |
| `artifact-tracked-ignored`（`.gitignore` 已覆盖但仍在索引） | 351 |
| 产物合计（去重文件） | **2466** |
| `hardcoded-path-script` | 38 |
| `hardcoded-path-doc` | 35 |
| **合计** | **2539** |

目录分布：`synth/` 1096、`sim/` 949、`xsim.dir/` 256、`tb/` 78、根目录约 10。规则分布：`vivado-project` 1173、`vivado-log` 510、`vivado-checkpoint` 228、`vivado-report` 211、`vivado-journal` 167、`xsim-waveform` 139、`sim-text-output` 20、`root-text-output` 12、`temp-source` 6。

**误判核对（决定方案 A 是否安全）**：125 个"源码类后缀"的被判产物文件逐个核对，全部为 XSim 生成的 `xsim_script.tcl`、Vivado 生成的 `runme.bat`/`ISEWrap.sh`，以及仓库根 6 个 `temp_B*_full.sv`（真临时文件）；`rtl/**`、`sim/tb_*.sv`、`ci/*.py`、`constraints/*.xdc` **零误判**。

方案：**A** allowlist + 分批 `git rm --cached`（预计 2539 → 73，余量全部是硬编码路径）/ **B** 签署偏差接受（需把 2466 项降级为 INFO，等效永久豁免门禁）/ **C** 维持现状。
推荐：**A**，并"先按 `evidence/README.md` 归档证据、再清索引"；已知冲突 `ci/README.md:218-221`（`evidence/` 放行 `*.log/*.rpt` 与 `repo_hygiene` 规则相冲）需在方案 A 中一并处理。

### DC-05 / `P0-01`

- 只引用现有 `docs/CR-2026-001-L3L4-Scope.md` 的 **A（范围裁剪）/ B（分期实现）/ C（维持挂起）**（CR §3.1~§3.3）与 **§6 Q-01~Q-10** 决策角色。
- 决策文档中**未新增任何范围意见**，未改 PRD/HLD/RTM 一行；TOE、TCP/UDP/IP、64 连接、`0x8000` 双子系统与 16-bit 地址空间**全部保持现状**（`doc_traceability` 的 57 项 TOE 相关 finding 如实保留）。
- 状态标 `AWAITING_USER`，并注明"本文件不新增意见"。

---

## 3. 静态核对结果（本沙箱实际执行）

| # | 核对项 | 方法 | 结果 |
|---|---|---|---|
| 1 | 整改树复现 | `git apply remediation-tree-2f414c5.patch` → `git write-tree` | `c934c774…` ✅ 与 `2f414c5` 的树一致 |
| 2 | 补丁可应用性 | 临时 worktree `@11fc798`：`git apply --check` → `apply` → `git write-tree` | `c4bd622…` ✅ 与提交 2 的树一致；worktree 已删除 |
| 3 | 帧首拍形状 | 读 `rx_engine_10g.sv:143-153, 251-263` 推导 | `pre_emit=4 → keep=0x0F`，与整改报告仿真证据一致 |
| 4 | `r0_pos` 序列 | 读 `vlan_tag_10g.sv:365, 391` | `0,4,12,20,…`，永不等于 `VLAN_BEAT=8` → 剥离恒不触发 |
| 5 | FCS tuser 路径 | 读 `mac_10g_top.sv:654`、`vlan_tag_10g.sv:60-86` | 顶层悬空 + 模块无 tuser 端口 → 仅 CSR |
| 6 | 契约文本一致性 | 读 `rx_engine_10g.sv:276-320` 对照整改报告 §4 表 | **不一致**，已登记待更正（文档层，不改 RTL） |
| 7 | 参考时钟矛盾 | XDC `-period 6.400` vs 注释 322.265625 MHz；`156.25×66` 与 `322.265625×66` 算术 | 注释组自相矛盾；**需板级 + Vivado 确认** |
| 8 | 分频链 | `TXOUT_DIV=4` + `BUFG_GT DIV=1`，两种 VCO 口径 | 1.2890625 / 2.578125 GHz，**不等于** 322.265625 MHz → `report_clocks`（NOT RUN） |
| 9 | 仓库卫生构成 | `python3 ci/repo_hygiene.py` + 逐文件规则分类 | 2539 = 2466 产物 + 73 硬编码路径 |
| 10 | 产物误判 | 125 个源码类后缀逐文件核对 | `rtl/`、`sim/tb_*.sv`、`ci/`、`constraints/` 零误判 |
| 11 | 门禁计数 | `python3 ci/run_all.py` 前后各一次 | 见下节，**未变** |
| 12 | 改动范围 | `git show --stat HEAD` | 仅 `docs/Decision_Options_2026-12-21.md`（+544/−0） |
| 13 | Git 状态 | `git branch --show-current` / `git tag` / `git status --short` | `fix/blocked-options` / 0 个 tag / 工作区干净 |

---

## 4. `ci/run_all.py` 计数未变的证据

加文件**前**（提交 1 `11fc798`，即复现树）：

```
=== 汇总 ===
  repo_hygiene: FAIL (2539 findings)
  param_consistency: PASS (0 findings)
  doc_traceability: FAIL (57 findings)
结果: FAIL（repo_hygiene, doc_traceability）
```

加文件**后**（提交 2 `7fa7dbf`，含新增 `docs/Decision_Options_2026-12-21.md`）：

```
=== 汇总 ===
  repo_hygiene: FAIL (2539 findings)
  param_consistency: PASS (0 findings)
  doc_traceability: FAIL (57 findings)
结果: FAIL（repo_hygiene, doc_traceability）
```

逐类计数（前后完全相同，说明新增文档**未引入任何 finding**）：

| 类别 | 加文件前 | 加文件后 |
|---|---:|---:|
| `artifact-tracked-unignored` | 2115 | 2115 |
| `artifact-tracked-ignored` | 351 | 351 |
| `hardcoded-path-script` | 38 | 38 |
| `hardcoded-path-doc` | 35 | 35 |
| **合计** | **2539** | **2539** |

- 未改 `ci/run_all.py`、`ci/repo_hygiene.py`、`ci/param_consistency.py`、`ci/doc_traceability.py`、`ci/params_manifest.py`。
- 新增文档内未出现被 `repo_hygiene` 拦截的 Windows 绝对路径字面量（`HARDCODED_PATH_RE` 未命中），因此 `hardcoded-path-doc` 计数未增加。
- 如果这个数字将来变化，只能是另有改动；本次交付对门禁的净影响为 **0**。

---

## 5. NOT RUN 清单（不得视为通过）

| 项 | 状态 |
|---|---|
| XSim 2020.2：`tb_vlan_tag_10g`、`tb_rx_engine_10g`、`tb_mac_10g_top_integ`、`tb_mac_pcs_loopback`、`pcs_rx_elastic_buffer_tb`、`pcs_gearbox_tb` | **NOT RUN** |
| Vivado 2020.2 `report_clocks` / `report_drc` / `report_cdc` / `report_clock_networks` / `report_utilization` | **NOT RUN** |
| 综合与实现、WNS/WHS（基线约 0.004 ns，是否退化未知） | **NOT RUN** |
| 持续线速丢帧率实测、PAUSE 联动、`tready` 背压下界标行为 | **NOT RUN** |
| 清理 2466 个产物后的门禁实测（DC-04 方案 A 尚未执行） | **NOT RUN** |
| 22 个 `sim/run_*.ps1|tcl` 是否依赖历史 `*.log/*.txt` | **NOT RUN**（沙箱无 Vivado） |
| 板级 GT 参考时钟实际频率 | **待硬件提供** |

---

## 6. 窗口环境复跑与验收点（本批未执行）

```powershell
# 1) 静态门禁：期望 2539 / 0 / 57 = 2596（与本报告一致）
Set-Location <仓库根>
python ci\run_all.py

# 2) 决策文档本身：应为唯一新增文件，且不含构建产物
git show --stat HEAD

# 3) 若后续采纳 DC-01 方案 B，XSim 复跑（示例）
cd sim
xvlog --sv -work xil_defaultlib -d XSIM -d BEHAVIORAL ..\rtl\mac\mac_10g_pkg.sv ..\rtl\mac\vlan_tag_10g.sv tb_vlan_tag_10g.sv
xelab -L xil_defaultlib --debug typical -snapshot tb_vlan_tag_10g xil_defaultlib.tb_vlan_tag_10g
xsim tb_vlan_tag_10g --runall
```

验收点：
1. `run_all.py` 三项计数与本文一致；若不一致，先查是否有人改过 `ci/`。
2. 决策文档为 `docs/Decision_Options_2026-12-21.md` 单文件改动。
3. 采纳任一方案后，按决策文档各章 §x.6 的"还需什么证据"逐条取证，再回填 RTM/评审记录（本批未动 87 份跟踪文档）。

---

## 7. 边界声明（逐条对照约束）

| 约束 | 状态 |
|---|---|
| 只分析、不改实现 | ✅ 仅新增 1 个 `.md`，RTL/约束/TB 零改动 |
| 不改 `ci/` | ✅ `git show --stat` 仅 1 文件 |
| 不改 PRD/HLD | ✅ 未触碰；DC-05 只引用 CR-2026-001 |
| 不裁剪 TOE / `0x8000` 范围 | ✅ 未新增任何范围意见，未改 PRD/HLD/RTM |
| 不签批 | ✅ 决策记录表全空，无姓名/日期/结论 |
| 不推送、不打 tag、不动 master | ✅ `git tag` = 0；`master` 仍 `64b02cc`；分支仅本地 `fix/blocked-options` |
| 不提交构建产物 | ✅ 提交 2 无产物；提交 1 是任务指定的复现树（内容与 `2f414c5` 完全一致，未额外新增任何产物） |
| 每项标 `AWAITING_USER` | ✅ 5 项 + 总览表 + 决策记录表 |
| 需 Vivado 的标 `NOT RUN` | ✅ DC-02 全章、DC-01/03/04 的证据表 |

---

*本报告只登记事实与实测计数，不含任何仿真/综合/时序结论。*
