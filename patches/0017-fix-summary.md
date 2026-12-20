# 0017 — VLAN 收尾：剥离后统计长度修正 + 事件计数器暴露

- 分支：`master`（本地提交 `9027505 fix(mac): 修正 VLAN 剥离后的统计长度并暴露计数器`，未推送）
- 补丁：`0017-vlan-stats.patch`（`git format-patch -1`，8 个文件，+326 / −11）
- 前置：`e01859e feat(mac): 实现 VLAN 标签插入与剥离`（0016）

## 1. 改动清单

| 文件 | 改动 |
|---|---|
| `rtl/mac/mac_core_10g.sv` | 新增 `rx_vlan_stripped` 标志 + `rx_frame_len_adj`（帧尾扣 4B）；`stats_block` 字节计数改接修正值；导出 `vlan_ins_evt_o/vlan_strip_evt_o/vlan_short_evt_o` |
| `rtl/mgmt/csr_reg_map.sv` | 新增只读 `VLAN_INS_CNT`(0x648)/`VLAN_STRIP_CNT`(0x64C)/`VLAN_SHORT_CNT`(0x650) |
| `rtl/top/mac_10g_top.sv` | xgmii 域 32 位饱和计数（CLEAR_ALL 清零）；MAC 统计快照打包 13→16 字、握手 416→512bit；CSR 读回接 bank[13..15] |
| `sim/tb_mac_10g.sv` | 新增 TC7：剥离帧 AXI-S 长度/逐字节/`rx_frame_len_adj`/`rx_byte_cnt`/`rx_frame_cnt` |
| `sim/tb_mac_10g_top_integ.sv` | 新增 SC-1b：VLAN 插入后 XGMII 字节 12..15 + payload 顺延 + 三计数器回读 + CLEAR_ALL 归零 |
| `docs/Detailed_Design.md` | 三处寄存器表新增 3 行；新增 §5.2.6（统计口径）与 §5.2.7（Q-in-Q 评估） |
| `docs/User_Manual_10G_MAC_IP.md` | §4.5 新增 3 行 + 快照/清零说明 |
| `ci/params_manifest.py` | 新增 `VLAN_TAG_BYTES=4`（rx_engine 常量 ↔ mac_core 扣减量 ↔ DD 文本） |

## 2. 关键实现

- **统计长度修正（要求 1）**：`rx_engine_10g.rx_frame_len_o` 按 XGMII 实际字节计数
  （含 4B 标签、含 4B FCS）。`mac_core` 用 RX VLAN 级的 `strip_evt` 置位
  `rx_vlan_stripped`，在 `rx_frame_event`（stats 采样同拍）将 `rx_byte_count_i`
  减 4；未剥离帧原样。**FCS 校验顺序不变**（`crc32_chk` 与 `rx_engine` ST_CHECK
  都在剥离级之前）。计数口径仍含 4B FCS（IEEE 帧长定义），本批只扣标签。
  - 时序：`strip_evt` 出现在帧首部，`rx_frame_event`（帧计数边沿）在帧尾，二者
    不会同拍；标志在事件拍仍为 1（该边沿才清零），故 stats 采样到修正值。
- **计数器（要求 2）**：事件脉冲在 `xgmii_clk` 域做 32 位饱和计数，清零沿用
  `stats_clr_all_xgmii`（STATS_CTRL.CLEAR_ALL），**与现有 MAC 统计完全一致**；
  回读复用已有多比特 `cdc_handshake_sync` 快照通道（打包宽度 416→512bit），
  因此读语义与 0x440–0x470 一致：周期快照（≈419 µs）或 STATS_CTRL bit0 软件快照后更新。
- **Q-in-Q 0x88A8（要求 4）**：PRD `F-009.5` 确实要求双标签；但评审 QA-8023-03
  已定为 Minor 并**推迟至 Phase 4**，本批**明确不支持**（0x88A8 原样透传）。
  方案已写入 DD §5.2.7：再串一级同类引擎（TX 先插 S-TAG 后插 C-TAG，RX 先剥外层再
  剥内层）、新增 `VLAN_STCI`/`stag_en`、按层计数、帧长按实际层数 ×4 修正；
  未改动数据通路，避免半实现。

## 3. 验证状态

| 项 | 结果 |
|---|---|
| PySlang `-d XSIM -d BEHAVIORAL`（rtl/*/*.sv + tb_mac_10g + tb_mac_10g_top_integ + tb_vlan_tag_10g） | **0 新增错误**；7 项既有基线（`CSR_ASSERT` 宏形参 3 项 + 4 个 Xilinx 原语 UnknownModule） |
| `python3 ci/run_all.py` | repo_hygiene FAIL 2539、**param_consistency PASS 0**、doc_traceability FAIL 79 → 合计 2618，与 0016 基线一致（新增 `VLAN_TAG_BYTES` 通过） |
| **XSim 仿真** | **未跑**（沙箱无 xsim/iverilog/verilator）。需回 Windows + Vivado 2020.2：`cd sim && make test_mac`（含 TC7）；`cd sim && powershell -ExecutionPolicy Bypass -File run_regression_mi059b.ps1`（含 tb_mac_10g_top_integ 的 SC-1b，该 TB 需 glbl/IOBUF，Makefile 无对应目标） |
| 综合/时序 | 未跑。新增组合路径仅 `rx_frame_len_adj`（16 位减法）+ 3 个 32 位计数器；握手位宽 416→512 会影响该路径布线，需复核 |

## 4. 风险与后续

1. **XSim 未执行**：TC7 / SC-1b 均为可判定用例（带具体期望值与 PASS/FAIL 计数），
   但只能在 Windows 环境确认。SC-1b 依赖 MAC 统计快照握手时序（代码中等待 100 个
   s_axi 周期），若环境更慢可加大等待。
2. **快照延迟**：0x648/0x64C/0x650 是快照值，非实时值；软件读前应触发一次
   STATS_CTRL bit0，否则最多滞后 ~419 µs（已在 User_Manual 4.5 说明）。
3. **FCS 计入**：`rx_byte_cnt` 仍含 4B FCS（历史口径，未改）。若上层要求"纯 payload
   字节数"，需另开任务统一口径（会同时影响 0x454/0x458 与既有统计 baseline）。
4. **0x88A8 Q-in-Q**：不支持，见 DD §5.2.7 方案（PRD F-009.5 未闭环，RTM 需标注
   "Phase 4 待实现"）。
5. **握手位宽**：416→512bit 使 `u_sync_mac_stats` 略增面积/布线压力，功能不变。
