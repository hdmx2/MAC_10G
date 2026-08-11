# ============================================================================
# pma_gtys_wrapper.xdc — GTYE4_CHANNEL Wrapper 时序约束
# WBS-4-B.2  |  Phase 4 Batch 2  |  C-04-05
#
# 约束对象: C:\work\MAC_10G\rtl\pma\pma_gtys_wrapper.sv
# 目标器件: xczu15eg-ffvb1156-2-i
# Vivado 版本: 2020.2
#
# 约束策略: 单时钟域设计（clk @ 322.265 MHz），
#           输入/输出延迟基于虚拟时钟设约束。
# ============================================================================

# ── 主时钟定义 ──
# clk 为 322.265 MHz 主时钟，来自外部 PLL/MMCM
create_clock -name clk_322m -period 3.103 [get_ports clk]

# ── 虚拟时钟（用于 IO 延迟参考） ──
# 虚拟时钟与主时钟同频同相，作为输入/输出延迟的参考端点
create_clock -name vclk_322m -period 3.103

# ── 输入延迟 ──
# 所有输入信号相对于虚拟时钟设置 input_delay
# min/max 值基于 IO 时序预算：Tco_ext(max) / Tco_ext(min) + board_delay

# 复位输入
set_input_delay -clock [get_clocks vclk_322m] -max 0.800 [get_ports rst_n]
set_input_delay -clock [get_clocks vclk_322m] -min 0.200 [get_ports rst_n]

# 复位控制输入
set_input_delay -clock [get_clocks vclk_322m] -max 0.800 [get_ports {tx_reset_i rx_reset_i}]
set_input_delay -clock [get_clocks vclk_322m] -min 0.200 [get_ports {tx_reset_i rx_reset_i}]

# 用户就绪输入
set_input_delay -clock [get_clocks vclk_322m] -max 0.800 [get_ports {tx_userrdy_i rx_userrdy_i}]
set_input_delay -clock [get_clocks vclk_322m] -min 0.200 [get_ports {tx_userrdy_i rx_userrdy_i}]

# TX 数据输入（32-bit 总线）
set_input_delay -clock [get_clocks vclk_322m] -max 0.800 [get_ports tx_data_i[*]]
set_input_delay -clock [get_clocks vclk_322m] -min 0.200 [get_ports tx_data_i[*]]

# TX 数据有效
set_input_delay -clock [get_clocks vclk_322m] -max 0.800 [get_ports tx_valid_i]
set_input_delay -clock [get_clocks vclk_322m] -min 0.200 [get_ports tx_valid_i]

# ── 输出延迟 ──
# 所有输出信号相对于虚拟时钟设置 output_delay
# min/max 值基于下游器件 setup/hold 需求

# TX 就绪输出
set_output_delay -clock [get_clocks vclk_322m] -max 1.200 [get_ports tx_ready_o]
set_output_delay -clock [get_clocks vclk_322m] -min -0.300 [get_ports tx_ready_o]

# RX 数据输出（32-bit 总线）
set_output_delay -clock [get_clocks vclk_322m] -max 1.200 [get_ports rx_data_o[*]]
set_output_delay -clock [get_clocks vclk_322m] -min -0.300 [get_ports rx_data_o[*]]

# RX 数据有效
set_output_delay -clock [get_clocks vclk_322m] -max 1.200 [get_ports rx_valid_o]
set_output_delay -clock [get_clocks vclk_322m] -min -0.300 [get_ports rx_valid_o]

# 复位完成输出
set_output_delay -clock [get_clocks vclk_322m] -max 1.200 [get_ports {tx_resetdone_o rx_resetdone_o}]
set_output_delay -clock [get_clocks vclk_322m] -min -0.300 [get_ports {tx_resetdone_o rx_resetdone_o}]

# PLL 锁定输出
set_output_delay -clock [get_clocks vclk_322m] -max 1.200 [get_ports pll_locked_o]
set_output_delay -clock [get_clocks vclk_322m] -min -0.300 [get_ports pll_locked_o]

# ── 时钟域声明 ──
# 本模块为单时钟域设计，所有逻辑由 clk_322m 驱动
# 异步复位 rst_n 通过内部复位同步器处理，不在此处约束

# ── False Path：异步复位输入 ──
# rst_n 为异步复位，不需时序分析
set_false_path -from [get_ports rst_n]

# ── False Path：异步边界 ──
# tx_reset_i / rx_reset_i / tx_userrdy_i / rx_userrdy_i
# 这些控制信号来自软件 CSR（慢速域），经内部同步后使用
# 设置 false_path 避免异步边界时序违规
set_false_path -from [get_ports {tx_reset_i rx_reset_i tx_userrdy_i rx_userrdy_i}]
