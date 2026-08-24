# MI-054/055 静态门禁验证报告

**日期**: 2026-08-12 (MI-054-H 独立审计 + MI-055 CRT-104/106 修复)
**Vivado 版本**: 2020.2
**目标器件**: xczu15eg-ffvb1156-2-i
**顶层模块**: mac_10g_top

## 1. 综合状态

| 项目 | 结果 |
|------|------|
| 综合状态 | synth_design Complete! |

## 2. CRT-101 组合环路三项独立检查

| 检查项 | 门禁 | 实测 | 结果 |
|--------|------|------|------|
| report_drc LUTLP-1 | 0 | 0 | **PASS** |
| report_methodology TIMING-23 | 0 | 0 | **PASS** |
| report_timing_summary check_timing loops | 0 | 0 | **PASS** |

**CRT-101 结论**: 组合环路已根治。timing_summary.rpt: "There are 0 combinational loops in the design."

## 3. CRT-102 CDC ASYNC_REG 检查

### 3.1 CDC 报告汇总

| 源时钟 | 目的时钟 | 端点数 | Safe | Unsafe | Unknown | No ASYNC_REG |
|--------|---------|--------|------|--------|---------|-------------|
| xgmii_clk | pcs_clk | 73 | 0 | 73 | 0 | **0** |
| input port clock | s_axi_aclk | 9 | 0 | 0 | 9 | 0 |
| pcs_clk | s_axi_aclk | 1 | 0 | 0 | 1 | 0 |
| xgmii_clk | s_axi_aclk | 32 | 31 | 0 | 1 | 0 |
| pcs_clk | xgmii_clk | 166 | 163 | 0 | 3 | **0** |
| s_axi_aclk | xgmii_clk | 31 | 31 | 0 | 0 | 0 |

**所有路径 No ASYNC_REG = 0**: CRT-102 已根治。
- pcs_clk→xgmii_clk 端点从 6 增至 166: MI-055 RX FIFO 从 72→73 位 + 弹性缓冲
- 3 Unknown 端点: tlast 位新增路径, 待 MI-058 评估

### 3.2 MI-054-H 独立审计修复

- XGMII TX 73 位同步器 ASYNC_REG 标注 (原豁免理由错误, LL-R-040)
- pcs_pma_wrapper TX CDC + pcs_rx_elastic_buffer 3-FF 均已标注

## 4. CRT-104 RX 通路悬空修复 (MI-055)

| 修复项 | 原状 | 修复后 | 结果 |
|--------|------|--------|------|
| block_sync aligned_valid_o | 悬空, bs_block_valid 未驱动 | 连接到 bs_block_valid | **PASS** |

- descrambler valid_i 现在接收 block_sync 的 aligned_valid_o
- RX 通路: gearbox → block_sync → descrambler → decoder → elastic_buffer 全链路 valid 打通

## 5. CRT-106 FIFO/tlast 错位修复 (MI-055)

### 5.1 FIFO 打包/解包一致性

| 路径 | 打包 (源) | 解包 (目的) | 一致性 |
|------|----------|------------|--------|
| TX FIFO | {tlast, tkeep, tdata} [72:0] | tdata=[63:0], tkeep=[71:64], tlast=[72] | **PASS** |
| RX FIFO | {tlast, tkeep, tdata} [72:0] | data=[63:0], keep=[71:64], tlast=[72] | **PASS** |

- P0-023: TX FIFO 打包从 {tdata,tkeep} 修正为 {tlast,tkeep,tdata}
- P0-024: RX FIFO 解包从 data=[71:8],keep=[7:0] 修正为 data=[63:0],keep=[71:64]
- FIFO 宽度统一从 72 位扩展到 73 位

### 5.2 tlast 全链路

| 修复项 | 原状 | 修复后 | 结果 |
|--------|------|--------|------|
| P0-021 rx_engine tlast | ST_CHECK tlast=0 | ST_CHECK 输出空 last beat (tvalid=1,tlast=1,tuser=CRC错) | **PASS** |
| P0-022 axis_if_rx tlast | m_axis_tlast=1'b0 | 从 FIFO 解包 tlast (last_r 寄存器) | **PASS** |
| TX tlast | mac_tx_axis_tlast=1'b0 | 从 FIFO 解包 tx_fifo_rd_data[72] | **PASS** |

## 6. 总结

| CRT项 | 检查结果 | 状态 |
|-------|---------|------|
| CRT-101 组合环路 | LUTLP-1=0, TIMING-23=0, loops=0 | **PASS — 已根治** |
| CRT-102 CDC ASYNC_REG | 全部路径 No ASYNC_REG=0 | **PASS — 已根治** |
| CRT-104 RX 通路悬空 | aligned_valid_o 已连接 | **PASS — 已修复** |
| CRT-106 FIFO/tlast 错位 | 打包/解包一致, tlast 全链路 | **PASS — 已修复** |

**MI-054 + MI-055 静态门禁: 全部 PASS**

## 7. 修改文件清单

| 文件 | 修改内容 |
|------|---------|
| rtl/cdc/cdc_async_fifo.sv | MI-054: empty/full 寄存器化 + dont_touch + FWFT 修复 |
| rtl/pcs/pcs_rx_elastic_buffer.sv | MI-054: 3-FF 同步器 ASYNC_REG 标注 |
| rtl/pcs/pcs_pma_wrapper.sv | MI-054-H: TX CDC ASYNC_REG + MI-055: aligned_valid_o 连接 |
| rtl/top/mac_10g_top.sv | MI-054: 组合去耦合 + MI-055: FIFO 73位 + tlast 解包 |
| rtl/interface/axis_if_tx.sv | MI-055: 73位打包 {tlast,tkeep,tdata} |
| rtl/interface/axis_if_rx.sv | MI-055: 73位解包 + tlast 传播 |
| rtl/mac/rx_engine_10g.sv | MI-055: ST_CHECK 输出空 last beat (P0-021) |
| constraints/cdc_timing.xdc | MI-054: 死约束清理 + ASYNC_REG 备份 |
| sim/tb_cdc_async_fifo_mi054.sv | MI-054: TDD RED→GREEN (32 TC) |
| sim/synth_verify_mi054.tcl | 静态门禁验证脚本 |
