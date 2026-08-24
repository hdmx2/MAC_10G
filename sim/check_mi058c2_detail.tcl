# 精确检查 LUTLP-1 和 CDC No ASYNC_REG
open_project C:/work/MAC_10G/synth/synth_verify_mi058c2/synth_verify_mi058c2.xpr
open_run synth_1

# 精确 LUTLP-1 检查
puts "=== LUTLP-1 DRC Check ==="
set drc_result [report_drc -checks {LUTLP-1} -return_string]
puts $drc_result

# 统计实际违例 (非 header 行)
set real_lutlp 0
foreach line [split $drc_result "\n"] {
    if {[regexp {^ERROR} $line] || [regexp {^CRITICAL} $line] || [regexp {^WARNING} $line]} {
        if {[regexp {LUTLP-1} $line]} {
            incr real_lutlp
            puts "  REAL LUTLP-1: $line"
        }
    }
}
puts "Real LUTLP-1 violations: $real_lutlp"

# 精确 CDC No ASYNC_REG 检查
puts "\n=== CDC No ASYNC_REG Detail ==="
set cdc_report [report_cdc -return_string]
# 写入文件以便检查
set fp [open "C:/work/MAC_10G/synth/reports/synth_verify_mi058c2/cdc_report.txt" w]
puts $fp $cdc_report
close $fp

# 查找实际违例行 (有 source/destination 的行)
set real_no_async 0
foreach line [split $cdc_report "\n"] {
    if {[regexp {No\s+ASYNC_REG} $line]} {
        # 跳过 header 行 (包含 "Severity" 或 "---")
        if {![regexp {Severity} $line] && ![regexp {^---} $line] && ![regexp {^===} $line]} {
            incr real_no_async
            puts "  CDC line: $line"
        }
    }
}
puts "Real No ASYNC_REG violations: $real_no_async"

close_project
