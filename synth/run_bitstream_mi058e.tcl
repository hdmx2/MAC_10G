#=============================================================================
# run_bitstream_mi058e.tcl — MI-058-E Bitstream generation on existing routed dcp
# Reuses impl_1 routed checkpoint from run_impl_mi058.tcl run
# Usage: vivado -mode batch -source synth/run_bitstream_mi058e.tcl
#=============================================================================

set routed_dcp "C:/work/MAC_10G/synth/impl_mi058/impl_mi058.runs/impl_1/mac_10g_top_routed.dcp"
set report_dir "C:/work/MAC_10G/synth/reports/synth_verify_mi058e"
set top_module "mac_10g_top"

if {![file exists $routed_dcp]} {
    puts "\[ERROR\] Routed checkpoint not found: $routed_dcp"
    exit 1
}

puts "\[INFO\] Opening routed design: $routed_dcp"
open_checkpoint $routed_dcp

# Downgrade NSTD-1/UCIO-1 (I/O standard/LOC pending PCB pin assignment, non-design-error)
set_property SEVERITY {Warning} [get_drc_checks NSTD-1]
set_property SEVERITY {Warning} [get_drc_checks UCIO-1]
puts "\[INFO\] NSTD-1/UCIO-1 downgraded to Warning (PCB pin assignment pending, MI-052 后续)"

# Re-verify GJB gate metrics on the open design
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts ""
puts "========================================"
puts "  MI-058-E GJB QUALITY GATE (RERUN)"
puts "========================================"
puts "  WNS (setup): $wns ns  (GJB >= 0)"
puts "  WHS (hold) : $whs ns  (GJB >= 0, target >= 0.2)"
puts "========================================"

# Generate bitstream directly on open design
set bitstream_out "${report_dir}/${top_module}.bit"
puts "\[INFO\] Generating bitstream: $bitstream_out"
write_bitstream -force $bitstream_out

if {[file exists $bitstream_out]} {
    puts "\[INFO\] Bitstream generated successfully: $bitstream_out"
    set fsize [file size $bitstream_out]
    puts "\[INFO\] Bitstream size: $fsize bytes"
} else {
    puts "\[ERROR\] Bitstream not generated"
}

close_project
puts "\[INFO\] Done."
