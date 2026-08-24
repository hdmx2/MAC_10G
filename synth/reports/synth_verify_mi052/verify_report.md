# MI-052 GTYE4 行为模型替换综合验证报告

**日期**: 2026-08-12
**Vivado 版本**: 2020.2
**�?标器�?**: xczu15eg-ffvb1156-2-i
**顶层模块**: mac_10g_top

## 1. 综合结果

| 项目 | 结果 |
|------|------|
| 综合状�? | synth_design Complete! |
| GTYE4_CHANNEL 实例敡� | 1 |
| GTYE4_COMMON 实例敡� | 1 |

## 2. GTYE4 Primitive 例化验证

�? GTYE4_CHANNEL primitive 已成功例�? (替换行为模型)
  - u_pcs_pma/u_gtys/u_gtye4_real/u_gtye4_channel

�? GTYE4_COMMON primitive 已成功例�? (QPLL0)
  - u_pcs_pma/u_gtys/u_qpll/u_gtye4_common

## 3. 后续步�?��

- PCB 引脚分配 (LOC + IOSTANDARD) 后跑 impl + bitstream
- IBERT 眼图�?描�?�验�?
- 板级�?回测�?
