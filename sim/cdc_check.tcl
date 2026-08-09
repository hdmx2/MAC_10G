# C-03: cdc_check.tcl — Vivado CDC 检查
# 修复 2026-08-07: 关闭 journal/trace 加速，report_cdc 改为启动 early estimate
enable_beta_device xczu15eg-ffvb1156-2-i
set_param general.maxThreads 4
create_project -in_memory -part xczu15eg-ffvb1156-2-i

add_files [glob C:/work/MAC_10G/rtl/cdc/*.sv]
add_files [glob C:/work/MAC_10G/rtl/interface/*.sv]
add_files [glob C:/work/MAC_10G/rtl/top/*.sv]
set_property file_type SystemVerilog [get_files *.sv]
set_property top mac_10g_top [current_fileset]

if {[file exists C:/work/MAC_10G/constraints/cdc_timing.xdc]} {
    read_xdc C:/work/MAC_10G/constraints/cdc_timing.xdc
    puts "\[C-03\] Loaded cdc_timing.xdc"
}

puts "\[C-03\] Running synth_design..."
synth_design -top mac_10g_top -part xczu15eg-ffvb1156-2-i

puts "\n\[C-03\] Running report_cdc..."
report_cdc -file C:/work/MAC_10G/sim/cdc_report.rpt -severity Critical
report_cdc -severity Critical

puts "\n\[C-03\] Checking CDC constraints..."
puts "  cdc_timing.xdc status: [file exists C:/work/MAC_10G/constraints/cdc_timing.xdc]"

puts "\n\[C-03\] Done."
exit
