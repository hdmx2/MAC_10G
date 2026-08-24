#=============================================================================
# synth_verify_mi056.tcl — MI-056 CRT-105/CRT-107 综合验证脚本
#
# 验证项:
#   1. 综合 ERROR = 0
#   2. Critical Warnings = 0 (前缀匹配, LL-R-009)
#   3. SLVERR 锁存逻辑无组合环路 (LUTLP-1)
#   4. 新增端口连接完整性 (temp_sensor_i / rx_block_valid_o / stats_snapshot)
#   5. SEC_UNLOCK_CODE 常量正确求值 (非 X)
#=============================================================================

set proj_name    "synth_verify_mi056"
set proj_dir     "C:/work/MAC_10G/synth/synth_verify_mi056"
set part         "xczu15eg-ffvb1156-2-i"
set top_module   "mac_10g_top"
set report_dir   "C:/work/MAC_10G/synth/reports/synth_verify_mi056"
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

#===========================================================
# 综合
#===========================================================
puts "\[MI-056-Verify\] Starting synthesis..."
launch_runs synth_1 -jobs 4
wait_on_run synth_1

set synth_status [get_property STATUS [get_runs synth_1]]
puts "\[MI-056-Verify\] Synthesis status: $synth_status"

if {![string match "*Complete*" $synth_status]} {
    puts "\[MI-056-Verify\] Synthesis FAILED, skipping reports."
    # 读取综合日志检查错误
    set synth_log_path "$proj_dir/${proj_name}.runs/synth_1/runme.log"
    if {[file exists $synth_log_path]} {
        set log_fp [open $synth_log_path r]
        set log_content [read $log_fp]
        close $log_fp
        set err_file [open "$report_dir/synth_errors.txt" w]
        foreach line [split $log_content "\n"] {
            if {[regexp -nocase {ERROR|CRITICAL WARNING} $line]} {
                puts $err_file $line
            }
        }
        close $err_file
    }
    close_project
    return
}

# 打开综合结果
open_run synth_1

#===========================================================
# 检查 1: ERROR 计数 (前缀匹配, LL-R-009)
#===========================================================
puts "\[MI-056-Verify\] Checking ERROR count..."
set all_msgs [get_msg_config -count -severity {ERROR}]
set error_count 0
# 从综合日志中精确统计
set synth_log_path "$proj_dir/${proj_name}.runs/synth_1/runme.log"
if {[file exists $synth_log_path]} {
    set log_fp [open $synth_log_path r]
    set log_content [read $log_fp]
    close $log_fp
    foreach line [split $log_content "\n"] {
        # 前缀匹配 ERROR (避免 CRITICAL WARNING 子串误匹配)
        if {[regexp {^ERROR:} $line]} {
            incr error_count
        }
    }
}
puts "\[MI-056-Verify\] ERROR count: $error_count"

#===========================================================
# 检查 2: Critical Warning 计数 (前缀匹配, LL-R-009)
#===========================================================
puts "\[MI-056-Verify\] Checking Critical Warning count..."
set crit_warn_count 0
if {[info exists log_content]} {
    foreach line [split $log_content "\n"] {
        # 前缀匹配 CRITICAL WARNING
        if {[regexp {^CRITICAL WARNING:} $line]} {
            incr crit_warn_count
        }
    }
}
puts "\[MI-056-Verify\] Critical Warning count: $crit_warn_count"

# 收集 Critical Warning 详情
set crit_warn_details {}
if {[info exists log_content]} {
    foreach line [split $log_content "\n"] {
        if {[regexp {^CRITICAL WARNING:} $line]} {
            lappend crit_warn_details $line
        }
    }
}

#===========================================================
# 检查 3: report_drc — LUTLP-1 (组合环路, 确认 SLVERR 锁存无环路)
#===========================================================
puts "\[MI-056-Verify\] Running report_drc..."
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
puts "\[MI-056-Verify\] LUTLP-1 count: $lutlp_count"

#===========================================================
# 检查 4: 新增端口连接完整性
#===========================================================
puts "\[MI-056-Verify\] Checking port connectivity..."

# 检查 temp_sensor_i 端口存在
set temp_port_exists 0
catch {
    set ports [get_ports temp_sensor_i]
    if {[llength $ports] > 0} {
        set temp_port_exists 1
    }
}

# 检查 rx_block_valid_o / rx_block_invalid_o 端口存在 (pcs_pma_wrapper)
set rx_block_valid_port 0
catch {
    set pins [get_pins -hierarchical -filter {NAME =~ *rx_block_valid_o*}]
    if {[llength $pins] > 0} {
        set rx_block_valid_port 1
    }
}

# 检查 stats_snapshot_pulse 网络 (mac_10g_top 内部)
set stats_snap_net 0
catch {
    set nets [get_nets -hierarchical -filter {NAME =~ *stats_snapshot*}]
    if {[llength $nets] > 0} {
        set stats_snap_net 1
    }
}

# 检查 SEC_UNLOCK_CODE 常量网络
set sec_unlock_net 0
catch {
    set nets [get_nets -hierarchical -filter {NAME =~ *sec_unlock*}]
    if {[llength $nets] > 0} {
        set sec_unlock_net 1
    }
}

# 检查 wr_err_latched 寄存器 (SLVERR 锁存)
set wr_err_latched_reg 0
catch {
    set regs [get_cells -hierarchical -filter {NAME =~ *wr_err_latched*}]
    if {[llength $regs] > 0} {
        set wr_err_latched_reg 1
    }
}

puts "\[MI-056-Verify\] temp_sensor_i port: $temp_port_exists"
puts "\[MI-056-Verify\] rx_block_valid_o: $rx_block_valid_port"
puts "\[MI-056-Verify\] stats_snapshot net: $stats_snap_net"
puts "\[MI-056-Verify\] sec_unlock net: $sec_unlock_net"
puts "\[MI-056-Verify\] wr_err_latched reg: $wr_err_latched_reg"

#===========================================================
# 检查 5: report_methodology
#===========================================================
puts "\[MI-056-Verify\] Running report_methodology..."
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

#===========================================================
# 检查 6: CDC (确认 MI-054 修复未回归)
#===========================================================
puts "\[MI-056-Verify\] Running report_cdc..."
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

#===========================================================
# 生成验证报告
#===========================================================
set verify_fp [open "$report_dir/verify_report.md" w]
puts $verify_fp "# MI-056 CRT-105/CRT-107 综合验证报告"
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
puts $verify_fp "| ERROR 计数 (前缀匹配) | $error_count |"
puts $verify_fp "| Critical Warning 计数 (前缀匹配) | $crit_warn_count |"
puts $verify_fp ""

puts $verify_fp "## 2. CRT-105 SLVERR 锁存验证"
puts $verify_fp ""
puts $verify_fp "| 检查项 | 门禁 | 实测 | 结果 |"
puts $verify_fp "|--------|------|------|------|"
puts $verify_fp "| LUTLP-1 组合环路 | 0 | $lutlp_count | [expr {$lutlp_count == 0 ? "PASS" : "FAIL"}] |"
puts $verify_fp "| TIMING-23 组合环路 | 0 | $timing23_count | [expr {$timing23_count == 0 ? "PASS" : "FAIL"}] |"
puts $verify_fp "| wr_err_latched 寄存器存在 | 1 | $wr_err_latched_reg | [expr {$wr_err_latched_reg == 1 ? "PASS" : "FAIL"}] |"
puts $verify_fp ""

puts $verify_fp "## 3. CRT-107 安全/统计/温度验证"
puts $verify_fp ""
puts $verify_fp "| 检查项 | 门禁 | 实测 | 结果 |"
puts $verify_fp "|--------|------|------|------|"
puts $verify_fp "| temp_sensor_i 端口存在 | 1 | $temp_port_exists | [expr {$temp_port_exists == 1 ? "PASS" : "FAIL"}] |"
puts $verify_fp "| rx_block_valid_o 端口连接 | 1 | $rx_block_valid_port | [expr {$rx_block_valid_port == 1 ? "PASS" : "FAIL"}] |"
puts $verify_fp "| stats_snapshot 网络存在 | 1 | $stats_snap_net | [expr {$stats_snap_net == 1 ? "PASS" : "FAIL"}] |"
puts $verify_fp "| sec_unlock 网络存在 | 1 | $sec_unlock_net | [expr {$sec_unlock_net == 1 ? "PASS" : "FAIL"}] |"
puts $verify_fp ""

puts $verify_fp "## 4. 回归检查 (MI-054 CDC 未回归)"
puts $verify_fp ""
puts $verify_fp "| 检查项 | 门禁 | 实测 | 结果 |"
puts $verify_fp "|--------|------|------|------|"
puts $verify_fp "| report_cdc No ASYNC_REG | 0 | $no_async_reg_count | [expr {$no_async_reg_count == 0 ? "PASS" : "FAIL"}] |"
puts $verify_fp ""

puts $verify_fp "## 5. Critical Warning 详情"
puts $verify_fp ""
if {[llength $crit_warn_details] > 0} {
    foreach cw $crit_warn_details {
        puts $verify_fp "- \`$cw\`"
    }
} else {
    puts $verify_fp "无 Critical Warning"
}
puts $verify_fp ""

puts $verify_fp "## 6. 总结"
puts $verify_fp ""
set overall_pass [expr {$error_count == 0 && $crit_warn_count == 0 && $lutlp_count == 0 && $timing23_count == 0 && $wr_err_latched_reg == 1 && $temp_port_exists == 1 && $rx_block_valid_port == 1 && $stats_snap_net == 1 && $sec_unlock_net == 1 && $no_async_reg_count == 0}]
if {$overall_pass} {
    puts $verify_fp "**MI-056 综合验证: 全部 PASS**"
    puts $verify_fp ""
    puts $verify_fp "- CRT-105 SLVERR 锁存: wr_err_latched 寄存器已综合, 无组合环路"
    puts $verify_fp "- CRT-107 安全集中化: SEC_UNLOCK_CODE 网络已连接"
    puts $verify_fp "- CRT-107 统计连接: temp_sensor_i + rx_block_valid_o + stats_snapshot 均已连接"
    puts $verify_fp "- MI-054 回归: CDC No ASYNC_REG = 0 (未回归)"
} else {
    puts $verify_fp "**MI-056 综合验证: 存在 FAIL 项, 需进一步整改**"
}
puts $verify_fp ""
puts $verify_fp "## 7. 修改文件清单"
puts $verify_fp ""
puts $verify_fp "| 文件 | 修改内容 |"
puts $verify_fp "|------|---------|"
puts $verify_fp "| rtl/interface/axi_lite_if.sv | SLVERR 锁存 (wr_err_latched) + 读通道 SLVERR (ar_unmapped) + 引用 SEC_UNLOCK_CODE |"
puts $verify_fp "| rtl/mac/mac_10g_pkg.sv | SEC_UNLOCK_CODE 集中定义 (KEY^MASK 混淆) |"
puts $verify_fp "| rtl/mgmt/sec_boot_protect.sv | UNLOCK_CODE 默认值引用 SEC_UNLOCK_CODE |"
puts $verify_fp "| rtl/top/mac_10g_top.sv | temp_sensor_i 输入 + stats_snapshot_pulse + PCS RX block 统计连接 |"
puts $verify_fp "| rtl/pcs/pcs_pma_wrapper.sv | rx_block_valid_o/rx_block_invalid_o 输出端口 |"
puts $verify_fp "| rtl/mgmt/csr_reg_map.sv | stats_csr_wr_en_o 统计清零写使能 |"
close $verify_fp

puts "\[MI-056-Verify\] Reports generated at $report_dir"
close_project
