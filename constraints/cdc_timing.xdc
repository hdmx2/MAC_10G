#=============================================================================
# cdc_timing.xdc — CDC 跨时钟域时序约束
# 项目: MAC_10G Phase 1
# 对应评审项: N-02, N-04
# 修复: 2026-08-07 — 改为 get_nets 获取内部时钟网络，避免 get_ports 空集合导致 report_cdc 挂死
#=============================================================================

# 时钟定义 — 使用 get_nets 获取内部生成的时钟网络
# clk_gen 输出：gtx_clk_out (156.25MHz), s_axi_aclk_out (100MHz)
create_clock -period 6.400 -name xgmii_clk [get_nets -hier *gtx_clk_out*]    # 156.25 MHz
create_clock -period 10.000 -name sys_clk   [get_nets -hier *s_axi_aclk_out*] # 100 MHz

# 异步时钟组声明
set_clock_groups -asynchronous -group [get_clocks xgmii_clk] -group [get_clocks sys_clk]

# AS-02: cdc_handshake_sync dst_data 跨时钟域组合路径约束
# 预留约束用于 Phase 2（cdc_handshake_sync 未在 mac_10g_top 中实例化）
set_max_delay -from [get_cells -hier *data_hold_reg*] -to [get_cells -hier *dst_data*] -datapath_only 3.0 -quiet
