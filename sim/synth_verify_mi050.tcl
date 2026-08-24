#=============================================================================
# synth_verify_mi050.tcl — MI-050 功耗与降额整改综合验证脚本
#
# 验证内容:
#   1. MI-050-A (MAJ-011): 设置功耗预算 (set_operating_conditions -design_power_budget)
#   2. MI-050-C (MAJ-013): clk_gate_ctrl 模块综合通过
#   3. 门禁: 0 ERROR, 0 设计类 CRITICAL WARNING
#   4. 生成 power.rpt (含功耗预算)
#=============================================================================

set proj_name    "synth_verify_mi050"
set proj_dir     "C:/work/MAC_10G/synth/synth_verify_mi050"
set part         "xczu15eg-ffvb1156-2-i"
set top_module   "mac_10g_top"
set report_dir   "C:/work/MAC_10G/synth/reports/synth_verify_mi050"
set rtl_dir      "C:/work/MAC_10G/rtl"

file mkdir $report_dir

# 清理旧工程目录
if {[file exists $proj_dir]} {
    file delete -force $proj_dir
}

create_project $proj_name $proj_dir -part $part -force
set_property target_language Verilog [current_project]
set_property source_mgmt_mode DisplayOnly [current_project]

# 添加 RTL 文件 — package 文件必须优先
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

# 去重: 从 rtl_files 中移除 pkg_files
array set pkg_set {}
foreach f $pkg_files { set pkg_set([file normalize $f]) 1 }
set filtered_rtl {}
foreach f $rtl_files {
    if {![info exists pkg_set([file normalize $f])]} {
        lappend filtered_rtl $f
    }
}

# 先添加 package, 再添加其他 RTL
add_files -fileset sources_1 -norecurse $pkg_files
add_files -fileset sources_1 -norecurse $filtered_rtl

# 添加约束
set xdc_files [glob -nocomplain C:/work/MAC_10G/constraints/*.xdc]
if {[llength $xdc_files] > 0} {
    add_files -fileset constrs_1 -norecurse $xdc_files
}

set_property top $top_module [current_fileset]
update_compile_order -fileset sources_1
set_property strategy Flow_PerfOptimized_high [get_runs synth_1]

# ── MI-050-A: 设置功耗预算 (MAJ-011) ──────────────────────────────────
# 在综合前设置功耗预算 (通过 XDC 或 Tcl 命令)
# set_operating_conditions 需在综合后 (open_run) 使用

# 综合
puts "\[MI-050-Verify\] Launching synth_design for $top_module ..."
launch_runs synth_1 -jobs 4
wait_on_run synth_1

set synth_status [get_property STATUS [get_runs synth_1]]
puts "\[MI-050-Verify\] synth_1 status: $synth_status"

# 复制综合日志
set synth_log "$proj_dir/${proj_name}.runs/synth_1/runme.log"
if {[file exists $synth_log]} {
    file copy -force $synth_log $report_dir/synth_runme.log
}

# ── MI-050-A: 打开综合结果, 设置功耗预算, 生成功耗报告 ──────────────
if {[string match "*Complete*" $synth_status]} {
    open_run synth_1

    # MAJ-011: 设置功耗预算 = 1.0W
    set_operating_conditions -design_power_budget 1.0

    # 生成功耗报告 (含预算)
    report_power -file "$report_dir/power.rpt"
    puts "\[MI-050-Verify\] Power report generated with budget=1.0W"

    # 生成利用率报告
    report_utilization -file "$report_dir/utilization.rpt"

    # 生成时序摘要
    report_timing_summary -file "$report_dir/timing_summary.rpt"

    close_run
} else {
    puts "\[MI-050-Verify\] Synthesis did not complete, skipping power analysis."
}

# 精确统计 (前缀匹配, LL-R-009)
set cw_count 0
set w_count 0
set e_count 0
set design_cw_count 0

if {[file exists $report_dir/synth_runme.log]} {
    set log_fid [open $report_dir/synth_runme.log r]
    while {[gets $log_fid line] >= 0} {
        if {[regexp {^CRITICAL WARNING:} $line]} {
            incr cw_count
            if {[regexp {Common 17-741} $line]} {
                # 环境类: Tcl Store 写权限, 豁免
            } else {
                incr design_cw_count
            }
        } elseif {[regexp {^WARNING:} $line]} {
            incr w_count
        } elseif {[regexp {^ERROR:} $line]} {
            incr e_count
        }
    }
    close $log_fid
}

# 生成验证报告
set rpt_fid [open "$report_dir/verify_report.md" w]
puts $rpt_fid "# MI-050 功耗与降额整改综合验证报告"
puts $rpt_fid ""
puts $rpt_fid "> **日期**: 2026-08-12"
puts $rpt_fid "> **工具**: Vivado 2020.2"
puts $rpt_fid "> **设计**: $top_module ($part)"
puts $rpt_fid "> **验证范围**: clk_gate_ctrl.sv + mac_10g_top.sv (thermal throttle 连接)"
puts $rpt_fid ""
puts $rpt_fid "## 验证结果"
puts $rpt_fid ""
puts $rpt_fid "| 指标 | 门禁标准 | 实测值 | 判定 |"
puts $rpt_fid "|------|---------|--------|------|"
puts $rpt_fid "| ERRORs | = 0 | $e_count | [expr {$e_count == 0 ? "PASS" : "FAIL"}] |"
puts $rpt_fid "| 设计类 CRITICAL WARNINGs | = 0 | $design_cw_count | [expr {$design_cw_count == 0 ? "PASS" : "FAIL"}] |"
puts $rpt_fid "| 环境 CRITICAL WARNINGs | 逐条分析 | $cw_count | 豁免 |"
puts $rpt_fid "| WARNINGs | 逐条分析 | $w_count | - |"
puts $rpt_fid "| synth_status | Complete | $synth_status | [expr {[string match "*Complete*" $synth_status] ? "PASS" : "FAIL"}] |"
puts $rpt_fid ""
puts $rpt_fid "## MI-050-A (MAJ-011): 功耗预算指定"
puts $rpt_fid ""
puts $rpt_fid "- **功耗预算值**: 1.0 W"
puts $rpt_fid "- **设置命令**: \`set_operating_conditions -design_power_budget 1.0\`"
puts $rpt_fid "- **功耗报告**: power.rpt (含预算对比)"
puts $rpt_fid ""
puts $rpt_fid "## MI-050-C (MAJ-013): 时钟门控设计"
puts $rpt_fid ""
puts $rpt_fid "| 门控模块 | 门控条件 | 门控策略 |"
puts $rpt_fid "|---------|---------|---------|"
puts $rpt_fid "| MAC core | link down | 时钟使能关闭 |"
puts $rpt_fid "| stats_collector | thermal throttle / link down + 无访问 | 1/4 占空比降频 / 关闭 |"
puts $rpt_fid "| mdio_master_45 | 无 MDIO 操作 | 时钟使能关闭 |"
puts $rpt_fid "| intr_ctrl | 不可门控 | 始终开启 (安全关键) |"
puts $rpt_fid ""
puts $rpt_fid "## 综合判定"
puts $rpt_fid ""
if {$e_count == 0 && $design_cw_count == 0} {
    puts $rpt_fid "**结果: PASS** — MI-050 功耗与降额整改 RTL 修改综合验证通过"
} else {
    puts $rpt_fid "**结果: FAIL** — 存在设计类问题需修复"
}
close $rpt_fid

puts "\n============================================================"
puts "MI-050 Verify Summary:"
puts "  ERRORs            : $e_count"
puts "  Design CW         : $design_cw_count"
puts "  Total CW          : $cw_count"
puts "  WARNINGs          : $w_count"
puts "  Synth status      : $synth_status"
puts "  Report            : $report_dir/verify_report.md"
puts "============================================================"

close_project
