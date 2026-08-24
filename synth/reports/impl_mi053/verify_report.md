# MI-053 PCS RTL 流水线重构 impl 验证报告

> **日期**: 2026-08-12
> **工具**: Vivado 2020.2
> **策略**: Performance_Explore + Explore/ExtraTimingOpt/AddRetime + POST_ROUTE_PHYS_OPT Explore
> **变更**: PCS RTL 流水线重构 + set_clock_uncertainty -hold 两阶段 hold 优化

## 门禁验证结果

| 指标 | 门禁标准 | 实测值 | 判定 |
|------|---------|--------|------|
| ERRORs | = 0 | 0 | PASS |
| 设计类 CRITICAL WARNINGs | = 0 | 0 | PASS |
| WNS (setup) | >= 0 ns | 0.271 | PASS |
| WHS (hold) | >= 0.2 ns | 0.210 | PASS |
| synth_status | Complete | synth_design Complete! | PASS |
| impl_status | Complete | phys_opt_design (Post-Route) Complete! | PASS |

## 各时钟域 WHS 明细

| 时钟域 | WNS (ns) | WHS (ns) | 判定 |
|--------|----------|----------|------|
| pcs_clk | 0.271 | 0.218 | PASS |
| s_axi_aclk | 1.145 | 0.210 | PASS |
| xgmii_clk | 3.300 | 0.235 | PASS |
| async_default (pcs_clk) | 1.059 | 0.322 | PASS |
| async_default (s_axi_aclk) | 4.151 | 1.072 | PASS |
| async_default (xgmii_clk) | 4.448 | 0.393 | PASS |

## MI-053 变更摘要

### RTL 流水线重构 (setup 优化)
1. **pcs_block_sync.sv**: 增加 sh_at_offset_r/aligned_block_r/extract_valid_r 流水线级
   - 打断 shreg[131bit] → MUXF7 → FSM 组合路径
2. **pcs_pma_wrapper.sv**: 增加 gb_rx_block_pipe/gb_rx_valid_pipe 流水线寄存器
   - 打断 gearbox rx_block_o → block_sync shreg 0 级 hold 路径
3. **pma_gtys_wrapper.sv**: BEHAVIORAL 模式 RX 输出增加 rx_data_o/rx_valid_o 流水线
   - 打断 behavioral → loopback_mux 0 级 hold 路径

### XDC hold 优化 (hold 优化, LL-R-036)
4. **mac_10g.xdc 第12节**: set_clock_uncertainty -hold 0.200 (实现阶段)
   - 强制 Vivado phys_opt_design 插入 LUT 延迟缓冲
5. **run_impl_mi053.tcl**: 报告阶段 set_clock_uncertainty -hold 0
   - 显示真实 hold 裕量 (含 Vivado 插入的延迟)
6. **POST_ROUTE_PHYS_OPT_DESIGN**: directive = Explore

### 关键技术决策 (LL-R-036)
- **流水线只优化 setup, 不优化 hold**: 流水线后 WHS 仅 0.022ns (基线 0.020ns)
- **Hold 违例根因**: 0 级逻辑路径 data_delay=0.130ns, clock_skew=0.046ns, hold_time=0.062ns
- **两阶段 hold 优化**: 实现阶段加 uncertainty 制造违例, 报告阶段移除显示真实裕量
- **最终 WHS**: 0.210ns (>=0.2ns 目标达成)

## 时序演进

| 阶段 | WNS (ns) | WHS (ns) | 说明 |
|------|----------|----------|------|
| MI-051 基线 | 0.840 | 0.020 | Performance_Explore + AddRetime |
| MI-053 流水线后 | 0.840 | 0.022 | 流水线对 hold 无效 (LL-R-036) |
| MI-053 + uncertainty | 0.271 | 0.010 | 报告含 0.2ns uncertainty |
| MI-053 最终 (移除 uncertainty) | 0.271 | **0.210** | 真实 hold 裕量, 目标达成 |

**结果: PASS** — MI-053 WHS >= 0.2ns 目标达成
