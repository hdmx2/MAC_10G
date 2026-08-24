#=============================================================================
# run_gjb_review.tcl — GJB 评审专用综合脚本 TR-10G-MAC-2026-002
# 基于 run_vivado.tcl，增加 power/methodology/clock_interaction 报告
# Usage: vivado -mode batch -source synth/run_gjb_review.tcl
#=============================================================================

set project_name "mac_10g_gjb_review"
set project_dir  "C:/work/MAC_10G/synth/${project_name}"
set rtl_root      "C:/work/MAC_10G/rtl"
set constraints_dir "C:/work/MAC_10G/constraints"
set top_module    "mac_10g_top"
set part_number   "xczu15eg-ffvb1156-2-i"
set report_dir    "C:/work/MAC_10G/synth/reports/gjb_review_2026-002"

# Clean up
if {[file exists $project_dir]} {
    file delete -force $project_dir
}

file mkdir $report_dir

#---------------------------------------------------------------------
# Create project
#---------------------------------------------------------------------
create_project -force $project_name $project_dir -part $part_number
set_property target_language Verilog [current_project]
set_property source_mgmt_mode DisplayOnly [current_project]

#---------------------------------------------------------------------
# Add source files (same order as run_vivado.tcl)
#---------------------------------------------------------------------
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

#---------------------------------------------------------------------
# Add constraints
#---------------------------------------------------------------------
set xdc_files [glob -nocomplain ${constraints_dir}/mac_10g.xdc]
if {[llength $xdc_files] > 0} { add_files -fileset constrs_1 $xdc_files }

#---------------------------------------------------------------------
# Synthesis
#---------------------------------------------------------------------
set_property strategy Flow_PerfOptimized_high [get_runs synth_1]

puts "\[GJB\] Launching synth_design for $top_module ..."
set t_start [clock seconds]

synth_design -top $top_module -part $part_number -mode out_of_context

set t_end [clock seconds]
set elapsed [expr {$t_end - $t_start}]
puts "\[GJB\] Synthesis completed in ${elapsed}s"

#---------------------------------------------------------------------
# GJB Review Reports (8 types)
#---------------------------------------------------------------------

# 1. Timing summary (WNS/TNS/WHS/THS + Top 20 paths)
report_timing_summary -max_paths 20 -file ${report_dir}/timing_summary.rpt
puts "\[GJB\] timing_summary.rpt written"

# 2. Clock interaction (CDC paths)
report_clock_interaction -file ${report_dir}/clock_interaction.rpt
puts "\[GJB\] clock_interaction.rpt written"

# 3. CDC report
report_cdc -file ${report_dir}/cdc.rpt
puts "\[GJB\] cdc.rpt written"

# 4. DRC
report_drc -file ${report_dir}/drc.rpt
puts "\[GJB\] drc.rpt written"

# 5. Utilization
report_utilization -file ${report_dir}/utilization.rpt
puts "\[GJB\] utilization.rpt written"

# 6. Power (NEW - not in original run)
report_power -file ${report_dir}/power.rpt
puts "\[GJB\] power.rpt written"

# 7. Methodology (NEW - not in original run)
report_methodology -file ${report_dir}/methodology.rpt
puts "\[GJB\] methodology.rpt written"

# 8. Clocks
report_clocks -file ${report_dir}/clocks.rpt
puts "\[GJB\] clocks.rpt written"

#---------------------------------------------------------------------
# CRITICAL WARNING summary
#---------------------------------------------------------------------
set crit_warns [get_msg_config -count -severity {CRITICAL WARNING}]
set warns [get_msg_config -count -severity {WARNING}]
set errs [get_msg_config -count -severity {ERROR}]
puts "========================================"
puts "  GJB REVIEW SYNTHESIS SUMMARY"
puts "========================================"
puts "  CRITICAL WARNINGs : $crit_warns"
puts "  WARNINGs          : $warns"
puts "  ERRORs            : $errs"

#---------------------------------------------------------------------
# Quick timing check
#---------------------------------------------------------------------
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]

puts "  WNS (setup)       : $wns ns"
puts "  WHS (hold)        : $whs ns"

if {$wns >= 0.0 && $whs >= 0.0} {
    puts "  TIMING STATUS     : PASS"
} else {
    puts "  TIMING STATUS     : FAIL"
}
puts "========================================"

#---------------------------------------------------------------------
# Write summary to file
#---------------------------------------------------------------------
set summary_fp [open "${report_dir}/synthesis_summary.txt" w]
puts $summary_fp "GJB Review Synthesis Summary - TR-10G-MAC-2026-002"
puts $summary_fp "Date: [clock format [clock seconds]]"
puts $summary_fp "Part: $part_number"
puts $summary_fp "Top:  $top_module"
puts $summary_fp ""
puts $summary_fp "CRITICAL WARNINGs : $crit_warns"
puts $summary_fp "WARNINGs          : $warns"
puts $summary_fp "ERRORs            : $errs"
puts $summary_fp "WNS (setup)       : $wns ns"
puts $summary_fp "WHS (hold)        : $whs ns"
close $summary_fp

close_project
puts "\[GJB\] Done. All reports in: $report_dir"
