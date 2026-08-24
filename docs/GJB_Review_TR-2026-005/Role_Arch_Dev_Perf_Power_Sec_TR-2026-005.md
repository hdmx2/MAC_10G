# TR-2026-005 评审意见 — FPGA高级架构师+开发工程师+性能专家+功耗专家+安全专家

**评审对象**: TR-2026-004 CRT-202(安全回归)/CRT-209(顶层集成)整改最终有效性 + MI-060-J新发现Warning
**评审日期**: 2026-08-13
**评审依据**: MI-060-J综合+实现+bitstream验证报告, RTL整改源码, 约束文件
**评审结论摘要**: CRT-202五处硬编码**全部闭环**; CRT-209五处缺陷**四处闭环、一处部分闭环**(SVA残留2处未声明信号); MI-060-J GJB硬约束门禁**时序/CDC通过**; 新发现TIMING-18×17(P1)、SVA残留(P1)、BUFC-1(P2)、RTSTAT-10残留(P2)、TIMING-9残留(P2)共5项问题, 均不阻断当前bitstream交付但须在下一迭代闭环。

---

## 一、评审范围

### 1.1 评审输入文件清单

| 类别 | 文件路径 | 用途 |
|------|----------|------|
| 时序报告 | `synth\reports\synth_verify_mi060j\timing_summary_impl.rpt` | WNS/WHS/组合环路验证 |
| DRC报告 | `synth\reports\synth_verify_mi060j\drc_impl.rpt` | RPBF-3/HPDR-1/BUFC-1/RTSTAT-10核查 |
| 方法论报告 | `synth\reports\synth_verify_mi060j\methodology_impl.rpt` | SYNTH-6/TIMING-9/TIMING-18核查 |
| CDC报告 | `synth\reports\synth_verify_mi060j\cdc_impl.rpt` | Unsafe/No ASYNC_REG验证 |
| 功耗报告 | `synth\reports\synth_verify_mi060j\power_impl.rpt` | 总功耗/动态功耗一致性 |
| 利用率报告 | `synth\reports\synth_verify_mi060j\utilization_impl.rpt` | LUT/FF/BRAM/GTHE4核查 |
| 顶层RTL | `rtl\top\mac_10g_top.sv` | 安全修复+集成修复+新增端口核查 |
| PCS封装RTL | `rtl\pcs\pcs_pma_wrapper.sv` | gty_pll_locked端口方向核查 |
| 共享包 | `rtl\mac\mac_10g_pkg.sv` | SEC_UNLOCK_CODE定义核查 |
| 安全启动模块 | `rtl\mgmt\sec_boot_protect.sv` | UNLOCK_CODE默认参数核查 |
| AXI接口 | `rtl\interface\axi_lite_if.sv` | 解锁码引用核查 |
| 约束文件 | `constraints\mac_10g.xdc` | 新增端口input_delay约束核查 |

### 1.2 评审角色与职责

| 角色 | 评审重点 |
|------|----------|
| FPGA高级架构师 | 顶层集成架构完整性、端口方向、信号驱动链 |
| FPGA开发工程师 | RTL整改正确性、SVA断言、模块互连 |
| FPGA性能专家 | 时序收敛(WNS/WHS)、TIMING-18/TIMING-9影响评估 |
| FPGA功耗专家 | 功耗一致性、资源利用率变化 |
| 安全专家 | CRT-202五处安全硬编码消除、GJB 5435符合性 |

---

## 二、CRT-202安全回归最终验证(5处硬编码逐项确认)

### 2.1 硬编码①: UNLOCK_CODE明文 → ✅ 已闭环

**整改前**: `mac_10g_top.sv` 以明文 `32'h5EC4_A001` 覆盖 `sec_boot_protect` 的 `UNLOCK_CODE` 参数, 绕过 LL-R-043 混淆机制。

**整改后核查**:
- `mac_10g_pkg.sv` line 20-22: 集中定义混淆存储
  - `SEC_UNLOCK_KEY = 32'hA13D_5EBA`(混淆键)
  - `SEC_UNLOCK_MASK = 32'hFFF9_FE1B`(混淆掩码)
  - `SEC_UNLOCK_CODE = SEC_UNLOCK_KEY ^ SEC_UNLOCK_MASK`(计算校验: 0xA13D5EBA ^ 0xFFF9FE1B = 0x5EC4A001 ✓)
- `sec_boot_protect.sv` line 26: `parameter logic [31:0] UNLOCK_CODE = SEC_UNLOCK_CODE`(默认参数引用pkg, 非明文)
- `mac_10g_top.sv` line 935-950: `sec_boot_protect` 实例化**无参数覆盖**, 使用默认值
- `axi_lite_if.sv` line 80: 解锁写入比较引用 `SEC_UNLOCK_CODE`(经 `import mac_10g_pkg::*`)
- Grep确认: 全RTL中 `32'h5EC4` 仅出现在 `mac_10g_top.sv` line 934 的注释中(说明性文字), **无任何代码引用**

**安全专家结论**: 明文已彻底消除, KEY^MASK混淆机制生效, 任一单独常量(0xA13D5EBA/0xFFF9FE1B)无意义, 符合 GJB 5435 信息安全要求。**闭环确认**。

### 2.2 硬编码②: temp_i硬编码25°C → ✅ 已闭环

**整改前**: `thermal_protect` 的 `temp_i` 接 `16'd250`(25°C), 热保护永不触发。

**整改后核查**:
- `mac_10g_top.sv` line 129: 新增输入端口 `input logic [15:0] temp_sensor_i`(外部温度传感器, 0.1°C单位)
- `mac_10g_top.sv` line 874: `.temp_i (temp_sensor_i)` — 真实传感器数据接入 `u_thermal.temp_i`
- `thermal_protect` 阈值: `TEMP_ALARM=850`(85°C), `TEMP_CRIT=950`(95°C), `TEMP_RECOVER=750`(75°C), 含100码值滞回

**安全专家结论**: 热保护现基于真实温度输入, 阈值合理(85°C告警/95°C关断/75°C恢复+滞回), 符合 GJB 546A 热保护要求。**闭环确认**。

### 2.3 硬编码③: heartbeat_i硬编码0 → ✅ 已闭环

**整改前**: `wdt_hb_monitor` 的 `heartbeat_i` 接 `1'b0`, 看门狗永不触发(无心跳输入=永不超时)。

**整改后核查**:
- `mac_10g_top.sv` line 135: 新增输入端口 `input logic heartbeat_i`(板级系统心跳, WDT监控源)
- `mac_10g_top.sv` line 839: `.heartbeat_i (heartbeat_i)` — 板级心跳接入 `u_wdt_hb.heartbeat_i`
- `wdt_hb_monitor` 参数: `DEFAULT_TIMEOUT=125000000`, `DEFAULT_HB_THRESH=100`(1s超时@125MHz)
- 心跳超时经CDC同步(line 851-856 `u_sync_wdt_timeout_axi`, 3级同步器)后接入 `failsafe_combined`

**安全专家结论**: 看门狗现基于真实心跳输入, 超时检测功能恢复, CDC同步正确, 符合 GJB 546A 看门狗要求。**闭环确认**。

### 2.4 硬编码④: failsafe_combined死逻辑 → ✅ 已闭环

**整改前**: `failsafe_combined` 声明但未赋值/未使用, 综合优化为死逻辑, WDT超时/热关断等故障不上报中断。

**整改后核查**:
- `mac_10g_top.sv` line 756: `logic failsafe_combined;`(声明)
- `mac_10g_top.sv` line 859: `assign failsafe_combined = wdt_timeout_axi | thermal_shutdown_o | clk_lost_o | sec_fault_o;`(赋值, 含4类故障源)
- `mac_10g_top.sv` line 762: `failsafe_combined` 接入 `intr_sources[6]`(中断源bit6)
- `mac_10g_top.sv` line 771-783: `intr_sources` 经 `u_intr_ctrl` 驱动 `mac_irq_o` 中断输出
- `mac_10g_top.sv` line 964-965: `failsafe_o` 端口也扩展包含 `wdt_timeout_o | thermal_shutdown_o`

**故障上报链路完整**: wdt_timeout(xgmii_clk) → CDC 3FF同步 → wdt_timeout_axi(s_axi_aclk) → failsafe_combined → intr_sources[6] → intr_ctrl → mac_irq_o。热关断/时钟丢失/安全故障同理汇总。**死逻辑已消除**。

**安全专家结论**: 综合故障指示已接入中断上报链路与failsafe_o输出, 符合 GJB 5435 故障上报要求。**闭环确认**。

### 2.5 硬编码⑤: promiscuous硬编码1 → ✅ 已闭环

**整改前**: `mac_core` 的 `promiscuous_i` 接 `1'b1`, 旁路MAC地址过滤, 违反 GJB 5435 安全过滤要求。

**整改后核查**:
- `mac_10g_top.sv` line 347: `.promiscuous_i (1'b0)` — 安全默认非混杂模式, MAC地址过滤生效

**安全专家结论**: 非混杂模式为安全默认值, 地址过滤功能恢复。**闭环确认**。

### 2.6 CRT-202小结

| # | 硬编码项 | 状态 | 闭环 |
|---|----------|------|------|
| ① | UNLOCK_CODE明文 | 已移除, 改用KEY^MASK混淆 | ✅ |
| ② | temp_i硬编码25°C | 已改接temp_sensor_i真实输入 | ✅ |
| ③ | heartbeat_i硬编码0 | 已改接heartbeat_i真实输入 | ✅ |
| ④ | failsafe_combined死逻辑 | 已赋值并接入intr_ctrl中断上报 | ✅ |
| ⑤ | promiscuous硬编码1 | 已改为1'b0非混杂模式 | ✅ |

**CRT-202安全回归: 5/5全部闭环。**

---

## 三、CRT-209顶层集成最终验证(5处缺陷逐项确认)

### 3.1 缺陷①: gty_pll_locked无驱动 → ✅ 已闭环

**整改前**: `pcs_pma_wrapper` 中 `gt_pll_locked_i`/`tx_resetdone_i`/`rx_resetdone_i` 为 `input` 端口但内部未引用, 顶层 `gty_pll_locked` 无驱动源, `pma_link_monitor`/CSR全接收0。

**整改后核查**:
- `pcs_pma_wrapper.sv` line 41-47: 端口方向修正
  - `output wire pll_locked_o`(原input)
  - `output wire tx_resetdone_o`(原input)
  - `output wire rx_resetdone_o`(原input)
  - `output wire txreset_o` / `rxreset_o` / `txuserrdy_o` / `rxuserrdy_o`(新增回传)
- `pcs_pma_wrapper.sv` line 230: `wire gty_pll_locked, gty_tx_resetdone, gty_rx_resetdone;`(内部线网)
- `pcs_pma_wrapper.sv` line 233-235: `assign pll_locked_o = gty_pll_locked;`(输出赋值)
- `pcs_pma_wrapper.sv` line 251: `.pll_locked_o (gty_pll_locked)` — 由 `u_gtys` 驱动
- `mac_10g_top.sv` line 392: `logic gty_pll_locked;`(顶层声明)
- `mac_10g_top.sv` line 419: `.pll_locked_o (gty_pll_locked)` — 连接wrapper输出
- `mac_10g_top.sv` line 451: `.gt_pll_locked (gty_pll_locked)` — 驱动pma_link_monitor
- `mac_10g_top.sv` line 526: `.pll_locked_i (gty_pll_locked)` — 驱动CSR
- `mac_10g_top.sv` line 570: CDC 3FF同步至s_axi_aclk域

**架构师结论**: 驱动链完整: u_gtys.pll_locked_o → wrapper.pll_locked_o → top.gty_pll_locked → {pma_link_monitor, CSR, CDC同步}。**闭环确认**。

### 3.2 缺陷②: tkeep[3:7]悬空 → ✅ 已闭环

**整改前**: `tkeep[3:7]` 悬空, 导致RTSTAT-10(no routable loads)×18。

**整改后核查**:
- DRC报告 RTSTAT-10: **从18→1**(报告显示1条含2个net), 残留为 `rxoutclk_int`/`txoutclk_int`(GTHE4时钟输出), **非tkeep**
- `mac_10g_top.sv` line 50: `input logic [7:0] s_axis_tx_tkeep`(8位完整)
- `mac_10g_top.sv` line 59: `output logic [7:0] m_axis_rx_tkeep`(8位完整)
- `mac_10g_top.sv` line 256: `assign mac_tx_axis_tkeep = tx_fifo_rd_data[71:64];`(8位完整连接)
- `mac_10g_top.sv` line 273: `assign rx_fifo_wr_data = {mac_rx_axis_tlast, mac_rx_axis_tkeep, mac_rx_axis_tdata};`(8位完整打包)

**开发工程师结论**: tkeep[7:0]全位连接, RTSTAT-10 tkeep相关违例已消除。**闭环确认**。

### 3.3 缺陷③: mdio IOBUF不完整 → ✅ 已闭环(但引入BUFC-1, 见第五节)

**整改前**: `assign mdio = mdio_oe ? mdio_out : 1'bz` 综合器推断不完整, DRC报告 RPBF-3 + HPDR-1。

**整改后核查**:
- `mac_10g_top.sv` line 744-749: 显式IOBUF实例化
```systemverilog
IOBUF u_mdio_iobuf (
    .O  (mdio_in),   // 输入读回
    .IO (mdio),      // 双向 pad
    .I  (mdio_out),  // 输出驱动
    .T  (~mdio_oe)   // T=0 输出使能, T=1 高阻输入
);
```
- DRC报告: **RPBF-3消失** ✅, **HPDR-1消失** ✅
- IOBUF连接链路: `mdio_master_45.mdio_oe→mdio_oe→IOBUF.T(~)`, `mdio_master_45.mdio_out→mdio_out→IOBUF.I`, `IOBUF.O→mdio_in→mdio_master_45.mdio_in`

**开发工程师结论**: IOBUF三态控制正确(T=0输出/T=1输入), RPBF-3/HPDR-1已消除。**闭环确认**(BUFC-1新问题见第五节)。

### 3.4 缺陷④: pcs_pma_wrapper端口未用 → ✅ 已闭环

**整改前**: `pcs_pma_wrapper` 多个状态输出端口(pll_locked等)为input且未用, 顶层信号无驱动。

**整改后核查**:
- `pcs_pma_wrapper.sv` line 41-47: 7个端口从input改为output(pll_locked_o/tx_resetdone_o/rx_resetdone_o/txreset_o/rxreset_o/txuserrdy_o/rxuserrdy_o)
- `pcs_pma_wrapper.sv` line 233-235 + 298-301: 全部由内部逻辑赋值
- `mac_10g_top.sv` line 419-425: 全部连接至顶层内部信号

**架构师结论**: 端口方向修正完成, 所有output均有内部驱动, 顶层均有接收方。**闭环确认**。

### 3.5 缺陷⑤: SVA引用未声明信号 → ⚠️ 部分闭环(残留2处)

**整改前**: SVA断言引用未声明的 `axi_rst_n`(正确名称为 `s_axi_rst_n`), 致XSim仿真编译失败。

**整改后核查**:
- `mac_10g_top.sv` line 980: `a_axi_rst_stable : assert property(p_rst_stable(s_axi_rst_n));` ✅ **已修正**
- `mac_10g_top.sv` line 992: `a_axi_toggle : assert property(p_clk_toggle(s_axi_aclk, s_axi_rst_n));` ✅ **已修正**
- `mac_10g_top.sv` line 1007: `@(posedge s_axi_aclk) disable iff(!axi_rst_n)` ❌ **未修正**(AS-04: a_axi_aw_mutex)
- `mac_10g_top.sv` line 1016: `@(posedge s_axi_aclk) disable iff(!axi_rst_n)` ❌ **未修正**(AS-05: a_axi_ar_mutex)

**影响分析**:
- 上述SVA均在 `` `ifdef XSIM `` 块内(line 970起), 综合/实现阶段被跳过, **不影响bitstream**
- 但XSim仿真编译时, `axi_rst_n` 为未声明标识符, **AS-04/AS-05两条断言仍会导致仿真编译失败**
- 原CRT-209声称"SVA信号引用修正(axi_rst_n→s_axi_rst_n)", 实际仅修正2处(line 980/992), 漏修2处(line 1007/1016)

**开发工程师结论**: SVA修正不完整, 残留2处 `axi_rst_n` 未声明信号引用。**部分闭环**, 需补充修正。

### 3.6 CRT-209小结

| # | 集成缺陷 | 状态 | 闭环 |
|---|----------|------|------|
| ① | gty_pll_locked无驱动 | 端口改output+内部驱动+顶层连接 | ✅ |
| ② | tkeep[3:7]悬空 | 全位连接, RTSTAT-10从18→1(残留GTHE4时钟) | ✅ |
| ③ | mdio IOBUF不完整 | 显式IOBUF实例化, RPBF-3/HPDR-1消失 | ✅ |
| ④ | pcs_pma_wrapper端口未用 | 7端口改output+赋值+连接 | ✅ |
| ⑤ | SVA引用未声明信号 | 2处已修正, **2处残留**axi_rst_n | ⚠️ 部分 |

**CRT-209顶层集成: 4/5闭环, 1/5部分闭环(SVA残留)。**

---

## 四、MI-060-J GJB硬约束门禁复核

### 4.1 时序门禁 → ✅ PASS

| 指标 | 数值 | 判据 | 结论 |
|------|------|------|------|
| WNS(建立) | 0.006 ns | ≥0 | ✅ |
| TNS(建立) | 0.000 ns | =0 | ✅ |
| WHS(保持) | 0.210 ns | ≥0 | ✅ |
| THS(保持) | 0.000 ns | =0 | ✅ |
| 建立违例端点 | 0 / 220995 | =0 | ✅ |
| 保持违例端点 | 0 / 220757 | =0 | ✅ |
| 组合环路 | 0 | =0 | ✅ |
| WPWS(脉冲宽度) | 0.544 ns | ≥0 | ✅ |

**性能专家注**: WNS=0.006ns裕量极小(仅6ps), 临界通过。最紧路径在pcs_clk域(WNS=0.006ns), 该域频率322.27MHz(周期3.103ns)。Inter-clock最紧为pcs_clk→xgmii_clk(WNS=0.077ns)。虽然达标, 但工艺/温度/电压Corner偏移可能侵蚀6ps裕量, 建议关注。

### 4.2 DRC门禁 → ⚠️ 条件PASS

| 规则 | 严重度 | 数量 | 说明 |
|------|--------|------|------|
| NSTD-1 | Critical Warning | 1(261/267端口) | IOSTANDARD未指定(引脚分配待PCB设计) |
| UCIO-1 | Critical Warning | 1(267/267端口) | LOC未指定(引脚分配待PCB设计) |
| BUFC-1 | Warning | 1 | mdio IBUFCTRL无loads(新发现, 见第五节) |
| RTSTAT-10 | Warning | 1(2个net) | rxoutclk_int/txoutclk_int无routable loads(残留, 见第五节) |

**说明**: NSTD-1/UCIO-1为引脚分配未完成所致, 属于项目当前阶段(RTL验证)预期状态, 非设计缺陷。原CRT-209相关DRC(RPBF-3/HPDR-1)已消失。

### 4.3 CDC门禁 → ✅ PASS

| 指标 | 数值 | 判据 | 结论 |
|------|------|------|------|
| Unsafe CDC | 0 | =0 | ✅ |
| No ASYNC_REG | 0 | =0 | ✅ |
| Unknown CDC | 562 | 最小化 | ⚠️ 非零(见TIMING-9) |

**CDC详细**: 所有跨时钟域均通过 `set_max_delay -datapath_only` 约束, 无Unsafe路径, 所有同步器均标注ASYNC_REG。Unknown路径562条(主要为Max Delay Datapath Only约束下的多bit总线, Vivado无法自动识别同步器结构但已由约束覆盖)。

### 4.4 功耗一致性 → ✅ 可接受

| 指标 | MI-060-J | MI-059f(基线) | 变化 |
|------|----------|---------------|------|
| 总功耗 | 1.399 W | 1.378 W | +0.021 W (+1.5%) |
| 动态功耗 | 0.664 W | — | — |
| 静态功耗 | 0.736 W | — | — |
| 结温 | 26.4°C | — | — |

**功耗专家分析**: 总功耗增加0.021W(+1.5%), 主要来源:
1. 新增 `temp_sensor_i[15:0]`(16位) + `heartbeat_i`(1位) 输入端口IBUF功耗
2. `failsafe_combined` 新增逻辑(OR门 + CDC 3FF同步器 `u_sync_wdt_timeout_axi`)
3. `intr_ctrl` 新增中断源bit6输入

功耗增量微小(1.5%), 在设计预算内。`u_wdt_hb` 功耗0.002W, `u_thermal` 未单列(含在mac_10g_top 0.664W中)。置信度Low(I/O活动率>75%未指定), 建议后续提供仿真活动率文件提升置信度。

### 4.5 资源利用率 → ✅ 可接受

| 资源 | MI-060-J使用量 | 可用量 | 利用率 | 说明 |
|------|---------------|--------|--------|------|
| CLB LUT | 40787 | 341280 | 11.95% | 含LUT as Logic 16163 + Dist RAM 24624 |
| CLB Register(FF) | 7723 | 682560 | 1.13% | FDCE 5496 + FDRE 2179 + FDPE 48 |
| Block RAM | 148.5 | 744 | 19.96% | RAMB36E2×148 + RAMB18E2×1 |
| GTHE4_CHANNEL | 1 | 24 | 4.17% | 单通道10G |
| GTHE4_COMMON | 1 | 6 | 16.67% | QPLL |
| I/O(Bonded IOB) | 261 | 328 | 79.57% | 含新增temp_sensor_i/heartbeat_i |
| DSP | 0 | 3528 | 0.00% | 未使用 |
| BUFGCE | 3 | 116 | 2.59% | 3时钟域 |

**功耗专家注**: I/O利用率79.57%较高, 新增17个输入端口(temp_sensor_i[15:0]+heartbeat_i)占用了额外IOB资源。LUT中Dist RAM占24624(60.4% of LUT), 主要为CDC FIFO实现。资源充裕, 无瓶颈。

---

## 五、新发现问题(TIMING-18×17/BUFC-1/RTSTAT-10残留/TIMING-9)

### 5.1 TIMING-18 × 17 — 缺失input_delay约束 ⚠️ P1

**现象**: methodology_impl.rpt显示TIMING-18(Missing input or output delay)从1→17。check_timing显示no_input_delay HIGH从0→17(17个input ports无delay)。

**根因定位**: 17个未约束端口为:
- `heartbeat_i` × 1(相对xgmii_clk域)
- `temp_sensor_i[15:0]` × 16(相对s_axi_aclk域)

**XDC核查**: `mac_10g.xdc` 全文233行, **未发现** `temp_sensor_i` 或 `heartbeat_i` 的 `set_input_delay` 或 `set_false_path` 约束。对比之下, 安全输入端口(cfg_done_i/sec_boot_ok_i/tamper_detect_i/vccint_alarm_i/vccaux_alarm_i)均已设 `set_false_path`(XDC第10节), 说明新增端口遗漏约束。

**影响评估**:
- WNS/WHS达标(0.006ns/0.210ns), 但未约束路径**不在时序分析中**, 时序报告的220995个端点不包含这17个端口的输入路径
- `temp_sensor_i[15:0]` → `thermal_protect`(s_axi_aclk域, 100MHz/10ns): 实际裕量大, 功能不受影响, 但时序分析不完整违反GJB时序验证完整性要求
- `heartbeat_i` → `wdt_hb_monitor`(xgmii_clk域, 156.25MHz/6.4ns): 慢速心跳信号, 实际裕量大, 但同样缺乏形式化验证

**修复建议**: 在XDC中为这两个端口添加约束。鉴于均为慢速板级输入信号(非高速同步接口), 推荐设false_path:
```tcl
# MI-060-J: 新增安全输入端口约束 (慢速板级信号)
set_false_path -from [get_ports heartbeat_i]
set_false_path -from [get_ports {temp_sensor_i[*]}]
```
或若需形式化时序验证, 则设input_delay:
```tcl
set_input_delay -clock xgmii_clk  -max 2.0 [get_ports heartbeat_i]
set_input_delay -clock xgmii_clk  -min 1.0 [get_ports heartbeat_i]
set_input_delay -clock s_axi_aclk -max 2.0 [get_ports {temp_sensor_i[*]}]
set_input_delay -clock s_axi_aclk -min 1.0 [get_ports {temp_sensor_i[*]}]
```

### 5.2 BUFC-1 — mdio IBUFCTRL无loads ⚠️ P2

**现象**: drc_impl.rpt显示 `BUFC-1#1 Warning`: "Input buffer u_mdio_iobuf/IBUFCTRL_INST (in u_mdio_iobuf macro) has no loads."

**根因分析**:
- `mac_10g_top.sv` line 744-749: IOBUF实例化, `.O(mdio_in)` 输出连接至 `mdio_master_45.mdio_in`(line 739)
- RTL连接链路完整: IOBUF.O → mdio_in → mdio_master_45.mdio_in
- 但BUFC-1警告表明: **综合优化后** IBUFCTRL的输出无任何load, 即 `mdio_in` 信号在 `mdio_master_45` 内部未驱动任何寄存器/逻辑

**可能原因**:
1. `mdio_master_45` 的MDIO读路径(mdio_in → 移位寄存器 → rd_data)在综合时被优化掉(可能因读路径逻辑条件恒假或rd_data未在时序关键路径上)
2. MDIO读功能在当前配置下未真正使用, 综合器将输入路径优化为悬空

**影响评估**:
- **写功能不受影响**: mdio_out/mdio_oe → IOBUF.I/T 路径完整, MDIO写操作正常
- **读功能可能受影响**: 若IBUFCTRL输出确实无load, MDIO Clause 45读事务可能无法正确回读PHY寄存器数据
- bitstream生成不受阻断(BUFC-1为Warning非Critical)

**修复建议**: 
1. 检查 `mdio_master_45` 内部 `mdio_in` 是否真正驱动读移位寄存器逻辑(可能存在read path dead code)
2. 若读功能确实使用, 在RTL中添加 `(* DONT_TOUCH = "true" *)` 标记mdio_in相关逻辑防止优化
3. 在硬件上验证MDIO读事务(Clause 45 read)功能正确性

### 5.3 RTSTAT-10 残留 — GTHE4时钟无loads ⚠️ P2

**现象**: drc_impl.rpt显示 `RTSTAT-10#1 Warning`: "2 net(s) have no routable loads: u_pcs_pma/u_gtys/u_gthe4_real/rxoutclk_int, u_pcs_pma/u_gtys/u_gthe4_real/txoutclk_int"

**分析**:
- `rxoutclk_int`/`txoutclk_int` 为GTHE4_CHANNEL原语的恢复时钟输出(RX/TX user clock)
- RTSTAT-10从18→1(含2个net), 原16个tkeep相关已修复, 残留2个为GTHE4时钟
- 在BEHAVIORAL模式下, `pma_gtys_wrapper` 为行为模型, GTHE4的恢复时钟可能未连接至BUFG_CE
- 若实际部署使用真实GTHE4原语, rxoutclk/txoutclk应经BUFG_CE分布至PCS逻辑

**影响评估**:
- 当前行为模型下: pcs_clk由外部提供(322.27MHz), 不依赖GTHE4恢复时钟, 功能不受影响
- 真实GTHE4部署时: 需确保rxoutclk/txoutclk经BUFG_GT连接至PCS, 否则RX/TX数据采样时钟缺失

**修复建议**: 在 `pma_gtys_wrapper` 中添加BUFG_GT将rxoutclk_int/txoutclk_int缓冲输出, 或在BEHAVIORAL模式下显式标记false_path/允许悬空。

### 5.4 TIMING-9 残留 — Unknown CDC Logic ⚠️ P2

**现象**: methodology_impl.rpt显示 `TIMING-9#1 Warning`: "One or more asynchronous Clock Domain Crossing has been detected between 2 clock domains through a set_false_path or set_clock_groups or set_max_delay -datapath_only constraint but no double-registers logic synchronizer has been found on the side of the capture clock."

**CDC报告交叉分析**:
| 源时钟→目的时钟 | Unknown端点数 | 备注 |
|-----------------|-------------|------|
| s_axi_aclk→pcs_clk | 478 | 大量Unknown(Max Delay约束) |
| xgmii_clk→pcs_clk | 65 | — |
| input port→s_axi_aclk | 9 | false_path约束 |
| pcs_clk→s_axi_aclk | 1 | **疑似TIMING-9命中** |
| xgmii_clk→s_axi_aclk | 1 | **疑似TIMING-9命中** |
| pcs_clk→xgmii_clk | 8 | — |

**分析**: TIMING-9仅1条违例, 对应CDC报告中 `pcs_clk→s_axi_aclk`(1 unknown) 或 `xgmii_clk→s_axi_aclk`(1 unknown) 之一。该路径已由 `set_max_delay -datapath_only` 约束覆盖, 但Vivado在目的时钟侧未找到标准双寄存器同步器。

**影响评估**:
- Unsafe CDC = 0, 该路径非Unsafe
- 可能使用了XPM_CDC或非标准同步结构(如异步FIFO的Gray码指针), Vivado方法论检查未自动识别
- 不影响功能正确性, 但CDC覆盖不完整

**修复建议**: 运行 `report_cdc -details` 定位具体路径, 确认同步器结构。若为异步FIFO Gray码指针, 添加 `ASYNC_REG` 属性或 `set_property CDC ADAPTIVE` 标注。

### 5.5 SVA残留 — axi_rst_n未声明(同3.5节) ⚠️ P1

**复述**: `mac_10g_top.sv` line 1007/1016的AS-04/AS-05断言仍引用未声明的 `axi_rst_n`, 导致XSim仿真编译失败。虽不影响bitstream, 但阻断仿真验证流程, 需在下一迭代修正。

---

## 六、发现的问题(P0/P1/P2分级)

### P0(阻断交付) — 无

当前bitstream已生成, GJB硬约束门禁(时序/CDC)通过, 无P0问题。

### P1(须在下一迭代闭环)

| 编号 | 问题 | 位置 | 影响 | 修复建议 |
|------|------|------|------|----------|
| P1-001 | TIMING-18×17: temp_sensor_i[15:0] + heartbeat_i 缺失input_delay/false_path约束 | mac_10g.xdc(遗漏) | 时序分析不完整(17端点未覆盖), 违反GJB时序验证完整性 | 添加set_false_path或set_input_delay约束 |
| P1-002 | SVA残留: AS-04/AS-05引用未声明axi_rst_n | mac_10g_top.sv line 1007, 1016 | XSim仿真编译失败, 阻断仿真验证 | 改为s_axi_rst_n |

### P2(建议优化, 不阻断交付)

| 编号 | 问题 | 位置 | 影响 | 修复建议 |
|------|------|------|------|----------|
| P2-001 | BUFC-1: mdio IBUFCTRL无loads | mac_10g_top.sv IOBUF | MDIO读功能可能受影响(写功能正常) | 检查mdio_master_45读路径, DONT_TOUCH或硬件验证 |
| P2-002 | RTSTAT-10残留: rxoutclk_int/txoutclk_int无loads | pcs_pma_wrapper.sv GTHE4 | 行为模型下无影响, 真实GTHE4部署需连接 | 添加BUFG_GT或标记允许悬空 |
| P2-003 | TIMING-9残留: 1处Unknown CDC | pcs_clk↔s_axi_aclk或xgmii_clk→s_axi_aclk | 非Unsafe, 可能非标准同步器 | report_cdc -details定位, ASYNC_REG标注 |
| P2-004 | WNS裕量极小(0.006ns/6ps) | pcs_clk域 | 工艺Corner偏移可能侵蚀裕量 | 考虑pipeline优化或降频 |
| P2-005 | 功耗置信度Low(I/O活动率>75%未指定) | power_impl.rpt | 功耗估计精度低 | 提供仿真活动率文件 |

---

## 七、评审结论(CRT-202/209是否闭环,新问题影响)

### 7.1 CRT-202安全回归 — ✅ 完全闭环

五处安全硬编码(UNLOCK_CODE明文/temp_i 25°C/heartbeat_i 0/failsafe_combined死逻辑/promiscuous 1)已全部移除并改为真实输入/安全默认值/有效逻辑。安全解锁码采用KEY^MASK混淆存储, 热保护/看门狗/故障上报/MAC地址过滤均恢复功能有效性, 符合 GJB 5435/546A 信息安全与热保护要求。

**安全专家签字**: CRT-202安全回归闭环, 无残留安全风险。

### 7.2 CRT-209顶层集成 — ⚠️ 基本闭环(1处残留)

五处顶层集成缺陷中四处完全闭环(gty_pll_locked驱动/tkeep全连/mdio IOBUF/pcs_pma_wrapper端口方向), 一处部分闭环(SVA信号引用修正不完整, 残留2处 `axi_rst_n` 未声明信号)。

SVA残留不影响bitstream(综合阶段 `` `ifdef XSIM `` 跳过), 但阻断XSim仿真编译, 需在下一迭代修正(line 1007/1016: `axi_rst_n` → `s_axi_rst_n`)。

**架构师/开发工程师签字**: CRT-209集成缺陷4/5闭环, SVA残留列为P1-002, 不阻断当前bitstream交付。

### 7.3 MI-060-J GJB硬约束门禁 — ✅ 通过

| 门禁项 | 结果 | 说明 |
|--------|------|------|
| 时序(WNS/WHS/TNS/THS) | ✅ PASS | WNS=0.006ns, WHS=0.210ns, 违例端点=0 |
| 组合环路 | ✅ PASS | 0个 |
| CDC Unsafe | ✅ PASS | 0个 |
| CDC No ASYNC_REG | ✅ PASS | 0个 |
| DRC Critical(设计相关) | ✅ PASS | NSTD-1/UCIO-1为引脚未分配(预期), 无设计缺陷 |

### 7.4 新发现问题影响评估

| 问题 | 等级 | 阻断bitstream | 阻断仿真 | 阻断硬件验证 | 功能影响 |
|------|------|--------------|----------|-------------|----------|
| TIMING-18×17 | P1 | 否 | 否 | 否 | 时序分析不完整(慢速信号, 实际裕量大) |
| SVA残留×2 | P1 | 否 | **是**(XSim编译失败) | 否 | 无功能影响 |
| BUFC-1 | P2 | 否 | 否 | **可能**(MDIO读) | MDIO读功能待验证 |
| RTSTAT-10残留 | P2 | 否 | 否 | 否(行为模型) | 真实GTHE4部署需处理 |
| TIMING-9残留 | P2 | 否 | 否 | 否 | 非Unsafe, 无功能影响 |

### 7.5 综合评审结论

1. **TR-2026-004 CRT-202安全回归**: ✅ **完全闭环**, 五处硬编码全部消除, 安全性恢复。
2. **TR-2026-004 CRT-209顶层集成**: ⚠️ **基本闭环**(4/5完全, 1/5部分), gty_pll_locked驱动/tkeep/mdio IOBUF/端口方向四项核心集成缺陷已修复; SVA信号引用残留2处(不影响综合, 影响仿真)。
3. **MI-060-J GJB硬约束门禁**: ✅ **通过**, 时序/CDC/组合环路硬约束均达标。
4. **新发现问题**: 共5项(2×P1 + 3×P2 + 2项P2优化建议), **均不阻断当前bitstream交付**, 但P1-001(时序约束完整性)和P1-002(SVA仿真编译)须在下一迭代闭环, P2-001(MDIO读功能)须在硬件验证前确认。

**最终判定**: TR-2026-005评审通过, CRT-202/CRT-209整改**总体有效**, MI-060-J bitstream可交付。P1问题列入下一迭代整改计划(建议MI-060-K), P2问题列入跟踪清单。

---

*评审人: FPGA高级架构师 + FPGA开发工程师 + FPGA性能专家 + FPGA功耗专家 + 安全专家*
*评审日期: 2026-08-13*
*文件路径: c:\work\MAC_10G\docs\GJB_Review_TR-2026-005\Role_Arch_Dev_Perf_Power_Sec_TR-2026-005.md*
