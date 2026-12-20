# 0015 交付摘要 — RTL 清理与顶层断言修正

日期：2026-12-20　提交：`ead5d60 refactor(rtl): 清理死模块并修正顶层断言`
环境：云端 Linux 沙箱（无 Vivado / XSim）；仓库再次被 re-clone，已用 0001–0014 补丁重建基线。
结论：**静态解析 0 error；param_consistency PASS；XSim 未运行。**

---

## 1 顶层 SVA 修正（`rtl/top/mac_10g_top.sv`）

| 断言 | 行位 | 修正 |
|---|---|---|
| `p_pcs_ready` (AS-07) | L1550-1558 | `pcs_ready_o = pcs_ready_axi`（3-FF 同步），原同拍断言必误报 → 改为 `$rose(pcs_ready) |-> ##[3:6] pcs_ready_o` |
| `p_link_up_stable` (AS-06) | L1541-1549 | `link_up_o = pma_link_up_axi` 属 s_axi 域，原在 `xgmii_clk` 采样 → 改到 `s_axi_aclk / s_axi_rst_n` |
| `p_axi_aw_mutex` (AS-04) | L1523-1531 | 原要求握手后下一拍撤 `awvalid`，误报背靠背写 → 改为 AXI 规则 `awvalid && !awready |-> ##1 awvalid` |
| `p_axi_ar_mutex` (AS-05) | L1534-1540 | 同上（读地址） |

## 2 死模块清理

- 头标 `OBSOLETE (0015)`：[clk_gen.sv](file:///workspace/MAC_10G-eu288ktc/rtl/cdc/clk_gen.sv#L3-L4)、[xgmii_if.sv](file:///workspace/MAC_10G-eu288ktc/rtl/interface/xgmii_if.sv#L3-L4)、[pcs_csr_if.sv](file:///workspace/MAC_10G-eu288ktc/rtl/mgmt/pcs_csr_if.sv#L3-L5)；
  TB：[tb_clk_gen.py](file:///workspace/MAC_10G-eu288ktc/sim/tb_clk_gen.py#L1-L2)、[tb_xgmii_if.py](file:///workspace/MAC_10G-eu288ktc/sim/tb_xgmii_if.py#L1-L2)、[tb_pcs_csr_if.sv](file:///workspace/MAC_10G-eu288ktc/sim/tb_mgmt/tb_pcs_csr_if.sv#L2)。
- 顶层无例化（全仓 grep 确认，仅定义与自身 TB）。
- 编译清单：`synth/run_vivado.tcl:63-71` 对三个 glob 结果用 `lsearch -not` 排除；
  `sim/Makefile` 只通配 `rtl/mac`，本就不含这三个文件（无需改）。
- 回归清单：`sim/run_regression_mi059b.ps1:151-154` 子目录循环跳过 `tb_pcs_csr_if`，并从 L161 的 `$mgmtTbs` 移除；cocotb 的 `tb_clk_gen.py/tb_xgmii_if.py` 未被任何入口引用。

## 3 pkg 参数收敛

`rtl/mac/mac_10g_pkg.sv:15-22` 新增（数值不变）：
```
XGMII_DATA_W = 64, XGMII_CTRL_W = 8,
TX_CDC_FIFO_DEPTH = 8192, RX_CDC_FIFO_DEPTH = 16384
```
- `mac_10g_top.sv`：删除本地 `XGMII_DATA_W/XGMII_CTRL_W` 与模块内重复 `import mac_10g_pkg::*`（L157-160），
  FIFO 实例改用 pkg 常量（L401/L428）。
- `rx_engine_10g.sv:23,27`：`DATA_WIDTH` 默认取 `mac_10g_pkg::XGMII_DATA_W`，
  `CRC_MAGIC` 默认取 `mac_10g_pkg::CRC32_MAGIC`（保留参数可覆盖，TB 覆盖仍可编译）。
- `crc32_chk_10g.sv:31`：`CRC_MAGIC = mac_10g_pkg::CRC32_MAGIC`。
- CI 清单同步：`ci/params_manifest.py` 允许符号名并新增 pkg 源；`ci/param_consistency.py` 增加符号解析。
  结果 **param_consistency PASS / 0 finding**（仍校验 8192/16384/73）。

## 4 顶层头注释实例清单

重写为代码实测值：
- 功能模块 18 类 / **22 个功能实例**（mac_core、pcs_pma、axi_lite、axis×2、fifo×2、csr、mdio、
  intr、stats_collector、stats_cdc_bridge、wdt、thermal、clock_monitor、sec_boot、link_monitor、
  reset_sync×3、cdc_handshake_sync×2）。
- 另有 CDC/时钟原语：`cdc_sync_2ff×29`、`cdc_pulse_sync×8`、`BUFG_GT×2`、`BUFG_GT_SYNC×2`、`IOBUF×1`。
- 合计 **23 类 / 64 个实例**；并注明 `pma_reset_controller` 在 wrapper 内、不在本层；
  删除原注释中并未例化的 `clk_gate_ctrl`。

## 5 `pcs_64b66b_enc.sv` txc=0x03

- L142-144 注释强化：802.3 表 49-1 无 2C+6D 对应 BTF，10GBASE-R 不产生，占位映射保留。
- L425-435 新增 `ifdef XSIM` 不可达断言：
  `xgmii_valid_i |-> xgmii_txc_i != 8'h03`，不改变编码行为。

## 6 静态验证

| 检查 | 结果 |
|---|---|
| PySlang 9.1.0 `-d XSIM -d BEHAVIORAL`，49 个 RTL 文件 | **0 syntax error** |
| PySlang 细化 | 7 项全为基线：`csr_reg_map` 宏展开 3、Xilinx 原语 4（`pma_qpll_wrapper` 2 / `pma_gtye4_real` 1 / `mac_10g_top` 1） |
| `python3 ci/run_all.py` | repo_hygiene 2539 + **param 0 (PASS)** + doc 79 = **2618**（总发现数与基线一致） |
| XSim | **未运行** |

## 7 待 Windows + Vivado 2020.2 验证

1. `xvlog/xelab/xsim` 编译全部 TB：SVA 语法（`##[3:6]`、AXI 稳定性属性）与 `$rose` 行为；
2. 顶层断言不再误报：PCS ready 传播 ≤6 拍、link_up 在 s_axi 域稳定、背靠背 AXI 写不触发 aw/ar 断言；
3. 综合：确认 `run_vivado.tcl` 排除三个死模块后 `get_files` 数量减少 3、无 missing module；
4. enc 的 `a_txc_03_unreachable` 在正常流量下不触发；
5. TB 参数覆盖（`DATA_WIDTH`/`CRC_MAGIC` 覆盖）仍能编译。

## 8 交付物绝对路径

- 补丁：`/trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-handoff/out/0015-rtl-cleanup.patch`
- 本摘要：`/trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-handoff/out/0015-fix-summary.md`
- 工作区副本：`/workspace/MAC_10G-eu288ktc/patches/0015-rtl-cleanup.patch`

分支 `master`（非 detached HEAD），未推送。
