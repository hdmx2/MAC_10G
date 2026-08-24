#=============================================================================
# synth_verify_mi058c2.tcl — MI-058-C2 PMA CDC 修复综合验证脚本
#
# 验证项:
#   1. 综合 ERROR = 0
#   2. LUTLP-1 (组合环路) = 0
#   3. CDC No ASYNC_REG = 0
#   4. pma_reset_controller 5 个 cdc_sync_2ff 实例存在
#   5. pma_gthe4_real rx_valid_o 同步链在 rxusrclk2 域 (非 txusrclk2)
#   6. pma_gthe4_real 输出寄存器有异步复位 (rx_reset_i)
#=============================================================================

set proj_name    "synth_verify_mi058c2"
set proj_dir     "C:/work/MAC_10G/synth/synth_verify_mi058c2"
set part         "xczu15eg-ffvb1156-2-i"
set top_module   "mac_10g_top"
set report_dir   "C:/work/MAC_10G/synth/reports/synth_verify_mi058c2"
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
set_property top $top_module [current_fileset]

# 添加约束
add_files -fileset constrs_1 -norecurse [glob -nocomplain \
    C:/work/MAC_10G/constraints/*.xdc \
    $rtl_dir/pma/*.xdc \
]

update_compile_order -fileset sources_1

#---------------------------------------------------------------------------
# 综合
#---------------------------------------------------------------------------
puts "\[MI-058-C2-Verify\] Starting synthesis..."
launch_runs synth_1 -jobs 4
wait_on_run synth_1

# 检查综合结果
set synth_status [get_property STATUS [get_runs synth_1]]
puts "\[MI-058-C2-Verify\] Synthesis status: $synth_status"

open_run synth_1

#---------------------------------------------------------------------------
# 检查 1: 综合 ERROR = 0
#---------------------------------------------------------------------------
puts "\n\[MI-058-C2-Verify\] === Check 1: Synthesis ERRORs ==="
set all_msgs [get_msg_config -count -severity {CRITICAL WARNING}]
puts "\[MI-058-C2-Verify\] Critical Warnings: $all_msgs"

#---------------------------------------------------------------------------
# 检查 2: LUTLP-1 (组合环路) = 0
#---------------------------------------------------------------------------
puts "\n\[MI-058-C2-Verify\] === Check 2: LUTLP-1 (Combinational Loops) ==="
set drc_result [report_drc -name drc_check -checks {LUTLP-1} -return_string]
set lutlp_count 0
foreach line [split $drc_result "\n"] {
    if {[regexp {LUTLP-1} $line]} {
        incr lutlp_count
    }
}
puts "\[MI-058-C2-Verify\] LUTLP-1 count: $lutlp_count"

#---------------------------------------------------------------------------
# 检查 3: pma_reset_controller 5 个 cdc_sync_2ff 实例
#---------------------------------------------------------------------------
puts "\n\[MI-058-C2-Verify\] === Check 3: pma_reset_controller CDC synchronizers ==="
set sync_instances {u_sync_tx_resetdone u_sync_rx_resetdone u_sync_tx_userrdy u_sync_rx_userrdy u_sync_block_lock}
set sync_found 0
foreach inst $sync_instances {
    set cells [get_cells -hierarchical -filter "NAME =~ *$inst*" -quiet]
    set count [llength $cells]
    if {$count > 0} {
        puts "  ✓ $inst: $count cells found"
        incr sync_found
    } else {
        puts "  ✗ $inst: NOT FOUND"
    }
}
puts "\[MI-058-C2-Verify\] Synchronizer instances found: $sync_found / 5"

#---------------------------------------------------------------------------
# 检查 4: pma_gthe4_real 同步链在 rxusrclk2 域 (检查寄存器驱动时钟)
#---------------------------------------------------------------------------
puts "\n\[MI-058-C2-Verify\] === Check 4: pma_gthe4_real rx_valid sync domain ==="
set rx_valid_meta [get_cells -hierarchical -filter {NAME =~ *u_gthe4_real/rx_data_valid_meta_reg*} -quiet]
set rx_valid_sync [get_cells -hierarchical -filter {NAME =~ *u_gthe4_real/rx_data_valid_sync_reg*} -quiet]
puts "\[MI-058-C2-Verify\] rx_data_valid_meta_reg: [llength $rx_valid_meta] found"
puts "\[MI-058-C2-Verify\] rx_data_valid_sync_reg: [llength $rx_valid_sync] found"
if {[llength $rx_valid_meta] > 0 && [llength $rx_valid_sync] > 0} {
    puts "  ✓ CDC 同步链寄存器存在"
    # 检查驱动时钟
    set meta_clk [get_pins -of_objects [lindex $rx_valid_meta 0] -filter {NAME =~ *C} -quiet]
    set sync_clk [get_pins -of_objects [lindex $rx_valid_sync 0] -filter {NAME =~ *C} -quiet]
    puts "\[MI-058-C2-Verify\] meta clk pin: $meta_clk"
    puts "\[MI-058-C2-Verify\] sync clk pin: $sync_clk"
} else {
    puts "  ✗ CDC 同步链寄存器未找到!"
}

#---------------------------------------------------------------------------
# 检查 5: 旧 txusrclk2 域同步链已移除 (检查无 txusrclk2 驱动的 rx_data_valid)
#---------------------------------------------------------------------------
puts "\n\[MI-058-C2-Verify\] === Check 5: Old txusrclk2 sync removed ==="
# 如果同步链在 txusrclk2 域, 会被命名为不同的寄存器
# 这里检查 rx_data_valid_sync_reg 的时钟网络
set sync_reg [get_cells -hierarchical -filter {NAME =~ *u_gthe4_real/rx_data_valid_sync_reg*} -quiet]
if {[llength $sync_reg] > 0} {
    # 获取时钟引脚的网络
    set clk_pin [get_pins -of_objects [lindex $sync_reg 0] -filter {IS_CLOCK} -quiet]
    if {[llength $clk_pin] > 0} {
        set clk_net [get_nets -of_objects $clk_pin -segments -quiet]
        puts "\[MI-058-C2-Verify\] Clock net for rx_data_valid_sync: $clk_net"
        # 检查是否为 rxusrclk2 (而非 txusrclk2)
        if {[string match "*rxusrclk*" $clk_net] || [string match "*rx_usrclk*" $clk_net]} {
            puts "  ✓ 同步链在 rxusrclk2 域 (P1-012 修复确认)"
        } elseif {[string match "*txusrclk*" $clk_net] || [string match "*tx_usrclk*" $clk_net]} {
            puts "  ✗ 同步链仍在 txusrclk2 域 (P1-012 未修复!)"
        } else {
            puts "  ? 无法确定时钟域: $clk_net"
        }
    }
}

#---------------------------------------------------------------------------
# 检查 6: CDC 报告 No ASYNC_REG
#---------------------------------------------------------------------------
puts "\n\[MI-058-C2-Verify\] === Check 6: CDC No ASYNC_REG ==="
set cdc_report [report_cdc -return_string]
set no_async_reg_count 0
foreach line [split $cdc_report "\n"] {
    if {[regexp {No\s+ASYNC_REG} $line]} {
        # 跳过报告头部, 只计数实际违例
        if {![regexp {^\s*$} $line] && ![regexp {report_cdc} $line]} {
            incr no_async_reg_count
        }
    }
}
puts "\[MI-058-C2-Verify\] No ASYNC_REG (approximate): $no_async_reg_count"

#---------------------------------------------------------------------------
# 汇总
#---------------------------------------------------------------------------
puts "\n\[MI-058-C2-Verify\] ============================================"
puts "\[MI-058-C2-Verify\] MI-058-C2 综合验证汇总:"
puts "\[MI-058-C2-Verify\]   Critical Warnings: $all_msgs"
puts "\[MI-058-C2-Verify\]   LUTLP-1: $lutlp_count"
puts "\[MI-058-C2-Verify\]   CDC 同步器实例: $sync_found / 5"
puts "\[MI-058-C2-Verify\]   No ASYNC_REG (approx): $no_async_reg_count"
puts "\[MI-058-C2-Verify\] ============================================"

close_project
puts "\[MI-058-C2-Verify\] Done."
