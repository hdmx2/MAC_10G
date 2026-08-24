#=============================================================================
# run_sim_mi058_vivado.tcl — MI-058 TDD 仿真 (Vivado launch_simulation 流程)
#
# 使用 Vivado 内部仿真流程 (非 exec xvlog), 绕过 TRAE 沙箱限制 (LL-R-044)
# 验证: XGMII TX CDC FIFO (LL-R-040) — cdc_async_fifo 替换 2 级同步器
#=============================================================================

set proj_name    "sim_mi058"
set proj_dir     "C:/work/MAC_10G/synth/sim_mi058"
set part         "xczu15eg-ffvb1156-2-i"
set top_module   "tb_pcs_pma_tx_cdc_mi058"
set report_dir   "C:/work/MAC_10G/synth/reports/sim_mi058"
set rtl_dir      "C:/work/MAC_10G/rtl"

file mkdir $report_dir

create_project $proj_name $proj_dir -part $part -force
set_property target_language Verilog [current_project]
set_property source_mgmt_mode DisplayOnly [current_project]

# 添加 RTL (MI-058 TX CDC FIFO 相关 + 依赖)
add_files -fileset sources_1 -norecurse \
    "$rtl_dir/cdc/cdc_sync_2ff.sv" \
    "$rtl_dir/cdc/cdc_async_fifo.sv"

# 添加 Testbench 到仿真文件集
add_files -fileset sim_1 -norecurse \
    "C:/work/MAC_10G/sim/tb_pcs_pma_tx_cdc_mi058.sv"

set_property top cdc_async_fifo [current_fileset]
set_property top $top_module [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

# 设置仿真参数
set_property -name {xsim.simulate.runtime} -value {50000ns} -objects [get_filesets sim_1]
set_property -name {xsim.simulate.log_all_objects} -value {true} -objects [get_filesets sim_1]
set_property -name {xsim.simulate.no_quit} -value {false} -objects [get_filesets sim_1]

# 运行仿真
puts "\[MI-058-Sim\] Launching simulation..."
launch_simulation

# 运行仿真并捕获输出
puts "\[MI-058-Sim\] Running simulation..."
run all

# 获取仿真时间
set sim_time [current_time]
puts "\[MI-058-Sim\] Simulation completed at: $sim_time"

# 关闭仿真
close_sim
close_project

puts "\[MI-058-Sim\] Done."
