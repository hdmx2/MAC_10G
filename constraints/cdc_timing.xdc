#=============================================================================
# cdc_timing.xdc — CDC 跨时钟域时序约束 + ASYNC_REG 备份约束
# 项目: MAC_10G Phase 1
# 对应评审项: N-02, N-04, CRT-002 (CDC ASYNC_REG 标注)
# 修复历史:
#   2026-08-07 — 改为 get_nets 获取内部时钟网络
#   2026-08-12 (MI-042) — 移除 set_clock_groups 避免与 set_max_delay 冲突;
#                新增 ASYNC_REG XDC 备份约束 (defense-in-depth, GJB 7400)
#   2026-08-13 (MI-058-C6) — P1-006/007 状态确认: 死约束已清理 (MI-054);
#                P1-016 确认: MUX 已通过 MI-053 寄存器化 + P1-015 hold uncertainty 缓解
#=============================================================================

#------------------------------------------------------------------------
# 1. 时钟定义 — MI-046 修复: 注释掉过时的内部时钟网络定义
#    原代码使用 get_nets *gtx_clk_out* / *s_axi_aclk_out* 获取 clk_gen
#    输出网络, 但 mac_10g_top 中时钟为顶层输入端口 (xgmii_clk, s_axi_aclk)
#    时钟定义已由 mac_10g.xdc 中的 create_clock 处理
#------------------------------------------------------------------------
# create_clock -period 6.400  -name xgmii_clk [get_nets -hier *gtx_clk_out*]
# create_clock -period 10.000 -name sys_clk   [get_nets -hier *s_axi_aclk_out*]

#------------------------------------------------------------------------
# 2. 异步时钟组声明 — MI-042 修复: 注释掉 set_clock_groups
#    原因: set_clock_groups 优先级高于 set_max_delay, 会覆盖第5节精确的
#          CDC 约束, 导致 set_max_delay -datapath_only 失效
#    改为: 仅使用 set_max_delay -datapath_only (第5节) 进行 CDC 约束
#------------------------------------------------------------------------
# set_clock_groups -asynchronous \
#     -group [get_clocks xgmii_clk] \
#     -group [get_clocks sys_clk]

#------------------------------------------------------------------------
# 3. ASYNC_REG XDC 备份约束 (MI-042, CRT-002)
#    Defense-in-depth: 即使 RTL 中已标注 ASYNC_REG, 在 XDC 中再备份一次,
#    确保综合优化不会丢失属性 (GJB 7400 可靠性要求)
#
#    覆盖范围:
#    a) reset_sync 实例 (3个): u_rst_xgmii, u_rst_pcs, u_rst_s_axi
#       寄存器: sync_ff1, sync_ff2, sync_rst_n_out_r
#       (MI-052-G: u_rst_gt_ref 已移除)
#    b) cdc_sync_2ff 实例 (在 cdc_async_fifo 中, 4个):
#       u_tx_cdc/u_wptr_sync, u_tx_cdc/u_rptr_sync
#       u_rx_cdc/u_wptr_sync, u_rx_cdc/u_rptr_sync
#       寄存器: gen_sync_chain.sync_stage[0..2]
#    c) cdc_handshake_sync 实例 (预留, 未在 top 中实例化)
#------------------------------------------------------------------------

# 3a. reset_sync 同步链寄存器 (4 实例 × 3 寄存器 = 12 个)
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_rst_xgmii/sync_ff1_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_rst_xgmii/sync_ff2_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_rst_xgmii/sync_rst_n_out_r_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_rst_pcs/sync_ff1_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_rst_pcs/sync_ff2_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_rst_pcs/sync_rst_n_out_r_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_rst_s_axi/sync_ff1_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_rst_s_axi/sync_ff2_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_rst_s_axi/sync_rst_n_out_r_reg*}] -quiet
# MI-052-G: u_rst_gt_ref 已移除 (gt_refclk_p 仅允许接 IBUFDS_GTE4, gt_ref_rst_n 未使用)

# 3b. cdc_async_fifo 中的 cdc_sync_2ff 同步链寄存器
#     TX CDC: u_tx_cdc/u_wptr_sync (rd_clk域), u_tx_cdc/u_rptr_sync (wr_clk域)
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_tx_cdc/u_wptr_sync/gen_sync_chain.sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_tx_cdc/u_rptr_sync/gen_sync_chain.sync_stage*reg*}] -quiet
#     RX CDC: u_rx_cdc/u_wptr_sync (rd_clk域), u_rx_cdc/u_rptr_sync (wr_clk域)
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_rx_cdc/u_wptr_sync/gen_sync_chain.sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_rx_cdc/u_rptr_sync/gen_sync_chain.sync_stage*reg*}] -quiet

# 3c. cdc_handshake_sync 中的 cdc_sync_2ff 同步链寄存器
# MI-054 (CRT-102): cdc_handshake_sync 未在 mac_10g_top 中实例化,
#   原 2 处约束引用未实例化模块, 产生 Vivado 12-180 WARNING (死约束)
#   已删除: u_ack_sync, u_req_sync 的 ASYNC_REG 约束
#   如 Phase 2 引入 cdc_handshake_sync, 需恢复此处约束

# 3e. MI-054 / P1-03: pcs_rx_elastic_buffer 3-FF 格雷码同步链 ASYNC_REG 备份
#     wr_ptr_gray (wr_clk/PCS 域) → wr_gray_s1/wr_gray_s2/wr_gray_s3 → gray2bin (rd_clk/xgmii_clk 域)
#     实例层次: u_pcs_pma/u_elastic_buf
#     RTL 已标注 ASYNC_REG, 此处为 XDC 备份 (defense-in-depth, GJB 7400)
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_elastic_buf/wr_gray_s1_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_elastic_buf/wr_gray_s2_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_elastic_buf/wr_gray_s3_reg*}] -quiet

# 3f. MI-058-C1 更新: pcs_pma_wrapper TX CDC 异步 FIFO 内部同步链 ASYNC_REG 备份
#     OLD (MI-054-H): 73 位总线 2 级同步器 (xgmii_txd_s1/s2, ...) — 已替换
#     NEW (MI-058-C1/LL-R-040): cdc_async_fifo (u_tx_cdc) Gray 码指针同步链
#     实例层次: u_pcs_pma/u_tx_cdc/u_wptr_sync (写指针 xgmii→pcs), u_rptr_sync (读指针 pcs→xgmii)
#     RTL 已标注 ASYNC_REG (cdc_sync_2ff: sync_stage 数组), 此处为 XDC 备份 (defense-in-depth, GJB 7400)
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_pcs_pma/u_tx_cdc/u_wptr_sync/*sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_pcs_pma/u_tx_cdc/u_rptr_sync/*sync_stage*reg*}] -quiet

# 3g. MI-058-C2 新增: pma_reset_controller 跨域输入同步器 ASYNC_REG 备份
#     P1-014: tx_resetdone/rx_resetdone/tx_userrdy_done/rx_userrdy_done/block_lock
#     来自 GTHE4 域 (txusrclk2/rxusrclk2), FSM 运行在 pcs_clk 域
#     5 个 cdc_sync_2ff 实例 (3-FF, ASYNC_REG), 实例名: u_sync_*
#     RTL 已标注 ASYNC_REG, 此处为 XDC 备份 (defense-in-depth, GJB 7400)
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_tx_resetdone/*sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_rx_resetdone/*sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_tx_userrdy/*sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_rx_userrdy/*sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_block_lock/*sync_stage*reg*}] -quiet

# 3h. MI-058-C2 新增: pma_gthe4_real RX 数据有效 CDC 同步链 ASYNC_REG 备份
#     P1-012: 同步链从 txusrclk2 改为 rxusrclk2 (数据与有效信号同域)
#     P1-013: 添加异步复位 (rx_reset_i)
#     寄存器: rx_data_valid_meta, rx_data_valid_sync (实例: u_gthe4_real)
#     RTL 已标注 ASYNC_REG, 此处为 XDC 备份 (defense-in-depth, GJB 7400)
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_gthe4_real/rx_data_valid_meta_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_gthe4_real/rx_data_valid_sync_reg*}] -quiet

# 3i. MI-060-J C-B: pma_reset_controller FSM 状态握手 CDC (pcs_clk → s_axi_aclk)
#     替换原 cdc_sync_2ff(N=3) — 多比特并行 2FF 存在 bit-skew, Vivado 标记 Unsafe
#     改用 cdc_handshake_sync(N=3): req/ack 握手 + 2FF 保证多比特原子性
#     实例: u_hs_sync_reset_fsm (mac_10g_top)
#     ASYNC_REG 标注在握手 CDC 内部的 req/ack 2FF 同步链 (cdc_sync_2ff N=1)
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_hs_sync_reset_fsm/u_req_sync/*sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_hs_sync_reset_fsm/u_ack_sync/*sync_stage*reg*}] -quiet

#------------------------------------------------------------------------
# 3j. MI-058-C5 新增: pma_link_monitor rx_valid CDC 同步器 (P1-030)
#     mac_xgmii_rx_valid (xgmii_clk) → pcs_clk, 实例: u_sync_rx_valid_pcs
#------------------------------------------------------------------------
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_rx_valid_pcs/*sync_stage*reg*}] -quiet

#------------------------------------------------------------------------
# 3k. MI-058-C5 新增: PCS/PMA 状态信号 → s_axi_aclk CDC 同步器 (P0-029)
#     block_lock/hi_ber/pcs_ready/pll_locked/tx_resetdone/rx_resetdone/rx_lol
#     link_up: 实例 u_sync_link_up_axi
#     pma_link_down_pulse 脉冲同步器: u_pulse_link_down_axi (toggle + 2FF + 边沿)
#------------------------------------------------------------------------
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_link_up_axi/*sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_block_lock_axi/*sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_hi_ber_axi/*sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_pcs_ready_axi/*sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_pll_locked_axi/*sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_tx_rstdone_axi/*sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_rx_rstdone_axi/*sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_rx_lol_axi/*sync_stage*reg*}] -quiet
# 脉冲同步器 (cdc_pulse_sync): toggle 寄存器 + 同步链
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_pulse_link_down_axi/toggle_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_pulse_link_down_axi/toggle_sync_meta_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_pulse_link_down_axi/toggle_sync_d1_reg*}] -quiet

#------------------------------------------------------------------------
# 3l. MI-058-C5 新增: stats_cdc_bridge 内部脉冲同步器 ASYNC_REG (P1-031)
#     u_valid_pulse_sync: stats_rd_valid (pcs_clk) → s_axi_aclk
#     u_req_pulse_sync:   req_pulse (s_axi_aclk) → pcs_clk
#     地址/数据多比特: 握手协议保证稳定, 用 set_max_delay (见 3m), 不用 2-FF
#------------------------------------------------------------------------
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_stats_cdc_bridge/u_valid_pulse_sync/toggle_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_stats_cdc_bridge/u_valid_pulse_sync/toggle_sync_meta_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_stats_cdc_bridge/u_valid_pulse_sync/toggle_sync_d1_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_stats_cdc_bridge/u_req_pulse_sync/toggle_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_stats_cdc_bridge/u_req_pulse_sync/toggle_sync_meta_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_stats_cdc_bridge/u_req_pulse_sync/toggle_sync_d1_reg*}] -quiet

#------------------------------------------------------------------------
# 3m. MI-058-C5/C6: stats_cdc_bridge 多比特数据路径 CDC 约束 (P1-031)
#     MI-058-C6 修复: 原寄存器级别 set_max_delay 因综合后寄存器名不匹配
#     产生 Vivado 12-180 死约束警告 (P1-006 新增实例)。
#     mac_10g.xdc 第9节已有时钟域级别约束覆盖:
#       set_max_delay -datapath_only -from [get_clocks s_axi_aclk] -to [get_clocks pcs_clk] 5.000
#       set_max_delay -datapath_only -from [get_clocks pcs_clk] -to [get_clocks s_axi_aclk] 5.000
#     握手协议 (cdc_pulse_sync) 保证多比特数据稳定性, 时钟域约束保证最大延迟。
#     此处不再重复寄存器级别约束 (defense-in-depth 由 ASYNC_REG + 时钟域 max_delay 保证)
#------------------------------------------------------------------------
#------------------------------------------------------------------------
# 3m. MI-060-J U-A: 恢复 stats_cdc_bridge 多比特数据路径寄存器级约束
#   问题: 原约束被注释, Vivado 找不到捕获端同步器 → TIMING-9 Unknown
#   方案: 恢复寄存器级 set_max_delay, 显式声明 CDC 路径
#------------------------------------------------------------------------
set_max_delay 5.0 -from [get_cells -hier -filter {NAME =~ *u_stats_cdc_bridge/stats_data_hold_reg*}] \
                   -to   [get_cells -hier -filter {NAME =~ *u_axi_lite_if*s_axi_rdata_reg*}] -datapath_only -quiet
set_max_delay 5.0 -from [get_cells -hier -filter {NAME =~ *u_stats_cdc_bridge/rd_addr_lat_reg*}] \
                   -to   [get_cells -hier -filter {NAME =~ *u_stats_collector/*}] -datapath_only -quiet

#------------------------------------------------------------------------
# 3n. MI-059-C3 / P2-017: MAC 地址/哈希表 CSR(s_axi_aclk) → MAC(xgmii_clk) CDC
#     准静态配置寄存器, 多比特 2-FF (3-FF) 同步, ASYNC_REG 已在 RTL 标注
#     实例: u_sync_mac_addr_xgmii (48-bit), u_sync_hash_table_xgmii (64-bit)
#     时钟域级 max_delay 已由 mac_10g.xdc 第9节 (s_axi_aclk → xgmii_clk 5.0ns) 覆盖
#------------------------------------------------------------------------
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_mac_addr_xgmii/*sync_stage*reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_sync_hash_table_xgmii/*sync_stage*reg*}] -quiet


# 3d. MI-051-B 新增: clock_monitor 中的 2FF 同步链 (clock-as-data CDC)
#     u_clk_monitor 采样 xgmii_clk/pcs_clk 作为数据 (非时钟), 需 ASYNC_REG + false_path
#     同步链: xgmii_d1/d2, pcs_d1/d2 (在 s_axi_aclk 域)
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_clk_monitor/xgmii_d1_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_clk_monitor/xgmii_d2_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_clk_monitor/pcs_d1_reg*}] -quiet
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_clk_monitor/pcs_d2_reg*}] -quiet

#------------------------------------------------------------------------
# 4. AS-02: cdc_handshake_sync dst_data 跨时钟域组合路径约束
# MI-054 (CRT-102): cdc_handshake_sync 未在 mac_10g_top 中实例化,
#   原约束引用 *data_hold_reg* / *dst_data* 产生 Vivado 12-180 WARNING (死约束)
#   已删除。如 Phase 2 引入 cdc_handshake_sync, 需恢复此处约束
#------------------------------------------------------------------------
# set_max_delay -from [get_cells -hier *data_hold_reg*] -to [get_cells -hier *dst_data*] -datapath_only 3.0 -quiet

#------------------------------------------------------------------------
# 5. CDC 跨时钟域最大延迟约束 — MI-051-B 修复: 移至 mac_10g.xdc 第9节
#    原因: cdc_timing.xdc 在 mac_10g.xdc 之前加载 (字母顺序),
#          此处引用 s_axi_aclk/xgmii_clk/pcs_clk 会触发 "No clocks matched"
#          警告, 且 10ns 与 mac_10g.xdc 的 3ns/5ns 冲突
#    CDC 约束已统一在 mac_10g.xdc 第9节管理:
#      - xgmii_clk ↔ pcs_clk: 3.0 ns (TX/RX FIFO)
#      - s_axi_aclk ↔ xgmii_clk: 5.0 ns (AXI ↔ XGMII)
#------------------------------------------------------------------------

#------------------------------------------------------------------------
# 6. CDC 验证提示
#    综合后执行以下命令验证 ASYNC_REG 标注:
#      report_cdc -verbose -file cdc_report.rpt
#    检查项:
#      - 无 "No ASYNC_REG" 违例
#      - 所有 CDC 路径均有同步器 (2FF/3FF)
#      - 无多比特 CDC 无握手警告
#------------------------------------------------------------------------
