# MI-056 TDD 仿真脚本 — 编译/精化/运行 tb_axi_lite_mi056
# 用法 (WMI 独立进程): vivado -mode batch -source sim/run_sim_mi056.tcl
set proj_root "C:/work/MAC_10G"

# 编译源文件 (xvlog 等价)
exec xvlog -sv "$proj_root/rtl/mac/mac_10g_pkg.sv" \
                "$proj_root/rtl/interface/axi_lite_if.sv" \
                "$proj_root/sim/tb_axi_lite_mi056.sv" \
           -log "$proj_root/sim_xvlog_mi056.log"

# 精化
exec xelab work.tb_axi_lite_mi056 -snapshot sim_mi056 -debug typical \
     -log "$proj_root/sim_xelab_mi056.log"

# 运行仿真
exec xsim sim_mi056 -tclbatch "$proj_root/sim/run_xsim_mi056.tcl"
