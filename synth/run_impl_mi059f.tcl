#=============================================================================
# run_impl_mi059f.tcl — MI-059-F Synthesis + Implementation + GJB Gate Check
# Target: xczu15eg-ffvb1156-2-i
# MI-059-E: 两阶段 WHS 0.2ns 目标 (复用 MI-053 set_clock_uncertainty -hold 策略)
# Usage: vivado -mode batch -source synth/run_impl_mi059f.tcl
#=============================================================================

set project_name "impl_mi059"
set project_dir  "C:/work/MAC_10G/synth/${project_name}"
set rtl_root      "C:/work/MAC_10G/rtl"
set constraints_dir "C:/work/MAC_10G/constraints"
set top_module    "mac_10g_top"
set part_number   "xczu15eg-ffvb1156-2-i"
set report_dir    "C:/work/MAC_10G/synth/reports/synth_verify_mi059f"

if {[file exists $project_dir]} {
    file delete -force $project_dir
}
file mkdir $report_dir

create_project -force $project_name $project_dir -part $part_number
set_property target_language Verilog [current_project]
set_property source_mgmt_mode DisplayOnly [current_project]

# Add source files
set pkg_files [glob -nocomplain ${rtl_root}/mac/mac_10g_pkg.sv]
if {[llength $pkg_files] > 0} { add_files -fileset sources_1 $pkg_files }
set top_pkg [glob -nocomplain ${rtl_root}/top/mac_10g_pkg.sv]
if {[llength $top_pkg] > 0} { add_files -fileset sources_1 $top_pkg }
set cdc_files [glob -nocomplain ${rtl_root}/cdc/*.sv]
if {[llength $cdc_files] > 0} { add_files -fileset sources_1 $cdc_files }
set if_files [glob -nocomplain ${rtl_root}/interface/*.sv]
if {[llength $if_files] > 0} { add_files -fileset sources_1 $if_files }
set mac_files [glob -nocomplain ${rtl_root}/mac/*.sv]
if {[llength $mac_files] > 0} { add_files -fileset sources_1 $mac_files }
set pcs_files [glob -nocomplain ${rtl_root}/pcs/*.sv]
if {[llength $pcs_files] > 0} { add_files -fileset sources_1 $pcs_files }
set pma_files [glob -nocomplain ${rtl_root}/pma/*.sv]
if {[llength $pma_files] > 0} { add_files -fileset sources_1 $pma_files }
set mgmt_files [glob -nocomplain ${rtl_root}/mgmt/*.sv]
if {[llength $mgmt_files] > 0} { add_files -fileset sources_1 $mgmt_files }
set top_files [glob -nocomplain ${rtl_root}/top/mac_10g_top.sv]
if {[llength $top_files] > 0} { add_files -fileset sources_1 $top_files }
set_property top $top_module [current_fileset]

# Add constraints
set xdc_files [glob -nocomplain ${constraints_dir}/mac_10g.xdc]
if {[llength $xdc_files] > 0} { add_files -fileset constrs_1 $xdc_files }
set cdc_xdc "C:/work/MAC_10G/constraints/cdc_timing.xdc"
if {[file exists $cdc_xdc]} { add_files -fileset constrs_1 $cdc_xdc }

# Synthesis
set_property strategy Flow_PerfOptimized_high [get_runs synth_1]
puts "\[INFO\] Launching synthesis..."
set t_start [clock seconds]
launch_runs synth_1 -jobs 4
wait_on_run synth_1
set t_end [clock seconds]
puts "\[INFO\] Synthesis completed in [expr {$t_end - $t_start}]s"

# Open synthesized design for reports
open_run synth_1
report_timing_summary -file ${report_dir}/timing_summary_synth.rpt
report_cdc -file ${report_dir}/cdc_synth.rpt
report_drc -file ${report_dir}/drc_synth.rpt
report_methodology -file ${report_dir}/methodology_synth.rpt
report_utilization -file ${report_dir}/utilization_synth.rpt

# Quick timing check
set wns_synth [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs_synth [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "  SYNTH WNS: $wns_synth ns  WHS: $whs_synth ns"

close_design

# Implementation
# MI-059-E: set_clock_uncertainty -hold 0.200 在 mac_10g.xdc:217 已设置 (仅 pcs_clk)
#           Performance_Explore 策略含 phys_opt_design, 将因 uncertainty 强制插入 LUT 延迟缓冲
set_property strategy Performance_Explore [get_runs impl_1]

puts "\[INFO\] Launching implementation (with hold uncertainty for LUT buffer insertion)..."
set t_impl_start [clock seconds]
launch_runs impl_1 -jobs 4
wait_on_run impl_1
set t_impl_end [clock seconds]
puts "\[INFO\] Implementation completed in [expr {$t_impl_end - $t_impl_start}]s"

# Open implemented design for reports
open_run impl_1

# Phase 1: Report WITH hold uncertainty (shows tool's hold fix effort)
report_timing_summary -file ${report_dir}/timing_summary_impl_with_uncertainty.rpt
set wns_unc [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs_unc [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "  PHASE 1 (with uncertainty): WNS: $wns_unc ns  WHS: $whs_unc ns"

# MI-059-E Phase 2: Remove hold uncertainty and re-report (shows real WHS margin)
# LL-R-036: set_clock_uncertainty -hold 强制 LUT 延迟缓冲插入, 移除后真实裕量显现
# MI-059-F: 恢复三域 uncertainty 移除 (pcs_clk + s_axi_aclk + xgmii_clk)
puts "\[INFO\] MI-059-E Phase 2: Removing hold uncertainty for real margin report..."
set_clock_uncertainty -hold 0 [get_clocks pcs_clk]
set_clock_uncertainty -hold 0 [get_clocks s_axi_aclk]
set_clock_uncertainty -hold 0 [get_clocks xgmii_clk]
report_timing_summary -file ${report_dir}/timing_summary_impl.rpt
report_cdc -file ${report_dir}/cdc_impl.rpt
report_drc -file ${report_dir}/drc_impl.rpt
report_methodology -file ${report_dir}/methodology_impl.rpt
report_utilization -file ${report_dir}/utilization_impl.rpt
report_power -file ${report_dir}/power_impl.rpt

# Phase 2: Real timing results (without uncertainty)
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]

puts ""
puts "========================================"
puts "  MI-059-F GJB QUALITY GATE CHECK"
puts "========================================"
puts "  Phase 1 (with uncertainty):  WNS: $wns_unc ns  WHS: $whs_unc ns"
puts "  Phase 2 (real margin):       WNS: $wns ns  WHS: $whs ns"
puts "  GJB >= 0ns:    WNS [expr {$wns >= 0 ? "PASS" : "FAIL"}]  WHS [expr {$whs >= 0 ? "PASS" : "FAIL"}]"
puts "  Target >= 0.2ns: WHS [expr {$whs >= 0.2 ? "PASS" : "FAIL"}]"
puts "========================================"

# Save checkpoint before bitstream (with real timing)
write_checkpoint -force ${report_dir}/mac_10g_top_routed.dcp

# Downgrade NSTD-1/UCIO-1 for bitstream generation (PCB pin assignment pending)
set downgrade_hook "${report_dir}/bitstream_prehook.tcl"
set fd [open $downgrade_hook w]
puts $fd "set_property SEVERITY {Warning} \[get_drc_checks NSTD-1\]"
puts $fd "set_property SEVERITY {Warning} \[get_drc_checks UCIO-1\]"
puts $fd "puts \"\\\[INFO\\\] NSTD-1/UCIO-1 downgraded by pre-hook (PCB pin assignment pending)\""
close $fd
set_property STEPS.WRITE_BITSTREAM.TCL.PRE $downgrade_hook [get_runs impl_1]
puts "\[INFO\] NSTD-1/UCIO-1 pre-hook configured for write_bitstream"

close_design

# Generate bitstream
puts "\[INFO\] Generating bitstream..."
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

set bitstream_file "${project_dir}/${project_name}.runs/impl_1/${top_module}.bit"
if {[file exists $bitstream_file]} {
    puts "\[INFO\] Bitstream generated: $bitstream_file"
    file copy -force $bitstream_file "${report_dir}/${top_module}.bit"
    puts "\[INFO\] Bitstream copied to: ${report_dir}/${top_module}.bit"
} else {
    puts "\[WARNING\] Bitstream not found at expected location"
}

puts "\[INFO\] MI-059-F verification complete. Reports in: ${report_dir}"
close_project
puts "\[INFO\] Done."
