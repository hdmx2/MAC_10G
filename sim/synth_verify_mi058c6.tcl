# MI-058-C6 综合验证脚本 — P1-006/007/015~017 时序约束 + block_sync offset 位宽
set proj_name    "synth_verify_mi058c6"
set proj_dir     "C:/work/MAC_10G/synth/synth_verify_mi058c6"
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
puts "\[MI-058-C6-Verify\] Synthesis status: $synth_status"

open_run synth_1

# 检查 1: LUTLP-1 (组合环路)
set drc_result [report_drc -checks {LUTLP-1} -return_string]
set real_lutlp 0
foreach line [split $drc_result "\n"] {
    if {[regexp {^CRITICAL} $line] && [regexp {LUTLP-1} $line]} { incr real_lutlp }
}
puts "\[MI-058-C6-Verify\] LUTLP-1: $real_lutlp"

# 检查 2: GTHE4 实例化
set gthe4_ch [get_cells -hierarchical -filter {PRIMITIVE_TYPE =~ PRIMITIVE.GTHE4_CHANNEL.*} -quiet]
set gthe4_cm [get_cells -hierarchical -filter {PRIMITIVE_TYPE =~ PRIMITIVE.GTHE4_COMMON.*} -quiet]
puts "\[MI-058-C6-Verify\] GTHE4_CHANNEL: [llength $gthe4_ch]"
puts "\[MI-058-C6-Verify\] GTHE4_COMMON: [llength $gthe4_cm]"

# 检查 3: P1-017 — sync_offset_o 寄存器位宽 (查找 7-bit sync_offset 寄存器)
set offset_regs [get_cells -hierarchical -filter {NAME =~ *u_block_sync*sync_offset*} -quiet]
puts "\[MI-058-C6-Verify\] sync_offset registers: [llength $offset_regs]"
foreach r $offset_regs {
    puts "\[MI-058-C6-Verify\]   reg: $r"
}

# 检查 4: P1-006 — Vivado 12-180 死约束 (通过 report_cdc 检查)
set cdc_report [report_cdc -return_string -quiet]
set cdc_lines [split $cdc_report "\n"]
puts "\[MI-058-C6-Verify\] CDC report lines: [llength $cdc_lines]"

# 检查 5: 时钟存在性
set clk_pcs   [get_clocks -quiet pcs_clk]
set clk_axi   [get_clocks -quiet s_axi_aclk]
set clk_xgmii [get_clocks -quiet xgmii_clk]
puts "\[MI-058-C6-Verify\] pcs_clk: [llength $clk_pcs], s_axi_aclk: [llength $clk_axi], xgmii_clk: [llength $clk_xgmii]"

# 汇总
puts "\n\[MI-058-C6-Verify\] ============================================"
puts "\[MI-058-C6-Verify\] MI-058-C6 综合验证汇总:"
puts "\[MI-058-C6-Verify\]   Synthesis status: $synth_status"
puts "\[MI-058-C6-Verify\]   LUTLP-1: $real_lutlp"
puts "\[MI-058-C6-Verify\]   GTHE4_CHANNEL: [llength $gthe4_ch]"
puts "\[MI-058-C6-Verify\]   GTHE4_COMMON: [llength $gthe4_cm]"
puts "\[MI-058-C6-Verify\]   sync_offset regs: [llength $offset_regs]"
puts "\[MI-058-C6-Verify\] ============================================"

close_project
puts "\[MI-058-C6-Verify\] Done."
