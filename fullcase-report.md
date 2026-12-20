# MAC_10G 全 case 测试组织报告（MI-064）

- 日期：2026-12-20
- 仓库：MAC_10G，基线 commit `64b02cc`（origin/master）
- 修复栈：`0001`–`0017` 全部按序 `git -c am.keepcr=true am` 应用成功，本次新增 `0018`
- 分支：`fullcase-regression`（未推送）
- 结论先行：**清单 74 条（52 active / 3 optional / 19 excluded），新增脚本与 CI 作业已就位；本沙箱无 xvlog/xelab/xsim/iverilog/verilator/make，52 条动态用例全部为 NOT RUN，本次没有任何仿真 PASS 结论。**

---

## 1. 修复栈重建与基线确认

| 项目 | 结果 |
|---|---|
| 应用补丁 | `0001`–`0007`（`agv2_2bcbaff2.../mac10g-handoff/patches/`）+ `0008`–`0015`（同目录 `out/`）+ `0016`–`0017`（`agv2_432823dc.../out/`） |
| 应用结果 | 17/17 成功，无冲突，`git log --oneline` 得到 17 个提交 |
| 说明 | 任务描述称 0001–0017 都在 `agv2_432823dc.../out/` 下，实际该目录只有 `0016`/`0017`；`0001`–`0015` 在 `agv2_2bcbaff2.../mac10g-handoff/{patches,out}/`，已按编号合并成一条连续栈 |
| `python3 ci/run_all.py` | `repo_hygiene` 2539 + `param_consistency` 0 + `doc_traceability` 79 = **2618**，与要求基线数一致 |

修复栈顶层 commit：`3ce9120 fix(mac): 修正 VLAN 剥离后的统计长度并暴露计数器`。

---

## 2. 全仓 testbench 盘点

### 2.1 盘点范围与文件数

| 位置 | 文件数 | 说明 |
|---|---|---|
| `sim/tb_*.sv` | 39 | 顶层单元/集成 SV TB |
| `sim/tb_mgmt/*.sv` | 5 | 管理面 SV TB |
| `sim/tb_fullchain/*.sv` | 1 | PCS/PMA 全链路 |
| `sim/pcs_*_tb/`、`sim/tb_pma_*`、`sim/phy_adapt_10g_tb/` | 10 | 目录式子 TB（含 1 个 `_min` 桩） |
| `sim/mi061_work/*.sv` | 2 | VLAN 调试草稿 |
| `sim/tb_*.py`（cocotb） | 10 | 32 个 `cocotb.test` 用例 |
| `sim/run_xsim_tdd.py` | 1 | 旧 TDD 入口（0013 已标 DEPRECATED） |
| `tb/*` | 6 | 早期 TB 目录（WBS-5-C.2 阶段副本） |
| **合计** | **74** | 与 `cases_manifest.json` 74 条一一对应，无遗漏文件 |

### 2.2 与 `sim/run_regression_mi059b.ps1` 逐项对照

ps1 现有选择逻辑（通配符 + 目录硬编码）：`sim/tb_*.sv`（排除 `tb_phy_adapt_10g`）= 38 条，加 10 个目录共 13 条，**合计 51 条**。

| 判定 | 数量 | 明细 |
|---|---|---|
| **已纳入且保留（active）** | 51 | ps1 的 51 条全部保留语义（含 `tb_min` 冒烟、含 4 对重复覆盖对） |
| **遗漏且本次补入（active）** | 1 | `tb/tb_mac_10g_top.sv`：TC1–TC4（复位/时钟/AXI 读写）自带 PASS/FAIL 判定，pyslang 编译零错误，ps1 未覆盖 |
| **遗漏但列 optional（默认不跑）** | 3 | `tb/clock_monitor_tb`、`tb/thermal_protect_tb`、`tb/wdt_hb_monitor_tb`：与 `sim/tb_*_mi062.sv` 覆盖同一模块、判定更弱（无 `RESULT:` 行），保留为历史对照，`-IncludeOptional` 才执行 |
| **遗漏且不可用（excluded）** | 12 | `tb/mac_10g_top_tb`、`tb/tb_min.sv`（端口表过时、编译不过）+ 10 个 cocotb TB（运行器未接入） |
| **ps1 已排除，本次维持（excluded）** | 3 | `tb_phy_adapt_10g`、`phy_adapt_10g_tb`、`tb_pcs_csr_if`（RTL 死模块，已核实无例化） |
| **ps1 未涉及，本次排除** | 4 | `pcs_gearbox_tb_min`（`_min` 桩）、`mi061_work/dbg_vlan{,2}.sv`（调试草稿、端口已失效）、`run_xsim_tdd.py`（DEPRECATED） |

### 2.3 重复用例（两处目录各有一份，均保留但标注）

| 模块 | 顶层版（`sim/`） | 目录版 | 处理 |
|---|---|---|---|
| `pcs_ber_monitor` | `tb_pcs_ber_monitor.sv` | `pcs_ber_monitor_tb/pcs_ber_monitor_tb.sv` | 均 active，场景重叠，目录版多一层超时看护 |
| `pcs_gearbox` | `tb_pcs_gearbox.sv` | `pcs_gearbox_tb/pcs_gearbox_tb.sv` | 同上 |
| `pcs_pma_wrapper` | `tb_pcs_pma_wrapper.sv` | `pcs_pma_wrapper_tb/pcs_pma_wrapper_tb.sv` | 同上（目录版需 `glbl`） |
| `pcs_rx_elastic_buffer` | `tb_pcs_rx_elastic_buffer.sv` | `pcs_rx_elastic_buffer_tb/pcs_rx_elastic_buffer_tb.sv` | 同上 |

结论：这 4 对属于**同一模块的两代 TB**，不是同名复制，全部保留；后续若要压缩回归时间，建议在清单里把其中一份改 `optional`（本次不动，避免隐藏覆盖）。

### 2.4 废弃/排除项与原因（19 条）

| 用例 | 排除码 | 原因（证据） |
|---|---|---|
| `tb_phy_adapt_10g`、`phy_adapt_10g_tb` | `deprecated-rca-dead-module` | `rtl/pcs/phy_adapt_10g.sv` 无任何例化；`rtl/top/mac_10g_top.sv:710` 明确注释排除（32b DDR ↔ 64b SDR 位宽不匹配） |
| `tb_pcs_csr_if` | `deprecated-rca-dead-module` | `rtl/mgmt/pcs_csr_if.sv` 在 `rtl/` 内 grep 不到例化点 |
| `pcs_gearbox_tb_min` | `deprecated-helper` | 42 行 `_min` 桩，无判定；正体为 `pcs_gearbox_tb` |
| `dbg_vlan`、`dbg_vlan2` | `deprecated-scratch-stale-ports` | 0016 改 VLAN 端口后 `insert_en_i/strip_en_i/s_tdata…` 全部失效，pyslang 各报 21 处 implicit named port 错误 |
| `tb/mac_10g_top_tb` | `deprecated-stale-ports` | 端口 `gt_refclk/gty_tx_data_o/gty_tx_charisk_o/gty_rx_data_i/gty_rx_charisk_i` 在当前 `mac_10g_top` 不存在（5 处 `PortDoesNotExist`），改由 `sim/tb_mac_10g_top_integ.sv` 覆盖 |
| `tb/tb_min.sv` | `deprecated-stale-ports` | 对 `mac_10g_top` 的连接缺 25 个端口，编译不过；`sim/tb_min.sv` 为已修复版本 |
| 10 × cocotb `sim/tb_*.py` | `unsupported-cocotb` | `sim/Makefile` 无 cocotb target，runner 无 cocotb/make；另 `tb_mac_10g_top.py` 使用 `dut.sys_clk`/`dut.rst_n`，与当前顶层端口（`xgmii_clk/pcs_clk/s_axi_aclk`）不一致，需先修 TB |
| `run_xsim_tdd.py` | `deprecated-tooling` | 0013 已标 DEPRECATED：`TB_WRAPPERS` 引用的 10 个 `*_wrap.sv` 全部缺失、源文件清单缺 `rtl/mac|pcs|pma|mgmt`、包路径指向不存在的 `rtl/top/` |

---

## 3. 交付物与清单内容

### 3.1 `sim/cases_manifest.json`

单条用例字段：

```json
{
  "id": "FC-001", "name": "tb_tx_engine_10g", "top": "tb_tx_engine_10g",
  "file": "sim/tb_tx_engine_10g.sv", "category": "mac",
  "status": "active", "runner": "xsim", "judge": "strict",
  "timeout_sec": 600, "est_sec": 120, "needs_glbl": false,
  "dut": ["tx_engine_10g"], "notes": "TX 引擎: 帧长/背压/尾拍/FCS 选项"
}
```

- `status`：`active`（默认跑）/ `optional`（`-IncludeOptional` 才跑）/ `excluded`（带 `exclude_code` + `reason`）
- `judge`：`strict` = 必须出现显式 PASS 证据；`exit` = 无自检 TB，仅凭退出码（仅 `tb_min`、`tb_rx_debug` 两条，已标注判定强度弱）
- `needs_glbl`：实例化 `mac_10g_top`（内含 `IOBUF`）的 3 条需要 `xil_defaultlib.glbl` 作为第二顶层

### 3.2 用例分类（active 52 条）

| 类别 | 条数 | 预估耗时 | 代表用例 |
|---|---|---|---|
| `pcs` | 12 | 840 s | `tb_pcs_scrambler`、`tb_pcs_gearbox`、`pcs_ber_monitor_tb` |
| `mac` | 11 | 1140 s | `tb_mac_10g`、`tb_tx_engine_10g`、`tb_vlan_tag_10g` |
| `mgmt` | 9 | 570 s | `tb_csr_reg_map`、`tb_thermal_protect_mi062` |
| `cdc` | 6 | 540 s | `tb_cdc_handshake_sync`、`tb_cdc_async_fifo_mi054` |
| `pma` | 6 | 960 s | `tb_pma_qpll_wrapper`、`tb_pma_reset_controller` |
| `integration` | 4 | 840 s | `tb_mac_10g_top_integ`、`tb_mac_10g_fullchain`、`tb_mac_pcs_loopback`、`tb_mac_10g_top` |
| `pcs-pma` | 2 | 480 s | `tb_pcs_pma_wrapper`、`pcs_pma_wrapper_tb` |
| `interface` | 1 | 90 s | `tb_axi_lite_mi056` |
| `smoke` | 1 | 30 s | `tb_min` |
| **合计** | **52** | **5490 s** | |

### 3.3 预计运行时间

- 清单 `est_sec` 累加：**5490 s ≈ 91.5 min**；加一次性包 + RTL + unisim 编译约 2 min，**预计 90–120 min**（单 runner、无并行）。
- 加 `-IncludeOptional`（3 条）再 +180 s。
- 该数值是**估计值，未实测**（本沙箱无仿真器）。清单里每条的 `timeout_sec` 是上限（小 TB 300 s、中等 600 s、顶层/PCS-PMA 900 s），不等于实际耗时。

---

## 4. `sim/run_all_cases.ps1` 设计要点

| 需求 | 实现 |
|---|---|
| pkg 最先编译 | 阶段 1 单独编译 `rtl/mac/mac_10g_pkg.sv`，失败即退出并全量记 `COMPILE_ERROR(stage=pkg)` |
| 编译带 `-d XSIM -d BEHAVIORAL` | 包、RTL、TB 三段编译统一 `$xvlogDefs = @("-d","XSIM","-d","BEHAVIORAL")` |
| 每个 TB 独立超时 | `Start-Process cmd.exe /c run_<case>.cmd` + `WaitForExit(timeout*1000)`，超时用 `taskkill /F /T` 杀进程树 |
| 日志 UTF-8 | 所有 `.log` 用 `UTF8Encoding($false)` 写；读取时按 UTF-16LE/BE、UTF-8 BOM 分派；CSV 用 UTF-8 **带 BOM** 便于 Excel |
| 逐 case 结果 | `PASS` / `FAIL` / `TIMEOUT` / `COMPILE_ERROR`（`stage` 区分 `pkg|rtl|compile|elab`）/ `NOT_RUN` |
| CSV + Markdown | `sim/fullcase_results/fullcase_results.csv`、`fullcase_summary.md`、`fullcase_run.log` |
| 任一失败 `exit 1` | 有 FAIL/TIMEOUT/COMPILE_ERROR → 1；缺仿真器（全部 NOT_RUN）→ **2**；正常全 PASS → 0 |

判定强度（修正了 ps1 的两个隐患）：

1. `strict` 模式要求**显式 PASS 证据**（`RESULT: PASS` / `[PASS]` / `[TC PASS]` / `n/m PASS, 0 FAIL`），单纯退出码 0 不再算 PASS。
2. 失败计数抓 `FAIL: n` / `FAIL=n` / `n FAIL` 三种写法，并先把 `PASS: 4` 抹掉，避免 `PASS: 4 FAIL: 0` 被误判成 4 个失败。
   原 ps1 的 `([1-9]\d*)\s+FAIL` 在 `Total: 4 PASS: 4 FAIL: 0` 这类行上会出现同类风险，新脚本已规避。

隔离措施：每个 TB 编译到独立库 `tb_<case>` 并单独 elaborate。原因：`sim/tb_pma_qpll_wrapper.sv` 在 `ifdef BEHAVIORAL` 下自带 `IBUFDS_GTE4`/`GTHE4_COMMON` 占位模型，若与 ps1 一样全部编进 `xil_defaultlib`，会覆盖 unisims 里的原语、影响后续 case 的 elaborate 结果。

---

## 5. CI 作业（`.github/workflows/vivado-regression.yml`）

新增 `workflow_dispatch` 作业 `fullcase-regression`（与既有 `vivado-regression` 并列，互不影响）：

- 新输入：`run_fullcase`（默认 true）、`fullcase_include_optional`（默认 false）
- 步骤：Checkout → 建 `C:\work\MAC_10G` junction → 校验 xvlog/xelab/xsim → **校验清单**（active 数 > 0、所有非 excluded 的 TB 文件存在）→ 跑 `sim\run_all_cases.ps1` → **CSV 门禁**（任何 `result != PASS` 即抛错）→ 写 Step Summary → 上传 `sim/fullcase_results/**`
- 未改动 RTL，也未改动既有 `vivado-regression` 作业的任何步骤逻辑。

---

## 6. 静态验证（本沙箱实际执行）

| 检查 | 工具 | 结果 |
|---|---|---|
| 仿真器探测 | `command -v` | `xsim`/`vivado`/`xvlog`/`xelab`/`iverilog`/`verilator`/`make` **全部缺失**；仅 `python3` 可用 |
| RTL/TB 全量解析 | PySlang 9.1.0 | 112 个 `.sv`（49 RTL + 63 `sim/`+`tb/` 下 TB/调试稿）解析完成，**0 error**，1 条非错误告警：`rtl/mac/vlan_tag_10g.sv:221 VectorLiteralOverflow` |
| 逐 TB 编译级检查 | PySlang `Compilation`（RTL + 单 TB） | **52 条 active + 3 条 optional 全部 0 error**；错误仅落在 excluded 文件：`mi061_work/dbg_vlan{,2}` 各 21 条、`tb/mac_10g_top_tb` 5 条、`tb/tb_min.sv` 25 条 |
| 静态门禁 | `python3 ci/run_all.py` | 2618（2539 / 0 / 79），与基线一致，改动未引入新发现 |
| cocotb/工具脚本语法 | `python3 -m py_compile sim/*.py` | 11 个文件全部通过 |
| PowerShell 语法 | PowerShell 7.4.6 `Parser.ParseFile` | `run_all_cases.ps1` 语法 OK（3542 tokens） |
| 判定函数单测 | 抽取 AST 中的 `Get-CaseVerdict` 实测 16 组样本 | 16/16 符合预期（含 `PASS: 4 FAIL: 0`、`FAIL=2`、`RESULT: 12/15 PASS, 3 FAIL`、超时优先、exit≠0 覆盖 PASS 等） |
| 脚本 NOT RUN 通路 | `pwsh -File sim/run_all_cases.ps1 -VivadoHome /nonexistent` | 选中 52 条 → 全量 `NOT_RUN` → 生成 CSV/MD/log → **exit 2**；`-IncludeOptional` 为 55 条；`-Case a,b` 过滤为 2 条 |
| Workflow YAML | PyYAML 6.0.3 | 解析 OK，2 个 job、3 个 dispatch 输入；新作业 6 段 `run` 块逐段 PowerShell 语法解析通过 |
| 补丁可复现性 | 临时 worktree 从 `64b02cc` 起 | `0001`–`0018` **18/18 应用成功**，结果树与 `fullcase-regression` 完全一致（`git diff` 为空） |

### 6.1 本次修的 TB harness 问题（未碰 RTL）

| 文件 | 问题 | 处理 |
|---|---|---|
| `sim/tb_pcs_scrambler.sv` | 缺 `` `timescale ``，与设计内其他单元混用报 *design element does not have a time scale defined* | 顶部补 `` `timescale 1ns / 1ps ``（与 xelab `-timescale` 一致，语义不变） |
| `sim/tb_mgmt/tb_csr_reg_map.sv` | 同上 | 同上 |
| `sim/tb_mgmt/tb_intr_ctrl.sv` | 同上 | 同上 |
| `sim/tb_rx_debug.sv` | `dut (.*)` 缺 `rx_frame_len_o` 同名 net（`rx_engine_10g.sv:57` 确有该端口） | 补 `wire [15:0] rx_frame_len_o;` |

影响：`tb_rx_debug` 原先在 ps1 清单内但缺少该 net，按 XSim 语义会在 elaborate 阶段报 `VRFC 10-2996`（待 Windows 复核），即**历史回归里这条应记 ELAB FAIL**；修复后 pyslang 零错误。

### 6.2 记录但未修的 RTL/其它问题（按任务要求只记录）

1. `rtl/mac/vlan_tag_10g.sv:221`：`VectorLiteralOverflow` 告警（0016 VLAN 改造引入），位宽字面量被截断，建议核实 `m_data_c = r0_data` 赋值上下文。
2. `rtl/cdc/cdc_async_fifo.sv`：pyslang 报多组 `arith-op-mismatch` / `sign-compare` 告警（`logic[13:0]` 与 `int` 混算），仅记录。
3. `rtl/top/mac_10g_top.sv:1160`：`IOBUF` 例化导致所有顶层 TB 必须带 `glbl`，清单用 `needs_glbl` 显式标注（3 条）。
4. `sim/tb_mac_10g_top.py`：`dut.sys_clk` / `dut.rst_n` 与顶层端口名不符，cocotb 若启用会直接 AttributeError，需先改 TB。
5. `phy_adapt_10g` / `pcs_csr_if`：RTL 死模块（顶层未例化），3 条 TB 随之废弃；是否删除 RTL 由架构师决定，本次不动。

---

## 7. Windows 执行命令

前置：自托管 runner 或开发机，Vivado 2020.2，`xvlog/xelab/xsim` 在 `C:\Xilinx\Vivado\2020.2\bin`。

```powershell
# 0) 进入仓库（脚本默认根路径 C:\work\MAC_10G，可用 -RepoRoot 覆盖）
cd C:\work\MAC_10G

# 1) 全 case 回归（默认 52 条 active）
powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1

# 2) 连 tb/ 下早期副本一起跑（55 条）
powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1 -IncludeOptional

# 3) 只跑指定用例（名称 / ID / top 均可，逗号分隔）
powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1 -Case tb_mac_10g,tb_vlan_tag_10g
powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1 -Case FC-011

# 4) 自定义根路径 / Vivado / 全局超时
powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1 `
    -RepoRoot D:\work\MAC_10G -VivadoHome D:\Xilinx\Vivado\2020.2 -DefaultTimeoutSec 900
```

预期输出（关键行）：

```
[hh:mm:ss] [INFO] 选中 case 数: 52 (optional=False)
[1/52] tb_tx_engine_10g ... PASS (62.4s, sim)
...
[hh:mm:ss] [INFO] Total: 52  PASS: 52  FAIL: 0  TIMEOUT: 0  COMPILE_ERROR: 0  NOT_RUN: 0
```

产物：

- `sim/fullcase_results/fullcase_results.csv`（逐 case 结果）
- `sim/fullcase_results/fullcase_summary.md`（汇总）
- `sim/fullcase_results/<case>.{compile,elab,sim}.log`、`00_compile_{pkg,rtl,utils}.log`

退出码：`0` 全 PASS；`1` 有 FAIL/TIMEOUT/COMPILE_ERROR；`2` 环境不具备（全量 NOT_RUN）或清单缺失。

CI：Actions → `vivado-regression` → Run workflow，勾选 `run_fullcase`；全 case 作业会额外把 Markdown 写入 Step Summary。

---

## 8. 当前沙箱未跑项（必须回 Windows 复验）

| 项 | 状态 |
|---|---|
| 52 条 active 动态用例 | **NOT RUN**（无 xvlog/xelab/xsim） |
| 3 条 optional 动态用例 | **NOT RUN** |
| 全链路的 compile/elab 真实报错（VRFC 等） | **未验证**，仅有 PySlang 等价检查 |
| 逐 case 实际耗时与总时长 | **未验证**（5490 s 仅为估计） |
| `run_all_cases.ps1` 在 Windows PowerShell 5.1 下的实跑 | **未验证**（沙箱用 PowerShell 7.4.6 只做了语法解析 + NOT RUN 通路 + 判定函数单测） |
| 综合/时序 | 不在本次范围 |

---

## 9. 交付物绝对路径

| 交付物 | 绝对路径 |
|---|---|
| 补丁 | `/workspace/MAC_10G-w40lwmka/0018-fullcase-regression.patch` |
| 本报告 | `/workspace/MAC_10G-w40lwmka/fullcase-report.md` |
| 用例清单 | `/workspace/MAC_10G-w40lwmka/sim/cases_manifest.json` |
| 全 case 脚本 | `/workspace/MAC_10G-w40lwmka/sim/run_all_cases.ps1` |
| CI 作业 | `/workspace/MAC_10G-w40lwmka/.github/workflows/vivado-regression.yml` |
| 沙箱 NOT RUN 演示产物（非仓库内） | `/tmp/fc_notrun/fullcase_results.csv`、`/tmp/fc_notrun/fullcase_summary.md` |

分支 `fullcase-regression` 上 commit `48aa2ed` 即 `0018` 对应的改动；**未推送**。
