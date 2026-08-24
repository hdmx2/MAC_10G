#=============================================================================
# verify_cdc_async_reg.tcl — CDC ASYNC_REG 标注验证脚本
# 项目: MAC_10G Phase 1
# 对应评审项: CRT-002 (CDC ASYNC_REG 标注)
# MI-042: 综合后验证所有 CDC 同步器寄存器已正确标注 ASYNC_REG
#
# 用法:
#   vivado -mode batch -source verify_cdc_async_reg.tcl
#   或在 Vivado GUI 中打开综合后设计, source 此脚本
#
# 检查项:
#   1. report_cdc 中无 "No ASYNC_REG" 违例
#   2. 所有 CDC 同步器寄存器均有 ASYNC_REG=TRUE 属性
#   3. CDC 路径统计汇总
#=============================================================================

puts "============================================"
puts "CDC ASYNC_REG 验证 (MI-042, CRT-002)"
puts "============================================"

# --- 1. 生成 report_cdc ---
set cdc_rpt "synth/reports/gjb_review_2026-002/cdc_report_post_synth.rpt"
file mkdir [file dirname $cdc_rpt]

if {[catch {report_cdc -verbose -file $cdc_rpt} err]} {
    puts "WARNING: report_cdc 失败: $err"
    puts "  可能原因: 设计未打开或未综合。请先打开综合后设计。"
} else {
    puts "[INFO] CDC 报告已生成: $cdc_rpt"
}

# --- 2. 检查 ASYNC_REG 属性标注 ---
puts "\n--- ASYNC_REG 属性检查 ---"

# 2a. reset_sync 同步链寄存器
set rst_instances {u_rst_xgmii u_rst_pcs u_rst_s_axi u_rst_gt_ref}
set rst_regs {sync_ff1_reg sync_ff2_reg sync_rst_n_out_r_reg}
set rst_total 0
set rst_async 0

foreach inst $rst_instances {
    foreach reg $rst_regs {
        set cells [get_cells -hier -filter "NAME =~ *${inst}/${reg}*" -quiet]
        foreach c $cells {
            incr rst_total
            set val [get_property ASYNC_REG $c]
            if {$val eq "TRUE"} {
                incr rst_async
            } else {
                puts "  [MISS] $c: ASYNC_REG=$val (期望 TRUE)"
            }
        }
    }
}
puts "reset_sync: ${rst_async}/${rst_total} 寄存器已标注 ASYNC_REG=TRUE"

# 2b. cdc_sync_2ff 同步链寄存器 (在 cdc_async_fifo 中)
set fifo_instances {u_tx_cdc u_rx_cdc}
set sync_instances {u_wptr_sync u_rptr_sync}
set sync_total 0
set sync_async 0

foreach fifo $fifo_instances {
    foreach sync $sync_instances {
        set cells [get_cells -hier -filter "NAME =~ *${fifo}/${sync}/gen_sync_chain.sync_stage*reg*" -quiet]
        foreach c $cells {
            incr sync_total
            set val [get_property ASYNC_REG $c]
            if {$val eq "TRUE"} {
                incr sync_async
            } else {
                puts "  [MISS] $c: ASYNC_REG=$val (期望 TRUE)"
            }
        }
    }
}
puts "cdc_sync_2ff: ${sync_async}/${sync_total} 寄存器已标注 ASYNC_REG=TRUE"

# --- 3. 汇总 ---
puts "\n============================================"
puts "ASYNC_REG 验证汇总:"
puts "  reset_sync 同步链: ${rst_async}/${rst_total}"
puts "  cdc_sync_2ff 同步链: ${sync_async}/${sync_total}"
set total [expr {$rst_total + $sync_total}]
set async [expr {$rst_async + $sync_async}]
puts "  总计: ${async}/${total}"

if {$total > 0 && $async == $total} {
    puts "  结论: PASS — 所有 CDC 同步器寄存器已正确标注 ASYNC_REG"
} elseif {$total == 0} {
    puts "  结论: SKIP — 未找到同步器寄存器 (设计可能未综合或实例名不匹配)"
} else {
    puts "  结论: FAIL — 部分寄存器缺少 ASYNC_REG 标注"
}
puts "============================================"

# --- 4. 检查 report_cdc 中的 "No ASYNC_REG" ---
if {[file exists $cdc_rpt]} {
    puts "\n--- 检查 report_cdc 中的违例 ---"
    set fp [open $cdc_rpt r]
    set content [read $fp]
    close $fp

    set no_async_count [regexp -all {No ASYNC_REG} $content]
    if {$no_async_count > 0} {
        puts "  [FAIL] 发现 ${no_async_count} 处 'No ASYNC_REG' 违例"
    } else {
        puts "  [PASS] 未发现 'No ASYNC_REG' 违例"
    }

    # 检查 unsafe CDC 路径
    set unsafe_count [regexp -all {unsafe} $content]
    if {$unsafe_count > 0} {
        puts "  [WARN] 发现 ${unsafe_count} 处 'unsafe' CDC 路径 (需人工审查)"
    }
}
