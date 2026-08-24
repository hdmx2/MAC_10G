#=============================================================================
# run_tb_boundary_mi047d.tcl — MI-047-D 边界用例 TB 仿真脚本
# 编译: mac_10g_pkg.sv → rx_engine_10g.sv → tb_rx_boundary_mi047d.sv
# 运行: xsim --runall
#=============================================================================

set work_lib  "xil_defaultlib"
set rtl_dir   "../rtl/mac"
set sim_dir   "."

# 清理
if {[file exists $work_lib]} { file delete -force $work_lib }
if {[file exists xsim.dir]}  { file delete -force xsim.dir }

# 编译: package 优先
exec xvlog --sv -work $work_lib -d XSIM "$rtl_dir/mac_10g_pkg.sv"

# 编译: RX engine RTL
exec xvlog --sv -work $work_lib -d XSIM "$rtl_dir/rx_engine_10g.sv"

# 编译: TB
exec xvlog --sv -work $work_lib -d XSIM "$sim_dir/tb_rx_boundary_mi047d.sv"

# 精化
exec xelab -L $work_lib --debug typical -snapshot tb_rx_boundary_mi047d ${work_lib}.tb_rx_boundary_mi047d

# 仿真
exec xsim tb_rx_boundary_mi047d --runall
