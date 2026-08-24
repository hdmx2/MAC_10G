#=============================================================================
# run_lint_check.tcl — MI-047-B Lint 检查脚本
#-----------------------------------------------------------------------------
# 对应评审项: CRT-007 (部分), MAJ-020, ISS-022
# 工具: Vivado 2020.2 (Verilator 不可用, 采用 xvlog 编译 + synth_design 方法论报告)
# 门禁: 0 ERROR, WARNING 逐条分析归档
#
# Lint 检查三层方法:
#   Layer 1: xvlog -sv 单文件语法/语义检查 (快速, 拦截语法错误)
#   Layer 2: Vivado synth_design 综合期 Warning/Critical Warning (深度, 拦截综合问题)
#   Layer 3: report_methodology 方法论检查 (规则一致性)
#
# 用法: vivado -mode batch -source sim/run_lint_check.tcl
#=============================================================================

set proj_name    "lint_check_mi047"
set proj_dir     "C:/work/MAC_10G/synth/lint_proj"
set part         "xczu15eg-ffvb1156-2-i"
set top_module   "mac_10g_top"
set report_dir   "C:/work/MAC_10G/synth/reports/lint_mi047"
set rtl_dir      "C:/work/MAC_10G/rtl"

file mkdir $report_dir

#=============================================================================
# Layer 1: xvlog 单文件语法检查 (独立日志)
#=============================================================================
puts "============================================================"
puts "Layer 1: xvlog syntax check (per-file)"
puts "============================================================"

# 优先加入 package 文件 (mac_10g_pkg.sv 必须先编译)
set pkg_files [glob -nocomplain \
    $rtl_dir/mac/mac_10g_pkg.sv \
    $rtl_dir/top/mac_10g_pkg.sv \
]

set rtl_files [glob -nocomplain \
    $rtl_dir/cdc/*.sv \
    $rtl_dir/interface/*.sv \
    $rtl_dir/mac/*.sv \
    $rtl_dir/mgmt/*.sv \
    $rtl_dir/pcs/*.sv \
    $rtl_dir/pma/*.sv \
    $rtl_dir/top/*.sv \
]

# 去重: pkg_files 与 rtl_files 中可能重复
array set pkg_set {}
foreach f $pkg_files {
    set pkg_set([file normalize $f]) 1
}
set filtered_rtl {}
foreach f $rtl_files {
    set nf [file normalize $f]
    if {![info exists pkg_set($nf)]} {
        lappend filtered_rtl $f
    }
}

set xvlog_log "$report_dir/xvlog_lint.log"
set xvlog_fid [open $xvlog_log w]
set syntax_error_count 0
set syntax_warn_count 0
set files_with_errors {}

# 批量编译: 先 pkg, 再其他 RTL (解决 package 依赖)
# xvlog -sv 一次编译多个文件, package 先编译后其他文件可引用
puts "  Compiling pkg files first..."
set pkg_cmd [list xvlog -sv]
foreach f $pkg_files {
    lappend pkg_cmd $f
}
puts $xvlog_fid "=== PKG compilation ==="
if {[catch {exec {*}$pkg_cmd 2>@1} pkg_out]} {
    puts $xvlog_fid $pkg_out
} else {
    puts $xvlog_fid $pkg_out
}
set pkg_err [regexp -all -line {^ERROR} $pkg_out]
set pkg_warn [regexp -all -line {^WARNING} $pkg_out]
set syntax_error_count [expr {$syntax_error_count + $pkg_err}]
set syntax_warn_count [expr {$syntax_warn_count + $pkg_warn}]
if {$pkg_err > 0} {
    puts "    PKG ERROR: $pkg_err errors"
}

# 批量编译其他 RTL 文件 (按目录分组, 减少单次编译文件数)
puts "  Compiling RTL files in batches..."
set batch_dirs {cdc interface mac mgmt pcs pma top}
foreach dir $batch_dirs {
    set batch_files [glob -nocomplain $rtl_dir/$dir/*.sv]
    if {[llength $batch_files] == 0} continue
    set batch_name $dir
    puts "  Checking batch: $batch_name ([llength $batch_files] files)"
    puts $xvlog_fid "=== Batch: $batch_name ==="
    set batch_cmd [list xvlog -sv]
    foreach f $batch_files {
        lappend batch_cmd $f
    }
    if {[catch {exec {*}$batch_cmd 2>@1} batch_out]} {
        puts $xvlog_fid $batch_out
    } else {
        puts $xvlog_fid $batch_out
    }
    set batch_err [regexp -all -line {^ERROR} $batch_out]
    set batch_warn [regexp -all -line {^WARNING} $batch_out]
    set syntax_error_count [expr {$syntax_error_count + $batch_err}]
    set syntax_warn_count [expr {$syntax_warn_count + $batch_warn}]
    if {$batch_err > 0} {
        puts "    ERROR in $batch_name: $batch_err errors"
        lappend files_with_errors $batch_name
    }
}
close $xvlog_fid

puts "\nLayer 1 Summary:"
puts "  Pkg files checked : [llength $pkg_files]"
puts "  RTL files checked : [llength $filtered_rtl]"
puts "  Syntax ERRORs     : $syntax_error_count"
puts "  Syntax WARNINGs   : $syntax_warn_count"
puts "  Log               : $xvlog_log"
if {[llength $files_with_errors] > 0} {
    puts "  Files with errors : $files_with_errors"
}

#=============================================================================
# Layer 2 & 3: Vivado 综合 + 方法论检查
#=============================================================================
puts "\n============================================================"
puts "Layer 2 & 3: Vivado synth_design + report_methodology"
puts "============================================================"

# 清理旧工程目录
if {[file exists $proj_dir]} {
    file delete -force $proj_dir
}

create_project $proj_name $proj_dir -part $part -force
set_property target_language Verilog [current_project]
set_property source_mgmt_mode DisplayOnly [current_project]

# 添加 package 文件 (优先)
if {[llength $pkg_files] > 0} {
    add_files -fileset sources_1 -norecurse $pkg_files
}

# 添加 RTL 文件 (排除 sim-only)
add_files -fileset sources_1 -norecurse $filtered_rtl

# 添加约束
set xdc_files [glob -nocomplain C:/work/MAC_10G/constraints/*.xdc]
if {[llength $xdc_files] > 0} {
    add_files -fileset constrs_1 -norecurse $xdc_files
}

set_property top $top_module [current_fileset]
set_property strategy Flow_PerfOptimized_high [get_runs synth_1]

# 综合
puts "\[MI-047-B] Launching synth_design for $top_module ..."
launch_runs synth_1 -jobs 4
wait_on_run synth_1

# 检查综合状态
set synth_status [get_property STATUS [get_runs synth_1]]
puts "\[MI-047-B] synth_1 status: $synth_status"

if {$synth_status ne "synth_design Complete!"} {
    puts "WARNING: synth_design did not complete normally, methodology report may be incomplete"
}

# 打开综合后设计并生成方法论报告
if {[catch {open_run synth_1} err_msg]} {
    puts "ERROR: open_run failed: $err_msg"
} else {
    report_methodology -file $report_dir/methodology.rpt
    # 生成 CDC 报告以交叉验证 TIMING-10
    report_cdc -file $report_dir/cdc.rpt
    # 生成时序摘要
    report_timing_summary -file $report_dir/timing_summary.rpt
}

# 复制综合日志
set synth_log "$proj_dir/${proj_name}.runs/synth_1/runme.log"
if {[file exists $synth_log]} {
    file copy -force $synth_log $report_dir/synth_runme.log
}

# 从综合日志中精确统计 CRITICAL WARNING / WARNING / ERROR (前缀匹配, 非 substring)
set cw_count 0
set w_count 0
set e_count 0
if {[file exists $report_dir/synth_runme.log]} {
    set log_fid [open $report_dir/synth_runme.log r]
    while {[gets $log_fid line] >= 0} {
        if {[regexp {^CRITICAL WARNING:} $line]} {
            incr cw_count
        } elseif {[regexp {^WARNING:} $line]} {
            incr w_count
        } elseif {[regexp {^ERROR:} $line]} {
            incr e_count
        }
    }
    close $log_fid
}

puts "\nLayer 2 & 3 Summary:"
puts "  Methodology report : $report_dir/methodology.rpt"
puts "  CDC report         : $report_dir/cdc.rpt"
puts "  Timing summary     : $report_dir/timing_summary.rpt"
puts "  Synth log          : $report_dir/synth_runme.log"
puts "  CRITICAL WARNINGs  : $cw_count  (prefix-match, LL-R-009)"
puts "  WARNINGs           : $w_count   (prefix-match)"
puts "  ERRORs             : $e_count   (prefix-match)"

close_project

#=============================================================================
# 汇总
#=============================================================================
puts "\n============================================================"
puts "MI-047-B Lint Check Summary"
puts "============================================================"
puts "  Layer 1 (xvlog syntax):"
puts "    ERRORs  : $syntax_error_count"
puts "    WARNINGs: $syntax_warn_count"
puts "  Layer 2&3 (synth + methodology):"
puts "    CRITICAL WARNINGs : $cw_count"
puts "    WARNINGs          : $w_count"
puts "    ERRORs            : $e_count"
puts "  Gate: Lint PASS if Layer1 ERRORs == 0 AND Layer2 ERRORs == 0"
if {$syntax_error_count == 0 && $e_count == 0} {
    puts "  Result: PASS"
} else {
    puts "  Result: FAIL - investigate errors"
}
puts "============================================================"
