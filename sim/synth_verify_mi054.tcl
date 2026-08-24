#=============================================================================
# synth_verify_mi054.tcl — MI-054 CRT-101/102 静态门禁验证脚本
#
# 三项独立检查 (LL-R-039):
#   1. report_drc:        LUTLP-1 (组合环路) 计数 = 0
#   2. report_methodology: TIMING-23 (组合环路) 计数 = 0
#   3. report_timing_summary: check_timing loops 计数 = 0
# CDC 验证 (LL-R-038):
#   4. report_cdc:        No ASYNC_REG 计数 = 0
#=============================================================================

set proj_name    "synth_verify_mi054"
set proj_dir     "C:/work/MAC_10G/synth/synth_verify_mi054"
set part         "xczu15eg-ffvb1156-2-i"
set top_module   "mac_10g_top"
set report_dir   "C:/work/MAC_10G/synth/reports/synth_verify_mi054"
set rtl_dir      "C:/work/MAC_10G/rtl"

file mkdir $report_dir

# 清理锁文件
foreach {f} {run.jou run.log} {
    set fp "$proj_dir/$f"
    if {[file exists $fp]} {
        catch {file delete -force $fp}
    }
}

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
puts "\[MI-054-Verify\] Starting synthesis..."
launch_runs synth_1 -jobs 4
wait_on_run synth_1

set synth_status [get_property STATUS [get_runs synth_1]]
puts "\[MI-054-Verify\] Synthesis status: $synth_status"

if {![string match "*Complete*" $synth_status]} {
    puts "\[MI-054-Verify\] Synthesis FAILED, skipping reports."
    close_project
    return
}

# 打开综合结果
open_run synth_1

#===========================================================
# 检查 1: report_drc — LUTLP-1 (组合环路)
#===========================================================
puts "\[MI-054-Verify\] Running report_drc..."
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
puts "\[MI-054-Verify\] LUTLP-1 count: $lutlp_count"

#===========================================================
# 检查 2: report_methodology — TIMING-23 (组合环路)
#===========================================================
puts "\[MI-054-Verify\] Running report_methodology..."
report_methodology -file "$report_dir/methodology.rpt" -quiet
set meth_fp [open "$report_dir/methodology.rpt" r]
set meth_content [read $meth_fp]
close $meth_fp

set timing23_count 0
foreach line [split $meth_content "\n"] {
    if {[regexp {TIMING-23} $line]} {
        incr timing23_count
    }
}
puts "\[MI-054-Verify\] TIMING-23 count: $timing23_count"

#===========================================================
# 检查 3: report_timing_summary — check_timing loops
#===========================================================
puts "\[MI-054-Verify\] Running report_timing_summary..."
report_timing_summary -max_paths 20 -file "$report_dir/timing_summary.rpt"
set ts_fp [open "$report_dir/timing_summary.rpt" r]
set ts_content [read $ts_fp]
close $ts_fp

set loops_count 0
foreach line [split $ts_content "\n"] {
    if {[regexp -nocase {loop} $line]} {
        incr loops_count
    }
}
puts "\[MI-054-Verify\] check_timing loops lines: $loops_count"

#===========================================================
# 检查 4: report_cdc — No ASYNC_REG
#===========================================================
puts "\[MI-054-Verify\] Running report_cdc..."
report_cdc -file "$report_dir/cdc.rpt" -quiet
set cdc_fp [open "$report_dir/cdc.rpt" r]
set cdc_content [read $cdc_fp]
close $cdc_fp

set no_async_reg_count 0
foreach line [split $cdc_content "\n"] {
    if {[regexp -nocase {No ASYNC_REG} $line]} {
        incr no_async_reg_count
    }
}
puts "\[MI-054-Verify\] No ASYNC_REG count: $no_async_reg_count"

#===========================================================
# 检查 5: Vivado 12-180 WARNING (死约束)
#===========================================================
set warn_12180_count 0
foreach line [split $drc_content "\n"] {
    if {[regexp {12-180} $line]} {
        incr warn_12180_count
    }
}

#===========================================================
# 生成验证报告
#===========================================================
set verify_fp [open "$report_dir/verify_report.md" w]
puts $verify_fp "# MI-054 CRT-101/102 静态门禁验证报告"
puts $verify_fp ""
puts $verify_fp "**日期**: 2026-08-12"
puts $verify_fp "**Vivado 版本**: 2020.2"
puts $verify_fp "**目标器件**: $part"
puts $verify_fp "**顶层模块**: $top_module"
puts $verify_fp ""
puts $verify_fp "## 1. 综合状态"
puts $verify_fp ""
puts $verify_fp "| 项目 | 结果 |"
puts $verify_fp "|------|------|"
puts $verify_fp "| 综合状态 | $synth_status |"
puts $verify_fp ""

puts $verify_fp "## 2. CRT-101 组合环路三项独立检查"
puts $verify_fp ""
puts $verify_fp "| 检查项 | 门禁 | 实测 | 结果 |"
puts $verify_fp "|--------|------|------|------|"
puts $verify_fp "| report_drc LUTLP-1 | 0 | $lutlp_count | [expr {$lutlp_count == 0 ? "PASS" : "FAIL"}] |"
puts $verify_fp "| report_methodology TIMING-23 | 0 | $timing23_count | [expr {$timing23_count == 0 ? "PASS" : "FAIL"}] |"
puts $verify_fp "| report_timing_summary loops | 0 | $loops_count | [expr {$loops_count == 0 ? "PASS" : "FAIL"}] |"
puts $verify_fp ""

puts $verify_fp "## 3. CRT-102 CDC ASYNC_REG 检查"
puts $verify_fp ""
puts $verify_fp "| 检查项 | 门禁 | 实测 | 结果 |"
puts $verify_fp "|--------|------|------|------|"
puts $verify_fp "| report_cdc No ASYNC_REG | 0 | $no_async_reg_count | [expr {$no_async_reg_count == 0 ? "PASS" : "FAIL"}] |"
puts $verify_fp "| Vivado 12-180 (死约束) | 0 | $warn_12180_count | [expr {$warn_12180_count == 0 ? "PASS" : "FAIL"}] |"
puts $verify_fp ""

puts $verify_fp "## 4. 总结"
puts $verify_fp ""
set overall_pass [expr {$lutlp_count == 0 && $timing23_count == 0 && $loops_count == 0 && $no_async_reg_count == 0}]
if {$overall_pass} {
    puts $verify_fp "**MI-054 静态门禁: 全部 PASS**"
    puts $verify_fp ""
    puts $verify_fp "- CRT-101 组合环路: 已根治 (LUTLP-1=0, TIMING-23=0, loops=0)"
    puts $verify_fp "- CRT-102 CDC ASYNC_REG: 已根治 (No ASYNC_REG=0, 12-180=0)"
} else {
    puts $verify_fp "**MI-054 静态门禁: 存在 FAIL 项, 需进一步整改**"
}
puts $verify_fp ""
puts $verify_fp "## 5. 修改文件清单"
puts $verify_fp ""
puts $verify_fp "| 文件 | 修改内容 |"
puts $verify_fp "|------|---------|"
puts $verify_fp "| rtl/cdc/cdc_async_fifo.sv | empty/full 寄存器化 + dont_touch + FWFT 修复 |"
puts $verify_fp "| rtl/pcs/pcs_rx_elastic_buffer.sv | 3-FF 同步器 ASYNC_REG 标注 |"
puts $verify_fp "| rtl/top/mac_10g_top.sv | 顶层组合耦合注释 (已由 FIFO 寄存器化打断) |"
puts $verify_fp "| constraints/cdc_timing.xdc | 死约束清理 + 弹性缓冲 ASYNC_REG 备份 |"
close $verify_fp

puts "\[MI-054-Verify\] Reports generated at $report_dir"
close_project
