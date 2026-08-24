# Open MI-057 synthesized checkpoint to check available transceiver sites
open_checkpoint C:/work/MAC_10G/synth/impl_mi057/impl_mi057.runs/synth_1/mac_10g_top.dcp

# Check available GTHE4 sites
set gth_ch [get_sites -quiet -filter "SITE_TYPE == GTHE4_CHANNEL"]
set gth_cm [get_sites -quiet -filter "SITE_TYPE == GTHE4_COMMON"]
set gty_ch [get_sites -quiet -filter "SITE_TYPE == GTYE4_CHANNEL"]
set gty_cm [get_sites -quiet -filter "SITE_TYPE == GTYE4_COMMON"]

puts "=== AVAILABLE TRANSCEIVER SITES ==="
puts "GTHE4_CHANNEL: [llength $gth_ch] sites"
puts "GTHE4_COMMON:  [llength $gth_cm] sites"
puts "GTYE4_CHANNEL: [llength $gty_ch] sites"
puts "GTYE4_COMMON:  [llength $gty_cm] sites"

if {[llength $gth_ch] > 0} {
    puts "  GTHE4_CHANNEL sample: [lrange $gth_ch 0 7]"
}
if {[llength $gth_cm] > 0} {
    puts "  GTHE4_COMMON sample:  [lrange $gth_cm 0 3]"
}

# Check what primitives are in the netlist
puts ""
puts "=== GT PRIMITIVES IN NETLIST ==="
set gtye4_ch_cells [get_cells -hierarchical -quiet -filter "REF_NAME == GTYE4_CHANNEL"]
set gtye4_cm_cells [get_cells -hierarchical -quiet -filter "REF_NAME == GTYE4_COMMON"]
set gthe4_ch_cells [get_cells -hierarchical -quiet -filter "REF_NAME == GTHE4_CHANNEL"]
set gthe4_cm_cells [get_cells -hierarchical -quiet -filter "REF_NAME == GTHE4_COMMON"]
puts "GTYE4_CHANNEL cells: [llength $gtye4_ch_cells]"
puts "GTYE4_COMMON cells:  [llength $gtye4_cm_cells]"
puts "GTHE4_CHANNEL cells: [llength $gthe4_ch_cells]"
puts "GTHE4_COMMON cells:  [llength $gthe4_cm_cells]"

close_project
