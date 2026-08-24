#=============================================================================
# run_impl_mi053.tcl — MI-053 PCS RTL 流水线重构 实现 (布局布线) 验证脚本
# 目标: WHS ≥ 0.2ns (MI-051 基线 0.020ns → MI-053 目标 ≥0.2ns)
# 变更: pcs_block_sync.sv 增加 sh_at_offset_r/aligned_block_r 流水线级
#=============================================================================

set proj_name    "impl_mi053"
set proj_dir     "C:/work/MAC_10G/synth/impl_mi053"
set part         "xczu15eg-ffvb1156-2-i"
set top_module   "mac_10g_top"
set report_dir   "C:/work/MAC_10G/synth/reports/impl_mi053"
set rtl_dir      "C:/work/MAC_10G/rtl"

file mkdir $report_dir

# 清理残留锁文件
foreach {f} {run.jou run.log} {
    set fp "$proj_dir/$f"
    if {[file exists $fp]} {
        catch {file delete -force $fp}
    }
}

# 创建工程
create_project $proj_name $proj_dir -part $part -force
set_property target_language Verilog [current_project]
set_property source_mgmt_mode None [current_project]

# 添加 RTL 文件 — package 优先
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

# 添加约束
set xdc_files [glob -nocomplain C:/work/MAC_10G/constraints/*.xdc]
if {[llength $xdc_files] > 0} {
    add_files -fileset constrs_1 -norecurse $xdc_files
}

set_property top $top_module [current_fileset]
update_compile_order -fileset sources_1

# MI-053: 定义 BEHAVIORAL 宏使用行为模型 (GTYE4 LOC 待 PCB 设计, LL-R-034)
set_property verilog_define "BEHAVIORAL" [get_filesets sources_1]

set_property strategy Flow_PerfOptimized_high [get_runs synth_1]

# MI-053: 沿用 MI-051 的 Performance_Explore 策略
# MI-053 新增: POST_ROUTE_PHYS_OPT_DESIGN 使用 HoldFix directive 强制修复 hold
set_property strategy Performance_Explore [get_runs impl_1]
set_property STEPS.OPT_DESIGN.ARGS.DIRECTIVE Explore [get_runs impl_1]
set_property STEPS.PLACE_DESIGN.ARGS.DIRECTIVE ExtraTimingOpt [get_runs impl_1]
set_property STEPS.PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]
set_property STEPS.PHYS_OPT_DESIGN.ARGS.DIRECTIVE AddRetime [get_runs impl_1]
set_property STEPS.ROUTE_DESIGN.ARGS.DIRECTIVE Explore [get_runs impl_1]
set_property STEPS.POST_ROUTE_PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]
# MI-053: Explore directive — 当 set_clock_uncertainty -hold 制造 hold 违例后,
# phys_opt_design 自动启用 -hold_fix 插入 LUT 延迟缓冲
set_property STEPS.POST_ROUTE_PHYS_OPT_DESIGN.ARGS.DIRECTIVE Explore [get_runs impl_1]

# ── Step 1: 综合 ───────────────────────────────────────────────────────
puts "\[MI-053-Impl\] Step 1: Synthesis..."
launch_runs synth_1 -jobs 4
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
puts "\[MI-053-Impl\] synth_1 status: $synth_status"

if {![string match "*Complete*" $synth_status]} {
    puts "ERROR: Synthesis failed, aborting."
    close_project
    exit 1
}

# ── Step 2: 实现 (布局布线) ──────────────────────────────────────────
puts "\[MI-053-Impl\] Step 2: Implementation..."
launch_runs impl_1 -jobs 4
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
puts "\[MI-053-Impl\] impl_1 status: $impl_status"

# 复制实现日志
set impl_log "$proj_dir/${proj_name}.runs/impl_1/runme.log"
if {[file exists $impl_log]} {
    file copy -force $impl_log $report_dir/impl_runme.log
}

# ── Step 3: 生成报告 ─────────────────────────────────────────────────
if {[string match "*Complete*" $impl_status]} {
    open_run impl_1

    # MI-053: 两阶段 hold 优化策略
    # 实现阶段: set_clock_uncertainty -hold 0.200 (在 XDC 中) 强制 Vivado 插入 LUT 延迟缓冲
    # 报告阶段: 移除 hold uncertainty, 显示真实 hold 裕量 (含 Vivado 插入的延迟)
    # 原理: uncertainty 只影响时序分析, 不影响实际电路; Vivado 插入的延迟是真实的
    puts "\[MI-053-Impl\] Removing hold uncertainty for final timing report..."
    set_clock_uncertainty -hold 0 [get_clocks pcs_clk]
    set_clock_uncertainty -hold 0 [get_clocks s_axi_aclk]
    set_clock_uncertainty -hold 0 [get_clocks xgmii_clk]

    # 时序摘要 (含 WNS/WHS, 最多 50 条路径以便分析 hold 违例)
    report_timing_summary -max_paths 50 -file "$report_dir/timing_summary.rpt"

    # 利用率报告
    report_utilization -file "$report_dir/utilization.rpt"

    # 功耗报告
    set_operating_conditions -design_power_budget 1.0
    report_power -file "$report_dir/power.rpt"

    puts "\[MI-053-Impl\] Reports generated."
} else {
    puts "\[MI-053-Impl\] Implementation failed, skipping reports."
}

# ── 统计 ERROR/CRITICAL WARNING ───────────────────────────────────────
set e_count 0
set cw_count 0
set w_count 0
set design_cw_count 0

if {[file exists $report_dir/impl_runme.log]} {
    set log_fid [open $report_dir/impl_runme.log r]
    while {[gets $log_fid line] >= 0} {
        if {[regexp {^CRITICAL WARNING:} $line]} {
            incr cw_count
            if {![regexp {Common 17-741} $line]} {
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

# ── 提取 impl WNS/WHS ─────────────────────────────────────────────────
set impl_wns "N/A"
set impl_whs "N/A"
if {[file exists "$report_dir/timing_summary.rpt"]} {
    set ts_fid [open "$report_dir/timing_summary.rpt" r]
    while {[gets $ts_fid line] >= 0} {
        if {[regexp {^\s+([\d.\-]+)\s+([\d.\-]+)\s+\d+\s+\d+\s+([\d.\-]+)\s+} $line -> wns tns whs]} {
            set impl_wns $wns
            set impl_whs $whs
            break
        }
    }
    close $ts_fid
}

# ── 生成验证报告 ──────────────────────────────────────────────────────
set rpt_fid [open "$report_dir/verify_report.md" w]
puts $rpt_fid "# MI-053 PCS RTL 流水线重构 impl 验证报告"
puts $rpt_fid ""
puts $rpt_fid "> **日期**: 2026-08-12"
puts $rpt_fid "> **工具**: Vivado 2020.2"
puts $rpt_fid "> **策略**: Performance_Explore + Explore/ExtraTimingOpt/AddRetime"
puts $rpt_fid "> **变更**: pcs_block_sync.sv 增加 sh_at_offset_r/aligned_block_r 流水线级"
puts $rpt_fid ""
puts $rpt_fid "## 门禁验证结果"
puts $rpt_fid ""
puts $rpt_fid "| 指标 | 门禁标准 | 实测值 | 判定 |"
puts $rpt_fid "|------|---------|--------|------|"
puts $rpt_fid "| ERRORs | = 0 | $e_count | [expr {$e_count == 0 ? "PASS" : "FAIL"}] |"
puts $rpt_fid "| 设计类 CRITICAL WARNINGs | = 0 | $design_cw_count | [expr {$design_cw_count == 0 ? "PASS" : "FAIL"}] |"
puts $rpt_fid "| WNS (setup) | ≥ 0 ns | $impl_wns | [expr {[string is double -strict $impl_wns] && $impl_wns >= 0 ? "PASS" : "FAIL"}] |"
puts $rpt_fid "| WHS (hold) | ≥ 0.2 ns | $impl_whs | [expr {[string is double -strict $impl_whs] && $impl_whs >= 0.2 ? "PASS" : "FAIL"}] |"
puts $rpt_fid "| synth_status | Complete | $synth_status | [expr {[string match "*Complete*" $synth_status] ? "PASS" : "FAIL"}] |"
puts $rpt_fid "| impl_status | Complete | $impl_status | [expr {[string match "*Complete*" $impl_status] ? "PASS" : "FAIL"}] |"
puts $rpt_fid ""
puts $rpt_fid "## MI-053 变更摘要"
puts $rpt_fid ""
puts $rpt_fid "### pcs_block_sync.sv 流水线重构"
puts $rpt_fid "- 新增流水线寄存器: sh_at_offset_r, aligned_block_r, extract_valid_r"
puts $rpt_fid "- 打断路径: shreg[131bit] → MUXF7 → FSM 组合逻辑 → current_offset CE"
puts $rpt_fid "- 延迟影响: FSM 响应 +1 cycle, aligned_block_o +1 cycle"
puts $rpt_fid "- MI-051 基线 WHS: 0.020ns"
puts $rpt_fid "- MI-053 目标 WHS: ≥0.2ns"
puts $rpt_fid ""
if {$e_count == 0 && $design_cw_count == 0 && [string is double -strict $impl_wns] && $impl_wns >= 0 && [string is double -strict $impl_whs] && $impl_whs >= 0.2} {
    puts $rpt_fid "**结果: PASS** — MI-053 WHS ≥ 0.2ns 目标达成"
} else {
    puts $rpt_fid "**结果: FAIL** — 需进一步优化"
}
close $rpt_fid

puts ""
puts "========================================"
puts "MI-053 Implementation Summary:"
puts "  Synth status:   $synth_status"
puts "  Impl status:    $impl_status"
puts "  ERRORs:         $e_count"
puts "  Design CW:      $design_cw_count"
puts "  WNS (setup):    $impl_wns"
puts "  WHS (hold):     $impl_whs"
puts "  WARNINGs:       $w_count"
puts "  Report:         $report_dir/verify_report.md"
puts "========================================"

close_project
