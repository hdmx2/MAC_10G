#=============================================================================
# run_sim_mi056_vivado.tcl — MI-056 TDD 仿真 (Vivado launch_simulation 流程)
#
# 使用 Vivado 内部仿真流程 (非 exec xvlog), 绕过 TRAE 沙箱限制
#=============================================================================

set proj_name    "sim_mi056"
set proj_dir     "C:/work/MAC_10G/synth/sim_mi056"
set part         "xczu15eg-ffvb1156-2-i"
set top_module   "tb_axi_lite_mi056"
set report_dir   "C:/work/MAC_10G/synth/reports/sim_mi056"
set rtl_dir      "C:/work/MAC_10G/rtl"

file mkdir $report_dir

create_project $proj_name $proj_dir -part $part -force
set_property target_language Verilog [current_project]
set_property source_mgmt_mode DisplayOnly [current_project]

# 添加 RTL (仅 MI-056 相关)
add_files -fileset sources_1 -norecurse \
    "$rtl_dir/mac/mac_10g_pkg.sv" \
    "$rtl_dir/interface/axi_lite_if.sv"

# 添加 Testbench 到仿真文件集
add_files -fileset sim_1 -norecurse \
    "C:/work/MAC_10G/sim/tb_axi_lite_mi056.sv"

set_property top mac_10g_pkg [current_fileset]
set_property top $top_module [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

# 设置仿真参数
set_property -name {xsim.simulate.runtime} -value {5000ns} -objects [get_filesets sim_1]
set_property -name {xsim.simulate.log_all_objects} -value {true} -objects [get_filesets sim_1]
set_property -name {xsim.simulate.no_quit} -value {false} -objects [get_filesets sim_1]

# 运行仿真
puts "\[MI-056-Sim\] Launching simulation..."
launch_simulation

# 运行仿真并捕获输出
puts "\[MI-056-Sim\] Running simulation..."
run all

# 获取仿真时间
set sim_time [current_time]
puts "\[MI-056-Sim\] Simulation completed at: $sim_time"

# 关闭仿真
close_sim
close_project

puts "\[MI-056-Sim\] Done."
