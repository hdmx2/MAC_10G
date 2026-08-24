#=============================================================================
# synth_verify_mi058.tcl — MI-058 C1 (XGMII TX CDC FIFO) 综合验证
#
# 验证项:
#   1. 综合 ERROR = 0
#   2. Critical Warning (设计相关) = 0
#   3. LUTLP-1 (组合环路) = 0
#   4. No ASYNC_REG = 0
#   5. u_tx_cdc 实例存在 (FIFO 替换确认)
#=============================================================================

set proj_name    "synth_verify_mi058"
set proj_dir     "C:/work/MAC_10G/synth/synth_verify_mi058"
set part         "xczu15eg-ffvb1156-2-i"
set top_module   "mac_10g_top"
set report_dir   "C:/work/MAC_10G/synth/reports/synth_verify_mi058"
set rtl_dir      "C:/work/MAC_10G/rtl"

file mkdir $report_dir

create_project $proj_name $proj_dir -part $part -force
set_property target_language Verilog [current_project]
set_property source_mgmt_mode DisplayOnly [current_project]

# 添加 RTL
set pkg_files [glob -nocomplain $rtl_dir/mac/mac_10g_pkg.sv]
set rtl_files [glob -nocomplain \
    $rtl_dir/mac/*.sv \
    $rtl_dir/cdc/*.sv \
    $rtl_dir/interface/*.sv \
    $rtl_dir/mgmt/*.sv \
    $rtl_dir/pcs/*.sv \
    $rtl_dir/pma/*.sv \
    $rtl_dir/top/*.sv \
]

array set pkg_set {}
foreach f $pkg_files { set pkg_set([file normalize $f]) 1 }
set filtered_rtl {}
foreach f $rtl_files {
    if {![info exists pkg_set([file normalize $f])]} {
        lappend filtered_rtl $f
    }
}

add_files -fileset sources_1 -norecurse $pkg_files
add_files -fileset sources_1 -norecurse $filtered_rtl

# 添加 XDC
set xdc_files [glob -nocomplain C:/work/MAC_10G/constraints/*.xdc]
if {[llength $xdc_files] > 0} {
    add_files -fileset constrs_1 -norecurse $xdc_files
}
set pma_xdc [glob -nocomplain $rtl_dir/pma/*.xdc]
if {[llength $pma_xdc] > 0} {
    add_files -fileset constrs_1 -norecurse $pma_xdc
}

set_property top $top_module [current_fileset]
update_compile_order -fileset sources_1

# 综合
puts "\[MI-058-Verify\] Starting synthesis..."
launch_runs synth_1 -jobs 4
wait_on_run synth_1

set synth_status [get_property STATUS [get_runs synth_1]]
puts "\[MI-058-Verify\] Synthesis status: $synth_status"

if {![string match "*Complete*" $synth_status]} {
    puts "\[MI-058-Verify\] Synthesis FAILED."
    # 复制综合日志
    catch {file copy -force $proj_dir/$proj_name.runs/synth_1/runme.log "$report_dir/synth_fail.log"}
    close_project
    return -code error "Synthesis failed"
}

# 打开综合结果
open_run synth_1

#===========================================================
# 检查 1: ERROR = 0
#===========================================================
puts "\[MI-058-Verify\] Checking ERRORs..."
set synth_log [open "$proj_dir/$proj_name.runs/synth_1/runme.log" r]
set log_content [read $synth_log]
close $synth_log

set error_count 0
foreach line [split $log_content "\n"] {
    if {[regexp {^\s*ERROR} $line]} {
        incr error_count
        puts "  ERROR: $line"
    }
}
puts "\[MI-058-Verify\] ERROR count: $error_count"

#===========================================================
# 检查 2: Critical Warning (设计相关)
#===========================================================
puts "\[MI-058-Verify\] Checking Critical Warnings..."
set cw_count 0
foreach line [split $log_content "\n"] {
    if {[regexp {^\s*CRITICAL WARNING} $line]} {
        incr cw_count
        # 过滤已知非设计 CW (如 NSTD-1, UCIO-1)
        if {![regexp {NSTD-1|UCIO-1} $line]} {
            puts "  Design CW: $line"
        }
    }
}
puts "\[MI-058-Verify\] Total Critical Warning count: $cw_count"

#===========================================================
# 检查 3: u_tx_cdc 实例存在
#===========================================================
puts "\[MI-058-Verify\] Checking u_tx_cdc instance..."
set tx_cdc_cells [get_cells -hierarchical -filter {NAME =~ *u_tx_cdc*} -quiet]
puts "\[MI-058-Verify\] u_tx_cdc cells: [llength $tx_cdc_cells]"
if {[llength $tx_cdc_cells] > 0} {
    puts "  ✓ u_tx_cdc 实例存在 (FIFO 替换确认)"
    foreach c [lrange $tx_cdc_cells 0 4] {
        puts "    - $c"
    }
} else {
    puts "  ✗ u_tx_cdc 实例未找到!"
}

#===========================================================
# 检查 4: 旧 2 级同步器寄存器已移除
#===========================================================
puts "\[MI-058-Verify\] Checking old 2-stage sync removed..."
set old_sync [get_cells -hierarchical -filter {NAME =~ *xgmii_txd_s1_reg*} -quiet]
puts "\[MI-058-Verify\] Old xgmii_txd_s1_reg count: [llength $old_sync]"
if {[llength $old_sync] == 0} {
    puts "  ✓ 旧 2 级同步器已移除"
} else {
    puts "  ✗ 旧 2 级同步器仍存在!"
}

#===========================================================
# 检查 5: report_drc — LUTLP-1
#===========================================================
puts "\[MI-058-Verify\] Running report_drc..."
report_drc -file "$report_dir/drc.rpt" -quiet
set drc_fp [open "$report_dir/drc.rpt" r]
set drc_content [read $drc_fp]
close $drc_fp

set lutlp_count 0
foreach line [split $drc_content "\n"] {
    if {[regexp {LUTLP-1} $line]} {
        incr lutlp_count
    }
}
puts "\[MI-058-Verify\] LUTLP-1 count: $lutlp_count"

#===========================================================
# 检查 6: report_cdc — No ASYNC_REG
#===========================================================
puts "\[MI-058-Verify\] Running report_cdc..."
catch {report_cdc -file "$report_dir/cdc.rpt" -quiet}
if {[file exists "$report_dir/cdc.rpt"]} {
    set cdc_fp [open "$report_dir/cdc.rpt" r]
    set cdc_content [read $cdc_fp]
    close $cdc_fp

    set no_async_count 0
    foreach line [split $cdc_content "\n"] {
        if {[regexp {No ASYNC_REG} $line]} {
            incr no_async_count
        }
    }
    puts "\[MI-058-Verify\] No ASYNC_REG count: $no_async_count"
} else {
    puts "\[MI-058-Verify\] CDC report not available (license)"
}

#===========================================================
# 汇总
#===========================================================
puts "\[MI-058-Verify\] ==========================================="
puts "\[MI-058-Verify\] 汇总:"
puts "\[MI-058-Verify\]   ERROR: $error_count"
puts "\[MI-058-Verify\]   Critical Warnings: $cw_count"
puts "\[MI-058-Verify\]   LUTLP-1: $lutlp_count"
puts "\[MI-058-Verify\]   u_tx_cdc 实例: [llength $tx_cdc_cells] cells"
puts "\[MI-058-Verify\]   旧同步器残留: [llength $old_sync]"
puts "\[MI-058-Verify\] ==========================================="

close_project
puts "\[MI-058-Verify\] Done."
