# MI-058-C3 综合验证脚本
set proj_name    "synth_verify_mi058c3"
set proj_dir     "C:/work/MAC_10G/synth/synth_verify_mi058c3"
set part         "xczu15eg-ffvb1156-2-i"
set top_module   "mac_10g_top"
set rtl_dir      "C:/work/MAC_10G/rtl"

file mkdir $proj_dir

create_project $proj_name $proj_dir -part $part -force
set_property target_language Verilog [current_project]
set_property source_mgmt_mode DisplayOnly [current_project]

set pkg_files [glob -nocomplain $rtl_dir/mac/mac_10g_pkg.sv]
set rtl_files [glob -nocomplain \
    $rtl_dir/mac/*.sv $rtl_dir/cdc/*.sv $rtl_dir/interface/*.sv \
    $rtl_dir/mgmt/*.sv $rtl_dir/pcs/*.sv $rtl_dir/pma/*.sv $rtl_dir/top/*.sv]

array set pkg_set {}
foreach f $pkg_files { set pkg_set([file normalize $f]) 1 }
set filtered_rtl {}
foreach f $rtl_files {
    if {![info exists pkg_set([file normalize $f])]} { lappend filtered_rtl $f }
}

add_files -fileset sources_1 -norecurse $pkg_files
add_files -fileset sources_1 -norecurse $filtered_rtl
set_property top $top_module [current_fileset]
add_files -fileset constrs_1 -norecurse [glob -nocomplain \
    C:/work/MAC_10G/constraints/*.xdc $rtl_dir/pma/*.xdc]
update_compile_order -fileset sources_1

launch_runs synth_1 -jobs 4
wait_on_run synth_1

set synth_status [get_property STATUS [get_runs synth_1]]
puts "\[MI-058-C3-Verify\] Synthesis status: $synth_status"

open_run synth_1

# 检查 1: Critical Warnings
set cw_count [get_msg_config -count -severity {CRITICAL WARNING}]
puts "\[MI-058-C3-Verify\] Critical Warnings: $cw_count"

# 检查 2: LUTLP-1
set drc_result [report_drc -checks {LUTLP-1} -return_string]
set real_lutlp 0
foreach line [split $drc_result "\n"] {
    if {[regexp {^CRITICAL} $line] && [regexp {LUTLP-1} $line]} { incr real_lutlp }
}
puts "\[MI-058-C3-Verify\] LUTLP-1: $real_lutlp"

# 检查 3: addr_pass 门控存在
set gate_cells [get_cells -hierarchical -filter {NAME =~ *u_mac_core/*addr_pass*} -quiet]
puts "\[MI-058-C3-Verify\] addr_pass cells: [llength $gate_cells]"

# 检查 4: fcs_insert/strip 连接 (检查 mac_core 实例)
set mac_core [get_cells -hierarchical -filter {NAME =~ *u_mac_core*} -quiet]
puts "\[MI-058-C3-Verify\] mac_core cells: [llength $mac_core]"

# 检查 5: jabber 事件检测
set jabber_cells [get_cells -hierarchical -filter {NAME =~ *u_mac_core/*jabber*} -quiet]
puts "\[MI-058-C3-Verify\] jabber cells: [llength $jabber_cells]"

# 汇总
puts "\n\[MI-058-C3-Verify\] ============================================"
puts "\[MI-058-C3-Verify\] MI-058-C3 综合验证汇总:"
puts "\[MI-058-C3-Verify\]   Critical Warnings: $cw_count"
puts "\[MI-058-C3-Verify\]   LUTLP-1: $real_lutlp"
puts "\[MI-058-C3-Verify\] ============================================"

close_project
puts "\[MI-058-C3-Verify\] Done."
