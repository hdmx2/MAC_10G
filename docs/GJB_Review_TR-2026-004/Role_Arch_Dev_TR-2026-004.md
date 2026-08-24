# TR-2026-004 评审意见 — FPGA高级架构师+FPGA开发工程师

**评审编号**: TR-2026-004
**评审角色**: FPGA高级架构师 + FPGA开发工程师
**评审依据**: GJB 7400-2012 / GJB 5310-2010 / GJB 546A-2020
**被审项目**: 10G MAC IP FPGA 实现 (xczu15eg-ffvb1156-2-i, Vivado 2020.2)
**评审日期**: 2026-08-13
**前序评审**: TR-2026-003 (2026-08-13 闭环通过, 83 项问题 100% 闭环, CRT-101~108 全部闭环)

---

## 一、评审范围

本次评审实际审查的文件清单如下:

### RTL 顶层与核心模块 (11 文件)
| 文件 | 说明 |
|------|------|
| rtl/top/mac_10g_top.sv | 顶层集成 (22 模块实例, 5 时钟域) |
| rtl/mac/mac_core_10g.sv | MAC Core 封装 (8 子模块) |
| rtl/mac/mac_10g_pkg.sv | 共享包 (CRC32 + 安全解锁码) |
| rtl/mac/rx_engine_10g.sv | RX 引擎 (XGMII→AXI-S) |
| rtl/mac/tx_engine_10g.sv | TX 引擎 (AXI-S→XGMII) |
| rtl/interface/axi_lite_if.sv | AXI4-Lite 从接口 |
| rtl/interface/axis_if_rx.sv | RX AXI-Stream 适配 (FWFT 寄存器化) |
| rtl/interface/axis_if_tx.sv | TX AXI-Stream 适配 |
| rtl/pcs/pcs_pma_wrapper.sv | PCS/PMA 顶层封装 (12 子模块) |
| rtl/pma/pma_gtys_wrapper.sv | GTHE4 收发器封装 (BEHAVIORAL 切换) |
| rtl/pma/pma_gtye4_real.sv | GTHE4_CHANNEL 真实原语封装 (文件名遗留 GTYE4) |
| rtl/pma/pma_qpll_wrapper.sv | GTHE4_COMMON (QPLL0) 封装 |
| rtl/cdc/cdc_async_fifo.sv | 异步 FIFO (Gray 码指针, FWFT) |
| rtl/cdc/cdc_sync_2ff.sv | 参数化多级 FF 同步器 (补充审查) |
| rtl/cdc/reset_sync.sv | 复位同步释放 (3-FF) |
| rtl/mgmt/mdio_master_45.sv | Clause 22/45 MDIO 主控 |
| rtl/mgmt/sec_boot_protect.sv | 安全启动/防篡改/故障注入防护 |

### 约束文件 (2 文件)
| 文件 | 说明 |
|------|------|
| constraints/mac_10g.xdc | 主约束 (时钟/CDC/IO/复位) |
| constraints/cdc_timing.xdc | CDC ASYNC_REG 备份约束 |

### 实现报告 (2 文件)
| 文件 | 说明 |
|------|------|
| synth/reports/synth_verify_mi059f/drc_impl.rpt | DRC 报告 (4 项违例) |
| synth/reports/synth_verify_mi059f/methodology_impl.rpt | Methodology 报告 (50 项违例) |

---

## 二、GJB 合规性检查 (12 项重点逐项验证)

### 重点 1: DRC RTSTAT-10 新问题 (axis_tkeep_o[3:7] 无 routable loads)

**结论: P1 严重 — 需进一步分析确认是否死代码或综合优化副作用**

**证据**:
- drc_impl.rpt:62-80: 18 个 net 无 routable loads, 均在 `u_mac_core/u_rx_engine/axis_tkeep_o[3:7]_*_i_1_n_0` 及其 `_rep_` 副本。
- rx_engine_10g.sv:33: `output logic [7:0] axis_tkeep_o` (8 位声明)
- rx_engine_10g.sv:143,218: `axis_tkeep_o <= ~xgmii_rxc_i;` (ST_DATA 状态, 8 位全赋值)
- rx_engine_10g.sv:164: `axis_tkeep_o <= '0;` (ST_CHECK 状态, 8 位全 0)
- mac_core_10g.sv:240: `.axis_tkeep_o (axis_tkeep_o)` (连接到 mac_core 输出端口)
- mac_10g_top.sv:325: `.axis_tkeep_o (mac_rx_axis_tkeep)` (连接到顶层线网)
- mac_10g_top.sv:267: `assign rx_fifo_wr_data = {mac_rx_axis_tlast, mac_rx_axis_tkeep, mac_rx_axis_tdata};` (tkeep[7:0] 全部打包到 fifo_wr_data[71:64])

**分析**:
RTL 层面 axis_tkeep_o[7:0] 全部连接到下游 (经 cdc_async_fifo → axis_if_rx → m_axis_rx_tkeep 顶层输出), 无悬空位。但综合后 bit[3:7] 的输入 LUT 副本 (`_i_1`, `_rep_i_1`, `_rep__0_i_1`, `_rep__1_i_1`) 无 routable loads, 而 bit[0:2] 未报告此问题。

根因推测:
- rx_engine 在 ST_CHECK 状态输出 `axis_tkeep_o='0` 且 `axis_tvalid_o=1, axis_tlast_o=1` (rx_engine_10g.sv:160-164), 此"空 last beat"的 tkeep=0。
- axis_if_rx.sv:92-96 的 SVA `m_axis_tvalid |-> m_axis_tkeep != '0` 与 tkeep=0 矛盾, 综合器可能据此对 tkeep[3:7] 做常数传播/复制优化, 产生无负载 LUT 副本。
- 也可能 tkeep[3:7] 在 ST_DATA 稳态常为 1 (正常数据帧 rxc=0x00 → tkeep=0xFF), 综合器将其近似常数优化。

**风险**: 若为综合优化副作用, 寄存器输出仍正确; 若为真实死代码, 可能导致 tkeep[3:7] 在特定状态下未正确更新, 造成下游 tkeep 错误。

**整改建议**:
1. 在 rx_engine_10g.sv 的 axis_tkeep_o 寄存器声明处加 `(* DONT_TOUCH = "true" *)` 防止优化。
2. 运行 `report_cdc` 与原理图分析确认 bit[3:7] 寄存器输出是否正确驱动下游。
3. 审查 ST_CHECK 状态 tkeep=0 + tvalid=1 的设计合理性 (与 axis_if_rx SVA 冲突)。

---

### 重点 2: DRC RPBF-3 + Methodology HPDR-1 新问题 (mdio IO buffer 不完整)

**结论: P1 严重 — mdio inout 端口 IOBUF 推断不完整, 需显式实例化 IOBUF**

**证据**:
- drc_impl.rpt:57-60 (RPBF-3): "Device port mdio expects both input and output buffering but the buffers are incomplete."
- methodology_impl.rpt:54-57 (HPDR-1): "Hierarchical port(pin) mdio direction INOUT is not consistent with the directions of the cell pins... Both drivers and loads were expected for the net (mdio) connected to this Port, but both were not found."
- mac_10g_top.sv:97: `inout wire mdio`
- mac_10g_top.sv:705-706:
  ```systemverilog
  assign mdio     = mdio_oe ? mdio_out : 1'bz;
  assign mdio_in  = mdio;
  ```
- mdio_master_45.sv:37-39: `output logic mdio_oe, output logic mdio_out, input logic mdio_in`

**分析**:
顶层用连续赋值 `assign mdio = mdio_oe ? mdio_out : 1'bz` 实现三态输出, 用 `assign mdio_in = mdio` 读回。该写法依赖综合器自动推断 IOBUF, 但因 `mdio_in = mdio` 形成读回路, 综合器未能完整推断双向 IOBUF (输入缓冲 IBUF 路径丢失), 导致 netlist 中 mdio 端口方向与 INOUT 声明不一致。

GJB 7400-2012 可综合性要求: 顶层 inout 端口应使用显式原语实例化, 避免综合推断歧义。

**整改建议**:
将 assign 三态替换为显式 IOBUF 原语:
```systemverilog
IOBUF #(.IOSTANDARD("LVCMOS25")) u_mdio_iobuf (
    .O  (mdio_in),   // 输入缓冲输出
    .IO (mdio),      // 双向 IO 焊盘
    .I  (mdio_out),  // 输出驱动输入
    .T  (~mdio_oe)   // 三态控制 (高=输入, 低=输出)
);
```

---

### 重点 3: Methodology TIMING-9 (Unknown CDC Logic 1 处)

**结论: P2 一般 — 需运行 report_cdc 定位具体路径**

**证据**:
- methodology_impl.rpt:279-282 (TIMING-9): "One or more asynchronous Clock Domain Crossing has been detected between 2 clock domains through a set_false_path or set_clock_groups or set_max_delay -datapath_only constraint but no double-registers logic synchronizer has been found on the side of the capture clock."

**分析**:
报告未给出具体路径。从代码审查, 所有多比特 CDC 路径均有同步措施 (cdc_sync_2ff / cdc_async_fifo / cdc_pulse_sync 握手桥)。TIMING-9 可能源于:
- clock_monitor 的 clock-as-data 路径 (xgmii_clk/pcs_clk 作为数据被 s_axi_aclk 域采样), 虽标注 ASYNC_REG + false_path (mac_10g.xdc:159-160), 但 Vivado 可能不识别 clock-as-data 的 2FF 结构。
- stats_cdc_bridge 多比特数据路径用握手协议 (非 2FF), Vivado TIMING-9 检查器可能未识别握手为合法同步器。

**整改建议**:
1. 运行 `report_cdc -verbose -file cdc_report.rpt` 定位具体路径。
2. 若为握手协议路径, 添加 CDC 约束注释或 `set_property ASYNC_REG` 标注同步链; 若为真实缺同步器, 补充 2FF/握手。

---

### 重点 4: Methodology TIMING-18 (缺少 input/output delay 1 处)

**结论: P2 一般 — mdio 缺 input_delay, 属合法 false_path, 建议补充约束注释**

**证据**:
- methodology_impl.rpt:284-287 (TIMING-18): "An input delay is missing on mdio relative to clock(s) s_axi_aclk"
- mac_10g.xdc:89-90: `set_false_path -to [get_ports {mdc}]` / `set_false_path -from [get_ports {mdio}]`

**分析**:
mdio 为 inout 慢速 MDIO 总线 (MDC 分频约 2.5 MHz), XDC 已设 false_path, 时序无实际要求。但 check_timing 的 no_input_delay 检查独立于 false_path, 仍报告缺失。这是 Vivado 检查逻辑特性, 非真实时序风险。

关于任务提及的 no_output_delay (HIGH, 1 个端口) 和 no_input_delay (MEDIUM, 6 个): 从 XDC 审查, gt_refclk_n / cfg_done_i / sec_boot_ok_i / tamper_detect_i / vccint_alarm_i / vccaux_alarm_i / gty_rxp / gty_rxn 等均已设 false_path, 属合法 (GT 参考时钟差分端、安全异步输入、GTY 串行端)。no_output_delay 的 1 个端口推测为 mdio 输出方向 (false_path -from 仅覆盖输入方向)。

**整改建议**:
1. 为 mdio 补充 `set_input_delay -clock s_axi_aclk 0 [get_ports mdio]` + 现有 false_path, 消除 check_timing 警告。
2. 或在 XDC 中添加注释说明 mdio false_path 的合法性依据 (GJB 5310 慢速总线豁免)。

---

### 重点 5: 组合逻辑环路回归验证 (check_timing loops=0)

**结论: 合规 — 组合环路已消除**

**证据**:
- cdc_async_fifo.sv:220-244: full_comb/empty_comb 使用寄存器指针值 (wptr_gray/rptr_gray, 非 _next), 输出 full_reg/empty_reg 寄存器化, 打断 LUT 级组合反馈 (MI-054/CRT-101 闭环)。
- mac_10g_top.sv:558-559: is_stats_read 仅依赖 csr_bus_addr (非 csr_bus_rd_en), 断开原 LUTLP-1 组合环 (MI-058-E 闭环)。
- mac_10g_top.sv:251-256: tx_fifo_empty 现为寄存器版 (empty_reg), 打断 "empty→tvalid→tx_engine→tready→rd_en→rptr_gray_next→empty" 组合环 (MI-054 闭环)。

---

### 重点 6: CDC ASYNC_REG 属性放置位置合规性

**结论: 合规 — ASYNC_REG 标注在 logic 声明处 + XDC 备份约束完整**

**证据**:
- reset_sync.sv:23-25: `(* ASYNC_REG = "TRUE" *) logic sync_ff1/sync_ff2/sync_rst_n_out_r;` (声明处标注)
- cdc_sync_2ff.sv:31: `(* ASYNC_REG = "TRUE" *) logic [N-1:0] sync_stage [0:SYNC_STAGES-1];` (声明处标注)
- pma_gtye4_real.sv:106-107: `(* ASYNC_REG = "TRUE" *) logic rx_data_valid_meta/sync;` (声明处标注)
- cdc_timing.xdc:48-184: XDC 备份约束覆盖 reset_sync (3a)、cdc_async_fifo 同步链 (3b/3f)、elastic_buffer (3e)、pma_reset_controller (3g)、gthe4_real (3h)、FSM 状态 (3i)、link_monitor (3j)、PCS 状态 (3k)、stats_bridge (3l)、MAC 地址 (3n)、clock_monitor (3d), 共 30+ 处, defense-in-depth 完整。

工程约定 "ASYNC_REG 放在 logic 声明处 + XDC 备份" 全部满足。

---

### 重点 7: 异步复位风格统一性

**结论: 合规 — BRAM 推断块无复位, 常规寄存器异步复位**

**证据**:
- cdc_async_fifo.sv:149: `always_ff @(posedge wr_clk)` (BRAM 写端口, 敏感列表不含 negedge rst_n, 允许 BRAM 推理)
- cdc_async_fifo.sv:132,162,229,236,271,299,327: 常规寄存器均用 `posedge clk or negedge rst_n` 异步复位
- rx_engine_10g.sv:91, tx_engine_10g.sv:177: FSM 寄存器异步复位
- pma_gtye4_real.sv:379,407: GTHE4 输出寄存器异步复位 (MI-058-C2/P1-013 闭环)
- reset_sync.sv:27: 复位同步器异步复位

工程约定 "BRAM 无复位, 常规寄存器异步复位" 全部满足。

---

### 重点 8: 异步 FIFO empty/full 使用寄存器指针值

**结论: 合规 — empty/full 使用寄存器指针值 (wptr_gray/rptr_gray), 非组合 _next 值**

**证据**:
- cdc_async_fifo.sv:220-226:
  ```systemverilog
  assign full_comb  = (wptr_gray[...] == ~rptr_sync_to_wr[...]) && ...;  // wptr_gray 寄存器值
  assign empty_comb = (rptr_gray == wptr_sync_to_rd);                    // rptr_gray 寄存器值
  ```
- cdc_async_fifo.sv:228-244: full/empty 输出寄存器化 (full_reg/empty_reg), 打断 LUT 级组合反馈。
- 注释 cdc_async_fifo.sv:207-210: 明确说明 MI-041 修复将 _next 改为寄存器值打断组合环。

工程约定 "empty/full 使用寄存器指针值 (非 _next 组合值)" 满足。

---

### 重点 9: GTYE4 真实原语端口/参数命名合规

**结论: 合规 — MI-057-B (CRT-103) GTYE4→GTHE4 整改闭环持续有效**

**证据**:
- 器件 xczu15eg-ffvb1156-2-i 配备 GTHE4 收发器 (非 GTYE4), MI-057-B/LL-R-046 整改正确。
- pma_gtye4_real.sv:116: `GTHE4_CHANNEL` 原语实例化
- pma_gtye4_real.sv:144-147: 串行端口 `GTHTXP/GTHTXN/GTHRXP/GTHRXN` (GTHE4 正确端口名, 非 GTYTXP)
- pma_gtye4_real.sv:195-196: 复位端口 `GTTXRESET/GTRXRESET` (端口, 非 TXRESET/RXRESET)
- pma_gtye4_real.sv:207,217: `TX8B10BEN/RX8B10BEN` 为端口 (非参数), 旁路 8B/10B
- pma_qpll_wrapper.sv:65: `GTHE4_COMMON` 原语
- pma_qpll_wrapper.sv:69: `AEN_QPLL0_FBDIV (1'b1)` 参数合规
- pma_qpll_wrapper.sv:51-57: `IBUFDS_GTE4` 参考时钟缓冲

**遗留问题 (P2-003)**: 文件名 `pma_gtye4_real.sv` 与模块名 `pma_gthe4_real` 不一致 (文件名未随 MI-057-B 更新), 影响可维护性, 建议文件名改为 `pma_gthe4_real.sv`。

---

### 重点 10: gt_refclk_p 仅连接 IBUFDS_GTE4 且输出共享

**结论: 基本合规, 存在冗余连接 (P2)**

**证据**:
- pma_qpll_wrapper.sv:51-57: `IBUFDS_GTE4` 实例化, 输入 GTREFCLKP/GTREFCLKN, 输出 gtrefclk_int
- pma_qpll_wrapper.sv:309: `assign gtrefclk_o = gtrefclk_int;` (IBUFDS_GTE4 输出共享给 GTHE4_CHANNEL)
- pma_gtys_wrapper.sv:159-167: QPLL wrapper 接收 gt_refclk_p_i/gt_refclk_n_i, 输出 gtrefclk_buf 共享给 u_gthe4_real.gtrefclk_i (pma_gtys_wrapper.sv:183)
- mac_10g_top.sv:433-434: `.gt_refclk_p_i(gt_refclk_p), .gt_refclk_n_i(gt_refclk_n)` (差分对正确连接 IBUFDS_GTE4)

**冗余连接 (P2-004)**:
- mac_10g_top.sv:401: `.gt_refclk(gt_refclk_p)` — gt_refclk_p 同时连接到 pcs_pma_wrapper.gt_refclk 端口
- pcs_pma_wrapper.sv:17: `input wire gt_refclk` — 该端口在 pcs_pma_wrapper 内部未使用 (TX/RX CDC 用 pcs_clk, 编码器用 pcs_clk), 为悬空输入

gt_refclk_p 应仅连接 IBUFDS_GTE4。建议移除 pcs_pma_wrapper.gt_refclk 端口及其顶层连接。

---

### 重点 11: 行为模型/真实原语 BEHAVIORAL 宏切换机制

**结论: 合规 — BEHAVIORAL 宏切换, 接口兼容**

**证据**:
- pma_gtys_wrapper.sv:69: `` `ifdef BEHAVIORAL `` → pma_gtys_behavioral (仿真)
- pma_gtys_wrapper.sv:122: `` `else `` → pma_gthe4_real + pma_qpll_wrapper (综合)
- pma_gtys_wrapper.sv:111-120: BEHAVIORAL 模式下扩展端口 (gty_txp_o, rx_charisk_o 等) 绑定常数 0, 保持接口兼容
- pma_gtys_wrapper.sv:50-57: 扩展端口带默认值 `= 1'b0`, 确保 BEHAVIORAL 模式下未连接端口不报错

工程约定 "行为模型与真实原语通过 BEHAVIORAL 宏切换, 保持接口兼容" 满足。

---

### 重点 12: 顶层端口连接完整性 (无悬空, 特别是 RX 通路 aligned_valid_o)

**结论: 发现 3 项严重连接缺陷 (P0/P1)**

**12a. P0-001: thermal_protect 温度输入硬编码, temp_sensor_i 端口未使用**
- mac_10g_top.sv:129: `input logic [15:0] temp_sensor_i` (声明外部温度传感器输入)
- mac_10g_top.sv:814: `.temp_i(16'd250)` (thermal_protect 实例接硬编码 25.0°C, 未用 temp_sensor_i)
- temp_sensor_i 在整个顶层文件中仅声明处出现, 从未连接到任何实例 → 顶层输入端口完全悬空。
- thermal_protect 阈值 thresh_high_i=16'd850 (85°C), 而 temp_i 恒为 16'd250 (25°C) < 850 → 热保护告警/关断永远不会触发。
- **违反 GJB 546A-2020 热保护必须基于真实温度的要求, 违反 MI-056/CRT-107 P0-014 修复意图 (注释 mac_10g_top.sv:126-128 声称已替代 25°C 硬编码, 实际未完成)**。

**12b. P1-001: gty_pll_locked 顶层信号无驱动源, PLL 锁定状态丢失**
- mac_10g_top.sv:386: `logic gty_pll_locked;` (声明)
- 该信号无任何 assign 或 always 块驱动, 无子模块输出端口连接到它 → 综合后默认值 0 (永远为 0)。
- pcs_pma_wrapper 端口列表 (pcs_pma_wrapper.sv:7-69) 无 pll_locked_o 输出端口; 内部 u_gtys.pll_locked_o (pcs_pma_wrapper.sv:244) 驱动的是 pcs_pma_wrapper 内部线网 gty_pll_locked (pcs_pma_wrapper.sv:228), 非顶层信号。
- 影响范围 (全部接 gty_pll_locked=0):
  - mac_10g_top.sv:445: u_pma_reset.gt_pll_locked = 0 → 顶层 PMA 复位控制器失效
  - mac_10g_top.sv:489: u_link_monitor.pll_locked_i = 0 → 链路监控误判 PLL 未锁定
  - mac_10g_top.sv:533: u_sync_pll_locked_axi.signal_in = 0 → CSR pll_locked 状态位恒 0
- 注: pcs_pma_wrapper 内部有独立的 pma_reset_controller (pcs_pma_wrapper.sv:275-294), 使用内部 gty_pll_locked 线网, PCS ready 路径不受影响。但顶层监控/可观测性全部失效。

**12c. P1-003: 顶层 SVA 引用未声明信号 axi_rst_n / gt_rst_n**
- mac_10g_top.sv:920: `a_axi_rst_stable : assert property(p_rst_stable(axi_rst_n));` — axi_rst_n 未声明
- mac_10g_top.sv:921: `a_gt_rst_stable : assert property(p_rst_stable(gt_rst_n));` — gt_rst_n 未声明 (MI-052-G 已移除 u_rst_gt_ref)
- mac_10g_top.sv:932,947,957: 同样引用 axi_rst_n
- 顶层仅声明 xgmii_rst_n / pcs_rst_n / s_axi_rst_n (mac_10g_top.sv:151), 无 axi_rst_n (应为 s_axi_rst_n) 和 gt_rst_n (已移除)。
- 这些断言在 `` `ifdef XSIM `` 块内 (mac_10g_top.sv:910-1019), 仿真编译时将因未声明标识符报错, 导致全部 7 条 SVA + 5 条 cover 无法运行。

**12d. RX 通路 aligned_valid_o 连接确认**
- pcs_pma_wrapper.sv:325: `.aligned_valid_o(bs_block_valid)` — block_sync 的 aligned_valid_o 已连接 (MI-055/CRT-104 闭环), 非 RX 通路切断。✓
- pcs_pma_wrapper.sv:332-333: rx_block_valid_o/rx_block_invalid_o 连接到 bs_block_valid/bs_sh_invalid, 输出到顶层供 stats_collector。✓

**12e. 其他悬空端口 (设计意图, 非缺陷)**
- mac_10g_top.sv:328: `.axis_tuser_o()` — RX tuser 悬空 (错误指示, 顶层不使用, 设计意图)
- mac_10g_top.sv:416-419: `.txreset_o()/.rxreset_o()/.txuserrdy_o()/.rxuserrdy_o()` — pcs_pma_wrapper 这些输出端口在顶层悬空, 但 pcs_pma_wrapper 内部已自洽 (内部 u_reset_ctrl 驱动 u_gtys)。

**12f. P1-005: pcs_pma_wrapper 输入端口内部未使用 + 复位控制器重复实例化**
- pcs_pma_wrapper.sv:39-41: `gt_pll_locked_i / tx_resetdone_i / rx_resetdone_i` 为输入端口
- 这三个端口在 pcs_pma_wrapper 内部未连接到任何逻辑 (内部 u_reset_ctrl 用自己的 gty_pll_locked/gty_tx_resetdone/gty_rx_resetdone 内部线网, pcs_pma_wrapper.sv:278-280)
- 顶层 mac_10g_top.sv:413-415 将 gty_pll_locked(=0)/tx_reset_done/rx_reset_done 连到这三个端口, 但内部未用 → 等效悬空
- 顶层 mac_10g_top.sv:442-457 的 u_pma_reset 与 pcs_pma_wrapper 内部 u_reset_ctrl (pcs_pma_wrapper.sv:275) 功能重复, 且 u_pma_reset 因 gty_pll_locked=0 而失效
- 架构应统一为单一复位控制器实例

---

## 三、发现的问题

### P0 阻断 (1 项)

#### P0-001: thermal_protect 温度输入硬编码 16'd250, temp_sensor_i 端口悬空, 热保护失效

| 项目 | 内容 |
|------|------|
| **描述** | 顶层 thermal_protect 实例的 temp_i 接硬编码 16'd250 (25.0°C), 未连接到已声明的 temp_sensor_i 输入端口。因 25°C 远低于告警阈值 85°C, 热保护告警/关断永远不会触发, 器件过温时无保护。 |
| **GJB 依据** | GJB 546A-2020: 热保护必须基于真实温度传感器输入, 不得接常数; GJB 7400-2012: 安全关键功能不得硬编码 |
| **证据** | mac_10g_top.sv:129 (temp_sensor_i 声明, 全文仅此一处, 未使用); mac_10g_top.sv:814 (.temp_i(16'd250) 硬编码); mac_10g_top.sv:126-128 (注释声称 MI-056 已替代 25°C 硬编码, 与实际代码矛盾) |
| **整改建议** | 1. 将 mac_10g_top.sv:814 改为 `.temp_i(temp_sensor_i)`; 2. 确认 PCB 温度传感器接入 temp_sensor_i 端口; 3. 审查 thresh_high_i/thresh_low_i/thresh_crit_i 是否应来自 CSR 配置而非硬编码; 4. 补充 temp_sensor_i 的 input_delay 或 false_path 约束 (当前 XDC 无此端口约束, 会触发 no_input_delay) |

---

### P1 严重 (5 项)

#### P1-001: gty_pll_locked 顶层信号无驱动源, PLL 锁定状态丢失

| 项目 | 内容 |
|------|------|
| **描述** | 顶层信号 gty_pll_locked (mac_10g_top.sv:386) 无任何驱动源 (无 assign/always, 无子模块输出连接)。pcs_pma_wrapper 未暴露 pll_locked_o 输出端口, 其内部 u_gtys.pll_locked_o 驱动的是 wrapper 内部线网。导致顶层 u_pma_reset / u_link_monitor / u_sync_pll_locked_axi / csr_reg_map 全部接收 gty_pll_locked=0。 |
| **GJB 依据** | GJB 7400-2012: 跨模块信号必须完整连接, 禁止悬空; GJB 5310-2010: 可观测性要求 |
| **证据** | mac_10g_top.sv:386 (声明), :413/:445/:489/:533 (使用, 全部读 0); pcs_pma_wrapper.sv:7-69 (端口列表无 pll_locked_o); pcs_pma_wrapper.sv:228,244 (内部线网, 非顶层信号) |
| **整改建议** | 方案 A (推荐): pcs_pma_wrapper 增加 `output wire pll_locked_o` 端口, 连接内部 gty_pll_locked 线网, 顶层连接到 gty_pll_locked; 方案 B: 移除顶层 u_pma_reset (与 pcs_pma_wrapper 内部 u_reset_ctrl 重复), 改用 pcs_pma_wrapper 的 pcs_ready_o 等输出 |

#### P1-002: mdio inout 端口 IOBUF 推断不完整 (RPBF-3 + HPDR-1)

| 项目 | 内容 |
|------|------|
| **描述** | 顶层 mdio 用 `assign mdio = mdio_oe ? mdio_out : 1'bz; assign mdio_in = mdio;` 实现三态, 综合器未完整推断双向 IOBUF, 导致 DRC RPBF-3 (IO buffer 不完整) + Methodology HPDR-1 (端口方向不一致)。 |
| **GJB 依据** | GJB 7400-2012: 顶层 inout 端口应使用显式原语; 可综合性要求 |
| **证据** | mac_10g_top.sv:705-706 (assign 三态); drc_impl.rpt:57-60 (RPBF-3); methodology_impl.rpt:54-57 (HPDR-1) |
| **整改建议** | 替换为显式 IOBUF 原语实例化: `IOBUF u_mdio_iobuf (.O(mdio_in), .IO(mdio), .I(mdio_out), .T(~mdio_oe));` |

#### P1-003: 顶层 SVA 引用未声明信号 axi_rst_n / gt_rst_n

| 项目 | 内容 |
|------|------|
| **描述** | 顶层 `ifdef XSIM` 块内 7 条 SVA + 5 条 cover 中, 4 条引用未声明的 axi_rst_n (应为 s_axi_rst_n), 1 条引用已移除的 gt_rst_n (MI-052-G 移除 u_rst_gt_ref)。仿真编译将报未声明标识符错误, 全部断言无法运行。 |
| **GJB 依据** | GJB 7400-2012: 仿真验证必须可执行; SVA 是设计验证的组成部分 |
| **证据** | mac_10g_top.sv:920 (axi_rst_n), :921 (gt_rst_n), :932 (axi_rst_n), :947 (axi_rst_n), :957 (axi_rst_n); 声明仅在 :151 (xgmii_rst_n/pcs_rst_n/s_axi_rst_n) |
| **整改建议** | 1. 将 axi_rst_n 全部替换为 s_axi_rst_n; 2. 移除 a_gt_rst_stable 断言 (gt_rst_n 已不存在); 3. 运行 XSIM 仿真确认全部 SVA 编译通过 |

#### P1-004: RTSTAT-10 axis_tkeep_o[3:7] 18 个 net 无 routable loads

| 项目 | 内容 |
|------|------|
| **描述** | rx_engine 的 axis_tkeep_o[3:7] 综合后 18 个输入 LUT 副本无 routable loads, 可能是综合优化副作用或死代码。RTL 层面 tkeep[7:0] 全部连接下游, 但 ST_CHECK 状态 tkeep=0 + tvalid=1 与 axis_if_rx SVA (tkeep 非 0) 矛盾, 综合器可能据此优化。 |
| **GJB 依据** | GJB 7400-2012: 禁止死代码/悬空逻辑; 可综合性要求 |
| **证据** | drc_impl.rpt:62-80; rx_engine_10g.sv:33,143,160-164,218 |
| **整改建议** | 1. axis_tkeep_o 寄存器声明加 `(* DONT_TOUCH = "true" *)`; 2. 运行 report_cdc/原理图确认 bit[3:7] 寄存器输出驱动; 3. 审查 ST_CHECK 状态 tkeep=0 + tvalid=1 设计合理性 |

#### P1-005: pcs_pma_wrapper 输入端口内部未用 + PMA 复位控制器重复实例化

| 项目 | 内容 |
|------|------|
| **描述** | pcs_pma_wrapper 的 gt_pll_locked_i/tx_resetdone_i/rx_resetdone_i 三个输入端口在内部未使用 (内部 u_reset_ctrl 用自己的线网)。顶层 u_pma_reset (mac_10g_top.sv:442) 与 pcs_pma_wrapper 内部 u_reset_ctrl (pcs_pma_wrapper.sv:275) 功能重复, 且 u_pma_reset 因 gty_pll_locked=0 而失效。架构存在两套复位控制逻辑, 互不连通。 |
| **GJB 依据** | GJB 7400-2012: 模块接口应完整使用, 禁止冗余/悬空端口; 架构单一职责 |
| **证据** | pcs_pma_wrapper.sv:39-41 (输入端口), :275-294 (内部 u_reset_ctrl, 用内部线网); mac_10g_top.sv:413-415 (接悬空信号), :442-457 (顶层 u_pma_reset) |
| **整改建议** | 统一为单一 PMA 复位控制器: 方案 A — 移除 pcs_pma_wrapper 内部 u_reset_ctrl, 由顶层 u_pma_reset 统一控制 (需先修复 P1-001 使 gty_pll_locked 有驱动); 方案 B — 移除顶层 u_pma_reset, 由 pcs_pma_wrapper 内部 u_reset_ctrl 统一控制, 并将 pcs_ready_o 等状态输出到顶层 |

---

### P2 一般 (7 项)

#### P2-001: TIMING-9 Unknown CDC Logic 1 处
- **描述**: 1 处 CDC 路径未找到 2FF 同步器, 可能是 clock-as-data 或握手协议路径。
- **证据**: methodology_impl.rpt:279-282
- **整改建议**: 运行 `report_cdc -verbose` 定位, 确认握手协议合法性或补充同步器。

#### P2-002: TIMING-18 mdio 缺 input_delay
- **描述**: mdio 缺 input_delay (已有 false_path), check_timing 仍报告。
- **证据**: methodology_impl.rpt:284-287; mac_10g.xdc:90
- **整改建议**: 补充 `set_input_delay -clock s_axi_aclk 0 [get_ports mdio]` 或添加注释说明豁免依据。

#### P2-003: 文件名 pma_gtye4_real.sv 与模块名 pma_gthe4_real 不一致
- **描述**: MI-057-B 将模块从 GTYE4 改为 GTHE4, 模块名已更新为 pma_gthe4_real, 但文件名仍为 pma_gtye4_real.sv。
- **证据**: rtl/pma/pma_gtye4_real.sv:22 (`module pma_gthe4_real`)
- **整改建议**: 文件名改为 pma_gthe4_real.sv, 同步更新 .f 文件/构建脚本。

#### P2-004: gt_refclk_p 冗余连接 pcs_pma_wrapper.gt_refclk 未用端口
- **描述**: gt_refclk_p 同时连接 IBUFDS_GTE4 (正确) 和 pcs_pma_wrapper.gt_refclk (内部未用), 违反"gt_refclk_p 仅连接 IBUFDS_GTE4"约定。
- **证据**: mac_10g_top.sv:401 (.gt_refclk(gt_refclk_p)); pcs_pma_wrapper.sv:17 (端口声明, 内部未用)
- **整改建议**: 移除 pcs_pma_wrapper.gt_refclk 端口及 mac_10g_top.sv:401 连接。

#### P2-005: NSTD-1 / UCIO-1 IOSTANDARD 与 LOC 缺失
- **描述**: 244/250 端口缺 IOSTANDARD, 250/250 端口缺 LOC (引脚分配)。
- **证据**: drc_impl.rpt:39-55
- **整改建议**: PCB 设计确定后补充 IOSTANDARD 与 LOC 约束 (属引脚分配阶段, 非 RTL 缺陷)。

#### P2-006: AVAL-324 GTHE4 原语缺 LOC 约束
- **描述**: GTHE4_CHANNEL / GTHE4_COMMON / IBUFDS_GTE4 三个硬块缺 LOC 约束。
- **证据**: methodology_impl.rpt:39-52
- **整改建议**: 根据 PCB GT 收发器 bank 分配, 补充 LOC 约束。

#### P2-007: SYNTH-6 BER monitor / CDC FIFO RAM 无输出寄存器 (44 处)
- **描述**: u_pcs_pma/u_ber_mon/fifo_mem (40 处) + u_rx_cdc/mem (2 处) + u_tx_cdc/mem (2 处) RAM 块未合并输出寄存器, 时序次优。
- **证据**: methodology_impl.rpt:59-277
- **整改建议**: 评估在 RAM 输出端加一级流水线寄存器 (BRAM output register) 改善时序, 或确认当前时序裕量满足后豁免。

---

## 四、评审结论

### 4.1 TR-2026-003 闭环持续有效性

TR-2026-003 的 8 个核心阻断项 (CRT-101~108) 闭环持续有效, 经本次逐项验证:

| CRT 项 | 内容 | 闭环状态 |
|--------|------|----------|
| CRT-101 | 异步 FIFO empty/full 组合环 (MI-054) | ✅ 持续有效 (寄存器指针 + empty_reg/full_reg) |
| CRT-102 | cdc_handshake_sync 死约束 (MI-054) | ✅ 持续有效 (已删除死约束) |
| CRT-103 | GTYE4→GTHE4 (MI-057-B) | ✅ 持续有效 (GTHE4 原语端口/参数合规) |
| CRT-104 | block_sync aligned_valid_o 悬空 (MI-055) | ✅ 持续有效 (已连接 bs_block_valid) |
| CRT-105 | AXI-Lite SLVERR (MI-056) | ✅ 持续有效 (锁存 + 未映射 SLVERR) |
| CRT-106 | AXI-S tlast/tkeep 打包 (MI-055) | ✅ 持续有效 (73 位 {tlast,tkeep,tdata}) |
| CRT-107 | 安全/统计/温度 (MI-056) | ⚠️ 部分回归 (P0-001: temp_sensor_i 未接入) |
| CRT-108 | CDC 同步器 (MI-058-C5) | ✅ 持续有效 (2FF/3FF + 脉冲同步器 + ASYNC_REG) |

**注意**: CRT-107 出现部分回归 — MI-056 声称已替代温度硬编码, 但 thermal_protect.temp_i 仍接 16'd250, temp_sensor_i 端口悬空 (P0-001)。

### 4.2 工程约定遵守情况

| 工程约定 | 遵守情况 |
|----------|----------|
| ASYNC_REG 放在 logic 声明处 + XDC 备份 | ✅ 合规 |
| 异步 FIFO empty/full 用寄存器指针值 | ✅ 合规 |
| FWFT 预取无条件 | ✅ 合规 (cdc_async_fifo.sv:324-325) |
| 异步复位风格统一 (BRAM 无复位, 常规异步复位) | ✅ 合规 |
| 时钟作为数据 CDC 用显式 false_path | ✅ 合规 (mac_10g.xdc:159-160) |
| BEHAVIORAL 宏切换, 接口兼容 | ✅ 合规 |

### 4.3 总体结论

**反对通过 (需先闭环 P0 + P1 项)**

理由:
1. **P0-001 (热保护失效)**: thermal_protect 温度输入硬编码 25°C, 热保护完全失效, 直接违反 GJB 546A-2020 安全要求。这是 CRT-107 修复的回归, 性质严重。
2. **P1-001 (PLL 锁定状态丢失)**: gty_pll_locked 顶层信号无驱动源, 导致链路监控、CSR 可观测性、顶层 PMA 复位控制器全部失效。虽 PCS 核心数据通路不受影响 (pcs_pma_wrapper 内部自洽), 但监控/可观测性丧失, 不满足 GJB 5310 可观测性要求。
3. **P1-002 (mdio IOBUF 不完整)**: MDIO 管理总线双向缓冲不完整, 可能导致 MDIO 读写通信异常, 影响 PHY 配置。
4. **P1-003 (SVA 编译失败)**: 顶层 12 条 SVA/cover 因引用未声明信号无法编译, 仿真验证无法执行, 违反 GJB 7400 验证要求。
5. **P1-004 (RTSTAT-10)**: rx_engine tkeep[3:7] 综合后无负载, 需确认是否影响 RX 数据完整性。
6. **P1-005 (架构重复)**: 两套 PMA 复位控制器互不连通, 架构混乱。

**放行条件** (需全部完成后方可进入下一阶段):
- [ ] P0-001: thermal_protect.temp_i 接 temp_sensor_i, 补充 XDC 约束
- [ ] P1-001: gty_pll_locked 接驱动源 (或移除冗余 u_pma_reset)
- [ ] P1-002: mdio 改为显式 IOBUF 实例化
- [ ] P1-003: 修正 SVA 未声明信号 (axi_rst_n→s_axi_rst_n, 移除 gt_rst_n)
- [ ] P1-004: axis_tkeep_o 加 DONT_TOUCH + report_cdc 确认
- [ ] P1-005: 统一 PMA 复位控制器架构
- [ ] P2 项: 按优先级排期处理

**积极方面**: TR-2026-003 的 CDC 同步器 (CRT-108)、异步 FIFO 指针 (CRT-101)、GTHE4 原语 (CRT-103)、AXI-S 打包 (CRT-106) 等核心整改闭环持续有效, 工程约定遵守情况良好。新发现问题集中在顶层连接完整性 (热保护/PLL 锁定/SVA) 和 IO buffer 推断, 属于集成层面, 未动摇核心 RTL 架构。

---

*评审人签字: FPGA高级架构师 + FPGA开发工程师*
*评审日期: 2026-08-13*
