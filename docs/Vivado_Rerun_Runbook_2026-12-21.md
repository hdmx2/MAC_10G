# MAC_10G Windows + Vivado 2020.2 精确复跑手册

| 项目 | 内容 |
|------|------|
| 文档编号 | RUNBOOK-10G-MAC-2026-12-21 |
| 文档版本 | V0.1（静态核对版，待实跑回填） |
| 编写日期 | 2026-12-21 |
| 适用基线 | `master` 提交 `64b02cc7e663c5385253dc5486fcc15072dc49f9` |
| 整改树 | `remediation-tree-2f414c5.patch` 应用后 tree `c934c7741e186cc4b212ae6990efab61146f4fe4` |
| 本地分支 | `fix/vivado-runbook`（不推送、不打 tag、不动 `master`） |
| 目标工具 | Vivado 2020.2（XSim：`xvlog` / `xelab` / `xsim`；综合/实现：`vivado`） |
| 目标器件 | `xczu15eg-ffvb1156-2-i` |
| 本轮执行环境 | Linux 沙箱；**无** `vivado` / `xvlog` / `xelab` / `xsim` / `make` |
| 本轮结论 | **10 项全部 NOT RUN；本手册不含任何本轮 PASS 结论** |

> **判定声明（必读）**
>
> 本手册在无 Vivado 的 Linux 沙箱内编写，只做静态核对，没有执行任何仿真、综合、实现、时序、CDC、DRC、功耗或上板活动。文中出现的 `RESULT: PASS`、`52/52`、`46/46`、`WNS >= 0`、`Unsafe = 0` 等字样，全部是“Windows 实跑后必须逐条核对的判据文本/目标证据”，**不是本轮已经出现的结果**。在 Windows + Vivado 2020.2 实际执行并留存原始日志、CSV、报告之前，不得把本手册任何一项写成“通过”“PASS”“已收敛”“已验证”。

---

## 0. 状态、口径与边界

### 0.1 状态定义

| 状态 | 含义 | 本手册用法 |
|------|------|-----------|
| `NOT RUN` | 未在目标环境执行，或执行了但未取得完整证据 | **本轮全部 10 项均为该状态** |
| `PASS` | 已实跑，且该节全部验收点同时满足，原始证据已归档 | 仅允许在实跑回填时使用 |
| `FAIL` | 已实跑，任一验收点不满足 | 必须附首条失败证据与可复现步骤 |
| `BLOCKED` | 环境/依赖缺失，无法进入执行 | 必须写明缺失项与解除条件 |

### 0.2 本轮总表

| 序号 | 项目 | 实际入口 | 本轮状态 |
|---:|------|---------|---------|
| 1 | VLAN 插入（13 TC） | `sim/tb_vlan_tag_10g.sv` | **NOT RUN** |
| 2 | PCS gearbox | `sim/tb_pcs_gearbox.sv`、`sim/pcs_gearbox_tb/pcs_gearbox_tb.sv`、`..._min.sv` | **NOT RUN** |
| 3 | RX 弹性缓冲（12 TC） | `sim/pcs_rx_elastic_buffer_tb/pcs_rx_elastic_buffer_tb.sv` | **NOT RUN** |
| 4 | 顶层/集成 | `sim/tb_mac_10g_top_integ.sv`、`tb/tb_mac_10g_top.sv`、`sim/tb_min.sv` | **NOT RUN** |
| 5 | 安全启动 | `sim/tb_sec_boot_protect_mi062.sv` | **NOT RUN** |
| 6 | 全量回归 | `sim/run_all_cases.ps1`（52 active） | **NOT RUN** |
| 7 | 历史入口 | `sim/run_regression_mi059b.ps1` | **NOT RUN** |
| 8 | 综合 | `synth/run_vivado.tcl` | **NOT RUN** |
| 9 | 实现后报告 | `report_timing_summary` / `report_cdc -details` / `report_drc` / `report_power` / `report_utilization` / `report_clocks` | **NOT RUN** |
| 10 | 证据归档 | `evidence/<日期>-<批次>/` | **NOT RUN** |

### 0.3 时钟域与约束基线

静态核对 [constraints/mac_10g.xdc](../constraints/mac_10g.xdc)：

| 时钟 | 周期 | 来源 | 备注 |
|------|-----:|------|------|
| `xgmii_clk` | 6.400 ns | 端口 | XGMII 用户侧 |
| `pcs_clk` | 3.103 ns | 端口 | 仅 XSIM 分支与 `clock_monitor` 采样；综合/实现阶段不是 PCS 工作时钟 |
| `s_axi_aclk` | 10.000 ns | 端口 | AXI4-Lite / AXI4-Stream 用户侧 |
| `gt_refclk` | 6.400 ns | `gt_refclk_p` 端口 | GT 参考时钟 |
| `txusrclk2` | 3.103 ns | `BUFG_GT(TXOUTCLK)` 生成 | 综合/实现阶段 PCS 域工作时钟 |
| `rxusrclk2` | — | — | P1-02a/统一用户时钟整改目标：**不再生成独立 `rxusrclk2` 时钟**，见 `mac_10g.xdc` 第 28–29 行与 `rtl/top/mac_10g_top.sv` 第 162–209 行 |

> 以上是约束文件的设计意图，不是本轮时序结果。`txusrclk2` 是否真正生成、`rxusrclk2` 是否真正消失，必须在第 9 项的 `report_clocks` 与 Tcl 查询中核对。

### 0.4 明确不在本手册范围

- 不修改 RTL、`ci/`、`sim/`、`synth/`、`constraints/` 下任何受控文件；只新增本手册。
- 不对 `tb/` 下已标记 excluded 的历史 TB 做修复或复活。
- 不接入 cocotb；`cases_manifest.json` 中 10 条 cocotb 用例仍为 `excluded`。
- 不把 2026-08 及更早的 `sim/mi059b_regression_log.txt`、`synth/reports/` 结果当作本轮结果。
- 不清理仓库中历史已跟踪的构建产物；本手册只保证新增证据批次不引入二进制。

---

## 1. 基线复现与路径调整

### 1.1 从 `master@64b02cc` 复现 `c934c77` 树

Windows PowerShell / cmd 均可执行 Git 命令；以下以 PowerShell 为例。

```powershell
# 1) 克隆团队仓库默认分支
git clone https://github.com/hdmx2/MAC_10G.git C:\work\MAC_10G
Set-Location C:\work\MAC_10G

# 2) 以 master 的 64b02cc 为起点新建本地分支（不要 detached HEAD）
git fetch origin
git switch -c fix/vivado-runbook 64b02cc7e663c5385253dc5486fcc15072dc49f9

# 3) 确认工作区干净
git status --short
# 期望：无输出

# 4) 把 remediation-tree-2f414c5.patch 复制到 Windows 可访问路径后应用
#    源文件在 Linux 共享目录：
#    /trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-remediation/remediation-tree-2f414c5.patch
$patch = "C:\work\patches\remediation-tree-2f414c5.patch"
git apply --check $patch
# 期望：无输出、退出码 0

git apply $patch
git add -A
# 先核对树哈希，再提交基线（只提交整改补丁内容，不提交构建产物）
git write-tree
# 期望：c934c7741e186cc4b212ae6990efab61146f4fe4

git commit -m "baseline: apply remediation tree 2f414c5 (c934c77)"
git rev-parse HEAD^{tree}
# 期望：c934c7741e186cc4b212ae6990efab61146f4fe4
```

约束：

1. 补丁应用前必须 `git apply --check` 通过；失败时不得用 `--3way` 或手工改 RTL 绕过，先报告差异。
2. 不推送、不打 tag、不改 `master`。
3. 后续只允许新增 `docs/Vivado_Rerun_Runbook_2026-12-21.md`；RTL/`ci/`/脚本保持补丁后的原样。
4. 提交前检查 `git status --short`，不得出现 `.bit`、`.xsa`、`.dcp`、`.wdb`、`.jou`、`.pb`、`.xpr`、`xsim.dir/` 等构建产物。

### 1.2 脚本硬编码路径调整（P2-01）

静态核对结果：

| 文件 | 硬编码/默认路径 | 可覆盖方式 |
|------|----------------|-----------|
| `sim/Makefile` | `VIVADO_HOME ?= C:/Xilinx/Vivado/2020.2`；`MSVC_HOME`、`WINSDK_ROOT`、`WINSDK_VER` 均有默认值 | 环境变量覆盖；PATH 用 `;` 连接 |
| `sim/run_all_cases.ps1` | 默认由 `$PSScriptRoot` 推导仓库根；Vivado 默认 `C:\Xilinx\Vivado\2020.2` | `-RepoRoot`、`-VivadoHome`、`$env:MAC_10G_ROOT`、`$env:XILINX_VIVADO` |
| `sim/run_regression_mi059b.ps1` | 默认仓库根 `C:\work\MAC_10G`；Vivado 默认 `C:\Xilinx\Vivado\2020.2` | `$env:MAC_10G_ROOT`、`$env:XILINX_VIVADO`、`$env:SIM_TIMEOUT_SEC` |
| `synth/run_vivado.tcl` | `project_dir`、`rtl_root`、`constraints_dir`、`cdc_xdc`、`report_dir` 全部写死 `C:/work/MAC_10G` | **无环境变量覆盖**；必须让仓库位于 `C:\work\MAC_10G`，或使用仓库外本地副本替换路径 |
| `synth/run_impl_mi059f.tcl` | 同上，且 `report_dir` 写死 `synth/reports/synth_verify_mi059f`（会覆盖历史证据） | 仓库外本地副本，重定向 `project_dir` 与 `report_dir` |

#### 方案 A（推荐，零脚本修改）

把仓库克隆/检出到 `C:\work\MAC_10G`。这样 `synth/*.tcl` 的绝对路径与仓库实际位置一致，不需要改受控脚本。

#### 方案 B（仓库在其他盘符/目录）

把需要运行的 Tcl 复制到仓库外，例如 `C:\work\runbook-tcl\`，只改副本：

```powershell
$repo = "D:\work\MAC_10G"          # 实际仓库根，使用正斜杠形式写入 Tcl
$tcl  = "C:\work\runbook-tcl"
New-Item -ItemType Directory -Force $tcl | Out-Null

Copy-Item "$repo\synth\run_vivado.tcl"        "$tcl\run_vivado.local.tcl"
Copy-Item "$repo\synth\run_impl_mi059f.tcl"   "$tcl\run_impl_runbook.local.tcl"

# 把所有 C:/work/MAC_10G 替换为实际仓库根（Tcl 内使用正斜杠）
(Get-Content "$tcl\run_vivado.local.tcl" -Raw) -replace 'C:/work/MAC_10G', 'D:/work/MAC_10G' |
    Set-Content "$tcl\run_vivado.local.tcl" -Encoding ASCII
(Get-Content "$tcl\run_impl_runbook.local.tcl" -Raw) -replace 'C:/work/MAC_10G', 'D:/work/MAC_10G' |
    Set-Content "$tcl\run_impl_runbook.local.tcl" -Encoding ASCII
```

同时把副本中的输出目录改到仓库外，避免覆盖 `synth/reports/` 历史基线：

| 副本变量 | 改为 |
|---------|------|
| `project_dir`（`run_vivado.local.tcl`） | `C:/work/mac10g-runs/synth_runbook` |
| `report_dir`（`run_vivado.local.tcl`） | `C:/work/mac10g-runs/reports/2026-12-21-fullcase-01/synth` |
| `project_name`（`run_impl_runbook.local.tcl`） | `impl_runbook` |
| `project_dir`（`run_impl_runbook.local.tcl`） | `C:/work/mac10g-runs/impl_runbook` |
| `report_dir`（`run_impl_runbook.local.tcl`） | `C:/work/mac10g-runs/reports/2026-12-21-fullcase-01/impl` |

> 注意：`run_vivado.tcl` 除变量外，第 92 行还有独立的 `set cdc_xdc "C:/work/MAC_10G/constraints/cdc_timing.xdc"`；`run_impl_mi059f.tcl` 也有同类独立路径。方案 B 必须替换文件内**所有** `C:/work/MAC_10G`，不能只改顶部变量。

### 1.3 Makefile 的 Windows 语义

[sim/Makefile](../sim/Makefile) 第 16–29 行：

```make
VIVADO_HOME ?= C:/Xilinx/Vivado/2020.2
export PATH := $(VIVADO_BIN);$(MSVC_BIN);$(PATH)
export LIB := $(MSVC_LIB);$(WINSDK_LIB)/ucrt/x64;...
export INCLUDE := $(MSVC_INC);$(WINSDK_INC)/ucrt;...
```

- `;` 是 **Windows PATH 分隔符**，只能在 `cmd.exe`/Windows GNU Make 语义下使用；在 PowerShell 中 `;` 是语句分隔符，在 Linux 中 `;` 是命令分隔符。
- 因此 `make` 类入口必须在 **Windows `cmd.exe`** 中执行；不要在 PowerShell 直接 `make`，也不要在 Linux 沙箱执行。
- 若 `MSVC_HOME` 默认的 VS 18 路径不存在，先 `Test-Path` 核对，再用实际 MSVC 路径覆盖；XSim 运行通常还依赖 MSVC 运行库。
- 没有 `make` 时，使用各节给出的 `xvlog` / `xelab` / `xsim` 等价命令。

### 1.4 证据目录

本手册统一使用批次目录：

```text
C:\work\MAC_10G\evidence\2026-12-21-fullcase-01\
```

重跑同一批次必须新建 `-02` 后缀，不得覆盖。详细命名见第 10 项与 [evidence/README.md](../evidence/README.md)。

---

## 2. 环境预检（NOT RUN）

| 项 | 内容 |
|----|------|
| 工作目录 | `C:\work\MAC_10G` |
| 状态 | **NOT RUN** |

```powershell
Set-Location C:\work\MAC_10G

where.exe vivado
where.exe xvlog
where.exe xelab
where.exe xsim
vivado -version
xvlog -version
xelab -version
xsim -version

# 确认器件可用（Vivado Tcl，批处理）
@'
puts "PART=[get_parts xczu15eg-ffvb1156-2-i]"
'@ | Set-Content C:\work\mac10g-runs\check_part.tcl -Encoding ASCII
vivado -mode batch -nojournal -nolog -source C:\work\mac10g-runs\check_part.tcl
```

目标证据：

- `vivado -version` 首行含 `Vivado v.2020.2`。
- `xvlog/xelab/xsim -version` 可执行，退出码 0。
- `PART=[xczu15eg-ffvb1156-2-i]` 非空。

验收点：

1. 四个工具均来自同一个 Vivado 2020.2 安装（`where` 路径一致）。
2. 器件 `xczu15eg-ffvb1156-2-i` 在 `get_parts` 中有返回。
3. 任一工具缺失即停止后续项目，状态记 `BLOCKED`，不得降级到其他 Vivado 版本冒充。

**状态：NOT RUN。**

---

## 3. 项目 1：VLAN 插入（`tb_vlan_tag_10g`，13 TC）

### 3.1 入口与工作目录

| 项 | 内容 |
|----|------|
| 工作目录 | `C:\work\MAC_10G\sim` |
| TB | [sim/tb_vlan_tag_10g.sv](../sim/tb_vlan_tag_10g.sv) |
| DUT | [rtl/mac/vlan_tag_10g.sv](../rtl/mac/vlan_tag_10g.sv) |
| 包 | [rtl/mac/mac_10g_pkg.sv](../rtl/mac/mac_10g_pkg.sv)（必须最先编译） |
| 清单 | `sim/cases_manifest.json` → `FC-010`，`judge=strict`，`timeout_sec=600` |
| 状态 | **NOT RUN** |

### 3.2 命令

方式 A（Makefile 入口，`cmd.exe`）：

```bat
cd /d C:\work\MAC_10G\sim
set VIVADO_HOME=C:\Xilinx\Vivado\2020.2
make test_vlan
```

方式 B（与 Makefile 等价的显式命令，推荐用于留证）：

```bat
cd /d C:\work\MAC_10G\sim
set VIVADO_HOME=C:\Xilinx\Vivado\2020.2

"%VIVADO_HOME%\bin\xvlog.bat" --sv -work xil_defaultlib -d XSIM -d BEHAVIORAL ^
  ..\rtl\mac\mac_10g_pkg.sv ..\rtl\mac\vlan_tag_10g.sv tb_vlan_tag_10g.sv

"%VIVADO_HOME%\bin\xelab.bat" -L xil_defaultlib --debug typical ^
  -snapshot tb_vlan_tag_10g xil_defaultlib.tb_vlan_tag_10g

"%VIVADO_HOME%\bin\xsim.bat" tb_vlan_tag_10g --runall > xsim_vlan.log 2>&1
type xsim_vlan.log
echo EXITCODE=%ERRORLEVEL%
```

> `make test_vlan` 会把 xsim 输出重定向到 `sim/xsim_vlan.log` 并按 `FAIL_PAT` 复核；显式命令方式需自行保留 `xsim_vlan.log`。

### 3.3 目标证据与退出码

| 项 | 判据 |
|----|------|
| 目标日志 | `xsim_vlan.log` 出现 `RESULT: PASS (tb_vlan_tag_10g: 13 TC)` |
| 退出码 | `0` |
| 失败文本 | 不得出现 `$fatal`、`FATAL`、`RESULT: FAIL`、`[FAIL]`、`FAIL=n`（n>0） |
| 覆盖 | 13 个 TC 全部执行，不能只跑部分 TC 后 `$finish` |

### 3.4 验收点（逐 TC）

| TC | 场景 | 关键判据（来自 TB 第 284–520 行） |
|---:|------|----------------------------------|
| TC1 | 透传 | 64B 帧逐字节一致；8 拍；`ins_cnt=0`、`strip_cnt=0` |
| TC2 | TX 插入 60B→64B | 字节 12..15 = `81 00 TCI[15:8] TCI[7:0]`；`rx_bytes.size()=64`；`ins_cnt=1`；8 拍 |
| TC3 | TX 插入 64B→68B | 长度 +4；逐字节一致；9 拍 |
| TC4 | RX 剥离 64B→60B | 标签后内容前移 4B；`strip_cnt=1`；`vlan_tci=0x2037`；8 拍 |
| TC5 | RX 非 VLAN | 原样输出；`strip_cnt=0` |
| TC6 | RX Q-in-Q | 只剥外层；`strip_cnt=1`；内层保留 |
| TC7 | RX 外层 TPID=0x88A8 | 不剥离；`strip_cnt=0` |
| TC8 | TX passthru | 已带标签帧不重复插入；`ins_cnt=0`；帧长 64B |
| TC9 | 背压 | `m_tready` 50% 占空比下插入结果仍逐字节正确 |
| TC10 | 无气泡 | 帧内输出拍满 8 字节；`tkeep` 低 lane 连续 |
| TC11 | TX 插入 24B | P1-01 定点用例；28B；4 拍；`ins_cnt=1`；1 帧 |
| TC12 | TX 插入 128B | 132B；17 拍；carry 连续 14 拍；`ins_cnt=1` |
| TC13 | TX 插入 1500B | 1504B；188 拍；carry 连续 186 拍；`ins_cnt=1` |

> 以上为 TB 内的判定条件，不代表本轮已执行。TC10 为全测试期累计检查，放在最后；TC1–TC13 的编号在 TB 中并非严格顺序执行（TC10 最后），以 `RESULT: PASS (tb_vlan_tag_10g: 13 TC)` 与逐 TC 输出共同核对。

**状态：NOT RUN。**

---

## 4. 项目 2：PCS gearbox

### 4.1 实际入口与关系

| 入口 | 文件 | 清单 | TC | 判定 | 本轮状态 |
|------|------|------|----:|------|---------|
| `tb_pcs_gearbox` | [sim/tb_pcs_gearbox.sv](../sim/tb_pcs_gearbox.sv) | `FC-024` active | 17 | `strict` | **NOT RUN** |
| `pcs_gearbox_tb` | [sim/pcs_gearbox_tb/pcs_gearbox_tb.sv](../sim/pcs_gearbox_tb/pcs_gearbox_tb.sv) | `FC-025` active | 14 | `strict` | **NOT RUN** |
| `pcs_gearbox_tb_min` | [sim/pcs_gearbox_tb/pcs_gearbox_tb_min.sv](../sim/pcs_gearbox_tb/pcs_gearbox_tb_min.sv) | `FC-059` excluded | 0 | 无自检 | **NOT RUN** |

DUT 均为 [rtl/pcs/pcs_gearbox.sv](../rtl/pcs/pcs_gearbox.sv)。该 DUT 不 `import mac_10g_pkg`，编译时只需 DUT + TB；不要误加包依赖。

### 4.2 `tb_pcs_gearbox`（17 TC）

工作目录：`C:\work\MAC_10G\sim`。

```bat
cd /d C:\work\MAC_10G\sim
set VIVADO_HOME=C:\Xilinx\Vivado\2020.2

"%VIVADO_HOME%\bin\xvlog.bat" --sv -work xil_defaultlib -d XSIM -d BEHAVIORAL ^
  ..\rtl\pcs\pcs_gearbox.sv tb_pcs_gearbox.sv

"%VIVADO_HOME%\bin\xelab.bat" -L xil_defaultlib --debug typical -timescale 1ns/1ps ^
  -snapshot tb_pcs_gearbox_snap xil_defaultlib.tb_pcs_gearbox

"%VIVADO_HOME%\bin\xsim.bat" tb_pcs_gearbox_snap --runall > xsim_pcs_gearbox.log 2>&1
type xsim_pcs_gearbox.log
echo EXITCODE=%ERRORLEVEL%
```

目标证据与验收：

1. 汇总行 `tb_pcs_gearbox summary: 17/17 PASS, 0 FAIL`（TB 第 368 行）。
2. `RESULT: PASS`（TB 第 371 行）。
3. 退出码 `0`；无 `$fatal`、`RESULT: FAIL`、`[FAIL]`。
4. 覆盖点：复位、TX 66→32 单块/背靠背/ready、RX 32→66 单字/连续、TX/RX 严格逐字序列、`tx_overflow` 正常速率/背靠背/脉冲合法性。
5. 严格比对失败时 TB 会 `$fatal(1, ...)`（第 375 行），此时不得以“有 RESULT 字样”判为满足。

**状态：NOT RUN。**

### 4.3 `pcs_gearbox_tb`（14 TC）

工作目录：`C:\work\MAC_10G\sim`。

```bat
cd /d C:\work\MAC_10G\sim
set VIVADO_HOME=C:\Xilinx\Vivado\2020.2

"%VIVADO_HOME%\bin\xvlog.bat" --sv -work xil_defaultlib -d XSIM -d BEHAVIORAL ^
  ..\rtl\pcs\pcs_gearbox.sv pcs_gearbox_tb\pcs_gearbox_tb.sv

"%VIVADO_HOME%\bin\xelab.bat" -L xil_defaultlib --debug typical -timescale 1ns/1ps ^
  -snapshot pcs_gearbox_tb_snap xil_defaultlib.pcs_gearbox_tb

"%VIVADO_HOME%\bin\xsim.bat" pcs_gearbox_tb_snap --runall > xsim_pcs_gearbox_tb.log 2>&1
type xsim_pcs_gearbox_tb.log
echo EXITCODE=%ERRORLEVEL%
```

目标证据与验收：

1. 汇总行 `pcs_gearbox_tb Summary: 14 PASS / 0 FAIL`（TB 第 349 行）。
2. `RESULT: PASS`（第 356 行）。
3. 退出码 `0`；无 `RESULT: FAIL`、`[FAIL]`、`$fatal`。
4. TC14 必须带激励并检查 `tc14_words` / `tc14_spurious`，不能以“无激励”空跑计满足（TB 第 57–58、337 行）。

**状态：NOT RUN。**

### 4.4 `pcs_gearbox_tb_min.sv`（辅助桩，excluded）

工作目录：`C:\work\MAC_10G\sim`。

```bat
cd /d C:\work\MAC_10G\sim
set VIVADO_HOME=C:\Xilinx\Vivado\2020.2

"%VIVADO_HOME%\bin\xvlog.bat" --sv -work xil_defaultlib -d XSIM -d BEHAVIORAL ^
  ..\rtl\pcs\pcs_gearbox.sv pcs_gearbox_tb\pcs_gearbox_tb_min.sv

"%VIVADO_HOME%\bin\xelab.bat" -L xil_defaultlib --debug typical -timescale 1ns/1ps ^
  -snapshot pcs_gearbox_tb_min_snap xil_defaultlib.pcs_gearbox_tb_min

"%VIVADO_HOME%\bin\xsim.bat" pcs_gearbox_tb_min_snap --runall > xsim_pcs_gearbox_tb_min.log 2>&1
type xsim_pcs_gearbox_tb_min.log
echo EXITCODE=%ERRORLEVEL%
```

目标证据与验收：

1. 输出 `MINIMAL: passed`（TB 第 34 行）。
2. 退出码 `0`。
3. **该桩无任何自检、无 `RESULT:` 行，不能作为 gearbox 功能验收证据**；`run_all_cases.ps1` 与 `run_regression_mi059b.ps1` 均按 `_min$` 排除。保留命令仅用于排查 XSim 挂死/编译链路，执行结果状态仍记 `NOT RUN`，不得据此写“gearbox 通过”。

**状态：NOT RUN。**

---

## 5. 项目 3：RX 弹性缓冲（12 TC）

### 5.1 实际 TB 名与差异

用户要求的“12 TC”对应目录版：

| 入口 | 文件 | 清单 | TC | 判定 | 本轮状态 |
|------|------|------|----:|------|---------|
| `pcs_rx_elastic_buffer_tb` | [sim/pcs_rx_elastic_buffer_tb/pcs_rx_elastic_buffer_tb.sv](../sim/pcs_rx_elastic_buffer_tb/pcs_rx_elastic_buffer_tb.sv) | `FC-029` active | 12 | `strict` | **NOT RUN** |
| `tb_pcs_rx_elastic_buffer` | [sim/tb_pcs_rx_elastic_buffer.sv](../sim/tb_pcs_rx_elastic_buffer.sv) | `FC-028` active | 13 个编号 / 14 次检查 | `strict` | **NOT RUN** |

DUT：[rtl/pcs/pcs_rx_elastic_buffer.sv](../rtl/pcs/pcs_rx_elastic_buffer.sv)，`import mac_10g_pkg::*`，编译时包文件必须最先。

> 注意：`tb_pcs_rx_elastic_buffer` 的 `TC13` 调用了两次 `check_tc`（拉低/释放各一次），所以 `tc_total=14`，汇总为 `14/14 PASS`；不要按“13 TC”核对成 13/13。

### 5.2 `pcs_rx_elastic_buffer_tb`（12 TC）

工作目录：`C:\work\MAC_10G\sim`。

```bat
cd /d C:\work\MAC_10G\sim
set VIVADO_HOME=C:\Xilinx\Vivado\2020.2

"%VIVADO_HOME%\bin\xvlog.bat" --sv -work xil_defaultlib -d XSIM -d BEHAVIORAL ^
  ..\rtl\mac\mac_10g_pkg.sv ..\rtl\pcs\pcs_rx_elastic_buffer.sv ^
  pcs_rx_elastic_buffer_tb\pcs_rx_elastic_buffer_tb.sv

"%VIVADO_HOME%\bin\xelab.bat" -L xil_defaultlib --debug typical -timescale 1ns/1ps ^
  -snapshot pcs_rx_elastic_buffer_tb_snap xil_defaultlib.pcs_rx_elastic_buffer_tb

"%VIVADO_HOME%\bin\xsim.bat" pcs_rx_elastic_buffer_tb_snap --runall > xsim_pcs_rx_eb.log 2>&1
type xsim_pcs_rx_eb.log
echo EXITCODE=%ERRORLEVEL%
```

目标证据与验收：

1. 汇总行 `pcs_rx_elastic_buffer_tb Summary: 12 PASS / 0 FAIL`（TB 第 234 行）。
2. `RESULT: PASS`（第 239 行）。
3. 退出码 `0`；无 `RESULT: FAIL`、`SOME TESTS FAILED`、`$fatal`。
4. 12 个 TC：复位空 FIFO、写 2 条读有效、3 写无溢出、half_full、溢出、排空 underflow、复位重写、4 写无溢出、排空 `rd_valid_o=0`、随机模式、`fifo_level_o` 合理、SVA-EB-01。
5. 判定强度提示：TC10 与 TC12 在 TB 内是直接 `tc_done()`（未做独立数值比对），即使 12/12 也不能单独证明随机模式与 SVA 的强覆盖；需结合 `tb_pcs_rx_elastic_buffer` 与 `report_cdc` 复核。

**状态：NOT RUN。**

### 5.3 `tb_pcs_rx_elastic_buffer`（13 个编号 / 14 次检查）

工作目录：`C:\work\MAC_10G\sim`。

```bat
cd /d C:\work\MAC_10G\sim
set VIVADO_HOME=C:\Xilinx\Vivado\2020.2

"%VIVADO_HOME%\bin\xvlog.bat" --sv -work xil_defaultlib -d XSIM -d BEHAVIORAL ^
  ..\rtl\mac\mac_10g_pkg.sv ..\rtl\pcs\pcs_rx_elastic_buffer.sv tb_pcs_rx_elastic_buffer.sv

"%VIVADO_HOME%\bin\xelab.bat" -L xil_defaultlib --debug typical -timescale 1ns/1ps ^
  -snapshot tb_pcs_rx_elastic_buffer_snap xil_defaultlib.tb_pcs_rx_elastic_buffer

"%VIVADO_HOME%\bin\xsim.bat" tb_pcs_rx_elastic_buffer_snap --runall > xsim_tb_pcs_rx_eb.log 2>&1
type xsim_tb_pcs_rx_eb.log
echo EXITCODE=%ERRORLEVEL%
```

目标证据与验收：

1. 汇总行 `RESULT: 14/14 PASS, 0 FAIL`（TB 第 165 行）。
2. 退出码 `0`；无 `$fatal`。
3. 覆盖点：复位输出全 0、写后读有效、读数据等于写入条目或补偿 IDLE、水位跟踪、half-full、overflow、underflow、排空后恢复、`xgmii_rst_n` 读侧复位独立清读指针/输出。
4. 该 TB 的 PASS 证据是 `n/m PASS` 形式，`run_all_cases.ps1` 的 strict 正则接受 `[1-9]\d*/\d+\s+PASS`；不得只凭退出码 0 判满足。

**状态：NOT RUN。**

---

## 6. 项目 4：顶层/集成

### 6.1 实际入口

| 入口 | 文件 | 清单 | 顶层 | 是否需 `glbl` | 本轮状态 |
|------|------|------|------|--------------|---------|
| `tb_mac_10g_top_integ` | [sim/tb_mac_10g_top_integ.sv](../sim/tb_mac_10g_top_integ.sv) | `FC-050` active | `mac_10g_top` | 是（IOBUF） | **NOT RUN** |
| `tb_mac_10g_top` | [tb/tb_mac_10g_top.sv](../tb/tb_mac_10g_top.sv) | `FC-051` active | `mac_10g_top` | 是（IOBUF） | **NOT RUN** |
| `tb_min` | [sim/tb_min.sv](../sim/tb_min.sv) | `FC-052` active | 无 DUT | 否 | **NOT RUN** |
| `tb_min`（legacy） | [tb/tb_min.sv](../tb/tb_min.sv) | `FC-063` excluded | `mac_10g_top` | — | **NOT RUN（不可编译）** |
| `mac_10g_top_tb`（legacy） | `tb/mac_10g_top_tb/mac_10g_top_tb.sv` | `FC-062` excluded | `mac_10g_top` | — | **NOT RUN（端口过时）** |

> `tb_mac_10g_top` 在 `tb/` 目录，不在 `sim/`；不要按 `sim/tb_mac_10g_top.sv` 查找。

### 6.2 `tb_mac_10g_top_integ`（FC-050）

工作目录：`C:\work\MAC_10G`。

推荐入口（由清单统一处理包、RTL、IOBUF、glbl、逐 case 日志）：

```powershell
Set-Location C:\work\MAC_10G
$env:MAC_10G_ROOT = "C:\work\MAC_10G"
$env:XILINX_VIVADO = "C:\Xilinx\Vivado\2020.2"
powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1 -Case tb_mac_10g_top_integ
```

手工展开的关键命令（等价语义，工作目录 `C:\work\MAC_10G\sim`）：

```bat
cd /d C:\work\MAC_10G\sim
set VIVADO_HOME=C:\Xilinx\Vivado\2020.2

REM 1) 包最先
"%VIVADO_HOME%\bin\xvlog.bat" --sv --work xil_defaultlib -d XSIM -d BEHAVIORAL ^
  ..\rtl\mac\mac_10g_pkg.sv

REM 2) 其余 RTL（PowerShell 收集文件列表，避免手写 49 个文件）
powershell -NoProfile -Command ^
  "$rtl = Get-ChildItem ..\rtl -Recurse -Filter *.sv | Where-Object Name -ne 'mac_10g_pkg.sv' | ForEach-Object FullName; & '%VIVADO_HOME%\bin\xvlog.bat' --sv -work xil_defaultlib -d XSIM -d BEHAVIORAL $rtl"

REM 3) IOBUF + glbl
"%VIVADO_HOME%\bin\xvlog.bat" -work xil_defaultlib "%VIVADO_HOME%\data\verilog\src\unisims\IOBUF.v"
"%VIVADO_HOME%\bin\xvlog.bat" -work xil_defaultlib "%VIVADO_HOME%\data\verilog\src\glbl.v"

REM 4) elaborate（glbl 作为第二顶层）
"%VIVADO_HOME%\bin\xelab.bat" -L xil_defaultlib -L unisims -L unimacro -L secureip ^
  xil_defaultlib.tb_mac_10g_top_integ xil_defaultlib.glbl ^
  -snapshot tb_mac_10g_top_integ_snap -debug typical -timescale 1ns/1ps

REM 5) run
"%VIVADO_HOME%\bin\xsim.bat" tb_mac_10g_top_integ_snap --runall > xsim_top_integ.log 2>&1
type xsim_top_integ.log
echo EXITCODE=%ERRORLEVEL%
```

目标证据与验收：

1. 汇总行 `PASS: <n> / FAIL: 0`（TB 第 696 行）。
2. `RESULT: PASS`（第 699 行）。
3. 退出码 `0`；无 `[FAIL]`、`$fatal`；超时看护 `[FAIL] TB timeout`（第 713 行）不得出现。
4. SC-1：XGMII 前导/SFD 无协议错误，payload/FCS/帧长/重复字逐字节比对。
5. SC-1b：VLAN 插入闭环；`VLAN_CONTROL(0x640)=1`、`VLAN_TCI(0x644)=0x2037`；字节 12..15=`81 00 20 37`；`VLAN_INS_CNT(0x648)=1`；`VLAN_STRIP_CNT(0x64C)=0`；`VLAN_SHORT_CNT(0x650)=0`；`CLEAR_ALL` 后计数归零。
6. SC-2：`PCS_VERSION(0x000)=0x01010001`；`MDIO_CTRL(0x200)=0xCAFEBABE` 写读一致；`STATS_CTRL(0x660)` 写后自清为 0；`PMA_CTRL` 写读一致；`dut.u_rx_cdc.FIFO_DEPTH=16384`、`dut.u_tx_cdc.FIFO_DEPTH=8192`。
7. SC-3：96°C 触发 `thermal_alarm_o`/`thermal_shutdown_o`，恢复 25°C 后撤销；心跳丢失触发 `wdt_timeout_o`/`wdt_reset_o`；篡改触发 `tamper_alarm_o`、`sec_fault_o`、`boot_locked_o`、`failsafe_o`。

**状态：NOT RUN。**

### 6.3 `tb_mac_10g_top`（FC-051，`tb/` 目录）

工作目录：`C:\work\MAC_10G`。

```powershell
Set-Location C:\work\MAC_10G
$env:MAC_10G_ROOT = "C:\work\MAC_10G"
$env:XILINX_VIVADO = "C:\Xilinx\Vivado\2020.2"
powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1 -Case tb_mac_10g_top
```

手工入口与 6.2 相同（包 + 全部 RTL + IOBUF + glbl），只把顶层/快照换为：

```text
xil_defaultlib.tb_mac_10g_top xil_defaultlib.glbl
-snapshot tb_mac_10g_top_snap
```

目标证据与验收：

1. 汇总 `Total: 4  PASS: 4  FAIL: 0`（TB 第 356 行）。
2. `RESULT: ALL TESTS PASSED`（第 359 行），且每个检查点有 `[PASS]` 行（`run_all_cases.ps1` 的 strict 判定认 `[PASS]`）。
3. 退出码 `0`；无 `[FAIL]`、`GREEN phase integration verification FAILED`、`$fatal`；1 ms 看门狗（第 375–376 行）不得触发。
4. TC1 复位稳定；TC2 三时钟非 X/Z；TC3 AXI4-Lite 读 `0x000` 非 X；TC4 写 `0x004=0xDEADBEEF` 后回读一致。

> 该 TB 的 `RESULT: ALL TESTS PASSED` 不匹配 `RESULT:\s*PASS` 正则，但 `[PASS]` 行与退出码 0 可作为 strict 证据；若日志只有 `RESULT: ALL TESTS PASSED` 而无任何 `[PASS]`，需人工复核，不能仅凭字符串判满足。

**状态：NOT RUN。**

### 6.4 `tb_min`（FC-052）

工作目录：`C:\work\MAC_10G\sim`。

```bat
cd /d C:\work\MAC_10G\sim
set VIVADO_HOME=C:\Xilinx\Vivado\2020.2

"%VIVADO_HOME%\bin\xvlog.bat" --sv -work xil_defaultlib -d XSIM -d BEHAVIORAL tb_min.sv
"%VIVADO_HOME%\bin\xelab.bat" -L xil_defaultlib --debug typical -timescale 1ns/1ps ^
  -snapshot tb_min_snap xil_defaultlib.tb_min
"%VIVADO_HOME%\bin\xsim.bat" tb_min_snap --runall > xsim_tb_min.log 2>&1
type xsim_tb_min.log
echo EXITCODE=%ERRORLEVEL%
```

目标证据与验收：

1. 输出 `DONE`，随后 `RESULT: PASS`（TB 第 12–14 行）。
2. 退出码 `0`；10 µs 看门狗不得输出 `[FAIL] TIMEOUT`（第 17–21 行）。
3. 该 TB 无 DUT、无自检，清单 `judge=exit`，只能证明 `xvlog/xelab/xsim` 链路可用，不能作为任何 RTL 功能证据。

**状态：NOT RUN。**

### 6.5 历史/排除入口

| 入口 | 原因 | 处理 |
|------|------|------|
| `tb/tb_min.sv` | 对 `mac_10g_top` 使用位置式/缺端口连接，静态核对报告 25 处端口缺失 | 不执行，不修复；`FC-063` excluded |
| `tb/mac_10g_top_tb/mac_10g_top_tb.sv` | 端口表过时（`gt_refclk`/`gty_tx_data_o` 等已不存在） | 不执行；`FC-062` excluded |
| `sim/tb_phy_adapt_10g.sv`、`sim/phy_adapt_10g_tb/` | `phy_adapt_10g` 为死模块 | 不执行；`FC-056/057` excluded |

**状态：NOT RUN。**

---

## 7. 项目 5：安全启动（`tb_sec_boot_protect_mi062`）

### 7.1 入口与命令

| 项 | 内容 |
|----|------|
| 工作目录 | `C:\work\MAC_10G\sim` |
| TB | [sim/tb_sec_boot_protect_mi062.sv](../sim/tb_sec_boot_protect_mi062.sv) |
| DUT | [rtl/mgmt/sec_boot_protect.sv](../rtl/mgmt/sec_boot_protect.sv) |
| 包 | `rtl/mac/mac_10g_pkg.sv`（`SEC_UNLOCK_CODE`） |
| 清单 | `FC-046` active，`strict`，`timeout_sec=300` |
| 状态 | **NOT RUN** |

```bat
cd /d C:\work\MAC_10G\sim
set VIVADO_HOME=C:\Xilinx\Vivado\2020.2

"%VIVADO_HOME%\bin\xvlog.bat" --sv -work xil_defaultlib -d XSIM -d BEHAVIORAL ^
  ..\rtl\mac\mac_10g_pkg.sv ..\rtl\mgmt\sec_boot_protect.sv tb_sec_boot_protect_mi062.sv

"%VIVADO_HOME%\bin\xelab.bat" -L xil_defaultlib --debug typical -timescale 1ns/1ps ^
  -snapshot tb_sec_boot_protect_mi062_snap xil_defaultlib.tb_sec_boot_protect_mi062

"%VIVADO_HOME%\bin\xsim.bat" tb_sec_boot_protect_mi062_snap --runall > xsim_sec_boot.log 2>&1
type xsim_sec_boot.log
echo EXITCODE=%ERRORLEVEL%
```

### 7.2 目标证据与总验收

1. 汇总 `PASS: <n> / FAIL: 0`（TB 第 319 行）。
2. `RESULT: PASS`（第 321 行）。
3. 退出码 `0`；无 `RESULT: FAIL`、`$fatal`、`[FAIL] TIMEOUT`（第 332–333 行）。
4. SC-1~SC-7 全部执行；SC-8~SC-11 使用专用实例 `dut_pol`（`UNLOCK_FAIL_MAX=3`、`UNLOCK_LOCKOUT_CYCLES=40`、`UNLOCK_HOLD_CYCLES=20`、`TRUST_LOSS_N=4`）。

### 7.3 SC-8~SC-11 逐场景判据

| 场景 | 检查点 | 判据（TB 行号） | 状态位含义 |
|------|--------|----------------|-----------|
| SC-8 解锁窗口超时自动 re-lock | SC-8a | `pol_status[1] === 1'b1`（第 275 行） | `sec_status_o[1]` = 进入 `BOOT_OK` |
| | SC-8b | `pol_boot_locked === 1'b0`（第 278 行） | 正确解锁码写入后解除锁定 |
| | SC-8c | `pol_boot_locked === 1'b1`（第 280 行） | 空闲窗口 > `UNLOCK_HOLD_CYCLES=20` 自动 re-lock |
| | SC-8d | `pol_boot_locked === 1'b0`（第 283 行） | 重新解锁成功 |
| SC-9 显式 re-lock（0xFF4） | SC-9 | `pol_boot_locked === 1'b1`（第 291 行） | `sec_relock_i` 单拍写 1 后立即锁定 |
| SC-10 解锁码错误限次 + 锁定超时 | SC-10a | `pol_boot_locked === 1'b0`（第 296 行） | 正确码解锁成功 |
| | SC-10b | `pol_status[19] === 1'b1`（第 301 行） | `sec_status_o[19]` = `unlock_lockout`；连续 3 次错误后置位 |
| | SC-10c | `pol_boot_locked === 1'b1`（第 304 行） | 锁定超时期间正确码被拒 |
| | SC-10d | `pol_boot_locked === 1'b0`（第 308 行） | 锁定超时（>40 拍）结束后可重新解锁 |
| SC-11 信任根丢失 → fail-closed | SC-11a | `pol_status[20] === 1'b1`（第 313 行） | `sec_status_o[20]` = `trust_root_lost` 取证位 |
| | SC-11b | `pol_boot_locked === 1'b1`（第 314 行） | 信任根丢失后保持锁定 |
| | SC-11c | `pol_status[4] === 1'b1`（第 315 行） | `sec_status_o[4]` = `sec_fault_o`，fail-closed |

补充状态位定义（`rtl/mgmt/sec_boot_protect.sv` 第 395–415 行）：

| 位 | 名称 | 本项用途 |
|---:|------|---------|
| `[0]` | `boot_locked_o` | 启动锁定 |
| `[1]` | `boot_state == BOOT_OK` | SC-8a / SC-5c |
| `[4]` | `sec_fault_o` | SC-11c |
| `[12]` | `pcs_lock_o` | 锁 PCS/PMA |
| `[13]` | `boot_ready` | SC-2a |
| `[18:15]` | `unlock_fail_cnt` | 连续错误次数（饱和 15） |
| `[19]` | `unlock_lockout` | SC-10b |
| `[20]` | `trust_root_lost` | SC-11a |

**状态：NOT RUN。**

---

## 8. 项目 6：全量回归（`sim\run_all_cases.ps1`）

### 8.1 入口与命令

| 项 | 内容 |
|----|------|
| 工作目录 | `C:\work\MAC_10G` |
| 脚本 | [sim/run_all_cases.ps1](../sim/run_all_cases.ps1) |
| 清单 | [sim/cases_manifest.json](../sim/cases_manifest.json)：74 条（52 active / 3 optional / 19 excluded） |
| 输出目录 | `sim\fullcase_results\` |
| 状态 | **NOT RUN** |

```powershell
Set-Location C:\work\MAC_10G
$env:MAC_10G_ROOT = "C:\work\MAC_10G"
$env:XILINX_VIVADO = "C:\Xilinx\Vivado\2020.2"

powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1
$rc = $LASTEXITCODE
Write-Host "RUN_ALL_CASES_EXIT=$rc"
```

> 本次验收**不加** `-IncludeOptional`。加 `-IncludeOptional` 会变为 55 条，不能与“52 行”口径混用；optional 结果另册记录。

### 8.2 目标证据

| 证据 | 位置/判据 |
|------|----------|
| 控制台/运行日志 | `sim\fullcase_results\fullcase_run.log` 末尾 `Total: 52  PASS: 52  FAIL: 0  TIMEOUT: 0  COMPILE_ERROR: 0  NOT_RUN: 0` |
| CSV | `sim\fullcase_results\fullcase_results.csv`，UTF-8 BOM，52 条数据行 + 1 行表头 |
| 汇总 Markdown | `sim\fullcase_results\fullcase_summary.md`，不得出现“非 PASS 明细” |
| 退出码 | `0` |

### 8.3 验收点

1. 退出码 `0`（脚本第 513–515 行：环境缺失 exit 2；任一非 PASS exit 1；全部满足 exit 0）。
2. CSV 数据行数为 **52**（不含表头）：

   ```powershell
   $csv = "C:\work\MAC_10G\sim\fullcase_results\fullcase_results.csv"
   $rows = Import-Csv $csv
   "ROWS=$($rows.Count)"
   "BAD=$((@($rows | Where-Object { $_.result -ne 'PASS' })).Count)"
   "TIMEOUT=$((@($rows | Where-Object { $_.result -eq 'TIMEOUT' })).Count)"
   "COMPILE_ERROR=$((@($rows | Where-Object { $_.result -eq 'COMPILE_ERROR' })).Count)"
   "NOT_RUN=$((@($rows | Where-Object { $_.result -eq 'NOT_RUN' })).Count)"
   ```

   目标证据：`ROWS=52`、`BAD=0`、`TIMEOUT=0`、`COMPILE_ERROR=0`、`NOT_RUN=0`。
3. 运行日志不得出现 `TIMEOUT` 看护句式、`PASS: 0`、`0/n PASS`、`[FAIL]`、`FAIL=n`（n>0）、`ERROR:`。
4. 逐 case 的 `result` 必须为 `PASS`；`judge=exit` 的 `tb_rx_debug`、`tb_min` 虽判定强度弱，但仍须 `PASS`，且其 `evidence` 字段会标注“判定强度弱”，不得把弱判定当强证据。
5. 52 条 active 的 ID 必须覆盖 `FC-001`~`FC-052`；不得只跑 `-Case` 子集冒充全量。

**状态：NOT RUN。**

---

## 9. 项目 7：历史入口（`sim\run_regression_mi059b.ps1`）

### 9.1 入口与命令

| 项 | 内容 |
|----|------|
| 工作目录 | `C:\work\MAC_10G` |
| 脚本 | [sim/run_regression_mi059b.ps1](../sim/run_regression_mi059b.ps1) |
| 日志 | `sim\mi059b_regression_log.txt`（脚本固定名，UTF-8） |
| 状态 | **NOT RUN** |

```powershell
Set-Location C:\work\MAC_10G
$env:MAC_10G_ROOT = "C:\work\MAC_10G"
$env:XILINX_VIVADO = "C:\Xilinx\Vivado\2020.2"
$env:SIM_TIMEOUT_SEC = "600"

powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_regression_mi059b.ps1
Write-Host "MI059B_EXIT=$LASTEXITCODE"
```

### 9.2 目标证据与验收

| 项 | 判据 |
|----|------|
| 汇总 | `Total TBs: 46`、`PASS: 46`、`FAIL: 0`（任务给定验收口径） |
| 退出码 | `0`（脚本第 319 行：`failCount > 0` 则 exit 1） |
| 失败文本 | 日志无 `: FAIL`、`COMPILE FAIL`、`ELAB FAIL`、`TIMEOUT after` |
| 覆盖 | 脚本第 132–175 行收集的 TB 全部执行 |

### 9.3 口径差异（必须在实跑时登记）

静态核对当前树 [sim/run_regression_mi059b.ps1](../sim/run_regression_mi059b.ps1) 第 132–175 行：

- 顶层 `tb_*.sv`：39 个，排除 `tb_phy_adapt_10g` 后 **38** 个；
- 子目录：`pcs_pma_wrapper_tb` 1、`pcs_ber_monitor_tb` 1、`pcs_gearbox_tb` 2（排除 `_min` 后 1）、`pcs_rx_elastic_buffer_tb` 1、`tb_fullchain` 1、`tb_mgmt` 5（排除 `tb_pcs_csr_if` 后 4）、`tb_pma_*` 4，合计 **13** 个；
- 静态合计 **51** 个，不是 46 个。历史日志 `sim/mi059b_regression_log.txt`（2026-08，仅背景）也记录 `Total TBs: 51` / `PASS: 51`。

因此：

1. 任务给定“46/46”作为验收口径，但当前脚本静态可收集 51 个 TB，46 的排除清单在脚本中不存在。
2. 实跑若输出 `Total TBs: 51`，**不得**把 46/46 写成满足；应记录实际 `51/51` 并登记“46 vs 51 口径差异”，由架构师/测试负责人确认 5 个差异 TB 的取舍后，再回填验收口径。
3. 在差异澄清前，本项状态保持 `NOT RUN`，不得以历史 51/51 或 46/46 作为本轮结果。

**状态：NOT RUN。**

---

## 10. 项目 8：综合（`synth\run_vivado.tcl`）

### 10.1 入口与命令

| 项 | 内容 |
|----|------|
| 工作目录 | `C:\work\MAC_10G`（推荐，路径与脚本一致） |
| 脚本 | [synth/run_vivado.tcl](../synth/run_vivado.tcl) |
| 顶层 | `mac_10g_top` |
| 器件 | `xczu15eg-ffvb1156-2-i` |
| 模式 | `synth_design -mode out_of_context`（第 124 行，仅 OOC 综合，不含实现/布线/bitstream） |
| 状态 | **NOT RUN** |

字面入口（仅用于确认脚本入口）：

```bat
cd /d C:\work\MAC_10G
C:\Xilinx\Vivado\2020.2\bin\vivado.bat -mode batch -source synth\run_vivado.tcl
```

> **不要**直接在受控树上执行字面入口：脚本第 133 行把报告写到 `synth/reports/` 固定文件名，会覆盖历史基线 `timing_summary.rpt` / `cdc.rpt` / `drc.rpt` / `utilization.rpt` / `clocks.rpt` / `methodology.rpt`。实际执行使用 §1.2 方案 B 的仓库外副本，并把 `report_dir` 重定向到 `C:/work/mac10g-runs/reports/2026-12-21-fullcase-01/synth`（或直接指向 `evidence/<批次>/reports`）。

实际执行命令（方案 B 副本）：

```bat
cd /d C:\work\MAC_10G
C:\Xilinx\Vivado\2020.2\bin\vivado.bat -mode batch ^
  -source C:\work\runbook-tcl\run_vivado.local.tcl ^
  -journal C:\work\mac10g-runs\synth_runbook.jou ^
  -log C:\work\mac10g-runs\synth_runbook.log
echo EXITCODE=%ERRORLEVEL%
```

### 10.2 目标证据与验收

| 项 | 判据 |
|----|------|
| 退出码 | `0` |
| 错误 | 日志无 `ERROR:`；Vivado 汇总行 `... and 0 Errors` |
| 综合结果 | 脚本第 177–181 行输出 `WNS (setup) : <值> ns`、`WHS (hold) : <值> ns`，且 `STATUS : PASS (WNS >= 0, WHS >= 0)` |
| 时序 | `WNS >= 0` 且 `WHS >= 0`；记录具体数值与时钟域 |
| 报告 | `timing_summary.rpt`、`clocks.rpt`、`utilization.rpt`、`drc.rpt`、`cdc.rpt`、`methodology.rpt` 均生成且非空 |
| 关键警告 | 记录 `Critical Warnings` 数量；若 >0，逐条判定是否影响时序/CDC/DRC，不得以 exit 0 掩盖 |

注意：

1. OOC 综合的 `report_cdc` 不等价于实现后 CDC；CDC 最终验收以第 9 项 `report_cdc -details` 为准。
2. 脚本内 `set_property strategy Flow_PerfOptimized_high`（第 114 行）与 `synth_design` 直接调用混用；实际以日志中的 strategy 与结果为准。
3. `WNS/WHS` 必须在同一份日志中连同时钟名、路径起点/终点一起留存，不能只截一行数字。

**状态：NOT RUN。**

---

## 11. 项目 9：实现后报告

### 11.1 前置条件

`synth/run_vivado.tcl` 只做 OOC 综合，**不产生 `impl_1`**。实现后报告必须另有实现流程。静态核对可用的既有实现入口：

| 脚本 | 用途 | 注意 |
|------|------|------|
| [synth/run_impl_mi059f.tcl](../synth/run_impl_mi059f.tcl) | 综合 + 实现 + bitstream + report | `project_dir`/`report_dir` 写死，会覆盖 `synth/reports/synth_verify_mi059f` |
| [synth/run_impl_mi058.tcl](../synth/run_impl_mi058.tcl) | 综合 + 实现 + report | 同上，写死 `synth_verify_mi058e` |
| [sim/run_impl_mi057.tcl](../sim/run_impl_mi057.tcl) | 实现验证 | 写死 `synth/impl_mi057` 与 `synth/reports/impl_mi057` |

本手册以 `run_impl_mi059f.tcl` 的仓库外副本为例；若选用其他脚本，路径与报告名按实际替换。

### 11.2 实现命令

1. 复制并改路径（见 §1.2 方案 B），确保：
   - `project_name = impl_runbook`
   - `project_dir = C:/work/mac10g-runs/impl_runbook`
   - `report_dir = C:/work/mac10g-runs/reports/2026-12-21-fullcase-01/impl`
   - `rtl_root` / `constraints_dir` 指向实际仓库
2. 执行：

```bat
cd /d C:\work\MAC_10G
C:\Xilinx\Vivado\2020.2\bin\vivado.bat -mode batch ^
  -source C:\work\runbook-tcl\run_impl_runbook.local.tcl ^
  -journal C:\work\mac10g-runs\impl_runbook.jou ^
  -log C:\work\mac10g-runs\impl_runbook.log
echo EXITCODE=%ERRORLEVEL%
```

目标证据：`impl_runbook.log` 含 `Implementation completed`、`impl_1` 状态 `route_design Complete`；无 `ERROR:`。

> 该脚本会生成 `.bit` / `.dcp` 到 `report_dir`（仓库外 staging）。这些文件**不得**复制进 `evidence/`，也不得 `git add`。

### 11.3 报告命令（独立 Tcl）

在仓库外创建 `C:\work\runbook-tcl\report_impl.local.tcl`：

```tcl
# report_impl.local.tcl — 实现后报告（仓库外本地副本，不纳入版本控制）
set ev "C:/work/MAC_10G/evidence/2026-12-21-fullcase-01/reports"
set ts "20261221-HHMM"   ;# 实跑时替换为实际时间戳
file mkdir $ev

open_project C:/work/mac10g-runs/impl_runbook/impl_runbook.xpr
open_run impl_1

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "RUNBOOK_WNS=$wns"
puts "RUNBOOK_WHS=$whs"

report_timing_summary -delay_type min_max -max_paths 10 -file "$ev/timing_summary_$ts.rpt"
report_cdc -details                       -file "$ev/cdc_$ts.rpt"
report_drc                                -file "$ev/drc_$ts.rpt"
report_power                              -file "$ev/power_$ts.rpt"
report_utilization                        -file "$ev/utilization_$ts.rpt"
report_clocks                             -file "$ev/clocks_$ts.rpt"

puts "RUNBOOK_BUFG_GT_COUNT=[llength [get_cells -hier -filter {REF_NAME == BUFG_GT}]]"
puts "RUNBOOK_RXUSRCLK2_COUNT=[llength [get_clocks -quiet rxusrclk2]]"
puts "RUNBOOK_CLOCKS=[get_clocks *]"
close_project
```

执行：

```bat
C:\Xilinx\Vivado\2020.2\bin\vivado.bat -mode batch ^
  -source C:\work\runbook-tcl\report_impl.local.tcl ^
  -journal C:\work\mac10g-runs\report_impl.jou ^
  -log C:\work\mac10g-runs\report_impl.log
echo EXITCODE=%ERRORLEVEL%
```

### 11.4 验收点

| 报告 | 判据 | 备注 |
|------|------|------|
| `report_timing_summary` | `WNS >= 0`、`WHS >= 0`；覆盖 `xgmii_clk` 6.400 ns、`txusrclk2` 3.103 ns、`s_axi_aclk` 10.000 ns、`gt_refclk` 6.400 ns | 与历史基线 WNS `0.004 ns` 对比，记录差值；历史值仅背景，不是本轮结果 |
| `report_cdc -details` | 所有行 `Unsafe = 0`；无 `Critical` 且 `Unsafe > 0`；`No ASYNC_REG` 逐行记录 | 重点复核 RX 弹性缓冲、TX CDC FIFO 复位、`vlan_ctrl`/`vlan_tci` |
| `report_drc` | 关键 DRC 0：GT/BUFG_GT/时钟相关、`TIMING-18`（CDC）等；`NSTD-1`/`UCIO-1` 属 PCB 引脚未定，必须单独列出，不得混入“关键项 0” | 历史 MI-062-C 记录 `TIMING-18×17=0`，仅背景 |
| `report_power` | 输出总功耗与结温；记录数值与报告路径 | 历史 1.393 W 仅背景；门控收益按 PRD 要求记录（预留未实现应为 0） |
| `report_utilization` | 记录 LUT/FF/BRAM/DSP；BRAM 主要由 16K×73 RX FIFO 贡献 | 与历史 `utilization_impl.rpt` 对比 |
| `report_clocks` | 出现 `txusrclk2`；**不得出现独立 `rxusrclk2` 时钟**；`pcs_clk` 仅作为端口/monitor 采样时钟存在 | 与 P1-02a 统一用户时钟整改目标一致 |
| `BUFG_GT` 数量 | `RUNBOOK_BUFG_GT_COUNT=1`（由 2 降为 1） | 历史 `utilization_impl.rpt` 的 `BUFG_GT=0` 是 OOC/报告口径问题，不能作为数量证据；以 `get_cells` 为准 |
| `rxusrclk2` 查询 | `RUNBOOK_RXUSRCLK2_COUNT=0` | 与 `report_clocks` 交叉复核 |

基线对比（仅背景，不得写成本轮结果）：

- 历史 `synth/reports/synth_verify_mi060j/timing_summary_impl.rpt` 记录 `pcs_clk` 域 `Worst Slack 0.004ns`、`WHS 0.210ns`；MI-062-C 复跑亦引用 WNS 0.004 ns。
- 本轮若 WNS/WHS 低于 0，直接判不满足；若 ≥0 但低于 0.004 ns，记录为“相对基线回退”，需定位而非写“满足”。
- 本轮时钟域应从历史 `pcs_clk` 切换为 `txusrclk2`；若报告中仍以 `pcs_clk` 作为 PCS 工作域，说明 P1-04/P1-02a 未生效，需登记。

**状态：NOT RUN。**

---

## 12. 项目 10：证据归档

### 12.1 目录结构（按 evidence/README.md）

批次目录：`evidence/2026-12-21-fullcase-01/`。重跑同批次用 `-02`，不得覆盖。

```text
evidence/2026-12-21-fullcase-01/
├── SUMMARY.md
├── fullcase_results_20261221-HHMM.csv
├── logs/
│   ├── FC-001_tb_tx_engine_10g.log
│   ├── FC-002_tb_rx_engine_10g.log
│   ├── ...（52 条 active，逐 case 一条）
│   ├── FC-052_tb_min.log
│   ├── regression_20261221-HHMM.log
│   ├── synth_20261221-HHMM.log
│   └── impl_20261221-HHMM.log
└── reports/
    ├── repo_state_20261221-HHMM.log
    ├── timing_summary_20261221-HHMM.rpt
    ├── cdc_20261221-HHMM.rpt
    ├── drc_20261221-HHMM.rpt
    ├── power_20261221-HHMM.rpt
    ├── utilization_20261221-HHMM.rpt
    ├── clocks_20261221-HHMM.rpt
    └── methodology_20261221-HHMM.rpt
```

说明：

1. `run_all_cases.ps1` 原始逐 case 日志名为 `sim/fullcase_results/<case>.sim.log` / `.compile.log` / `.elab.log`，不是 `logs/<CASE-ID>_<tb>.log`。归档时需按 CSV 首列 `id` 重命名，例如 `FC-010_tb_vlan_tag_10g.log`，保证 CSV 的 `id` 与日志文件名一一对应。
2. `report_clocks` 与 `methodology` 未被 `evidence/README.md` 第 22–35 行显式列出；本手册要求补充 `clocks_<时间戳>.rpt`，`methodology_<时间戳>.rpt` 可选。
3. `SUMMARY.md` 必须写明：命令、执行人角色（D3/QA-01）、Vivado 版本、器件 `xczu15eg-ffvb1156-2-i`、用例总数/通过数/失败数、以及“本目录文件来自实跑”的声明。未实际执行时只能写 `NOT RUN`，不得写 PASS。

### 12.2 采集命令

```powershell
Set-Location C:\work\MAC_10G
$ts = Get-Date -Format "yyyyMMdd-HHmm"
$ev = "C:\work\MAC_10G\evidence\2026-12-21-fullcase-01"
New-Item -ItemType Directory -Force "$ev\logs", "$ev\reports" | Out-Null

# 0) 仓库状态（证明证据出自哪棵树）
git rev-parse HEAD, HEAD^{tree}, status --short |
  Tee-Object "$ev\reports\repo_state_$ts.log"

# 1) 全量回归 CSV / 日志
powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1
Copy-Item sim\fullcase_results\fullcase_results.csv "$ev\fullcase_results_$ts.csv"
Copy-Item sim\fullcase_results\fullcase_summary.md  "$ev\SUMMARY.md"
# 逐 case 日志按 CSV id 重命名后复制（示例，实际用循环）
$rows = Import-Csv "$ev\fullcase_results_$ts.csv"
foreach ($r in $rows) {
  $src = Join-Path "sim\fullcase_results" ("{0}.sim.log" -f $r.name)
  if (Test-Path $src) { Copy-Item $src "$ev\logs\$($r.id)_$($r.name).log" }
}

# 2) 历史入口日志
powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_regression_mi059b.ps1 |
  Tee-Object "$ev\logs\regression_$ts.log"

# 3) 综合/实现日志（来自仓库外 staging）
Copy-Item C:\work\mac10g-runs\synth_runbook.log "$ev\logs\synth_$ts.log"
Copy-Item C:\work\mac10g-runs\impl_runbook.log  "$ev\logs\impl_$ts.log"
```

### 12.3 入库检查（无 bit/xsa/dcp/wdb）

```powershell
Set-Location C:\work\MAC_10G

# 只应出现 csv / log / md / rpt
git status --short evidence

# 新批次不得出现二进制/构建产物
git ls-files --others --exclude-standard evidence |
  Select-String -Pattern '\.(bit|xsa|dcp|wdb|wdf|jou|pb|xpr|str|rpx|sdb)$'
# 目标证据：无输出

# .gitignore 应拦住 evidence 下的二进制
git check-ignore -v evidence\2026-12-21-fullcase-01\dummy.bit
git check-ignore -v evidence\2026-12-21-fullcase-01\dummy.dcp
git check-ignore -v evidence\2026-12-21-fullcase-01\dummy.wdb
```

验收点：

1. `git status --short evidence` 只列 `.csv`、`.log`、`.md`、`.rpt`（以及目录）。
2. 新批次无 `.bit`、`.xsa`、`.dcp`、`.wdb`、`.wdf`、`.jou`、`.pb`、`.xpr`、`.str`、`.rpx`、`.sdb`。
3. `git check-ignore -v` 对上述二进制均命中 `.gitignore` 第 93–100 行规则。
4. **仓库存量说明**：静态核对当前树已有历史跟踪的 `*.bit` 7 个、`*.xsa` 0 个、`*.dcp` 46 个、`*.wdb` 81 个（集中在 `synth/impl_*`、`synth/reports/synth_verify_*` 与仓库根）。这些是既有技术债，不由本手册引入；本手册的验收只要求**新增证据批次**为零，不把全仓历史二进制清零当作本轮门槛。若要求全仓为零，需另立整改项并单独评审。

**状态：NOT RUN。**

---

## 13. 实跑回填模板（仅在真实执行后填写）

```markdown
| 序号 | 项目 | 命令 | 开始/结束时间 | 退出码 | 关键证据（路径:行） | 结果 |
|---:|------|------|--------------|-------:|-------------------|------|
| 1 | VLAN | ... | ... | ... | ... | PASS/FAIL |
| 2 | gearbox | ... | ... | ... | ... | PASS/FAIL |
| ... | ... | ... | ... | ... | ... | ... |
```

回填规则：

1. 只有同时满足该节全部验收点，才可写 `PASS`；否则写 `FAIL` 并附首条失败证据。
2. 未执行/证据缺失写 `NOT RUN`；环境缺失写 `BLOCKED`。
3. 不得覆盖历史报告；新批次目录不可复用。
4. 回填后同步更新 `docs/Test_Report_2026-12-21.md`、`docs/RTM_10G_MAC_2026-002.md`、`docs/Issue_Log.md`、`docs/Configuration_Item_List_2026-12-21.md`（仅限真实执行后的结果）。
