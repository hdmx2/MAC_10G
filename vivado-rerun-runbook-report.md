# Vivado 复跑手册编制与静态核对报告

| 项目 | 内容 |
|------|------|
| 报告日期 | 2026-12-21 |
| 任务 | 编写 Windows + Vivado 2020.2 精确复跑手册，全部标 NOT RUN |
| 仓库 | MAC_10G（GitHub: hdmx2/MAC_10G） |
| 基线 | `master@64b02cc7e663c5385253dc5486fcc15072dc49f9` |
| 整改树 | tree `c934c7741e186cc4b212ae6990efab61146f4fe4`（patch `remediation-tree-2f414c5.patch`） |
| 本地分支 | `fix/vivado-runbook` |
| 提交 | `f0ab69d`（应用整改树基线）→ `073a5ba`（新增手册） |
| 执行环境 | Linux 沙箱，无 `vivado` / `xvlog` / `xelab` / `xsim` / `make` |
| 本轮结论 | **10 项全部 NOT RUN；无任何仿真、综合、实现、时序、CDC、DRC、功耗结果；不写 PASS** |

> 本报告只记录静态核对与手册编制结果。所有动态验证结论必须在 Windows + Vivado 2020.2 实跑后另行回填。

---

## 1. 基线复现结果（本地静态）

| 检查 | 命令 | 结果 |
|------|------|------|
| 补丁可应用性 | `git apply --check .../remediation-tree-2f414c5.patch` | 退出码 0；仅有 trailing whitespace 警告，无拒绝 |
| 应用后树哈希 | `git rev-parse HEAD^{tree}` | `c934c7741e186cc4b212ae6990efab61146f4fe4`，与任务给定一致 |
| 分支状态 | `git symbolic-ref -q HEAD` | `refs/heads/fix/vivado-runbook`（非 detached） |
| 提交链 | `git log --oneline -3` | `073a5ba` → `f0ab69d` → `64b02cc` |
| 新增文件 | `git show --stat --oneline 073a5ba` | 仅 `docs/Vivado_Rerun_Runbook_2026-12-21.md` |

补丁共 128 个文件（RTL/文档/脚本/TB），应用后 `sim/Makefile`、`sim/run_all_cases.ps1`、`sim/run_regression_mi059b.ps1`、`synth/run_vivado.tcl`、`constraints/`、`evidence/README.md` 与相关 TB 均为整改树版本。

---

## 2. 核对过的脚本清单

| 文件 | 关键行 | 核对内容 | 结论/发现 |
|------|--------|---------|----------|
| [sim/Makefile](sim/Makefile) | 16–29、35–56、202–215 | `VIVADO_HOME` 默认值；PATH 用 `;`；`test_vlan` 目标与 `VLAN_SRCS` | 无 gearbox / elastic buffer / top / sec 目标；仅 10 个 target；手册第 1.3 节说明 Windows 语义 |
| `sim/run_all_cases.ps1` | 22–26、31–40、55、98–150、200–231、327–425、427–515 | 用法、参数、CSV 路径、strict 判定、环境探测、逐 case 执行、退出码 | 52 active；环境缺失 exit 2；非 PASS exit 1；CSV 路径 `sim/fullcase_results/fullcase_results.csv` |
| `sim/run_regression_mi059b.ps1` | 13–17、56–61、66–122、130–175、299–319 | 默认根路径、包/RTL/IOBUF/glbl 编译、TB 收集、汇总退出码 | 默认根 `C:\work\MAC_10G`；静态收集 **51** 个 TB，与任务给定 46/46 存在口径差异（见 §5） |
| `synth/run_vivado.tcl` | 10–15、26、37–104、124、133–158、168–181 | 硬编码路径、器件、源文件、约束、OOC 综合、报告、WNS/WHS 判定 | 仅 OOC 综合；报告写死 `synth/reports/`，会覆盖历史基线；无实现流程 |
| `synth/run_impl_mi059f.tcl` | 7–14、78–106、108–150 | 实现入口、报告目录、bitstream | 可作实现参考；`report_dir` 写死 `synth/reports/synth_verify_mi059f`，手册要求仓库外副本并重定向 |
| `sim/run_impl_mi057.tcl` | 9–16、77–128 | 另一实现入口 | 写死 `synth/impl_mi057`；未在本手册作为主路径 |
| `constraints/mac_10g.xdc` | 10–19、22–52、169–182 | 时钟定义、`txusrclk2` 生成、`rxusrclk2` 删除说明、CDC max_delay | 与 P1-02a/统一用户时钟目标一致；手册第 0.3 节、第 11.4 节引用 |
| `constraints/cdc_timing.xdc` | 17–28、92 | CDC 约束注释 | 作为 CDC 背景；最终以 `report_cdc -details` 为准 |
| `evidence/README.md` | 8–18、22–35、45–86 | 允许/禁止入库、目录结构、采集命令 | 未列出 `report_clocks`；手册补充 `clocks_<时间戳>.rpt` |
| `.gitignore` | 93–100 | evidence 下二进制封禁 | 已验证 `bit/xsa/dcp/wdb/wdf/jou/pb/xpr/str/rpx/sdb` 规则存在 |

---

## 3. 核对过的 TB 清单

| 清单 ID | TB / 顶层 | 文件 | TC/检查 | judge | 静态核对 |
|--------|-----------|------|--------:|-------|----------|
| FC-010 | `tb_vlan_tag_10g` | `sim/tb_vlan_tag_10g.sv` | 13 TC | strict | 第 527 行 `RESULT: PASS (tb_vlan_tag_10g: 13 TC)`；13 个 TC 覆盖透传/插入/剥离/Q-in-Q/0x88A8/背压/24B/128B/1500B |
| FC-024 | `tb_pcs_gearbox` | `sim/tb_pcs_gearbox.sv` | 17 TC | strict | 第 368 行 `17/17 PASS, 0 FAIL`；第 371 行 `RESULT: PASS`；失败 `$fatal` |
| FC-025 | `pcs_gearbox_tb` | `sim/pcs_gearbox_tb/pcs_gearbox_tb.sv` | 14 TC | strict | 第 349 行 `14 PASS / 0 FAIL`；第 356 行 `RESULT: PASS` |
| FC-059 | `pcs_gearbox_tb_min` | `sim/pcs_gearbox_tb/pcs_gearbox_tb_min.sv` | 0 | excluded | 仅 `MINIMAL: passed`，无自检；只能作 XSim 链路排查 |
| FC-029 | `pcs_rx_elastic_buffer_tb` | `sim/pcs_rx_elastic_buffer_tb/pcs_rx_elastic_buffer_tb.sv` | 12 TC | strict | 第 234 行 `12 PASS / 0 FAIL`；第 239 行 `RESULT: PASS`；TC10/TC12 为无独立比对的 `tc_done()`（弱判定） |
| FC-028 | `tb_pcs_rx_elastic_buffer` | `sim/tb_pcs_rx_elastic_buffer.sv` | 13 编号 / 14 检查 | strict | 第 165 行 `RESULT: 14/14 PASS, 0 FAIL`；TC13 两次检查；第 169 行 `$fatal` |
| FC-050 | `tb_mac_10g_top_integ` | `sim/tb_mac_10g_top_integ.sv` | SC-1/1b/2/3 | strict | 第 696–705 行汇总/`RESULT: PASS`；需 `IOBUF.v` + `glbl.v`；第 713 行超时看护 |
| FC-051 | `tb_mac_10g_top` | `tb/tb_mac_10g_top.sv` | TC1–TC4 | strict | 第 356–367 行；`RESULT: ALL TESTS PASSED`，每个检查有 `[PASS]`；需 `glbl` |
| FC-052 | `tb_min` | `sim/tb_min.sv` | 0 | exit | 第 12–14 行 `DONE` + `RESULT: PASS`；10 µs 看门狗；无 DUT |
| FC-046 | `tb_sec_boot_protect_mi062` | `sim/tb_sec_boot_protect_mi062.sv` | SC-1~SC-11 | strict | 第 319–333 行汇总/`RESULT: PASS`/`$fatal`；SC-8~SC-11 状态位判据见手册第 7.3 节 |
| FC-063 | legacy `tb_min` | `tb/tb_min.sv` | — | excluded | 端口缺失，不可编译；不得作为入口 |
| FC-062 | legacy `mac_10g_top_tb` | `tb/mac_10g_top_tb/mac_10g_top_tb.sv` | — | excluded | 端口表过时；不得作为入口 |

补充核对：

- `sim/cases_manifest.json`：74 条（52 active / 3 optional / 19 excluded）；`defaults.judge=strict`，`defaults.timeout_sec=600`。
- `sim/fullcase_results/` 当前不存在；本轮无 CSV / 逐 case 日志。
- `sim/mi059b_regression_log.txt` 为 2026-08 历史日志（UTF-16），记录 `Total TBs: 51`、`PASS: 51`；仅背景，不是本轮结果。

---

## 4. 命令来源映射

| 手册项目 | 命令来源 | 说明 |
|---------|---------|------|
| 1 VLAN | `sim/Makefile` 第 202–215 行 `test_vlan`；`cases_manifest.json` FC-010 | 手册给出 Makefile 入口与等价 `xvlog/xelab/xsim` 显式命令 |
| 2 gearbox | `cases_manifest.json` FC-024/025/059；无 Makefile target | 手册按 TB 文件路径给出 3 组命令 |
| 3 RX 弹性缓冲 | `cases_manifest.json` FC-028/029；包依赖见 `pcs_rx_elastic_buffer.sv:13` | 手册给出 12 TC 目录版与 14 检查顶层版两套命令 |
| 4 顶层/集成 | `cases_manifest.json` FC-050/051/052；`needs_glbl` 字段 | 手册以 `run_all_cases.ps1 -Case` 为主入口，并给出 IOBUF/glbl 手工展开 |
| 5 安全 | `cases_manifest.json` FC-046；TB 第 260–315 行 | 手册逐条列出 SC-8~SC-11 判据与状态位 |
| 6 全量回归 | `run_all_cases.ps1` 第 22–26 行用法、第 513–515 行退出码 | 手册给出 CSV 52 行核对脚本 |
| 7 历史入口 | `run_regression_mi059b.ps1` 第 13–17 行默认值、第 319 行退出码 | 手册明确 `MAC_10G_ROOT` 覆盖与 46/51 口径差异 |
| 8 综合 | `synth/run_vivado.tcl` 第 4 行用法、第 124 行 OOC、第 168–181 行 WNS | 手册警告报告覆盖，给出仓库外副本路径 |
| 9 实现后报告 | `synth/run_impl_mi059f.tcl` 第 2–5 行、第 86–110 行；补充 `report_clocks` | 手册给出 `report_impl.local.tcl`，含 `BUFG_GT`/`rxusrclk2` 查询 |
| 10 证据归档 | `evidence/README.md` 第 22–35 行、第 45–86 行；`.gitignore` 第 93–100 行 | 手册补充 `logs/<CASE-ID>_<tb>.log` 重命名与无二进制检查 |

---

## 5. 未覆盖项与静态发现

### 5.1 未覆盖项

1. **动态执行全部未覆盖**：无 Vivado/XSim，10 项均 NOT RUN；无 CSV、无 xsim 日志、无综合/实现报告。
2. **cocotb 未覆盖**：`cases_manifest.json` FC-065~FC-074 共 10 条 cocotb 用例仍 `excluded`，本手册不提供 cocotb 命令。
3. **optional 3 条未纳入 52 行验收**：FC-053~FC-055 为 `tb/` 早期副本，默认不跑；加 `-IncludeOptional` 会变 55 条，不能与 52 行口径混用。
4. **历史/排除 TB 未纳入**：`tb_min` legacy、`mac_10g_top_tb`、`tb_phy_adapt_10g`、`pcs_gearbox_tb_min` 等 excluded 项不提供功能验收。
5. **实现流程未由 `run_vivado.tcl` 覆盖**：该脚本只做 OOC 综合；第 9 项必须另跑实现脚本，手册以 `run_impl_mi059f.tcl` 副本为例。
6. **上板/bitstream 未覆盖**：不在本手册范围；`.bit`/`.dcp` 仅允许留在仓库外 staging。

### 5.2 静态发现（需在实跑时处理）

| 发现 | 证据 | 影响 | 手册处置 |
|------|------|------|---------|
| `run_regression_mi059b.ps1` 静态收集 51 个 TB，任务给定验收为 46/46 | 脚本第 132–175 行；顶层 38 + 子目录 13 | 46 的排除清单不存在；实跑可能输出 51 | 手册第 9.3 节要求登记差异，不得硬套 46/46 |
| `run_vivado.tcl` 报告写死 `synth/reports/` 固定文件名 | 第 133 行；第 137–158 行 | 直接运行会覆盖历史基线 | 手册要求仓库外副本并重定向 `report_dir` |
| `run_impl_mi059f.tcl` 报告目录写死且生成 bitstream | 第 14 行、第 86–150 行 | 覆盖 MI-059F 历史证据；bit/dcp 可能误入库 | 手册要求仓库外 staging，仅复制 rpt/log |
| `evidence/README.md` 未列 `report_clocks` / `methodology` | 第 22–35 行 | 第 9 项要求 `report_clocks`，归档规范缺口 | 手册补充 `clocks_<时间戳>.rpt`，methodology 可选 |
| `pcs_rx_elastic_buffer_tb` TC10/TC12 无独立数值比对 | TB 第 217–231 行 | 12/12 不能单独证明随机模式/SVA 强覆盖 | 手册第 5.2 节标注判定强度提示 |
| `tb_pcs_rx_elastic_buffer` TC7 允许“数据或补偿 IDLE” | TB 第 118–120 行 | 读数据检查存在宽容分支 | 手册要求结合目录版与 CDC 报告复核 |
| 仓库已跟踪历史 `*.bit` 7、`*.xsa` 0、`*.dcp` 46、`*.wdb` 81 | `git ls-files` 静态统计 | 全仓并非“零二进制” | 手册第 12.3 节只要求新增证据批次为零，并标注存量技术债 |
| `tb_mac_10g_top` 的 `RESULT: ALL TESTS PASSED` 不匹配 `RESULT:\s*PASS` 正则 | TB 第 359 行；`run_all_cases.ps1` 第 134 行 | 仅靠该行可能缺少 strict PASS 证据 | 手册要求同时核对 `[PASS]` 行与退出码 |

### 5.3 重要边界

- 历史 `sim/mi059b_regression_log.txt` 的 51/51、历史 `synth/reports/` 的 WNS 0.004 ns / WHS 0.210 ns 均只作背景，不能写成本轮结果。
- `rtl/` 没有 TOE 实现；本手册不涉及 PRD 中宣称的 TCP/UDP/IP 卸载。
- 沙箱没有 `make`；即使 Makefile 的 PATH 语义写对，也不代表可在 Linux 执行。
- `sim/Makefile` 的 `MSVC_HOME` 默认路径为 VS 18 Community 的特定版本；实跑前必须 `Test-Path` 核对，否则可能因运行库缺失失败。

---

## 6. 交付物

| 交付物 | 路径 | 说明 |
|--------|------|------|
| 复跑手册 | `docs/Vivado_Rerun_Runbook_2026-12-21.md` | 已提交到 `fix/vivado-runbook`（`073a5ba`）；SHA256 `60b759a4…` |
| 补丁（共享） | `/trae/shared/agv2_9e1a06ae53247d60079b88bf15f0ab0ef01cc6bb/vivado-rerun-runbook/vivado-rerun-runbook.patch` | 相对整改树 `c934c77` 的仅文档增量；SHA256 `6359614b…` |
| 补丁（工作区副本） | `vivado-rerun-runbook.patch` | 与共享副本逐字节一致，供预览/下载 |
| 本报告（共享） | `/trae/shared/agv2_9e1a06ae53247d60079b88bf15f0ab0ef01cc6bb/vivado-rerun-runbook/vivado-rerun-runbook-report.md` | 共享目录副本 |
| 本报告（工作区） | `vivado-rerun-runbook-report.md` | 与共享副本同步，供预览 |

补丁基线说明：`vivado-rerun-runbook.patch` 只包含 `docs/Vivado_Rerun_Runbook_2026-12-21.md` 的新增，应用前需先应用 `remediation-tree-2f414c5.patch` 得到 `c934c77` 树。

---

## 7. 复核建议（按顺序）

1. 在 Windows + Vivado 2020.2 按手册第 1 节复现 `c934c77` 树，确认 `git status` 干净。
2. 先跑第 2 节环境预检；任一工具缺失即 BLOCKED，不进入后续。
3. 依次执行第 3~7 节单模块/集成用例，逐项保存日志；全部 NOT RUN 状态改为实际结果。
4. 执行第 8 节综合、第 9 节实现后报告；重点核对 WNS/WHS、CDC `Unsafe=0`、DRC 关键项、`BUFG_GT=1`、`rxusrclk2` 消失。
5. 执行第 6 节全量回归与第 7 节历史入口；先解决 46 vs 51 口径差异，再回填。
6. 按第 10 节归档；确认 `evidence/` 新批次只有 csv/log/md/rpt，无 bit/xsa/dcp/wdb。
7. 只有全部验收点满足且证据齐全，才允许在测试报告/RTM 中写 PASS；否则保持 NOT RUN/FAIL。
