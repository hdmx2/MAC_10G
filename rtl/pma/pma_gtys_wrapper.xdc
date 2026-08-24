# ============================================================================
# pma_gtys_wrapper.xdc — GTHE4_CHANNEL Wrapper 时序约束 (MI-052-D)
# CRT-004 整改: 行为模型 → 真实 GTHE4 primitive 约束
# MI-057-B (LL-R-046): GTYE4→GTHE4 (xczu15eg 仅有 GTHE4, 无 GTYE4)
#
# 约束对象: C:\work\MAC_10G\rtl\pma\pma_gtys_wrapper.sv
#           C:\work\MAC_10G\rtl\pma\pma_gtye4_real.sv (含 pma_gthe4_real 模块)
#           C:\work\MAC_10G\rtl\pma\pma_qpll_wrapper.sv
# 目标器件: xczu15eg-ffvb1156-2-i (UltraScale+ Zynq UltraScale+ MPSoC)
# Vivado 版本: 2020.2
#
# 线速率: 10.3125 Gbps
# 参考时钟: 322.265625 MHz
# 用户接口: 32-bit @ 322.265625 MHz
#
# 注: BEHAVIORAL 模式下, 这些约束对行为模型无效但不会报错 (端口不存在)
#     真实 GTHE4 primitive 模式下生效
# ============================================================================

# ── 1. GTY 参考时钟 (差分输入) ─────────────────────────────────────────────
# GTREFCLK 322.265625 MHz, 差分输入, IBUFDS_GTE4 自动推断
# 注: 实际端口名需根据顶层 mac_10g_top.sv 端口名调整
# 此处使用 wrapper 内部 GTREFCLKP/N 端口约束 (如果 wrapper 为顶层)
# 若 wrapper 被 pcs_pma_wrapper/mac_10g_top 例化, 约束应在顶层 xdc 中

# GTY 参考时钟周期约束 (322.265625 MHz ≈ 3.103 ns)
# 注: GTREFCLK 通过 IBUFDS_GTE4 进入, 不需要 create_clock (Vivado 自动推断)
# 若需要显式约束:
# create_clock -name gt_refclk -period 3.103 [get_ports gt_refclk_p_i]

# ── 2. GTY 通道位置约束 ───────────────────────────────────────────────────
# QUAD_X0Y0 (示例, 实际 PCB 设计决定)
# 注: PCB 引脚分配未定, 此处使用示例位置, PCB 设计后需更新
# set_property LOC GTHE4_CHANNEL_X0Y0 [get_cells -hier -filter {NAME =~ *u_gthe4_real/u_gthe4_channel*}]
# set_property LOC GTHE4_COMMON_X0Y0  [get_cells -hier -filter {NAME =~ *u_qpll/u_gthe4_common*}]

# ── 3. 用户时钟约束 (TXUSRCLK2 / RXUSRCLK2) ───────────────────────────────
# TXUSRCLK2 / RXUSRCLK2 由 BUFG_GT 从 TXOUTCLK/RXOUTCLK 生成
# 频率: 322.265625 MHz (周期 3.103 ns)
# Vivado 自动从 GTHE4_CHANNEL 推断 TXOUTCLK/RXOUTCLK 约束
# 若需要显式约束 (推荐):
# create_generated_clock -name txusrclk2 -source [get_pins -hier *u_gthe4_channel/TXOUTCLK] \
#                         -divide_by 1 [get_pins -hier *bufg_gt_txusrclk/O]
# create_generated_clock -name rxusrclk2 -source [get_pins -hier *u_gthe4_channel/RXOUTCLK] \
#                         -divide_by 1 [get_pins -hier *bufg_gt_rxusrclk/O]

# ── 4. 异步时钟组声明 (TXUSRCLK2 与 RXUSRCLK2 异步) ──────────────────────
# TXUSRCLK2 (源自 TX PLL) 与 RXUSRCLK2 (源自 RX CDR) 为异步时钟域
# set_clock_groups -asynchronous \
#     -group [get_clocks txusrclk2] \
#     -group [get_clocks rxusrclk2]

# GTY 参考时钟与用户时钟异步
# set_clock_groups -asynchronous \
#     -group [get_clocks gt_refclk] \
#     -group [get_clocks -include_generated_clocks txusrclk2]

# ── 5. ASYNC_REG 属性 (CDC 同步链) ─────────────────────────────────────────
# rx_data_valid CDC 同步链 (GTY RX 域 → pcs_clk 域)
# RTL 中已标注 (* ASYNC_REG = "TRUE" *), 此处为 XDC 备份约束 (defense-in-depth)
# set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_gthe4_real/rx_data_valid_meta_reg*}]
# set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_gthe4_real/rx_data_valid_sync_reg*}]

# ── 6. False Path: 异步复位与控制信号 ─────────────────────────────────────
# tx_reset_i / rx_reset_i / tx_userrdy_i / rx_userrdy_i 来自 pma_reset_controller (pcs_clk 域)
# 这些信号经 GTHE4 内部同步后使用, 设置 false_path 避免跨域时序违规
# set_false_path -from [get_ports {tx_reset_i rx_reset_i tx_userrdy_i rx_userrdy_i}]
# set_false_path -from [get_pins -hier *pma_reset_controller*/tx_reset*] -to [get_pins -hier *u_gthe4_channel/TXRESET*]
# set_false_path -from [get_pins -hier *pma_reset_controller*/rx_reset*] -to [get_pins -hier *u_gthe4_channel/RXRESET*]

# ── 7. False Path: GTY serial 端口 ─────────────────────────────────────────
# TXP/TXN/RXP/RXN 为模拟差分端口, 不参与数字时序分析
# Vivado 自动处理, 无需显式约束

# ── 8. False Path: loopback_i (慢速 CSR 配置) ──────────────────────────────
# set_false_path -from [get_ports loopback_i]

# ── 9. False Path: tx_charisk_i (RAW 模式固定 0) ────────────────────────────
# 64B/66B 模式下 tx_charisk_i 固定为 0, 不参与时序分析
# set_false_path -from [get_ports tx_charisk_i]

# ── 10. Max Delay: CDC 路径 (备份约束, ASYNC_REG 已处理) ──────────────────
# rx_data_valid_o (GTY RX 域) → rx_valid_o (pcs_clk 域) 2FF 同步链
# set_max_delay -datapath_only -from [get_pins -hier *u_gthe4_channel/RXDATAVALID*] \
#                                -to   [get_cells -hier -filter {NAME =~ *u_gthe4_real/rx_data_valid_meta_reg*}] 3.0

# ============================================================================
# MI-057 (CRT-103): 行为模型约束已禁用 — 使用真实 GTHE4 primitive 模式
# MI-057-B (LL-R-046): GTYE4→GTHE4 (xczu15eg 仅有 GTHE4)
# 原行为模型约束引用 wrapper 级端口, 在顶层综合时产生 20 条 Critical Warning (12-4739)
# 真实 GTHE4 模式下, 时钟/约束由 mac_10g.xdc 统一管理
# ============================================================================

# ── 原行为模型约束 (已禁用, MI-057 CRT-103) ─────────────────────────────
# # create_clock -name clk_322m -period 3.103 [get_ports clk]
# # create_clock -name vclk_322m -period 3.103
# # set_input_delay / set_output_delay / set_false_path — 均引用 wrapper 级端口
# # 在顶层 mac_10g_top 综合时, 这些端口为内部信号, get_ports 返回空 → Critical Warning
# # 真实 GTHE4 模式下, 时钟约束由 mac_10g.xdc 中的 create_clock 管理
