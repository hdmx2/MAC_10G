# P0-02 PCS 64B/66B 码表整改报告

- 日期：2026-12-21
- 仓库：MAC_10G（分析基线 `64b02cc` + 0001–0018 候选树）
- 工作分支：`fix/p0-02-pcs-64b66b`（从候选 HEAD 拉出，未改 master、未推送、未打 tag）
- 补丁：[p0-02-pcs.patch](p0-02-pcs.patch)（SHA256 `b3dbfbcb11f2c5818d67a440cf8d29549eebfbe128333badb7d6d1d3466e4d45`）
- 判定：静态整改完成、静态核对工具 PASS；**仿真/综合/实链全部 NOT RUN，不能声称 PASS**。

---

## 0. 结论摘要

1. 候选树重建成功：基线 `64b02cc` + `0001–0018` 共 **18/18** 个补丁，`git status` 干净。
2. 已修正 `pcs_64b66b_enc/dec` 的 64B/66B 码表：终止块 BTF 按 `/T/` lane0-7 映射、C…C D…D 数据位置、IDLE/错误块语义、`0x4B` 有序集标注；同步修正两个 TB 的期望值（20 + 19 个用例，覆盖全表与非法 txc）；修正 DD/HLD/Phase3 评审结论。
3. 新增 `tools/pcs_64b66b_table_check.py`（纯 Python），解析编码器 `case` 分支与解码器反向映射，对 256 种 txc 逐一比对 802.3 表，运行结果 **enc FAIL=0 / dec FAIL=0 / DEV=1**。
4. **重要：任务书与评审报告 §4.3.1 的码表本身有 4 处事实错误**，若照抄会把正确实现改错。本整改以 IEEE 802.3 Table 49-1 / Figure 49-7 为准，逐条差异见 §3。

---

## 1. 复现与候选树

### 1.1 实际执行

```bash
# 在 /workspace/MAC_10G-lmcd946g（基线 64b02cc 的克隆）上
git checkout -b fix/p0-02-pcs-64b66b
git config user.name "Mac10G FPGA Dev"; git config user.email "fpga-dev@mac10g.local"
git config am.keepcr true          # 关键：补丁引用 CRLF，缺少此项 0001 会失败
for f in patches/000[1-9]-*.patch patches/001[0-8]-*.patch; do git am -q "$f"; done
```

结果：

```
applied=18  commits=18  status=0（干净）  tree=a98f2b070e551c699b482e59117f6c3bd2df1c64
```

### 1.2 两个与 README 不一致的现象（非阻塞，供打包方修正）

| 现象 | 说明 |
|------|------|
| 顺序 `git am` 必须 `--keep-cr` | 补丁引用 CRLF 文件；不带 `--keep-cr`（或 `am.keepcr=true`）时 `0001` 在 `csr_reg_map.sv/intr_ctrl.sv/pcs_64b66b_*.sv` 上失败。README 未提示。 |
| 顺序打 patch 的 tree 不是 `9eb3399a…` | 顺序方式得到 `a98f2b07…`；`0000-all-fullcase.patch` 得到 `9eb3399a…`。逐文件 diff 确认：**源码内容完全一致**，差异仅是 `0000` 额外带入了 `0018-fullcase-regression.patch` 与 `fullcase-report.md` 两个根目录文件。README 的“两种方式文件树完全一致”不准确。 |

### 1.3 环境限制

云端沙箱无 `vivado / iverilog / verilator / verible / slang / yosys / make`，因此本报告中的仿真、综合、时序、实链结论一律为 **NOT RUN**；只做了静态代码审查与纯 Python 核对。

---

## 2. P0-02 根因

原实现存在**系统性 lane 镜像**和**表项错位**：

1. 终止块 BTF 按 lane 反了：`T lane1→0xE1`、`T lane7→0x87`；标准是 `T lane1→0x99`、`T lane7→0xFF`。
2. `txc` 与 C…C D…D 格式对调：`0x03→0x33`、`0x07→0x66`；正确的 txc 是 `0x3F→0x33`、`0x1F→0x66`、`0x0F→0x55`、`0x7F→0x2D`，且数据应放在**高 lane**而不是 payload 低位。
3. 非法 txc 默认映射成 `0xFF`，但 `0xFF` 本身是合法的 `T lane7` 终止块，错误无法被接收端识别。
4. `0x4B` 被当成自定义扩展；实际上它是 Table 49-1 / Figure 49-7 的标准有序集块类型。
5. 解码器完整复刻了上述镜像：`0x87` 解成 T lane7、`0xFF` 当错误块、`0x2D/0x33/0x66/0x55` 数据源位段错误。

> **为什么旧回归没发现**：旧 enc/dec 使用同一套镜像表，内部 loopback 自洽（enc 把 T lane4 编成 0xB4，dec 又把 0xB4 解回 T lane4），因此 `tb_mac_10g_fullchain` 等自环用例可以 PASS；只有与标准对端互通时才暴露。新 TB 用**绝对期望值**（按 Table 49-1）打断这种自洽，`tb_pcs_64b66b_*` 与 `tools/pcs_64b66b_table_check.py` 都能独立发现镜像。

---

## 3. 与任务书 / 评审报告 §4.3.1 的差异（必须复核）

任务书第 1 条中的括注和评审报告 §4.3.1 的表格与 IEEE 标准不符。逐条对照：

| # | 任务书/评审报告说法 | IEEE 802.3 实际 | 依据 |
|---|---------------------|-----------------|------|
| 1 | 数据块 BTF=`0x1E`、payload=`txd_q[65:10]` | **数据块（SH=01）没有 BTF**，64 bit 全部是数据；`0x1E` 是 8 控制字符块（SH=10） | 802.3ae 64b/66b coding update“Code Summary”：`DDDD/DDDD 0 1 D0…D7`；`ZZZZ/ZZZZ 1 0 0x1e…`；Figure 49-7 |
| 2 | IDLE=`0x2D`、payload `0x07` | **IDLE=`0x1E`**；`0x2D` 是 7C+1D | 同上；Figure 49-7 中 `0x1e`=C0…C7、`0x2d`=C0…C6D7 |
| 3 | 7C+1D=`0x07` | **7C+1D=`0x2D`**；`0x07` 是 XGMII /I/ 控制字符值（也是 txc=3C+5D），不是 BTF | Figure 49-7；Table 49-1 控制字符映射 /I/ XGMII=0x07 |
| 4 | 1D+T1=`0xE1`、7D+T7=`0x87` | **T lane0..7 = 0x87/0x99/0xAA/0xB4/0xCC/0xD2/0xE1/0xFF**（1D+T1=`0x99`，7D+T7=`0xFF`） | Figure 49-7：`0x87 T0…`、`0x99 D0T1…`、…、`0xFF …D6T7`；VIAVI R_TYPE：T 类型 BTF 为 0x87/0x99/0xAA/0xB4/0xCC/0xD2/0xE1/0xFF |
| 5 | `0x4B` 若为自定义有序集则标注非标准扩展 | `0x4B` 是**标准有序集块类型**（O0+7D）；非标准的是本设计 `txc=0x01+/O/` 的 XGMII 入口 | Figure 49-7 的 15 个 BTF 列表；802.3ba R_TYPE：C 类型包含 BTF `0x4B`；25G-EPON 亦把 `0x4b` 列为 Figure 49-7 的 BTF |

> 结论：**评审报告 §4.3.1 的表格不能作为整改依据**，建议评审方同步勘误。本整改没有按第 1 条的括注实现，否则会把数据块改成非法控制块、把 IDLE 和终止块全部改错。任务书第 2–5 条（修 TB、修文档、加工具、不碰其他 P0/P1）已全部执行。

### 3.1 本整改采用的 Table 49-1 码表（有效 BTF）

| BTF | 块格式 |
|-----|--------|
| `0x1E` | C0 C1 C2 C3 C4 C5 C6 C7 |
| `0x2D` | C0 C1 C2 C3 C4 C5 C6 D7 |
| `0x33` | C0 C1 C2 C3 C4 C5 D6 D7 |
| `0x66` | C0 C1 C2 C3 C4 D5 D6 D7 |
| `0x55` | C0 C1 C2 C3 D4 D5 D6 D7 |
| `0x78` | S0 D1 D2 D3 D4 D5 D6 D7 |
| `0x4B` | O0 D1 D2 D3 D4 D5 D6 D7 |
| `0x87` | T0 C1 C2 C3 C4 C5 C6 C7 |
| `0x99` | D0 T1 C2 C3 C4 C5 C6 C7 |
| `0xAA` | D0 D1 T2 C3 C4 C5 C6 C7 |
| `0xB4` | D0 D1 D2 T3 C4 C5 C6 C7 |
| `0xCC` | D0 D1 D2 D3 T4 C5 C6 C7 |
| `0xD2` | D0 D1 D2 D3 D4 T5 C6 C7 |
| `0xE1` | D0 D1 D2 D3 D4 D5 T6 C7 |
| `0xFF` | D0 D1 D2 D3 D4 D5 D6 T7 |

数据块：SH=01 + D0..D7，无 BTF。未定义 BTF 按错误块处理。

---

## 4. 改动清单

| 文件 | 关键行（新文件） | 改动 |
|------|------------------|------|
| `rtl/pcs/pcs_64b66b_enc.sv` | 78–91、102–201、357–419、449–465 | 新增 Table 49-1 注释与 `TXC_4C4D/TXC_5C3D/TXC_6C2D/TXC_7C1D/IDLE56`；`casez`→`case`；终止块 T lane0-7→0x87/0x99/0xAA/0xB4/0xCC/0xD2/0xE1/0xFF；C…C D…D 改为 0x0F/0x1F/0x3F/0x7F 且数据放高 lane；`txc=0xFF` 区分 T lane0(0x87)/全 IDLE(0x1E)/非法(0x00)；非法 txc→0x00；SVA/cover 同步 |
| `rtl/pcs/pcs_64b66b_dec.sv` | 111–205、303–365、407–411 | BTF 反向映射按 Table 49-1 重写；`0x87..0xFF`→T lane0-7；`0x2D/0x33/0x66/0x55` 数据源位段改为 `raw[55:48]/[55:40]/[55:32]/[55:24]`；`0x1E` 归 IDLE；`0xFF` 不再当错误块；未定义 BTF→`ctrl_err`；SVA/cover 同步 |
| `sim/tb_pcs_64b66b_enc.sv` | 全文（TC1–TC20） | 期望值按标准重写：数据/起始/IDLE/有序集/T lane0-7/C…C D…D/非法 txc，共 20 组；禁止固化旧表 |
| `sim/tb_pcs_64b66b_dec.sv` | 全文（TC1–TC19） | 反向映射期望值重写，覆盖 15 个 BTF + 非法 BTF + SH 错误 + MIN-DEC-02 握手 |
| `docs/Detailed_Design.md` | 130–166、251–285 | §1.6 编码表、§1.7 要点、§2.5 反向表、§2.6 要点按标准重写 |
| `docs/High_Level_Design.md` | 1660–1687 | §7.4.3.3 块格式表按 Figure 49-7 重写；0x4B 标注标准/入口简化 |
| `docs/Phase3_Review_Report.md` | 61–84 | 编码器/解码器相关 PASS 改为“整改后待复评”，结论改为“整改后待复评” |
| `tools/pcs_64b66b_table_check.py` | 新增（约 300 行） | 解析 RTL case 分支 + 15 个 BTF 解码反向映射，覆盖 256 种 txc |

补丁规模：8 个文件，`+852 / -289`（含新增工具 291 行；以 `git apply --numstat` 为准）。

未触碰：VLAN、TB 超时脚本、`docs/RTM`、构建产物、`dist/`、`patches/`。

---

## 5. 静态校验（已实际运行）

### 5.1 码表核对工具

```bash
python3 tools/pcs_64b66b_table_check.py
```

输出（节选，完整输出见 §5.4）：

```
=== PCS 64B/66B Table Check (IEEE 802.3 Table 49-1 / Figure 49-7) ===
case 分支: 14 个显式 txc + default

0x00   DATA (SH=01)            DATA (SH=01)            OK
0x01   {0x00,0x4B,0x78}        {0x00,0x4B,0x78}        OK
0x0F   {0x55}                  {0x55}                  OK
0x1F   {0x66}                  {0x66}                  OK
0x3F   {0x33}                  {0x33}                  OK
0x7F   {0x2D}                  {0x2D}                  OK
0x80   {0xFF}                  {0xFF}                  OK
0xC0   {0xE1}                  {0xE1}                  OK
0xE0   {0xD2}                  {0xD2}                  OK
0xF0   {0xCC}                  {0xCC}                  OK
0xF8   {0xB4}                  {0xB4}                  OK
0xFC   {0xAA}                  {0xAA}                  OK
0xFE   {0x99}                  {0x99}                  OK
0xFF   {0x00,0x1E,0x87}        {0x00,0x1E,0x87}        OK
other  242 patterns        -> default BTF {0x00}        OK

-- payload lane 位置检查 --
all explicit branches: payload/data lane 赋值与 Table 49-1 一致  [OK]

-- 解码器 BTF -> txc 反向映射检查 --
BTF 0x1E -> 0xFF  OK ... BTF 0xFF -> 0x80  OK   （15/15 OK）

-- 已登记偏差 (不计 FAIL) --
0xF1: 期望 0x4B, 实际 {0x00} — 标准 XGMII 序列有序集模式未实现，本设计用 0x01+/O/

SUMMARY: 256 txc patterns, 14 explicit + 242 default; enc FAIL=0, dec FAIL=0, DEV=1
RESULT: PASS (with registered deviations)
```

退出码 0。

### 5.2 其他静态检查

- `python3 -m py_compile tools/pcs_64b66b_table_check.py`：OK。
- 修改的 4 个 SV 文件 `begin/end`、`case/endcase`、`module/endmodule`、`task/endtask` 计数平衡。
- 独立 Python 模型按 RTL 逻辑复算 20 个编码 TB 用例的 BTF/数据位段：与 TB 期望一致（TC1–TC20）。
- 在**全新候选树副本**上 `git apply --check` + `git apply`：OK，补丁只涉及 8 个预期文件；应用后运行工具仍为 PASS。
- 交叉检查其他 TB：仅 `tb_mac_10g_fullchain` 使用原始块，且只用 `0x1E` IDLE 与 `SH=01` 数据块，语义未变；无其他 TB 依赖旧镜像表。

### 5.3 未运行的检查（NOT RUN）

- XSim 编译/仿真（无 Vivado）
- 综合/实现/时序（无 Vivado）
- 实链互通/误码测试（无硬件）
- 完整回归 `make test_mac`、`sim/run_*.tcl`、`run_regression_mi059b.ps1`

### 5.4 工具完整输出

```
=== PCS 64B/66B Table Check (IEEE 802.3 Table 49-1 / Figure 49-7) ===
RTL      : <repo>/rtl/pcs/pcs_64b66b_enc.sv
case 分支: 14 个显式 txc + default

txc    expected BTF            actual BTF              result
-----  ----------------------  ----------------------  ------
0x00   DATA (SH=01)            DATA (SH=01)            OK
0x01   {0x00,0x4B,0x78}        {0x00,0x4B,0x78}        OK
0x0F   {0x55}                  {0x55}                  OK
0x1F   {0x66}                  {0x66}                  OK
0x3F   {0x33}                  {0x33}                  OK
0x7F   {0x2D}                  {0x2D}                  OK
0x80   {0xFF}                  {0xFF}                  OK
0xC0   {0xE1}                  {0xE1}                  OK
0xE0   {0xD2}                  {0xD2}                  OK
0xF0   {0xCC}                  {0xCC}                  OK
0xF8   {0xB4}                  {0xB4}                  OK
0xFC   {0xAA}                  {0xAA}                  OK
0xFE   {0x99}                  {0x99}                  OK
0xFF   {0x00,0x1E,0x87}        {0x00,0x1E,0x87}        OK
other  242 patterns        -> default BTF {0x00}        OK

-- payload lane 位置检查 --
all explicit branches: payload/data lane 赋值与 Table 49-1 一致  [OK]

-- 解码器 BTF -> txc 反向映射检查 --
BTF 0x1E -> txc 0xFF  实际 0xFF  OK
BTF 0x2D -> txc 0x7F  实际 0x7F  OK
BTF 0x33 -> txc 0x3F  实际 0x3F  OK
BTF 0x4B -> txc 0x01  实际 0x01  OK
BTF 0x55 -> txc 0x0F  实际 0x0F  OK
BTF 0x66 -> txc 0x1F  实际 0x1F  OK
BTF 0x78 -> txc 0x01  实际 0x01  OK
BTF 0x87 -> txc 0xFF  实际 0xFF  OK
BTF 0x99 -> txc 0xFE  实际 0xFE  OK
BTF 0xAA -> txc 0xFC  实际 0xFC  OK
BTF 0xB4 -> txc 0xF8  实际 0xF8  OK
BTF 0xCC -> txc 0xF0  实际 0xF0  OK
BTF 0xD2 -> txc 0xE0  实际 0xE0  OK
BTF 0xE1 -> txc 0xC0  实际 0xC0  OK
BTF 0xFF -> txc 0x80  实际 0x80  OK

-- 已登记偏差 (不计 FAIL) --
0xF1: 期望 0x4B, 实际 {0x00} — 标准 XGMII 序列有序集模式 (lane0=/Q/,
lane1-3=O code, lane4-7=/I/); 本设计用 0x01+/O/ 简化映射产生 0x4B,
未实现 0xF1 入口

SUMMARY: 256 txc patterns, 14 explicit + 242 default; enc FAIL=0, dec FAIL=0, DEV=1
RESULT: PASS (with registered deviations)
```

---

## 6. Windows + Vivado 2020.2 仿真命令与验收点

> 仓库脚本硬编码 `C:/work/MAC_10G`、Makefile 使用 Windows PATH 语义。以下命令在 **Windows cmd/PowerShell + Vivado 2020.2** 下执行；当前沙箱 **NOT RUN**。

### 6.1 单测（推荐，先跑这两个）

```bat
call C:\Xilinx\Vivado\2020.2\settings64.bat
cd /d C:\work\MAC_10G\sim

:: 编码器（建议独立 work 库，避免与历史 xsim.dir 冲突）
xvlog --sv -work pcs02 -d XSIM -d BEHAVIORAL ^
      ..\rtl\mac\mac_10g_pkg.sv ..\rtl\pcs\pcs_64b66b_enc.sv tb_pcs_64b66b_enc.sv
xelab -L pcs02 --debug typical -s tb_pcs_64b66b_enc pcs02.tb_pcs_64b66b_enc
xsim tb_pcs_64b66b_enc --runall | tee xsim_pcs_enc.log

:: 解码器
xvlog --sv -work pcs02 -d XSIM -d BEHAVIORAL ^
      ..\rtl\mac\mac_10g_pkg.sv ..\rtl\pcs\pcs_64b66b_dec.sv tb_pcs_64b66b_dec.sv
xelab -L pcs02 --debug typical -s tb_pcs_64b66b_dec pcs02.tb_pcs_64b66b_dec
xsim tb_pcs_64b66b_dec --runall | tee xsim_pcs_dec.log
```

### 6.2 回归

```bat
cd /d C:\work\MAC_10G\sim
make test_mac
:: 或按仓库既有入口
::   sim\run_*.tcl
::   powershell -ExecutionPolicy Bypass -File sim\run_regression_mi059b.ps1
```

### 6.3 验收点

**tb_pcs_64b66b_enc**

- 日志出现 `RESULT: PASS — ALL TESTS PASSED`，`FAIL=0`。
- TC5：`txc=0xFF, lane0=/T/` → BTF=`0x87`。
- TC6–TC12：`txc=0xFE/0xFC/0xF8/0xF0/0xE0/0xC0/0x80` → BTF=`0x99/0xAA/0xB4/0xCC/0xD2/0xE1/0xFF`，且 D0 起自 block byte1。
- TC13–TC16：`txc=0x0F/0x1F/0x3F/0x7F` → BTF=`0x55/0x66/0x33/0x2D`，数据分别位于 byte4-7 / byte5-7 / byte6-7 / byte7。
- TC17–TC20：非法 txc/字符 → BTF=`0x00`（错误块），SH=10。
- 无 `[SVA-ENC-0x]` 断言失败。

**tb_pcs_64b66b_dec**

- 日志出现 `RESULT: PASS`，`FAIL=0`。
- BTF `0x87/0x99/0xAA/0xB4/0xCC/0xD2/0xE1/0xFF` → `txc=0xFF/0xFE/0xFC/0xF8/0xF0/0xE0/0xC0/0x80`，`/T/` 在 lane0-7。
- BTF `0x55/0x66/0x33/0x2D` → `txc=0x0F/0x1F/0x3F/0x7F`，数据源位段正确。
- BTF `0x00` → `ctrl_err_o=1`；`0xFF` 不再触发 `ctrl_err`。
- 无 `[SVA-DEC-0x]` 断言失败。

**回归/系统**

- `make test_mac` 及全 case 回归无新增 FAIL；PCS/MAC/fullchain 用例 PASS。
- 波形抽查：MAC 尾拍 `txc=0xF0`（4 数据 + T lane4）时，tx block BTF 应为 `0xCC`；RX 侧恢复 `txc=0xF0`、lane4=`0xFD`。
- 实链：与 10GBASE-R 对端互通，`ctrl_err` 不增长、无 errored block；**NOT RUN**。

**综合/时序（可选）**

```bat
cd /d C:\work\MAC_10G
vivado -mode batch -source synth\run_vivado.tcl
```

- 预期：改动仅组合 case 重映射，无新增寄存器/时钟域；资源与时序应与整改前基本一致。**NOT RUN**。

---

## 7. 残余风险与已登记偏差

1. **7-bit 控制码打包**：本设计按 8-bit 字节承载 C 码（/I/=0x07），而 802.3 标准是 7-bit 打包。对全 IDLE、终止块（填充全 0/0x07 且无 /E/、无保留控制码）本实现与标准的比特流在填充位为 0 时等价；但严格 10GBASE-R 实链仍需按 7-bit 打包复核。该问题超出 P0-02（码表）范围，建议单独立项。
2. **0xF1 标准有序集入口未实现**（已登记 DEV）：本设计仍用 `txc=0x01 + /O/` 简化入口产生标准 BTF `0x4B`；标准 XGMII 为 lane0=/Q/、lane1-3=O code、lane4-7=/I/（txc=0xF1）。MAC 当前不产生有序集。
3. **0x1E + /E/**：解码器把 `0x1E` 一律当 IDLE，不检查 payload 中的 /E/ 控制码；外部对端发 0x1E+/E/ 时不会报错。编码器内部已把 0xFF+/E/ 映射为错误块 0x00，内部闭环不受影响；实链误码监测需后续补强。
4. 本报告中的“PASS”仅指**静态码表核对工具**；仿真/综合/实链均为 **NOT RUN**。

---

## 8. 验证状态矩阵

| 项目 | 状态 |
|------|------|
| 候选树 18/18 + 工作区干净 | 已执行，通过 |
| 静态代码审查（位宽/复位/lane/状态机/可综合性） | 已执行 |
| `tools/pcs_64b66b_table_check.py` 256 txc 全表 | 已运行，enc/dec FAIL=0，DEV=1 |
| 补丁在全新候选树 `git apply --check` | 已执行，通过 |
| `tb_pcs_64b66b_enc` XSim | **NOT RUN** |
| `tb_pcs_64b66b_dec` XSim | **NOT RUN** |
| `make test_mac` / 全回归 | **NOT RUN** |
| 综合/实现/时序 | **NOT RUN** |
| 实链互通/误码 | **NOT RUN** |

---

## 9. 交付物

- 补丁：`/trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-remediation/p0-02-pcs.patch`
  SHA256 `b3dbfbcb11f2c5818d67a440cf8d29549eebfbe128333badb7d6d1d3466e4d45`
- 报告：本文件
- 工作分支：`fix/p0-02-pcs-64b66b`（未推送、未打 tag、未改 master）
- 说明：报告与补丁副本放在工作区 `deliverables/p0-02/` 仅供预览，不属于补丁内容；补丁自身只含 §4 的 8 个文件。
