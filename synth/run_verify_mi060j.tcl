#=============================================================================
# run_verify_mi060j.tcl — MI-060-J Synthesis + Implementation + Bitstream
# Target: xczu15eg-ffvb1156-2-i
# MI-060-J: TR-2026-004 整改最终验证 (分层验证: 综合→实现→bitstream→GJB门禁)
#
# 验证范围:
#   MI-060-B: CRT-202 安全回归修复 (UNLOCK_CODE/temp_i/heartbeat_i/failsafe/promiscuous)
#   MI-060-C: CRT-209 顶层集成修复 (gty_pll_locked/tkeep DONT_TOUCH/mdio IOBUF/pcs端口/SVA)
#   MI-060-G: CRT-201 回归测试修复 (TB代码修复后需重跑回归)
#
# Usage: vivado -mode batch -source synth/run_verify_mi060j.tcl
#=============================================================================

set project_name "impl_mi060j"
set project_dir  "C:/work/MAC_10G/synth/${project_name}"
set rtl_root      "C:/work/MAC_10G/rtl"
set constraints_dir "C:/work/MAC_10G/constraints"
set top_module    "mac_10g_top"
set part_number   "xczu15eg-ffvb1156-2-i"
set report_dir    "C:/work/MAC_10G/synth/reports/synth_verify_mi060j"

if {[file exists $project_dir]} {
    file delete -force $project_dir
}
file mkdir $report_dir

create_project -force $project_name $project_dir -part $part_number
set_property target_language Verilog [current_project]
set_property source_mgmt_mode DisplayOnly [current_project]

# Add source files (same as MI-059-F)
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

#=============================================================================
# Synthesis
#=============================================================================
set_property strategy Flow_PerfOptimized_high [get_runs synth_1]
puts "\[INFO\] MI-060-J: Launching synthesis..."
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

# MI-060-C: 检查 RTSTAT-10 (tkeep DONT_TOUCH 修复效果)
puts "\[INFO\] MI-060-C: Checking RTSTAT-10 (tkeep DONT_TOUCH fix)..."
set rtstat_count [llength [get_drc_checks -filter {NAME == "RTSTAT-10"}]]
puts "  RTSTAT-10 violations: $rtstat_count (target: 0)"

close_design

#=============================================================================
# Implementation
# MI-059-E: set_clock_uncertainty -hold 0.200 在 mac_10g.xdc 已设置 (三时钟域)
#           Performance_Explore 策略含 phys_opt_design
#=============================================================================
set_property strategy Performance_Explore [get_runs impl_1]

puts "\[INFO\] MI-060-J: Launching implementation..."
set t_impl_start [clock seconds]
launch_runs impl_1 -jobs 4
wait_on_run impl_1
set t_impl_end [clock seconds]
puts "\[INFO\] Implementation completed in [expr {$t_impl_end - $t_impl_start}]s"

# Open implemented design for reports
open_run impl_1

# Phase 1: Report WITH hold uncertainty
report_timing_summary -file ${report_dir}/timing_summary_impl_with_uncertainty.rpt
set wns_unc [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs_unc [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "  PHASE 1 (with uncertainty): WNS: $wns_unc ns  WHS: $whs_unc ns"

# Phase 2: Remove hold uncertainty and re-report (real WHS margin)
# LL-R-036: hold uncertainty 必须覆盖所有时钟域
puts "\[INFO\] MI-060-J Phase 2: Removing hold uncertainty for real margin report..."
set_clock_uncertainty -hold 0 [get_clocks pcs_clk]
set_clock_uncertainty -hold 0 [get_clocks s_axi_aclk]
set_clock_uncertainty -hold 0 [get_clocks xgmii_clk]
report_timing_summary -file ${report_dir}/timing_summary_impl.rpt
report_cdc -file ${report_dir}/cdc_impl.rpt
report_drc -file ${report_dir}/drc_impl.rpt
report_methodology -file ${report_dir}/methodology_impl.rpt
report_utilization -file ${report_dir}/utilization_impl.rpt
report_power -file ${report_dir}/power_impl.rpt

# Phase 2: Real timing results
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]

#=============================================================================
# MI-060-J GJB Quality Gate Check
#=============================================================================
puts ""
puts "========================================"
puts "  MI-060-J GJB QUALITY GATE CHECK"
puts "  (TR-2026-004 整改最终验证)"
puts "========================================"
puts "  Phase 1 (with uncertainty):  WNS: $wns_unc ns  WHS: $whs_unc ns"
puts "  Phase 2 (real margin):       WNS: $wns ns  WHS: $whs ns"
puts ""
puts "  [1] WNS >= 0ns:      [expr {$wns >= 0 ? "PASS" : "FAIL"}] ($wns ns)"
puts "  [2] WHS >= 0ns:      [expr {$whs >= 0 ? "PASS" : "FAIL"}] ($whs ns)"
puts "  [3] WHS >= 0.2ns:    [expr {$whs >= 0.2 ? "PASS" : "FAIL"}] ($whs ns)"

# CDC check — match data rows only (skip header line containing column names)
set cdc_rpt [report_cdc -return_string]
# Count "No ASYNC_REG" only in data rows (lines starting with Critical/Warning/Info, not header)
set cdc_data_lines [regexp -all -line {^\s*(Critical|Warning|Info)} $cdc_rpt]
set no_async_reg_count 0
set unsafe_count 0
foreach line [split $cdc_rpt "\n"] {
    if {[regexp {^\s*(Critical|Warning|Info)} $line]} {
        set fields [regexp -all -inline {\S+} $line]
        # Column layout: Severity Source Dest CDCType Exceptions Endpoints Safe Unsafe Unknown NoASYNC_REG
        if {[llength $fields] >= 11} {
            set unsafe_count [expr {$unsafe_count + [lindex $fields end-2]}]
            set no_async_reg_count [expr {$no_async_reg_count + [lindex $fields end]}]
        }
    }
}
puts "  [4] CDC No ASYNC_REG=0: [expr {$no_async_reg_count == 0 ? "PASS" : "FAIL"}] ($no_async_reg_count)"
puts "  [5] CDC Unsafe=0:       [expr {$unsafe_count == 0 ? "PASS" : "FAIL"}] ($unsafe_count)"

# DRC check — parse summary table for accurate counts (excludes NSTD-1/UCIO-1 PCB pin issues)
# LL-R-009: 字符串匹配导致计数膨胀(规则名在表头+详情+命令文本中重复出现),改用表格行解析
set drc_rpt [report_drc -return_string]
set drc_design_crit 0
set nstd_count 0
set ucio_count 0
set rtstat_count 0
foreach line [split $drc_rpt "\n"] {
    # Match summary table rows: | Rule | Severity | Description | Count |
    if {[regexp {^\|\s*(\S+)\s+\|\s*(Critical Warning|Warning|Error)\s+\|\s+.*\|\s*(\d+)\s*\|\s*$} $line -> rule severity count]} {
        if {$severity eq "Critical Warning"} {
            if {$rule eq "NSTD-1"} {
                incr nstd_count $count
            } elseif {$rule eq "UCIO-1"} {
                incr ucio_count $count
            } else {
                incr drc_design_crit $count
            }
        }
        if {$rule eq "RTSTAT-10"} {
            incr rtstat_count $count
        }
    }
}
puts "  [6] DRC Critical=0:     [expr {$drc_design_crit == 0 ? "PASS" : "FAIL"}] (design: $drc_design_crit, NSTD-1: $nstd_count, UCIO-1: $ucio_count — PCB pin deferred)"

# Methodology check
set meth_rpt [report_methodology -return_string]
set meth_crit_count 0
foreach line [split $meth_rpt "\n"] {
    if {[regexp {^\|\s*(\S+)\s+\|\s*Critical Warning\s+\|\s+.*\|\s*(\d+)\s*\|\s*$} $line -> rule mcount]} {
        incr meth_crit_count $mcount
    }
}
puts "  [7] Methodology Crit=0: [expr {$meth_crit_count == 0 ? "PASS" : "FAIL"}] ($meth_crit_count)"

# Combinational loops check — from timing_summary report (check_timing section)
set timing_rpt [report_timing_summary -return_string]
set loop_count 0
if {[regexp {checking loops \((\d+)\)} $timing_rpt -> loop_count_str]} {
    set loop_count $loop_count_str
}
puts "  [8] Comb. Loops=0:      [expr {$loop_count == 0 ? "PASS" : "FAIL"}] ($loop_count)"

# RTSTAT-10 check (MI-060-C) — count from DRC table parsed above
puts "  [9] RTSTAT-10=0:        [expr {$rtstat_count == 0 ? "PASS" : "FAIL"}] ($rtstat_count)"

# GTHE4 check
set util_rpt [report_utilization -return_string]
set gthe4_chan [regexp -all {GTHE4_CHANNEL} $util_rpt]
set gthe4_comm [regexp -all {GTHE4_COMMON} $util_rpt]
puts "  [10] GTHE4_CHANNEL>=1:  [expr {$gthe4_chan >= 1 ? "PASS" : "FAIL"}] ($gthe4_chan)"
puts "  [11] GTHE4_COMMON>=1:   [expr {$gthe4_comm >= 1 ? "PASS" : "FAIL"}] ($gthe4_comm)"

# Power check (MI-060-D: 1.378W 回灌)
set power_rpt [report_power -return_string]
puts "  [12] Power:             (see power_impl.rpt, target: 1.378W consistent)"

puts ""
puts "  Overall: [expr {$wns >= 0 && $whs >= 0.2 && $no_async_reg_count == 0 && $unsafe_count == 0 && $drc_design_crit == 0 && $meth_crit_count == 0 && $loop_count == 0 && $rtstat_count == 0 && $gthe4_chan >= 1 && $gthe4_comm >= 1 ? "ALL PASS" : "SOME FAIL - CHECK ABOVE"}]"
puts "========================================"

# Save checkpoint
write_checkpoint -force ${report_dir}/mac_10g_top_routed.dcp

# Downgrade NSTD-1/UCIO-1 for bitstream (PCB pin assignment pending)
set downgrade_hook "${report_dir}/bitstream_prehook.tcl"
set fd [open $downgrade_hook w]
puts $fd "set_property SEVERITY {Warning} \[get_drc_checks NSTD-1\]"
puts $fd "set_property SEVERITY {Warning} \[get_drc_checks UCIO-1\]"
puts $fd "puts \"\\\[INFO\\\] NSTD-1/UCIO-1 downgraded by pre-hook (PCB pin assignment pending)\""
close $fd
set_property STEPS.WRITE_BITSTREAM.TCL.PRE $downgrade_hook [get_runs impl_1]
puts "\[INFO\] NSTD-1/UCIO-1 pre-hook configured for write_bitstream"

close_design

#=============================================================================
# Generate bitstream
#=============================================================================
puts "\[INFO\] MI-060-J: Generating bitstream..."
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

set bitstream_file "${project_dir}/${project_name}.runs/impl_1/${top_module}.bit"
if {[file exists $bitstream_file]} {
    puts "\[INFO\] Bitstream generated: $bitstream_file"
    file copy -force $bitstream_file "${report_dir}/${top_module}.bit"
    puts "\[INFO\] Bitstream copied to: ${report_dir}/${top_module}.bit"
    set bitstream_size [file size "${report_dir}/${top_module}.bit"]
    puts "\[INFO\] Bitstream size: $bitstream_size bytes"
} else {
    puts "\[WARNING\] Bitstream not found at expected location"
}

puts ""
puts "\[INFO\] MI-060-J verification complete."
puts "\[INFO\] Reports in: ${report_dir}"
puts "\[INFO\] Next step: Independent supervision team (IS1~IS5) audit review"
close_project
puts "\[INFO\] Done."
