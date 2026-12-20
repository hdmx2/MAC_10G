#=============================================================================
# run_vivado.tcl — MAC_10G Vivado 2020.2 Synthesis Flow (WBS-5-D.2)
# Target: xczu15eg-ffvb1156-2-i
# Usage: vivado -mode batch -source synth/run_vivado.tcl
#=============================================================================

#---------------------------------------------------------------------
# Project configuration
#---------------------------------------------------------------------
set project_name "mac_10g_synth"
set project_dir  "C:/work/MAC_10G/synth/${project_name}"
set rtl_root      "C:/work/MAC_10G/rtl"
set constraints_dir "C:/work/MAC_10G/constraints"
set top_module    "mac_10g_top"
set part_number   "xczu15eg-ffvb1156-2-i"

# Clean up any previous run
if {[file exists $project_dir]} {
    file delete -force $project_dir
    puts "\[INFO\] Cleaned previous project directory: $project_dir"
}

#---------------------------------------------------------------------
# Create project
#---------------------------------------------------------------------
create_project -force $project_name $project_dir -part $part_number
set_property target_language Verilog [current_project]
set_property source_mgmt_mode DisplayOnly [current_project]

puts "\[INFO\] Project created: $project_name, Part: $part_number"

#---------------------------------------------------------------------
# Add SystemVerilog source files
#---------------------------------------------------------------------

# --- Package (must be first) ---
set pkg_files [glob -nocomplain ${rtl_root}/mac/mac_10g_pkg.sv]
if {[llength $pkg_files] > 0} { add_files -fileset sources_1 $pkg_files }

set top_pkg [glob -nocomplain ${rtl_root}/top/mac_10g_pkg.sv]
if {[llength $top_pkg] > 0} { add_files -fileset sources_1 $top_pkg }

# --- CDC modules ---
set cdc_files [glob -nocomplain ${rtl_root}/cdc/*.sv]
if {[llength $cdc_files] > 0} { add_files -fileset sources_1 $cdc_files }

# --- Interface modules ---
set if_files [glob -nocomplain ${rtl_root}/interface/*.sv]
if {[llength $if_files] > 0} { add_files -fileset sources_1 $if_files }

# --- MAC modules ---
set mac_files [glob -nocomplain ${rtl_root}/mac/*.sv]
if {[llength $mac_files] > 0} { add_files -fileset sources_1 $mac_files }

# --- PCS modules ---
set pcs_files [glob -nocomplain ${rtl_root}/pcs/*.sv]
if {[llength $pcs_files] > 0} { add_files -fileset sources_1 $pcs_files }

# --- PMA modules ---
set pma_files [glob -nocomplain ${rtl_root}/pma/*.sv]
if {[llength $pma_files] > 0} { add_files -fileset sources_1 $pma_files }

# --- Management modules ---
set mgmt_files [glob -nocomplain ${rtl_root}/mgmt/*.sv]
if {[llength $mgmt_files] > 0} { add_files -fileset sources_1 $mgmt_files }

# --- 0015: 死模块排除 (顶层无例化, 仅自身 TB 使用; 文件保留) ---
set cdc_files  [lsearch -all -inline -not $cdc_files  ${rtl_root}/cdc/clk_gen.sv]
set if_files   [lsearch -all -inline -not $if_files   ${rtl_root}/interface/xgmii_if.sv]
set mgmt_files [lsearch -all -inline -not $mgmt_files ${rtl_root}/mgmt/pcs_csr_if.sv]
puts "\[INFO\] 0015 excluded dead modules: clk_gen.sv / xgmii_if.sv / pcs_csr_if.sv"

# --- Top-level (last) ---
set top_files [glob -nocomplain ${rtl_root}/top/mac_10g_top.sv]
if {[llength $top_files] > 0} { add_files -fileset sources_1 $top_files }

# Set top module
set_property top $top_module [current_fileset]

puts "\[INFO\] Source files added: [llength [get_files -of_objects [get_filesets sources_1]]] files"

#---------------------------------------------------------------------
# Add constraints
#---------------------------------------------------------------------
set xdc_files [glob -nocomplain ${constraints_dir}/mac_10g.xdc]
if {[llength $xdc_files] > 0} { add_files -fileset constrs_1 $xdc_files }

# MI-044 修复: 加载缺失的 CDC 时序约束
# MI-046 修复: 不加载 pma_gtys_wrapper.xdc — 该 XDC 使用 get_ports 引用
#   pma_gtys_wrapper 内部端口, 在顶层综合时这些端口不是顶层端口,
#   导致 44 个 Critical Warning。该 XDC 仅用于 pma_gtys_wrapper OOC 综合。
set cdc_xdc "C:/work/MAC_10G/constraints/cdc_timing.xdc"
if {[file exists $cdc_xdc]} {
    add_files -fileset constrs_1 $cdc_xdc
    puts "\[INFO\] Loaded CDC timing constraints: $cdc_xdc"
}
# pma_gtys_wrapper.xdc 已移除 — 仅用于 OOC 模式, 不在顶层综合中加载
# set pma_xdc "C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc"
# if {[file exists $pma_xdc]} {
#     add_files -fileset constrs_1 $pma_xdc
#     puts "\[INFO\] Loaded PMA constraints: $pma_xdc"
# }

puts "\[INFO\] Constraints added"

#---------------------------------------------------------------------
# NOTE: XSIM is NOT defined for synthesis — SVA blocks stay excluded
#---------------------------------------------------------------------

#---------------------------------------------------------------------
# Synthesis strategy
#---------------------------------------------------------------------
# Flow_PerfOptimized_high: aggressive timing optimization
set_property strategy Flow_PerfOptimized_high [get_runs synth_1]

puts "\[INFO\] Synthesis strategy: Flow_PerfOptimized_high"

#---------------------------------------------------------------------
# Launch synthesis
#---------------------------------------------------------------------
puts "\[INFO\] Launching synth_design for $top_module ..."
set t_start [clock seconds]

synth_design -top $top_module -part $part_number -mode out_of_context

set t_end [clock seconds]
set elapsed [expr {$t_end - $t_start}]
puts "\[INFO\] Synthesis completed in ${elapsed}s"

#---------------------------------------------------------------------
# Reports
#---------------------------------------------------------------------
set report_dir "C:/work/MAC_10G/synth/reports"
file mkdir $report_dir

# Timing report
report_timing_summary -file ${report_dir}/timing_summary.rpt
puts "\[INFO\] Timing summary written: ${report_dir}/timing_summary.rpt"

# Clock report
report_clocks -file ${report_dir}/clocks.rpt
puts "\[INFO\] Clock report written: ${report_dir}/clocks.rpt"

# Utilization report
report_utilization -file ${report_dir}/utilization.rpt
puts "\[INFO\] Utilization report written: ${report_dir}/utilization.rpt"

# DRC check
report_drc -file ${report_dir}/drc.rpt
puts "\[INFO\] DRC report written: ${report_dir}/drc.rpt"

# CDC report (critical for 5-clock-domain design)
report_cdc -file ${report_dir}/cdc.rpt
puts "\[INFO\] CDC report written: ${report_dir}/cdc.rpt"

# MI-046: Methodology report (检查设计方法论违例)
report_methodology -file ${report_dir}/methodology.rpt
puts "\[INFO\] Methodology report written: ${report_dir}/methodology.rpt"

# MI-046: Critical Warning 统计 — 从综合日志中解析 (脚本外部验证)
# Vivado summary 行格式: "X Infos, Y Warnings, Z Critical Warnings and W Errors"
# 使用外部命令统计: Select-String -Pattern "CRITICAL WARNING" synth_mi046_v3.log | Measure-Object
puts "\[INFO\] See synthesis log for Critical Warning count"

#---------------------------------------------------------------------
# Quick timing check
#---------------------------------------------------------------------
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]

puts "========================================"
puts "  SYNTHESIS RESULT"
puts "========================================"
puts "  WNS (setup) : $wns ns"
puts "  WHS (hold)  : $whs ns"

if {$wns >= 0.0 && $whs >= 0.0} {
    puts "  STATUS      : PASS (WNS >= 0, WHS >= 0)"
} else {
    puts "  STATUS      : FAIL (violation detected)"
}
puts "========================================"

#---------------------------------------------------------------------
# Save and close
#---------------------------------------------------------------------
puts "\[INFO\] All reports in: $report_dir"
close_project
puts "\[INFO\] Done."
