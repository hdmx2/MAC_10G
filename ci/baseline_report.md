# MAC_10G CI 基线报告（Baseline）

> 生成时间: 2026-12-21 19:09:02 CST  
> 仓库状态: `fix/p0-06-quality` @ `9fef0e3`（本地分支；未推送、未打 tag、未动 `master`）  
> 基线来源: 提交 `64b02cc7e663c5385253dc5486fcc15072dc49f9` + `remediation-base.patch`（sha256 `2f9d245b…7d8d9557`，树 `ba7ce8f0…`，对应 `f427c77`），在此之上叠加本批整改  
> 运行环境: Python 3.13.5 / Linux  
> 生成命令: `python3 ci/run_all.py --write-baseline`

> **追溯勘误（P1-09，2026-12-21）**：本报告上一版本头部写 `trae/agent-fba689a2c6824375 @ 524ad7a`，
> 该提交在本仓库不存在（`git cat-file -t 524ad7a` 返回 `Not a valid object name`），且统计为旧口径
> 2618（2539 / 0 / 79）。本次改为“基线提交 + 补丁摘要 + 补丁树”的可复现标识，并在整改后的树上重跑，
> 实测 **2596（2539 / 0 / 57）**。数值差异 22 项全部来自 DD 章节引用修正，未修改任何判定规则。

本报告只做只读检查，检查过程不修改 `rtl/`、`docs/`。**FAIL 表示门禁未通过，是阻断项，不是可接受的“期望基线”**；本报告用于量化当前仓库卫生、参数一致性与文档追溯的存量问题，并作为整改前后差值的比较基准。

## 1. 总览

| 检查 | 结果 | 发现数 | 关键统计 |
|---|---|---|---|
| repo_hygiene | FAIL | 2539 | allowed_log_exceptions=2, artifacts_ignored_but_tracked=351, artifacts_not_ignored=2115, build_artifacts_tracked=2466, hardcoded_doc_files=35, hardcoded_other_files=0, hardcoded_script_files=38, tracked_files=2794, untracked_artifacts=0 |
| param_consistency | PASS | 0 | params=19, params_failed=0, sources=52, sources_matched=52, sources_missing=0, value_mismatches=0 |
| doc_traceability | FAIL | 57 | dd_headings=196, dd_refs=186, dd_refs_missing=6, rtl_toe_modules=0, rtm_ids=40, rtm_ids_missing_in_prd=15, toe_claims=36 |

合计 **2596** 项失败发现，覆盖 **7** 个失败类别。

### Workflow YAML 校验

| 文件 | 解析 | 关键字段 |
|---|---|---|
| `.github/workflows/static-checks.yml` | SKIP | PyYAML 未安装 |
| `.github/workflows/vivado-regression.yml` | SKIP | PyYAML 未安装 |

## 2. repo_hygiene — 仓库卫生（构建产物 / 硬编码路径 / .gitignore 覆盖）

| 统计项 | 值 |
|---|---|
| allowed_log_exceptions | 2 |
| artifacts_ignored_but_tracked | 351 |
| artifacts_not_ignored | 2115 |
| build_artifacts_tracked | 2466 |
| hardcoded_doc_files | 35 |
| hardcoded_other_files | 0 |
| hardcoded_script_files | 38 |
| tracked_files | 2794 |
| untracked_artifacts | 0 |

### 失败类别

| 类别 | 数量 | 典型明细 |
|---|---|---|
| `artifact-tracked-ignored` | 351 | `sim.log` 构建产物已被 .gitignore 覆盖但仍在 Git 索引中（类别: vivado-log）；应执行 git rm --cached 停止跟踪<br>`sim/mi061_work/tb_addr_filter_r.log` 构建产物已被 .gitignore 覆盖但仍在 Git 索引中（类别: vivado-log）；应执行 git rm --cached 停止跟踪<br>`sim/mi061_work/tb_fifo_r.log` 构建产物已被 .gitignore 覆盖但仍在 Git 索引中（类别: vivado-log）；应执行 git rm --cached 停止跟踪<br>`sim/mi061_work/tb_mac_10g_dbg.log` 构建产物已被 .gitignore 覆盖但仍在 Git 索引中（类别: vivado-log）；应执行 git rm --cached 停止跟踪<br>`sim/mi061_work/tb_mac_10g_dbg2.log` 构建产物已被 .gitignore 覆盖但仍在 Git 索引中（类别: vivado-log）；应执行 git rm --cached 停止跟踪<br>`sim/mi061_work/tb_mac_10g_dbg3.log` 构建产物已被 .gitignore 覆盖但仍在 Git 索引中（类别: vivado-log）；应执行 git rm --cached 停止跟踪<br>`sim/mi061_work/tb_mac_10g_dbg4.log` 构建产物已被 .gitignore 覆盖但仍在 Git 索引中（类别: vivado-log）；应执行 git rm --cached 停止跟踪<br>`sim/mi061_work/tb_mac_10g_dbg5.log` 构建产物已被 .gitignore 覆盖但仍在 Git 索引中（类别: vivado-log）；应执行 git rm --cached 停止跟踪<br>… 其余 343 项 |
| `artifact-tracked-unignored` | 2115 | `c5_bridge_snap.wdb` 构建产物被 Git 跟踪且 .gitignore 未覆盖（类别: xsim-waveform）；应补充忽略规则并 git rm --cached<br>`c5_pulse_snap.wdb` 构建产物被 Git 跟踪且 .gitignore 未覆盖（类别: xsim-waveform）；应补充忽略规则并 git rm --cached<br>`mi050_verify.cache/wt/project.wpc` 构建产物被 Git 跟踪且 .gitignore 未覆盖（类别: vivado-project）；应补充忽略规则并 git rm --cached<br>`mi050_verify.hw/mi050_verify.lpr` 构建产物被 Git 跟踪且 .gitignore 未覆盖（类别: vivado-project）；应补充忽略规则并 git rm --cached<br>`mi050_verify.xpr` 构建产物被 Git 跟踪且 .gitignore 未覆盖（类别: vivado-project）；应补充忽略规则并 git rm --cached<br>`mi058c6_snap.wdb` 构建产物被 Git 跟踪且 .gitignore 未覆盖（类别: xsim-waveform）；应补充忽略规则并 git rm --cached<br>`pcs_pma_tb2.wdb` 构建产物被 Git 跟踪且 .gitignore 未覆盖（类别: xsim-waveform）；应补充忽略规则并 git rm --cached<br>`pcs_pma_wrapper_tb.wdb` 构建产物被 Git 跟踪且 .gitignore 未覆盖（类别: xsim-waveform）；应补充忽略规则并 git rm --cached<br>… 其余 2107 项 |
| `hardcoded-path-doc` | 35 | `.trae/documents/GJB_10G_MAC_FPGA_Review_Plan.md:5` 硬编码 Windows 路径 C:\work\MAC_10G（共 3 处），CI/自托管 runner 下会失效<br>`docs/Detailed_Design.md:5` 硬编码 Windows 路径 C:\work\MAC_10G（共 17 处），CI/自托管 runner 下会失效<br>`docs/Development_Plan.md:909` 硬编码 Windows 路径 C:\work\MAC_10G（共 2 处），CI/自托管 runner 下会失效<br>`docs/GJB_Review_TR-2026-002/00_Review_Minutes_TR-10G-MAC-2026-002.md:5` 硬编码 Windows 路径 C:\work\MAC_10G（共 7 处），CI/自托管 runner 下会失效<br>`docs/GJB_Review_TR-2026-002/02_FPGA_Dev_Engineer_Review.md:6` 硬编码 Windows 路径 C:\work\MAC_10G（共 1 处），CI/自托管 runner 下会失效<br>`docs/GJB_Review_TR-2026-002/03_FPGA_Test_Engineer_Review.md:6` 硬编码 Windows 路径 C:\work\MAC_10G（共 1 处），CI/自托管 runner 下会失效<br>`docs/GJB_Review_TR-2026-002/07_Project_Manager_Review.md:9` 硬编码 Windows 路径 C:\work\MAC_10G（共 1 处），CI/自托管 runner 下会失效<br>`docs/GJB_Review_TR-2026-002/08_Product_Manager_Review.md:9` 硬编码 Windows 路径 C:\work\MAC_10G（共 1 处），CI/自托管 runner 下会失效<br>… 其余 27 项 |
| `hardcoded-path-script` | 38 | `rtl/pma/pma_gtys_wrapper.xdc:6` 硬编码 Windows 路径 C:\work\MAC_10G（共 3 处），CI/自托管 runner 下会失效<br>`sim/cdc_check.tcl:7` 硬编码 Windows 路径 C:\work\MAC_10G（共 7 处），CI/自托管 runner 下会失效<br>`sim/check_mi058c2_detail.tcl:2` 硬编码 Windows 路径 C:\work\MAC_10G（共 2 处），CI/自托管 runner 下会失效<br>`sim/check_param_consistency_mi063e.ps1:8` 硬编码 Windows 路径 C:\work\MAC_10G（共 4 处），CI/自托管 runner 下会失效<br>`sim/run_bs_mi053.bat:2` 硬编码 Windows 路径 C:\work\MAC_10G（共 1 处），CI/自托管 runner 下会失效<br>`sim/run_bs_mi053.ps1:4` 硬编码 Windows 路径 C:\work\MAC_10G（共 1 处），CI/自托管 runner 下会失效<br>`sim/run_impl_mi051.tcl:13` 硬编码 Windows 路径 C:\work\MAC_10G（共 4 处），CI/自托管 runner 下会失效<br>`sim/run_impl_mi053.tcl:8` 硬编码 Windows 路径 C:\work\MAC_10G（共 4 处），CI/自托管 runner 下会失效<br>… 其余 30 项 |

### 说明

- sim/logs/*.log 为 .gitignore 显式保留（N-06），不计入构建产物失败。

### 构建产物按规则分布

| 规则 | 数量 |
|---|---|
| `root-text-output` | 12 |
| `sim-text-output` | 20 |
| `temp-source` | 6 |
| `vivado-checkpoint` | 228 |
| `vivado-journal` | 167 |
| `vivado-log` | 510 |
| `vivado-project` | 1173 |
| `vivado-report` | 211 |
| `xsim-waveform` | 139 |

### 硬编码路径文件（前 15 个）

| 类型 | 文件 | 处数 | 首次行 |
|---|---|---|---|
| `hardcoded-path-script` | `rtl/pma/pma_gtys_wrapper.xdc` | 3 | 6 |
| `hardcoded-path-script` | `sim/cdc_check.tcl` | 7 | 7 |
| `hardcoded-path-script` | `sim/check_mi058c2_detail.tcl` | 2 | 2 |
| `hardcoded-path-script` | `sim/check_param_consistency_mi063e.ps1` | 4 | 8 |
| `hardcoded-path-script` | `sim/run_bs_mi053.bat` | 1 | 2 |
| `hardcoded-path-script` | `sim/run_bs_mi053.ps1` | 1 | 4 |
| `hardcoded-path-script` | `sim/run_impl_mi051.tcl` | 4 | 13 |
| `hardcoded-path-script` | `sim/run_impl_mi053.tcl` | 4 | 8 |
| `hardcoded-path-script` | `sim/run_impl_mi057.tcl` | 4 | 10 |
| `hardcoded-path-script` | `sim/run_lint_check.tcl` | 4 | 17 |
| `hardcoded-path-script` | `sim/run_regression_mi059b.ps1` | 2 | 6 |
| `hardcoded-path-script` | `sim/run_sim_mi056.tcl` | 1 | 3 |
| `hardcoded-path-script` | `sim/run_sim_mi056_vivado.tcl` | 4 | 8 |
| `hardcoded-path-script` | `sim/run_sim_mi058.ps1` | 4 | 5 |
| `hardcoded-path-script` | `sim/run_sim_mi058_vivado.tcl` | 4 | 9 |
| … | 其余 58 个文件 | | |

## 3. param_consistency — 关键参数一致性（RTL / docs / 约束）

| 统计项 | 值 |
|---|---|
| params | 19 |
| params_failed | 0 |
| sources | 52 |
| sources_matched | 52 |
| sources_missing | 0 |
| value_mismatches | 0 |

### 失败类别

无失败项。

### 说明

- 清单期望值以 RTL 实际取值为基准；doc 不匹配代表文档需整改，本阶段不修改 docs。

### 参数核对明细

| 参数 | 期望值 | RTL 实测 | 文档实测 | 结论 |
|---|---|---|---|---|
| `XGMII_DATA_WIDTH` | 64 bit | 64 bit | 64 bit | PASS |
| `XGMII_CTRL_WIDTH` | 8 bit | 8 bit | 8 bit | PASS |
| `TX_FIFO_DEPTH` | 8192 条目 | 8192 条目 | 8192 条目 | PASS |
| `RX_FIFO_DEPTH` | 16384 条目 | 16384 条目 | 16384 条目 | PASS |
| `CDC_FIFO_WIDTH` | 73 bit | 73 bit | 73 bit | PASS |
| `TEMP_ALARM_C` | 85 °C | 85 °C | 85 °C | PASS |
| `TEMP_CRIT_C` | 95 °C | 95 °C | 95 °C | PASS |
| `TEMP_RECOVER_C` | 75 °C | 75 °C | 75 °C | PASS |
| `WNS_TARGET_NS` | 0 ns | — | 0 ns | PASS |
| `WHS_TARGET_NS` | 0.2 ns | 0.2 ns | 0.2 ns | PASS |
| `CRC32_POLY` | 0xEDB88320 | 0xEDB88320 | 0xEDB88320 | PASS |
| `CRC32_MAGIC` | 0xC704DD7B | 0xC704DD7B | 0xC704DD7B | PASS |
| `ELASTIC_FIFO_DEPTH` | 32 条目 | 32 条目 | 32 条目 | PASS |
| `GEARBOX_TX_FIFO_DEPTH` | 16 条目 | 16 条目 | 16 条目 | PASS |
| `GEARBOX_RX_FIFO_DEPTH` | 33 条目 | 33 条目 | 33 条目 | PASS |
| `XGMII_CLOCK_PERIOD_NS` | 6.4 ns | 6.4 ns | 6.4 ns | PASS |
| `PCS_CLOCK_PERIOD_NS` | 3.103 ns | 3.103 ns | 3.103 ns | PASS |
| `VLAN_TPID` | 0x00008100 | 0x00008100 | 0x00008100 | PASS |
| `VLAN_TAG_BYTES` | 4 字节 | 4 字节 | 4 字节 | PASS |

## 4. doc_traceability — 文档可追溯性（RTM / DD 章节 / TOE 声明）

| 统计项 | 值 |
|---|---|
| dd_headings | 196 |
| dd_refs | 186 |
| dd_refs_missing | 6 |
| rtl_toe_modules | 0 |
| rtm_ids | 40 |
| rtm_ids_missing_in_prd | 15 |
| toe_claims | 36 |

### 失败类别

| 类别 | 数量 | 典型明细 |
|---|---|---|
| `dd-section-missing` | 6 | `docs/GJB_Review_TR-2026-004/Role_PM_QM_DOC_TR-2026-004.md:132` 引用 DD §2681，但 Detailed_Design.md 无该编号章节<br>`docs/GJB_Review_TR-2026-004/Role_PM_QM_DOC_TR-2026-004.md:185` 引用 DD §2681，但 Detailed_Design.md 无该编号章节<br>`docs/GJB_Review_TR-2026-004/Role_PM_QM_DOC_TR-2026-004.md:211` 引用 DD §2726，但 Detailed_Design.md 无该编号章节<br>`docs/Remediation_Plan_TR-10G-MAC-2026-005.md:57` 引用 DD §4303，但 Detailed_Design.md 无该编号章节<br>`docs/Review_Report.md:150` 引用 DD §7.4.3.2，但 Detailed_Design.md 无该编号章节<br>`docs/Review_Report.md:152` 引用 DD §7.4.4.1，但 Detailed_Design.md 无该编号章节 |
| `rtm-id-missing-in-prd` | 15 | `docs/RTM_10G_MAC_2026-002.md:158` RTM 需求 I-001 在 PRD 中不存在（可能 ID 错位或需求未定义）<br>`docs/RTM_10G_MAC_2026-002.md:159` RTM 需求 I-002 在 PRD 中不存在（可能 ID 错位或需求未定义）<br>`docs/RTM_10G_MAC_2026-002.md:160` RTM 需求 I-003 在 PRD 中不存在（可能 ID 错位或需求未定义）<br>`docs/RTM_10G_MAC_2026-002.md:161` RTM 需求 I-004 在 PRD 中不存在（可能 ID 错位或需求未定义）<br>`docs/RTM_10G_MAC_2026-002.md:110` RTM 需求 P-001 在 PRD 中不存在（可能 ID 错位或需求未定义）<br>`docs/RTM_10G_MAC_2026-002.md:111` RTM 需求 P-002 在 PRD 中不存在（可能 ID 错位或需求未定义）<br>`docs/RTM_10G_MAC_2026-002.md:112` RTM 需求 P-003 在 PRD 中不存在（可能 ID 错位或需求未定义）<br>`docs/RTM_10G_MAC_2026-002.md:113` RTM 需求 P-004 在 PRD 中不存在（可能 ID 错位或需求未定义）<br>… 其余 7 项 |
| `toe-claim-without-rtl` | 36 | `docs/PRD_10G_MAC_IP.md:17` 文档声明 TOE/TCP/UDP 协议栈能力，但 rtl/ 中无对应模块（现状仅 MAC 数据通路）：- **产品名称**: 10G 以太网 MAC + TCP/UDP/IP 协议栈 FPGA IP 核<br>`docs/PRD_10G_MAC_IP.md:19` 文档声明 TOE/TCP/UDP 协议栈能力，但 rtl/ 中无对应模块（现状仅 MAC 数据通路）：- **产品代号**: MAC-10G-TOE-001<br>`docs/PRD_10G_MAC_IP.md:23` 文档声明 TOE/TCP/UDP 协议栈能力，但 rtl/ 中无对应模块（现状仅 MAC 数据通路）：MAC_10G 是一款基于 FPGA 实现的**万兆以太网媒体访问控制（MAC）+ TCP/UDP/IP 协议栈硬化 IP 核**，提供从物理层适配（10GBASE-R PCS/PMA 或 USXGMII）到传输...<br>`docs/PRD_10G_MAC_IP.md:33` 文档声明 TOE/TCP/UDP 协议栈能力，但 rtl/ 中无对应模块（现状仅 MAC 数据通路）：\| **FPGA 智能网卡（SmartNIC）** \| 硬件 TCP/UDP 卸载，释放主机 CPU 资源 \|<br>`docs/PRD_10G_MAC_IP.md:77` 文档声明 TOE/TCP/UDP 协议栈能力，但 rtl/ 中无对应模块（现状仅 MAC 数据通路）：\| **架构设计** \| L1→L2→L3→L4 分层架构、双子系统（MAC + TCP/IP）架构 \| 直接复用架构，升级模块 \|<br>`docs/PRD_10G_MAC_IP.md:414` 文档声明 TOE/TCP/UDP 协议栈能力，但 rtl/ 中无对应模块（现状仅 MAC 数据通路）：\| **TCP TOE 延迟** \| — \| ≤ 2 μs \| TCP 校验和计算 + 帧组包延迟（156.25MHz 下） \|<br>`docs/PRD_10G_MAC_IP.md:734` 文档声明 TOE/TCP/UDP 协议栈能力，但 rtl/ 中无对应模块（现状仅 MAC 数据通路）：- C-001.1: AXI4-Lite 寄存器地址空间映射保持 MAC 子系统从 0x0000 开始、TCP/IP 子系统从 0x8000 开始的布局<br>`docs/PRD_10G_MAC_IP.md:797` 文档声明 TOE/TCP/UDP 协议栈能力，但 rtl/ 中无对应模块（现状仅 MAC 数据通路）：\| **MAC_10G TOE IP** \| 自定义 IP \| 本项目开发产物 \|<br>… 其余 28 项 |

### 说明

- 扫描 PRD/HLD 的 TOE/协议栈声明；rtl/ 无 TCP/UDP/IP 模块。User_Manual 与 Integration_Guide 未声明 TOE，故未纳入。
- DD 章节号存在重复编号（如上篇 §9/§10 与下篇 §9/§10），本检查只校验编号是否存在，不校验引用语义。

### RTM 需求 ID 未在 PRD 中找到

| 需求 ID | RTM 行号 |
|---|---|
| I-001 | 158 |
| I-002 | 159 |
| I-003 | 160 |
| I-004 | 161 |
| P-001 | 110 |
| P-002 | 111 |
| P-003 | 112 |
| P-004 | 113 |
| P-005 | 114 |
| R-005 | 126 |
| R-006 | 127 |
| R-007 | 128 |
| R-008 | 129 |
| S-003 | 139 |
| S-004 | 140 |

### 引用的 DD 章节不存在

| 文档:行号 | 引用章节 |
|---|---|
| `docs/GJB_Review_TR-2026-004/Role_PM_QM_DOC_TR-2026-004.md:132` | §2681 |
| `docs/GJB_Review_TR-2026-004/Role_PM_QM_DOC_TR-2026-004.md:185` | §2681 |
| `docs/GJB_Review_TR-2026-004/Role_PM_QM_DOC_TR-2026-004.md:211` | §2726 |
| `docs/Remediation_Plan_TR-10G-MAC-2026-005.md:57` | §4303 |
| `docs/Review_Report.md:150` | §7.4.3.2 |
| `docs/Review_Report.md:152` | §7.4.4.1 |

### TOE 声明但 RTL 无实现

共 36 处声明（PRD / HLD），`rtl/` 中无 TCP/UDP/IP 模块。

| 文档:行号 | 声明摘录 |
|---|---|
| `docs/PRD_10G_MAC_IP.md:17` | - **产品名称**: 10G 以太网 MAC + TCP/UDP/IP 协议栈 FPGA IP 核 |
| `docs/PRD_10G_MAC_IP.md:19` | - **产品代号**: MAC-10G-TOE-001 |
| `docs/PRD_10G_MAC_IP.md:23` | MAC_10G 是一款基于 FPGA 实现的**万兆以太网媒体访问控制（MAC）+ TCP/UDP/IP 协议栈硬化 IP 核**，提供从物理层适配（10GBASE-R PCS/PMA 或 USXGMII）到传输层（TCP/UDP）的完整网络协议硬件卸载能力。该 IP 核面向军用嵌入式网络通信场景，满足国军标（G... |
| `docs/PRD_10G_MAC_IP.md:33` | \| **FPGA 智能网卡（SmartNIC）** \| 硬件 TCP/UDP 卸载，释放主机 CPU 资源 \| |
| `docs/PRD_10G_MAC_IP.md:77` | \| **架构设计** \| L1→L2→L3→L4 分层架构、双子系统（MAC + TCP/IP）架构 \| 直接复用架构，升级模块 \| |
| `docs/PRD_10G_MAC_IP.md:414` | \| **TCP TOE 延迟** \| — \| ≤ 2 μs \| TCP 校验和计算 + 帧组包延迟（156.25MHz 下） \| |
| `docs/PRD_10G_MAC_IP.md:734` | - C-001.1: AXI4-Lite 寄存器地址空间映射保持 MAC 子系统从 0x0000 开始、TCP/IP 子系统从 0x8000 开始的布局 |
| `docs/PRD_10G_MAC_IP.md:797` | \| **MAC_10G TOE IP** \| 自定义 IP \| 本项目开发产物 \| |
| `docs/PRD_10G_MAC_IP.md:822` | \| AC-007 \| TCP 协议栈 \| RFC 9293 状态机全状态遍历、RTO/拥塞控制功能 \| 仿真（TCP 发包器） \| |
| `docs/PRD_10G_MAC_IP.md:1012` | \| **TOE** \| TCP Offload Engine \| TCP 卸载引擎 \| |
| `docs/High_Level_Design.md:57` | MAC_10G 概要设计的核心目标是在继承 MAC_1G（V7 基线，2026-08-05）成熟架构的基础上，通过数据通路位宽扩展（8-bit→64-bit）、时钟域升级（125MHz→156.25MHz）、物理层接口替代（RGMII→XGMII/USXGMII）、模块化复用策略，实现满足国军标 GJB 2786... |
| `docs/High_Level_Design.md:65` | \| 协议栈复用 \| TCP TOE 核心状态机直接复用 \| RFC 9293 状态机与速率无关，连接数从 16→64 \| |
| `docs/High_Level_Design.md:88` | \| **L3/L4 协议栈** \| ARP/ICMP/IPv4 引擎、TCP TOE（64 连接）、UDP 引擎 \| 概要设计（复用策略+扩展方案） \| |
| `docs/High_Level_Design.md:110` | \| §2 系统架构 \| 双子系统架构（MAC+TCP/IP） \| F-001 \| 继承 1G 分层架构 \| |
| `docs/High_Level_Design.md:121` | \| §3 模块层次 \| tcp_toe (扩展) \| PRD §3 TCP 协议栈 \| 连接数 16→64 \| |
| `docs/High_Level_Design.md:171` | \| **TOE** \| TCP Offload Engine \| TCP 硬件卸载引擎 \| |
| `docs/High_Level_Design.md:268` | │                     TCP/IP Subsystem (AXI-Stream 连接)                            │ |
| `docs/High_Level_Design.md:270` | │  │ tcp_udp_ip.sv / l3_stack.sv (复用 1G 协议栈核心)              │                │ |
| `docs/High_Level_Design.md:276` | │  │  │ tcp_toe.sv (核心状态机复用, 连接数 16→64) │               │                │ |
| `docs/High_Level_Design.md:300` | \| **TCP 连接数** \| 16 \| 64 \| **扩展** \| tcp_toe per-conn 数组化 \| |
| `docs/High_Level_Design.md:315` | \| **TCP/IP 协议栈子系统** \| tcp_udp_ip.sv / l3_stack.sv \| L3 ARP/ICMP/IPv4 + L4 TCP/UDP 协议处理 \| s_axi_aclk (数据路径经 CDC 后由 xgmii_clk 域处理) \| 复用 1G 核心状态机，连接数 16→64 \| |
| `docs/High_Level_Design.md:330` | │ PHY/SerDes│                     │ TCP/IP   │ |
| `docs/High_Level_Design.md:438` | └── [TCP/IP 协议栈 — AXI-Stream 连接] |
| `docs/High_Level_Design.md:439` | ├── tcp_udp_ip (顶层)                          [修改] 位宽适配+连接数 |
| `docs/High_Level_Design.md:440` | │   └── l3_stack                                [修改] 位宽适配 |
| … | 其余 11 项 |

## 5. 结论

- 门禁实测失败共 **2596** 项：该结果是**未通过**，不得作为放行依据，也不得以“预期基线”表述豁免。
- `static-checks` 在 GitHub 上显示失败（红色）属真实门禁失败；在 finding 清零或经批准的allowlist/偏差登记前，不得判定通过。
- 整改应逐类消除 finding（构建产物 `git rm --cached`、硬编码路径参数化、文档追溯补齐），每次整改后重跑本报告并保留差值。
- `vivado-regression` 依赖自托管 runner，不影响 `static-checks` 的触发与结果。

## 复跑方式

```bash
python3 ci/run_all.py                                   # 运行全部检查
python3 ci/repo_hygiene.py                             # 单项检查
python3 ci/param_consistency.py
python3 ci/doc_traceability.py
python3 ci/run_all.py --write-baseline                 # 重新生成本报告
```

Workflow YAML 解析校验（需要 PyYAML）：

```bash
python3 -m pip install pyyaml
python3 -c "import yaml; [yaml.safe_load(open(p, encoding='utf-8')) for p in ['.github/workflows/static-checks.yml', '.github/workflows/vivado-regression.yml']]; print('YAML OK')"
```
