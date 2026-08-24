#=============================================================================
# run_tb_mi054.tcl — MI-054 TDD RED→GREEN 仿真脚本
# 编译: cdc_sync_2ff.sv → cdc_async_fifo.sv → tb_cdc_async_fifo_mi054.sv
# 运行: xsim --runall
#=============================================================================

set work_lib  "xil_defaultlib"
set rtl_dir   "../rtl/cdc"
set sim_dir   "."

# 清理
if {[file exists $work_lib]} { file delete -force $work_lib }
if {[file exists xsim.dir]}  { file delete -force xsim.dir }

# 编译: cdc_sync_2ff (cdc_async_fifo 依赖)
exec xvlog --sv -work $work_lib -d XSIM "$rtl_dir/cdc_sync_2ff.sv"

# 编译: cdc_async_fifo (DUT)
exec xvlog --sv -work $work_lib -d XSIM "$rtl_dir/cdc_async_fifo.sv"

# 编译: TB
exec xvlog --sv -work $work_lib -d XSIM "$sim_dir/tb_cdc_async_fifo_mi054.sv"

# 精化
exec xelab -L $work_lib --debug typical -snapshot tb_cdc_async_fifo_mi054 ${work_lib}.tb_cdc_async_fifo_mi054

# 仿真
exec xsim tb_cdc_async_fifo_mi054 --runall
