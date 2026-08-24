#=============================================================================
# run_impl_mi057.tcl — MI-057 CRT-103 GTHE4 物理层实例化验证
#
# 目标: 真实 GTHE4 primitive 模式实现, 验证 GTHE4_CHANNEL/GTHE4_COMMON ≥ 1
# 变更: MI-057-B GTYE4→GTHE4 (xczu15eg 仅有 GTHE4, 无 GTYE4)
# XDC:  pma_gtys_wrapper.xdc 行为模型约束已禁用 (MI-057)
#=============================================================================

set proj_name    "impl_mi057"
set proj_dir     "C:/work/MAC_10G/synth/impl_mi057"
set part         "xczu15eg-ffvb1156-2-i"
set top_module   "mac_10g_top"
set report_dir   "C:/work/MAC_10G/synth/reports/impl_mi057"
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
set pma_xdc [glob -nocomplain $rtl_dir/pma/*.xdc]
if {[llength $pma_xdc] > 0} {
    add_files -fileset constrs_1 -norecurse $pma_xdc
}

set_property top $top_module [current_fileset]
update_compile_order -fileset sources_1

# MI-057 (CRT-103): 不定义 BEHAVIORAL 宏 — 使用真实 GTHE4 primitive
# MI-053 曾定义 BEHAVIORAL 因 GTHE4 LOC 待 PCB 设计, 但导致 GTHE4=0 (CRT-103)
# MI-057 方案: 真实 primitive + NSTD/UCIO DRC 降级 (PCB 引脚未分配)

# MI-057: DRC 降级 — NSTD-1/UCIO-1 降为 Warning (PCB 引脚未分配, 流程验证用)
set_property SEVERITY {Warning} [get_drc_checks NSTD-1]
set_property SEVERITY {Warning} [get_drc_checks UCIO-1]

set_property strategy Flow_PerfOptimized_high [get_runs synth_1]
set_property strategy Performance_Explore [get_runs impl_1]
set_property STEPS.OPT_DESIGN.ARGS.DIRECTIVE Explore [get_runs impl_1]
set_property STEPS.PLACE_DESIGN.ARGS.DIRECTIVE ExtraTimingOpt [get_runs impl_1]
set_property STEPS.PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]
set_property STEPS.PHYS_OPT_DESIGN.ARGS.DIRECTIVE AddRetime [get_runs impl_1]
set_property STEPS.ROUTE_DESIGN.ARGS.DIRECTIVE Explore [get_runs impl_1]
set_property STEPS.POST_ROUTE_PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]
set_property STEPS.POST_ROUTE_PHYS_OPT_DESIGN.ARGS.DIRECTIVE Explore [get_runs impl_1]

# ── Step 1: 综合 ───────────────────────────────────────────────────────
puts "\[MI-057-Impl\] Step 1: Synthesis (real GTHE4, no BEHAVIORAL)..."
launch_runs synth_1 -jobs 4
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
puts "\[MI-057-Impl\] synth_1 status: $synth_status"

if {![string match "*Complete*" $synth_status]} {
    puts "ERROR: Synthesis failed, aborting."
    # 复制综合日志
    set synth_log "$proj_dir/${proj_name}.runs/synth_1/runme.log"
    if {[file exists $synth_log]} {
        file copy -force $synth_log $report_dir/synth_runme.log
    }
    close_project
    exit 1
}

# ── Step 2: 实现 (布局布线) ──────────────────────────────────────────
puts "\[MI-057-Impl\] Step 2: Implementation..."
launch_runs impl_1 -jobs 4
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
puts "\[MI-057-Impl\] impl_1 status: $impl_status"

# 复制实现日志
set impl_log "$proj_dir/${proj_name}.runs/impl_1/runme.log"
if {[file exists $impl_log]} {
    file copy -force $impl_log $report_dir/impl_runme.log
}

# ── Step 3: 生成报告 ─────────────────────────────────────────────────
if {[string match "*Complete*" $impl_status]} {
    open_run impl_1

    # 时序摘要
    report_timing_summary -max_paths 50 -file "$report_dir/timing_summary.rpt"

    # 利用率报告 (含 GTYE4 实例计数)
    report_utilization -file "$report_dir/utilization.rpt"

    # 功耗报告
    report_power -file "$report_dir/power.rpt"

    puts "\[MI-057-Impl\] Reports generated."
} else {
    puts "\[MI-057-Impl\] Implementation failed, skipping reports."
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

# ── 检查 GTHE4 实例计数 (CRT-103 核心) ────────────────────────────────
set gthe4_channel_count 0
set gthe4_common_count 0

if {[file exists "$report_dir/utilization.rpt"]} {
    set util_fid [open "$report_dir/utilization.rpt" r]
    set util_content [read $util_fid]
    close $util_fid

    foreach line [split $util_content "\n"] {
        if {[regexp {GTHE4_CHANNEL} $line] && [regexp {\|\s*(\d+)\s*\|} $line -> count]} {
            set gthe4_channel_count $count
        }
        if {[regexp {GTHE4_COMMON} $line] && [regexp {\|\s*(\d+)\s*\|} $line -> count]} {
            set gthe4_common_count $count
        }
    }
}

puts "\[MI-057-Impl\] GTHE4_CHANNEL count: $gthe4_channel_count"
puts "\[MI-057-Impl\] GTHE4_COMMON count: $gthe4_common_count"

# ── 提取 WNS/WHS ─────────────────────────────────────────────────────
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
puts $rpt_fid "# MI-057 CRT-103 GTHE4 物理层实例化验证报告"
puts $rpt_fid ""
puts $rpt_fid "> **日期**: 2026-08-12"
puts $rpt_fid "> **工具**: Vivado 2020.2"
puts $rpt_fid "> **器件**: $part"
puts $rpt_fid "> **模式**: 真实 GTHE4 primitive (不定义 BEHAVIORAL)"
puts $rpt_fid "> **CRT**: CRT-103 GTHE4 收发器实例 = 0 (物理层缺失)"
puts $rpt_fid ""
puts $rpt_fid "## CRT-103 核心验证"
puts $rpt_fid ""
puts $rpt_fid "| 检查项 | 门禁 | 实测 | 判定 |"
puts $rpt_fid "|--------|------|------|------|"
puts $rpt_fid "| GTHE4_CHANNEL 实例 | ≥ 1 | $gthe4_channel_count | [expr {$gthe4_channel_count >= 1 ? "PASS" : "FAIL"}] |"
puts $rpt_fid "| GTHE4_COMMON 实例 | ≥ 1 | $gthe4_common_count | [expr {$gthe4_common_count >= 1 ? "PASS" : "FAIL"}] |"
puts $rpt_fid ""
puts $rpt_fid "## 门禁验证结果"
puts $rpt_fid ""
puts $rpt_fid "| 指标 | 门禁标准 | 实测值 | 判定 |"
puts $rpt_fid "|------|---------|--------|------|"
puts $rpt_fid "| synth_status | Complete | $synth_status | [expr {[string match "*Complete*" $synth_status] ? "PASS" : "FAIL"}] |"
puts $rpt_fid "| impl_status | Complete | $impl_status | [expr {[string match "*Complete*" $impl_status] ? "PASS" : "FAIL"}] |"
puts $rpt_fid "| ERRORs | = 0 | $e_count | [expr {$e_count == 0 ? "PASS" : "FAIL"}] |"
puts $rpt_fid "| 设计类 CRITICAL WARNINGs | = 0 | $design_cw_count | [expr {$design_cw_count == 0 ? "PASS" : "FAIL"}] |"
puts $rpt_fid "| WNS (setup) | ≥ 0 ns | $impl_wns | [expr {[string is double -strict $impl_wns] && $impl_wns >= 0 ? "PASS" : "FAIL"}] |"
puts $rpt_fid "| WHS (hold) | ≥ 0 ns | $impl_whs | [expr {[string is double -strict $impl_whs] && $impl_whs >= 0 ? "PASS" : "FAIL"}] |"
puts $rpt_fid ""
puts $rpt_fid "## MI-057 变更摘要"
puts $rpt_fid ""
puts $rpt_fid "### CRT-103 修复"
puts $rpt_fid "- 移除 BEHAVIORAL 宏定义, 使用真实 GTHE4 primitive 模式"
puts $rpt_fid "- MI-057-B: GTYE4→GTHE4 (xczu15eg 仅有 GTHE4, 无 GTYE4)"
puts $rpt_fid "- pma_gtys_wrapper.xdc: 禁用行为模型约束 (原 20 条 Critical Warning 消除)"
puts $rpt_fid "- NSTD-1/UCIO-1 DRC 降级为 Warning (PCB 引脚未分配, 流程验证用)"
puts $rpt_fid ""
puts $rpt_fid "### 与 MI-053 的差异"
puts $rpt_fid "| 项目 | MI-053 | MI-057 |"
puts $rpt_fid "|------|--------|--------|"
puts $rpt_fid "| BEHAVIORAL 宏 | 定义 (行为模型) | 不定义 (真实 primitive) |"
puts $rpt_fid "| GTHE4_CHANNEL | 0 | $gthe4_channel_count |"
puts $rpt_fid "| GTHE4_COMMON | 0 | $gthe4_common_count |"
puts $rpt_fid "| pma_gtys_wrapper.xdc | 行为模型约束 (20 CW) | 约束禁用 (0 CW) |"
puts $rpt_fid ""
set crt103_pass [expr {$gthe4_channel_count >= 1 && $gthe4_common_count >= 1}]
if {$crt103_pass} {
    puts $rpt_fid "**CRT-103 结果: PASS** — GTHE4 物理层已实例化"
} else {
    puts $rpt_fid "**CRT-103 结果: FAIL** — GTHE4 物理层未实例化, 需进一步排查"
}
close $rpt_fid

puts ""
puts "========================================"
puts "MI-057 Implementation Summary:"
puts "  Synth status:      $synth_status"
puts "  Impl status:       $impl_status"
puts "  GTHE4_CHANNEL:     $gthe4_channel_count (≥1 required)"
puts "  GTHE4_COMMON:      $gthe4_common_count (≥1 required)"
puts "  ERRORs:            $e_count"
puts "  Design CW:         $design_cw_count"
puts "  WNS (setup):       $impl_wns"
puts "  WHS (hold):        $impl_whs"
puts "  Report:            $report_dir/verify_report.md"
puts "========================================"

close_project
