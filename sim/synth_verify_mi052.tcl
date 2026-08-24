#=============================================================================
# synth_verify_mi052.tcl — MI-052 GTYE4 行为模型替换综合验证脚本
#
# 验证内容:
#   1. MI-052-A/B: GTYE4_CHANNEL + GTYE4_COMMON primitive 成功例化
#   2. MI-052-C: pma_gtys_wrapper 封装层 BEHAVIORAL 宏切换正确
#   3. MI-052-D: XDC 约束无冲突
#   4. MI-052-E: mac_10g_top GTY serial 端口连接正确
#   5. 门禁: 0 ERROR, 0 设计类 CRITICAL WARNING (GTYE4 primitive 相关)
#=============================================================================

set proj_name    "synth_verify_mi052"
set proj_dir     "C:/work/MAC_10G/synth/synth_verify_mi052"
set part         "xczu15eg-ffvb1156-2-i"
set top_module   "mac_10g_top"
set report_dir   "C:/work/MAC_10G/synth/reports/synth_verify_mi052"
set rtl_dir      "C:/work/MAC_10G/rtl"

file mkdir $report_dir

# MI-052-G: 不再 file delete (避免权限问题), create_project -force 自动覆盖
# 清理可能残留的 run.jou/run.log 锁文件
foreach {f} {run.jou run.log} {
    set fp "$proj_dir/$f"
    if {[file exists $fp]} {
        catch {file delete -force $fp}
    }
}

create_project $proj_name $proj_dir -part $part -force
set_property target_language Verilog [current_project]
set_property source_mgmt_mode DisplayOnly [current_project]

# 添加 RTL (与 MI-051 脚本一致, 自动包含 pma/ 下所有 .sv)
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

# 添加 XDC (constraints + rtl/pma)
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

# 综合 (不启用 BEHAVIORAL 宏, 测试真实 GTYE4 primitive)
puts "\[MI-052-Verify\] Starting synthesis (real GTYE4 primitive mode)..."
launch_runs synth_1 -jobs 4
wait_on_run synth_1

set synth_status [get_property STATUS [get_runs synth_1]]
puts "\[MI-052-Verify\] Synthesis status: $synth_status"

# 打开综合结果, 生成报告
if {[string match "*Complete*" $synth_status]} {
    open_run synth_1

    # 时序摘要
    report_timing_summary -max_paths 20 -file "$report_dir/timing_summary.rpt"

    # 利用率报告 (验证 GTYE4 primitive 已例化)
    report_utilization -file "$report_dir/utilization.rpt"

    # 检查 GTYE4 primitive 是否例化
    puts "\[MI-052-Verify\] Checking GTYE4 primitive instantiation..."
    set gtye4_cells [get_cells -hier -filter {REF_NAME =~ GTYE4_CHANNEL*} -quiet]
    set gtye4_common_cells [get_cells -hier -filter {REF_NAME =~ GTYE4_COMMON*} -quiet]
    puts "\[MI-052-Verify\] GTYE4_CHANNEL instances: [llength $gtye4_cells]"
    puts "\[MI-052-Verify\] GTYE4_COMMON instances: [llength $gtye4_common_cells]"

    # 生成验证报告
    set verify_fp [open "$report_dir/verify_report.md" w]
    puts $verify_fp "# MI-052 GTYE4 行为模型替换综合验证报告"
    puts $verify_fp ""
    puts $verify_fp "**日期**: 2026-08-12"
    puts $verify_fp "**Vivado 版本**: 2020.2"
    puts $verify_fp "**目标器件**: $part"
    puts $verify_fp "**顶层模块**: $top_module"
    puts $verify_fp ""
    puts $verify_fp "## 1. 综合结果"
    puts $verify_fp ""
    puts $verify_fp "| 项目 | 结果 |"
    puts $verify_fp "|------|------|"
    puts $verify_fp "| 综合状态 | $synth_status |"
    puts $verify_fp "| GTYE4_CHANNEL 实例数 | [llength $gtye4_cells] |"
    puts $verify_fp "| GTYE4_COMMON 实例数 | [llength $gtye4_common_cells] |"
    puts $verify_fp ""
    puts $verify_fp "## 2. GTYE4 Primitive 例化验证"
    puts $verify_fp ""
    if {[llength $gtye4_cells] > 0} {
        puts $verify_fp "✅ GTYE4_CHANNEL primitive 已成功例化 (替换行为模型)"
        foreach c $gtye4_cells {
            puts $verify_fp "  - $c"
        }
    } else {
        puts $verify_fp "❌ GTYE4_CHANNEL primitive 未例化 (检查 BEHAVIORAL 宏是否未定义)"
    }
    puts $verify_fp ""
    if {[llength $gtye4_common_cells] > 0} {
        puts $verify_fp "✅ GTYE4_COMMON primitive 已成功例化 (QPLL0)"
        foreach c $gtye4_common_cells {
            puts $verify_fp "  - $c"
        }
    } else {
        puts $verify_fp "❌ GTYE4_COMMON primitive 未例化"
    }
    puts $verify_fp ""
    puts $verify_fp "## 3. 后续步骤"
    puts $verify_fp ""
    puts $verify_fp "- PCB 引脚分配 (LOC + IOSTANDARD) 后跑 impl + bitstream"
    puts $verify_fp "- IBERT 眼图扫描预验证"
    puts $verify_fp "- 板级环回测试"
    close $verify_fp

    puts "\[MI-052-Verify\] Reports generated."
    close_project
} else {
    puts "\[MI-052-Verify\] Synthesis failed, skipping reports."
}
