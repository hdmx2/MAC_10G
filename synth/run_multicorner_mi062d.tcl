# run_multicorner_mi062d.tcl - MI-062-D: WNS temperature/voltage tolerance analysis
# Based on synth_verify_mi060j routed checkpoint
# Usage: vivado -mode batch -source synth/run_multicorner_mi062d.tcl

set dcp_file "C:/work/MAC_10G/synth/reports/synth_verify_mi060j/mac_10g_top_routed.dcp"
set report_dir "C:/work/MAC_10G/synth/reports/synth_verify_mi060j"

if {![file exists $dcp_file]} {
    puts "ERROR: Checkpoint not found: $dcp_file"
    exit 1
}

puts "\[INFO\] MI-062-D: Opening routed checkpoint..."
open_checkpoint $dcp_file

# Remove hold uncertainty for real margin (same as MI-060-J Phase 2)
set_clock_uncertainty -hold 0 [get_clocks pcs_clk]
set_clock_uncertainty -hold 0 [get_clocks s_axi_aclk]
set_clock_uncertainty -hold 0 [get_clocks xgmii_clk]

puts ""
puts "========================================"
puts "  MI-062-D: Multi-Corner Timing Analysis"
puts "  (GJB 5310: Full temp/voltage tolerance)"
puts "========================================"

# Corner 1: Typical (25C, 0.85V) - baseline
puts "\n--- Corner 1: Typical (25C, Vccint=0.85V) ---"
set_operating_conditions -process typical -temperature 25 -voltage 0.85
report_timing_summary -max_paths 10 -file ${report_dir}/timing_typical_25C.rpt
set wns_typ [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs_typ [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "  WNS: $wns_typ ns  WHS: $whs_typ ns"

# Corner 2: Hot (100C, 0.81V = -5%)
puts "\n--- Corner 2: Hot (100C, Vccint=0.81V -5%) ---"
set_operating_conditions -process slow -temperature 100 -voltage 0.81
report_timing_summary -max_paths 10 -file ${report_dir}/timing_slow_100C.rpt
set wns_hot [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs_hot [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "  WNS: $wns_hot ns  WHS: $whs_hot ns"

# Corner 3: Cold (-40C, 0.89V = +5%)
puts "\n--- Corner 3: Cold (-40C, Vccint=0.89V +5%) ---"
set_operating_conditions -process fast -temperature -40 -voltage 0.89
report_timing_summary -max_paths 10 -file ${report_dir}/timing_fast_minus40C.rpt
set wns_cold [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs_cold [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "  WNS: $wns_cold ns  WHS: $whs_cold ns"

# Corner 4: Worst case (100C, 0.81V slow)
puts "\n--- Corner 4: Worst Setup (100C, Vccint=0.81V slow) ---"
set_operating_conditions -process slow -temperature 100 -voltage 0.81
report_timing_summary -max_paths 10 -file ${report_dir}/timing_worst_setup.rpt
set wns_worst [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs_worst [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "  WNS: $wns_worst ns  WHS: $whs_worst ns"

puts ""
puts "========================================"
puts "  MI-062-D Multi-Corner Summary"
puts "========================================"
puts "  Corner 1 (Typical 25C):   WNS=$wns_typ  WHS=$whs_typ"
puts "  Corner 2 (Hot 100C):      WNS=$wns_hot  WHS=$whs_hot"
puts "  Corner 3 (Cold -40C):     WNS=$wns_cold  WHS=$whs_cold"
puts "  Corner 4 (Worst Setup):   WNS=$wns_worst  WHS=$whs_worst"
puts ""
puts "  Worst-case WNS >= 0: [expr {$wns_worst >= 0 ? "PASS" : "FAIL"}] ($wns_worst ns)"
puts "  Worst-case WHS >= 0.2: [expr {$whs_worst >= 0.2 ? "PASS" : "FAIL"}] ($whs_worst ns)"
set all_pass [expr {$wns_worst >= 0 && $whs_worst >= 0.2}]
puts "  Overall: [expr {$all_pass ? "ALL PASS" : "SOME FAIL"}]"
puts "========================================"

close_checkpoint
puts "\[INFO\] MI-062-D analysis complete."
