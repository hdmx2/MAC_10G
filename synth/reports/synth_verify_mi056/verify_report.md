# MI-056 CRT-105/CRT-107 综合验证报告

**日期**: 2026-08-12
**Vivado 版本**: 2020.2
**�?标器�?**: xczu15eg-ffvb1156-2-i
**顶层模块**: mac_10g_top

## 1. 综合状�?

| 项目 | 结果 |
|------|------|
| 综合状�? | synth_design Complete! |
| ERROR 计数 (前缀匹配) | 0 |
| Critical Warning 计数 (前缀匹配) | 20 |

## 2. CRT-105 SLVERR 锁存验证

| 检查项 | 门�?? | 实测 | 结果 |
|--------|------|------|------|
| LUTLP-1 组合�?�? | 0 | 0 | PASS |
| TIMING-23 组合�?�? | 0 | 0 | PASS |
| wr_err_latched 寄存器存圡� | 1 | 1 | PASS |

## 3. CRT-107 安全/统�??/温度验证

| 检查项 | 门�?? | 实测 | 结果 |
|--------|------|------|------|
| temp_sensor_i �?口存圡� | 1 | 1 | PASS |
| rx_block_valid_o �?口连�? | 1 | 0 | FAIL |
| stats_snapshot 网络存在 | 1 | 0 | FAIL |
| sec_unlock 网络存在 | 1 | 0 | FAIL |

## 4. 回归检�? (MI-054 CDC �?回归)

| 检查项 | 门�?? | 实测 | 结果 |
|--------|------|------|------|
| report_cdc No ASYNC_REG | 0 | 1 | FAIL |

## 5. Critical Warning 详情

- `CRITICAL WARNING: [Vivado 12-4739] create_clock:No valid object(s) found for '-objects [get_ports clk]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:92]`
- `CRITICAL WARNING: [Vivado 12-4739] set_input_delay:No valid object(s) found for '-objects [get_ports {tx_reset_i rx_reset_i}]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:100]`
- `CRITICAL WARNING: [Vivado 12-4739] set_input_delay:No valid object(s) found for '-objects [get_ports {tx_reset_i rx_reset_i}]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:101]`
- `CRITICAL WARNING: [Vivado 12-4739] set_input_delay:No valid object(s) found for '-objects [get_ports {tx_userrdy_i rx_userrdy_i}]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:102]`
- `CRITICAL WARNING: [Vivado 12-4739] set_input_delay:No valid object(s) found for '-objects [get_ports {tx_userrdy_i rx_userrdy_i}]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:103]`
- `CRITICAL WARNING: [Vivado 12-4739] set_input_delay:No valid object(s) found for '-objects [get_ports {tx_data_i[*]}]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:104]`
- `CRITICAL WARNING: [Vivado 12-4739] set_input_delay:No valid object(s) found for '-objects [get_ports {tx_data_i[*]}]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:105]`
- `CRITICAL WARNING: [Vivado 12-4739] set_input_delay:No valid object(s) found for '-objects [get_ports tx_valid_i]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:106]`
- `CRITICAL WARNING: [Vivado 12-4739] set_input_delay:No valid object(s) found for '-objects [get_ports tx_valid_i]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:107]`
- `CRITICAL WARNING: [Vivado 12-4739] set_output_delay:No valid object(s) found for '-objects [get_ports tx_ready_o]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:110]`
- `CRITICAL WARNING: [Vivado 12-4739] set_output_delay:No valid object(s) found for '-objects [get_ports tx_ready_o]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:111]`
- `CRITICAL WARNING: [Vivado 12-4739] set_output_delay:No valid object(s) found for '-objects [get_ports {rx_data_o[*]}]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:112]`
- `CRITICAL WARNING: [Vivado 12-4739] set_output_delay:No valid object(s) found for '-objects [get_ports {rx_data_o[*]}]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:113]`
- `CRITICAL WARNING: [Vivado 12-4739] set_output_delay:No valid object(s) found for '-objects [get_ports rx_valid_o]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:114]`
- `CRITICAL WARNING: [Vivado 12-4739] set_output_delay:No valid object(s) found for '-objects [get_ports rx_valid_o]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:115]`
- `CRITICAL WARNING: [Vivado 12-4739] set_output_delay:No valid object(s) found for '-objects [get_ports {tx_resetdone_o rx_resetdone_o}]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:116]`
- `CRITICAL WARNING: [Vivado 12-4739] set_output_delay:No valid object(s) found for '-objects [get_ports {tx_resetdone_o rx_resetdone_o}]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:117]`
- `CRITICAL WARNING: [Vivado 12-4739] set_output_delay:No valid object(s) found for '-objects [get_ports pll_locked_o]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:118]`
- `CRITICAL WARNING: [Vivado 12-4739] set_output_delay:No valid object(s) found for '-objects [get_ports pll_locked_o]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:119]`
- `CRITICAL WARNING: [Vivado 12-4739] set_false_path:No valid object(s) found for '-from [get_ports {tx_reset_i rx_reset_i tx_userrdy_i rx_userrdy_i}]'. [C:/work/MAC_10G/rtl/pma/pma_gtys_wrapper.xdc:123]`

## 6. 总结

**MI-056 综合验证: 存在 FAIL �?, 需进一步整�?**

## 7. �?改文件清�?

| 文件 | �?改内�? |
|------|---------|
| rtl/interface/axi_lite_if.sv | SLVERR 锁存 (wr_err_latched) + 读通道 SLVERR (ar_unmapped) + 引用 SEC_UNLOCK_CODE |
| rtl/mac/mac_10g_pkg.sv | SEC_UNLOCK_CODE 集中定义 (KEY^MASK 混淆) |
| rtl/mgmt/sec_boot_protect.sv | UNLOCK_CODE 默�?�值引甡� SEC_UNLOCK_CODE |
| rtl/top/mac_10g_top.sv | temp_sensor_i 输入 + stats_snapshot_pulse + PCS RX block 统�?�连�? |
| rtl/pcs/pcs_pma_wrapper.sv | rx_block_valid_o/rx_block_invalid_o 输出�?�? |
| rtl/mgmt/csr_reg_map.sv | stats_csr_wr_en_o 统�?�清零写使能 |
