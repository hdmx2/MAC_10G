# TR-2026-004 评审意见 — FPGA性能专家

> 评审依据:GJB 7400-2012《航天用FPGA设计要求》、GJB 5310-2010《军用集成电路可靠性设计要求》
> 评审对象:10G MAC IP FPGA实现项目(器件 xczu15eg-ffvb1156-2-i,Vivado 2020.2)
> 评审批次:synth_verify_mi059f(报告日期 2026-08-13 08:43)
> 上一轮:TR-2026-003 已于 2026-08-13 闭环通过(WNS=0.010ns/WHS=0.210ns)
> 评审角色:FPGA性能专家(时序/CDC/资源利用率)
> 评审日期:2026-08-13

---

## 一、评审范围

本轮 TR-2026-004 以 `synth_verify_mi059f` 目录实现报告为对象,对 10G MAC IP FPGA 项目进行时序门禁、跨时钟域(CDC)完整性、资源利用率与方法论合规性评审。重点复核 GJB 硬约束六项门禁,并对 TR-2026-003 闭环报告中未充分分析的"CDC Unknown 端点(466个)"新关注点进行深度评估。

评审覆盖以下报告与约束文件:

| 类别 | 文件 | 路径 |
|------|------|------|
| 时序(真实裕量) | timing_summary_impl.rpt | synth\reports\synth_verify_mi059f\ |
| 时序(含hold uncertainty) | timing_summary_impl_with_uncertainty.rpt | 同上 |
| CDC(实现) | cdc_impl.rpt | 同上 |
| CDC(综合) | cdc_synth.rpt | 同上 |
| 方法论 | methodology_impl.rpt | 同上 |
| DRC | drc_impl.rpt | 同上 |
| 资源利用率 | utilization_impl.rpt | 同上 |
| 主约束 | mac_10g.xdc | constraints\ |
| CDC约束 | cdc_timing.xdc | constraints\ |
| 经验教训 | Lessons_Learned_Remediation.md(LL-R-036) | docs\ |

时钟域定义(三主时钟 + GT参考时钟):

| 时钟 | 频率 | 周期 | 用途 |
|------|------|------|------|
| pcs_clk | 322.269 MHz | 3.103 ns | PCS/PMA 核心域 |
| s_axi_aclk | 100.000 MHz | 10.000 ns | AXI4-Lite 配置/状态域 |
| xgmii_clk | 156.250 MHz | 6.400 ns | XGMII 数据域 |
| gt_refclk | 156.250 MHz | 6.400 ns | GTY 参考时钟 |

---

## 二、GJB硬约束门禁复核(时序/CDC/资源表格)

### 2.1 GJB硬约束六项门禁

| 序号 | 约束项 | GJB门限 | 实测值 | 证据(报告行号) | 结论 |
|------|--------|---------|--------|------------------|------|
| 1 | Critical Warning(设计类) | =0 | **0**(设计类);2项为I/O约束类(NSTD-1/UCIO-1) | drc_impl.rpt L31-32, L39-55 | ✅ PASS(设计类) |
| 2 | Errors | =0 | 0 | drc_impl.rpt L27(Violations=4,无Error);methodology_impl.rpt L26(Violations=50,无Error) | ✅ PASS |
| 3 | WNS(setup) | ≥0 ns | **0.010 ns** | timing_summary_impl.rpt L132, L135 | ✅ PASS |
| 4 | WHS(hold) | ≥0 ns(MI-053目标≥0.2ns) | **0.210 ns** | timing_summary_impl.rpt L132 | ✅ PASS(达0.2ns目标) |
| 5 | 组合逻辑环路 | =0 | 0 | timing_summary_impl.rpt L104-106 | ✅ PASS |
| 6 | CDC No ASYNC_REG | =0 | 0 | cdc_impl.rpt L17-24(所有行 No ASYNC_REG=0) | ✅ PASS |

**门禁结论:六项 GJB 硬约束全部满足。** Critical Warning 经分类判定:2 项(NSTD-1 未指定 IOSTANDARD、UCIO-1 未指定 LOC)属 I/O 引脚约束类,非设计逻辑缺陷,依据 LL-R-031 已作为 PCB 引脚分配未完成的流程项处理(开发期通过 `set_property SEVERITY {Warning}` 降级生成比特流)。设计类 Critical Warning = 0。

### 2.2 时序门禁明细(三时钟域 WHS 复核)

依据评审重点 1,复核三时钟域 WHS 是否均 ≥0.2ns。`timing_summary_impl.rpt`(报告阶段移除 hold uncertainty,显示真实裕量):

| 时钟域 | WNS(ns) | WHS(ns) | TNS/THS Failing | 证据行号 | WHS≥0.2ns |
|--------|---------|---------|-----------------|----------|-----------|
| pcs_clk(intra) | 0.032 | **0.210** | 0/0 | L160 | ✅ |
| s_axi_aclk(intra) | 1.133 | **0.210** | 0/0 | L161 | ✅ |
| xgmii_clk(intra) | 1.303 | **0.218** | 0/0 | L162 | ✅ |
| 全局汇总 | 0.010 | **0.210** | 0/0 | L132 | ✅ |

`timing_summary_impl.rpt` L135 明确:`All user specified timing constraints are met.`

跨时钟域(Inter Clock)建立时间均满足,WHS 标记为 NA(因 `set_max_delay -datapath_only` 按规范禁用跨域 hold 检查,属 CDC 标准处理):

| 源→目的 | WNS(ns) | 端点数 | 证据行号 |
|---------|---------|--------|----------|
| s_axi_aclk→pcs_clk | 1.901 | 415 | L172 |
| xgmii_clk→pcs_clk | 0.646 | 142 | L173 |
| pcs_clk→s_axi_aclk | 3.337 | 37 | L174 |
| xgmii_clk→s_axi_aclk | 4.444 | 31 | L175 |
| pcs_clk→xgmii_clk | 0.282 | 222 | L176 |
| s_axi_aclk→xgmii_clk | 4.091 | 31 | L177 |

### 2.3 CDC 门禁明细

`cdc_impl.rpt`(实现阶段,最终态):

| 源时钟 | 目的时钟 | 异常约束 | 端点 | Safe | Unsafe | Unknown | No ASYNC_REG |
|--------|----------|----------|------|------|--------|---------|--------------|
| s_axi_aclk | pcs_clk | Max Delay Datapath Only | 415 | 33 | **0** | 382 | **0** |
| xgmii_clk | pcs_clk | Max Delay Datapath Only | 142 | 77 | **0** | 65 | **0** |
| input port | s_axi_aclk | False Path | 10 | 1 | **0** | 9 | **0** |
| pcs_clk | s_axi_aclk | Max Delay Datapath Only | 38 | 37 | **0** | 1 | **0** |
| xgmii_clk | s_axi_aclk | Max Delay Datapath Only | 32 | 31 | **0** | 1 | **0** |
| pcs_clk | xgmii_clk | Max Delay Datapath Only | 189 | 181 | **0** | 8 | **0** |
| s_axi_aclk | xgmii_clk | Max Delay Datapath Only | 31 | 31 | 0 | 0 | 0 |
| **合计** | | | **857** | **391** | **0** | **466** | **0** |

CDC 硬约束(Unsafe=0 / No ASYNC_REG=0)全部满足。Unknown 端点合计 466 个,详见第三节重点 2 分析。

### 2.4 资源利用率

`utilization_impl.rpt`:

| 资源类型 | 已用 | 可用 | 利用率 | 余量评估 |
|----------|------|------|--------|----------|
| CLB LUTs | 4170 | 341280 | **1.22%** | 极充足(98.78%余量) |
| CLB Registers | 5898 | 682560 | **0.86%** | 极充足 |
| Block RAM Tile | 188.5 | 744 | **25.34%** | 充足(74.66%余量) |
| URAM | 0 | 112 | 0.00% | 未用,可扩展 |
| DSP | 0 | 3528 | 0.00% | 未用,可扩展 |
| GTHE4_CHANNEL | 1 | 24 | 4.17% | 充足 |
| GTHE4_COMMON | 1 | 6 | 16.67% | 充足 |
| Bonded IOB | 244 | 328 | 74.39% | 偏紧(见重点7) |
| BUFGCE | 3 | 116 | 2.59% | 充足 |

---

## 三、GJB合规性检查(重点1-9逐项验证结论)

### 重点1:时序门禁复核 — ✅ 合规

**结论:WNS=0.010ns / WHS=0.210ns,三时钟域 WHS 均 ≥0.2ns,时序门禁全部满足。**

- 全局 WNS=0.010ns、WHS=0.210ns,0 个 setup/hold 失败端点(timing_summary_impl.rpt L132)。
- L135 确认 `All user specified timing constraints are met.`
- 三时钟域 intra WHS:pcs_clk=0.210ns、s_axi_aclk=0.210ns、xgmii_clk=0.218ns(L160-162),均达 MI-053 改进目标 0.2ns。
- 关键路径性质判定:全局 WNS=0.010ns 为**异步复位恢复(Recovery)路径**,非数据建立路径(详见重点8)。

### 重点2:CDC Unknown端点分析 — ⚠️ 需补充分析(P1)

**结论:Unsafe=0/No ASYNC_REG=0 硬约束满足;466 个 Unknown 端点经研判为合法的 Max Delay Datapath Only / False Path 约束路径,但需补充逐端点证据存档。**

Unknown 端点分布(cdc_impl.rpt L17-24):

| 源→目的 | Unknown | 占该域比 | 异常约束 |
|---------|---------|----------|----------|
| s_axi_aclk→pcs_clk | 382 | 92.0%(382/415) | Max Delay Datapath Only |
| xgmii_clk→pcs_clk | 65 | 45.8%(65/142) | Max Delay Datapath Only |
| input port→s_axi_aclk | 9 | 90.0%(9/10) | False Path |
| pcs_clk→xgmii_clk | 8 | 4.2%(8/189) | Max Delay Datapath Only |
| pcs_clk→s_axi_aclk | 1 | 2.6% | Max Delay Datapath Only |
| xgmii_clk→s_axi_aclk | 1 | 3.1% | Max Delay Datapath Only |
| **合计** | **466** | | |

**Unknown 端点成因研判(基于约束与 RTL 结构):**

Vivado CDC 分析器将端点标记为 "Unknown" 的语义为:检测到 CDC 路径已被 `set_max_delay -datapath_only` 或 `set_false_path` 约束覆盖,但**无法自动确认捕获侧存在标准 2FF 同步器**。结合本项目设计,466 个 Unknown 端点可归为以下合法类别:

1. **异步 FIFO 多比特数据路径(主体)**:`u_tx_cdc`/`u_rx_cdc`/`u_pcs_pma/u_tx_cdc` 的数据总线跨域,稳定性由 Gray 码指针 + FIFO 满空判断保证,数据路径本身不挂 2FF 同步器(指针才挂)。CDC 分析器对数据路径标记 Unknown 属**预期行为**,非缺陷。证据:cdc_timing.xdc L62-66, 87-88 已对 `u_*_wptr_sync`/`u_rptr_sync` 同步链标注 ASYNC_REG。
2. **握手保护多比特路径**:`u_stats_cdc_bridge` 统计数据(s_axi_aclk↔pcs_clk)经 `cdc_pulse_sync` 握手保证稳定(cdc_timing.xdc L146-151)。382 个 s_axi_aclk→pcs_clk Unknown 的主体应为此类。
3. **准静态配置寄存器**:`u_sync_mac_addr_xgmii`(48-bit)、`u_sync_hash_table_xgmii`(64-bit)多比特配置(cdc_timing.xdc L174-175),2FF 同步但宽度大,CDC 分析器可能标记 Unknown。
4. **clock-as-data 路径**:`u_clk_monitor` 采样 pcs_clk/xgmii_clk 作数据,已用 ASYNC_REG + false_path 处理(cdc_timing.xdc L181-184;mac_10g.xdc L159-160)。
5. **input port 异步输入**:`rst_n`/`cfg_done_i`/`sec_boot_ok_i` 等异步输入 false_path(mac_10g.xdc L127, 168-176),9 个 Unknown 属此类。

**风险研判:**
- No ASYNC_REG=0 证明所有**应标注同步器的寄存器均已正确标注 ASYNC_REG**,defense-in-depth 双重标注(RTL + XDC)已生效(cdc_timing.xdc 第3节,共覆盖 reset_sync×3、cdc_async_fifo×4、elastic_buf、pma 同步链×5、stats bridge、mac_addr/hash、clk_monitor 等全部 CDC 实例)。
- Unsafe=0 证明无确认的未同步危险跨越。
- 综合阶段 cdc_synth.rpt L21 曾出现 xgmii_clk→s_axi_aclk Unsafe=1,实现阶段 cdc_impl.rpt L21 降为 Unsafe=0,表明 ASYNC_REG XDC 备份约束在实现阶段生效,defense-in-depth 有效。

**残余风险:** 466 个 Unknown 中无法排除极少数"被 max_delay 掩盖的真实未同步多比特路径"。TR-2026-003 闭环报告未对此逐端点分析。建议补充 `report_cdc -verbose` 端点明细,对 382 个 s_axi_aclk→pcs_clk Unknown 逐条确认归属(FIFO/握手/准静态),形成闭环证据。此为 P1 跟踪项(非阻断)。

### 重点3:两阶段hold优化策略合规性 — ✅ 合规

**结论:LL-R-036 要求 hold uncertainty 覆盖所有时钟域已满足;两阶段策略(实现注入 uncertainty → 报告移除显示真实裕量)数据自洽,合规。**

**约束覆盖验证(mac_10g.xdc L217-221):**
```
set_clock_uncertainty -hold 0.200 [get_clocks pcs_clk]      # L217
set_clock_uncertainty -hold 0.200 [get_clocks s_axi_aclk]   # L218
set_clock_uncertainty -hold 0.200 [get_clocks xgmii_clk]    # L219
```
三时钟域均施加 0.200ns hold uncertainty。L220-221 注释明确 MI-059-F 恢复全局施加(MI-058-C6 曾仅施加 pcs_clk 域导致 s_axi_aclk WHS=0.012ns、xgmii_clk WHS=0.037ns 回归),印证 LL-R-036"必须覆盖所有时钟域"教训。

**两阶段策略数据自洽验证:**

| 时钟域 | 含uncertainty报告WHS(ns) | 注入uncertainty(ns) | 真实裕量WHS(ns) | 自洽校验 |
|--------|-------------------------|---------------------|-----------------|----------|
| pcs_clk | 0.010(with_uncertainty L203) | 0.200 | 0.210(impl L160) | 0.010+0.200=0.210 ✅ |
| s_axi_aclk | 0.010(with_uncertainty L411) | 0.200 | 0.210(impl L161) | 0.010+0.200=0.210 ✅ |
| xgmii_clk | 0.018(with_uncertainty L579) | 0.200 | 0.218(impl L162) | 0.018+0.200=0.218 ✅ |

两报告 WHS 差值精确等于注入的 0.200ns uncertainty,证明:
- 实现阶段确实施加了 0.2ns hold uncertainty(Vivado 在悲观假设下强制插入 hold 延迟缓冲,使保守情形仍 WHS≥0.010ns 通过);
- 报告阶段移除 uncertainty 后真实 hold 裕量 0.210ns,达 MI-053 目标。
- with_uncertainty 报告 L378/L547/L734 可见 `clock uncertainty 0.200` 项,确证注入生效。

策略符合 GJB 5310-2010 裕量设计要求:实现悲观、报告真实,二者一致,无"钝器掩盖"问题。

### 重点4:Methodology TIMING-9 Unknown CDC Logic — ⚠️ 低风险(P2)

**结论:1 处 TIMING-9 Warning(methodology_impl.rpt L279-282),与重点2 Unknown 端点同源,属 CDC 分析器对 max_delay/false_path 路径未检出 2FF 同步器的提示,风险低。**

TIMING-9 描述(L281):"asynchronous CDC detected through set_false_path/set_clock_groups/set_max_delay -datapath_only but no double-registers synchronizer found on capture side"。

该 Warning 与 cdc_impl.rpt 的 466 Unknown 端点为同一现象的不同视角(方法论检查 vs CDC 专项报告)。鉴于 No ASYNC_REG=0、Unsafe=0,且同步器以 2FF/3FF + ASYNC_REG 双重标注存在,TIMING-9 属分析器覆盖局限而非真实缺陷。建议在重点2的端点明细分析中一并闭合此条。

### 重点5:Methodology TIMING-18 缺少delay — ⚠️ 低风险(P2)

**结论:1 处 TIMING-18(methodology_impl.rpt L284-287)与 check_timing no_output_delay(HIGH,1端口)(timing_summary_impl.rpt L85-89)同源,均指向 `mdio` INOUT 端口,属慢速 MDIO 管理接口,已 false_path 处理,风险低。**

- TIMING-18(L286):"input delay is missing on mdio relative to s_axi_aclk"。
- check_timing no_output_delay(L87):"1 port with no output delay specified (HIGH)"。
- mac_10g.xdc L89-90:`set_false_path -to [get_ports {mdc}]` + `set_false_path -from [get_ports {mdio}]`。

**问题:** `mdio` 为 INOUT 三态口,false_path `-from mdio` 仅覆盖输入方向;输出方向(OUT)既无 output_delay 也无 false_path `-to mdio`,故 no_output_delay HIGH 告警。结合 RPBF-3(drc_impl.rpt L57-60,mdio 缓冲不完整)与 HPDR-1(L54-57,mdio 方向不一致),mdio INOUT 的约束/缓冲存在小缺口。但 mdc 实际为 2.5MHz 分频输出(mdio 半双工慢速),无实际时序要求,风险低。建议补 `set_false_path -to [get_ports {mdio}]` 或明确 output_delay 闭合告警。

### 重点6:SYNTH-6 RAM次优时序 — ⚠️ 残留跟踪项RT-6(P2)

**结论:44 处 SYNTH-6 Warning(methodology_impl.rpt L32, L59-277),40 处为 BER monitor FIFO(u_pcs_pma/u_ber_mon/fifo_mem_reg_*),4 处为 RX/TX CDC FIFO(u_rx_cdc/u_tx_cdc/mem_reg_*),均无输出寄存器。对时序实际影响有限,属残留跟踪项 RT-6。**

**时序实际影响评估:**
- 最差 RAM 相关路径:pcs_clk intra WNS=0.032ns(timing_summary_impl.rpt L210-219),源 `u_ber_mon/fifo_mem_reg_1_5`→`window_sum_reg[35]`,**9 级逻辑**(CARRY8=6, LUT4=2, LUT5=1),逻辑延迟 1.711ns(60.7%)。该路径仍满足时序(0.032ns 裕量),但 9 级逻辑偏高,印证 SYNTH-6"无输出寄存器导致次优"判断。
- 全局最差路径 WNS=0.010ns 为复位恢复路径(非 RAM 路径),SYNTH-6 未恶化全局最差路径。
- RX/TX CDC FIFO 的 BRAM 输出在跨域 max_delay(3.0ns/5.0ns)约束下裕量充足(WNS=0.646~4.091ns)。

**建议:** BER monitor FIFO 累加路径(9 级逻辑)可在后续迭代加输出寄存器或流水化累加器以提升裕量,但当前满足时序,列为 RT-6 残留跟踪项,不阻断本轮评审。

### 重点7:资源利用率 — ✅ 充足(附I/O注意项)

**结论:逻辑/存储/算术/高速收发资源利用率极低,余量充足;I/O 资源偏紧需关注。**

- **LUT 1.22% / FF 0.86%**:远低于 50% 阈值,GJB 5310 余量充足,时序优化空间大。
- **BRAM 25.34%**(188 RAMB36 + 1 RAMB18):中等,74.66% 余量,满足 10G MAC FIFO 需求。
- **URAM 0% / DSP 0%**:未使用,后续扩展(如统计计数、FEC)资源可用。
- **GTHE4_CHANNEL 1/24(4.17%)**:仅用 1 路 10G 串行通道,余量充足。
- **I/O 74.39%**(244/328):**HPIOB_M 96/96=100%、HPIOB_S 96/96=100%**(utilization_impl.rpt L131, L135),高性能 I/O bank 已满载。当前设计可布通,但若 PCB 引脚分配调整(UCIO-1 待定),HP bank 无余量,需启用 HDIOB(当前 33.33%)或精简 I/O。此为 I/O 规划注意项,非逻辑资源问题。
- **时钟缓冲 BUFGCE 3/116(2.59%)**:3 个主时钟各 1 路 BUFGCE,时钟资源充足。

寄存器类型分布(utilization_impl.rpt L53-66):异步复位 FDCE=3645、同步复位 FDRE=2207,复位策略混合,无 latch(Register as Latch=0),符合 GJB 7400 同步设计偏好。

### 重点8:关键路径分析 — ⚠️ 复位路径裕量极紧(P1)

**结论:全局 WNS=0.010ns 为异步复位恢复路径(非数据路径),逻辑级数 0,路由延迟占 97.2%,裕量极紧;最差数据路径为 BER FIFO 累加(9 级逻辑,WNS=0.032ns)。**

**路径1(全局最差,WNS=0.010ns)— 复位恢复路径:**
- 源:`u_rst_pcs/sync_rst_n_out_r_reg/C`(pcs_clk 域复位同步器输出)
- 目的:`u_pcs_pma/u_gearbox/rx_sr_reg[11]/CLR`(异步复位引脚)
- 类型:Recovery(Max at Slow)(timing_summary_impl.rpt L1058)
- 数据路径延迟:2.824ns(逻辑 0.080ns 占 2.8%,**路由 2.744ns 占 97.2%**)
- 逻辑级数:0(L1061)
- 扇出:**2667**(L1092,fo=2667)
- 根因:复位同步器输出以普通网络扇出 2667 个目的端,路由延迟主导。

**风险:** 0.010ns 裕量极度紧张,虽满足 GJB WNS≥0 硬约束,但 PVT/板级抖动余量不足。该路径与 TR-2026-003 一致(同为 0.010ns),非本轮回归。建议后续优化:复位网络改用 BUFGCE 复用全局时钟树,或复位寄存器复制降扇出。

**路径2(最差数据路径,WNS=0.032ns)— BER FIFO 累加:**
- 源:`u_ber_mon/fifo_mem_reg_1_5/CLKBWRCLK`→目的:`window_sum_reg[35]/D`
- 9 级逻辑(CARRY8=6, LUT4=2, LUT5=1),逻辑延迟 1.711ns(L218-219)
- 与重点6 SYNTH-6 同源,RT-6 跟踪。

**路径3(跨域最差,WNS=0.282ns)— pcs_clk→xgmii_clk:** 跨域路径裕量相对最紧(0.282ns),但仍满足 3.0ns max_delay 约束,逻辑级数 0(L1015),属 FIFO 指针同步路径,合理。

### 重点9:时钟域交互约束完整性 — ✅ 合规

**结论:6 对时钟域交互全部以 set_max_delay -datapath_only 约束,无 set_clock_groups 笼统切断,约束完整可追溯。**

- mac_10g.xdc L134-147 对 6 对 CDC 域显式设置 max_delay(xgmii↔pcs 3.0ns;s_axi↔xgmii 5.0ns;s_axi↔pcs 5.0ns),无遗漏。
- L22-30 注释说明已移除 set_clock_groups(因其优先级高于 set_max_delay 会覆盖精确 CDC 约束),改用 max_delay 单一来源,约束无冲突。
- Inter Clock Table(L170-177)6 对域均有端点且 WNS 全部 MET,无 unconstrained 跨域路径。
- check_timing unconstrained_internal_endpoints=0(L71-75),无内部未约束端点。
- clock-as-data CDC 已用 false_path + ASYNC_REG 显式处理(mac_10g.xdc L155-160),覆盖 clock port→同步链路径。

---

## 四、发现的问题(P0/P1/P2分级)

### P0(阻断性)— 无

本轮未发现 P0 级阻断性问题。GJB 六项硬约束全部满足。

### P1(需跟踪闭环)

| 编号 | 问题 | 证据 | 建议 |
|------|------|------|------|
| P1-1 | CDC Unknown 端点 466 个未逐条归档(重点2/TR-2026-003未充分分析) | cdc_impl.rpt L17-24 | 补充 `report_cdc -verbose` 端点明细,对 382 个 s_axi_aclk→pcs_clk Unknown 逐条确认归属(FIFO/握手/准静态/clock-as-data),形成闭环证据存档。研判为合法约束路径,非阻断。 |
| P1-2 | 全局 WNS=0.010ns 为复位恢复路径,裕量极紧(扇出2667,路由占97.2%) | timing_summary_impl.rpt L1052-1092 | 后续迭代优化复位网络:BUFGCE 复用全局时钟树或复位寄存器复制降扇出。当前满足 WNS≥0 硬约束,与 TR-2026-003 一致非回归。 |
| P1-3 | 2 项 I/O 约束类 Critical Warning(NSTD-1/UCIO-1),PCB 引脚/IOSTANDARD 未分配 | drc_impl.rpt L31-32, L39-55 | 量产前必须完成 PCB 引脚分配与 IOSTANDARD 定义,移除 severity 降级。开发期按 LL-R-031 处理。设计类 Critical Warning=0 已满足。 |

### P2(低风险/残留跟踪)

| 编号 | 问题 | 证据 | 建议 |
|------|------|------|------|
| P2-1 | TIMING-9(1处)Unknown CDC Logic,与 P1-1 同源 | methodology_impl.rpt L279-282 | 随 P1-1 端点分析一并闭合。 |
| P2-2 | TIMING-18(1处)+ no_output_delay(HIGH,1端口),mdio INOUT 输出方向约束缺失 | methodology_impl.rpt L284-287;timing_summary_impl.rpt L85-89 | 补 `set_false_path -to [get_ports {mdio}]` 或 output_delay;一并核查 RPBF-3/HPDR-1 mdio 缓冲与方向。 |
| P2-3 | SYNTH-6(44处)RAM 无输出寄存器,BER FIFO 累加 9 级逻辑 | methodology_impl.rpt L32, L59-277;timing_summary_impl.rpt L219 | 残留跟踪项 RT-6,后续加输出寄存器/流水化累加器。当前 WNS=0.032ns 满足。 |
| P2-4 | HPIOB_M/HPIOB_S 利用率 100%,HP bank 无余量 | utilization_impl.rpt L131, L135 | I/O 规划注意项,PCB 引脚分配时启用 HDIOB 或精简 I/O。 |
| P2-5 | RTSTAT-10(18网)无可路由负载(axis_tkeep_o 复制网) | drc_impl.rpt L62-79 | 死网清理,非功能影响。 |
| P2-6 | AVAL-324(3处)GTHE4 硬块缺 LOC | methodology_impl.rpt L39-52 | 量产前 PCB 定型后补 GTHE4_CHANNEL/COMMON/IBUFDS_GTE4 的 LOC 约束。 |

---

## 五、评审结论

### 结论:✅ 赞成通过 TR-2026-004(附 P1 跟踪条件)

**赞成理由:**

1. **GJB 六项硬约束全部满足**:Errors=0;设计类 Critical Warning=0(NSTD-1/UCIO-1 为 I/O 约束类,已按 LL-R-031 流程处理);WNS=0.010ns≥0;WHS=0.210ns≥0 且达 MI-053 改进目标 0.2ns(三时钟域 WHS 均≥0.2ns);组合环路=0;CDC No ASYNC_REG=0、Unsafe=0。`All user specified timing constraints are met.`(timing_summary_impl.rpt L135)。

2. **两阶段 hold 优化策略合规且数据自洽**:LL-R-036 要求 hold uncertainty 覆盖所有时钟域已满足(mac_10g.xdc L217-219 三域均 0.200ns);含/不含 uncertainty 两报告 WHS 差值精确等于 0.200ns,实现悲观、报告真实,符合 GJB 5310 裕量设计要求。

3. **CDC 防御体系完整**:ASYNC_REG 双重标注(RTL + XDC cdc_timing.xdc)覆盖全部 CDC 实例(reset_sync/async_fifo/elastic_buf/pma同步链/stats_bridge/mac_addr_hash/clk_monitor);综合阶段 Unsafe=1 经实现阶段 ASYNC_REG 生效降为 0,defense-in-depth 有效。

4. **资源利用率充足**:LUT 1.22%/FF 0.86%/BRAM 25.34%/GTHE4 4.17%,逻辑与存储余量极大,时序优化空间充足。

5. **关键路径合理**:最差路径为复位恢复(逻辑级数0,路由主导)与 BER FIFO 累加(9级逻辑),均满足时序,无组合逻辑深度异常。

6. **本轮无回归**:时序指标(WNS=0.010/WHS=0.210)与 TR-2026-003 闭环态一致,设计状态稳定。

**附条件(P1 跟踪项,不阻断本轮通过):**

- **P1-1**:补充 466 个 CDC Unknown 端点逐条归档(`report_cdc -verbose`),重点确认 382 个 s_axi_aclk→pcs_clk Unknown 归属,闭合 TR-2026-003 遗留的新关注点。研判为合法 max_delay/false_path 约束路径(FIFO/握手/准静态/clock-as-data),风险可控。
- **P1-2**:复位恢复路径 WNS=0.010ns 裕量极紧,后续迭代优化复位网络(BUFGCE/降扇出)。
- **P1-3**:量产前完成 PCB 引脚分配与 IOSTANDARD 定义,闭合 NSTD-1/UCIO-1。

**评审声明:** 本评审基于 synth_verify_mi059f 实现报告静态分析,未含板级硬件验证。P1 项建议在下一轮评审或量产前闭环。CDC Unknown 端点(P1-1)为本轮新增重点,虽研判为合法约束路径,但 466 个端点的逐条证据存档是 GJB 7400 CDC 可靠性可追溯性的必要补充。

---

*评审人:FPGA性能专家 | 评审轮次:TR-2026-004 | 日期:2026-08-13*
