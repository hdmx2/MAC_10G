# TR-2026-003 详细问题清单

| 附件编号 | Issue_List_TR-2026-003 |
|---------|------------------------|
| 主文档 | [Review_Opinion_TR-2026-003.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-003/Review_Opinion_TR-2026-003.md) |
| 问题总数 | 83 项(去重合并后) |
| P0 / P1 / P2 | 38 / 27 / 18 |

> 问题编号规则:P0-XXX(P0 阻断)/ P1-XXX(P1 严重)/ P2-XXX(P2 一般)。CRT-101~108 为核心阻断项(对应 P0 汇总)。

---

## 一、P0 阻断性问题(38 项)

### A. 静态分析门禁(5 项)

| 编号 | CRT | 模块/文件 | 问题 | 证据 | GJB 条款 |
|------|-----|----------|------|------|---------|
| P0-001 | CRT-101 | tx_cdc/tx_fwft | 组合逻辑环路未消除:LUTLP-1 ×2(21+26 LUT)、TIMING-23 ×3、check_timing ×19 | drc.rpt:31-65, methodology.rpt:32,428-441, timing_summary.rpt:51 | GJB 7400/5310 |
| P0-002 | CRT-102 | 跨时钟域同步器 | CDC No ASYNC_REG=48(s_axi↔xgmii 45 + input port 3) | cdc.rpt:15-20, methodology.rpt:30,38-41 | GJB 7400 CDC |
| P0-003 | CRT-103 | pma_gtye4_real | GTHE4_CHANNEL=0/24, GTHE4_COMMON=0/6,物理层缺失 | impl_mi051/utilization.rpt:173-174, impl_mi053 同 | GJB 5000B 功能完整性 |
| P0-004 | — | 综合 | 综合 Critical Warnings=46(含 2 LUTLP-1),超 0 阈值 | synthesis_summary.txt:6 | GJB 7400 综合质量 |
| P0-005 | CRT-108 | impl_mi051 | MI-051 WHS=0.020ns(pcs 0.020/axi 0.021/xgmii 0.046),远低于 0.2ns | impl_mi051/timing_summary.rpt:132,158-160 | GJB 5310 hold |

### B. PCS/PMA 代码走查(6 项)

| 编号 | CRT | 模块:行 | 问题 | GJB 条款 |
|------|-----|--------|------|---------|
| P0-006 | CRT-104 | pcs_pma_wrapper.sv:277,294-303 | block_sync `aligned_valid_o` 未连接,`bs_block_valid` 悬空,descrambler valid 恒 0,RX 通路切断 | GJB 7400 功能正确性 |
| P0-007 | — | pcs_pma_wrapper.sv:77-90 | TX 64-bit xgmii_txd + 8-bit txc 用 2-FF 跨域,多比特数据撕裂 | 工程约定:多比特 CDC |
| P0-008 | — | pcs_64b66b_enc.sv:45,110-111 + wrapper:114-142 | enc_block1 恒 0,双块扰码注入 50% 伪零块,破坏 64B/66B 同步 | IEEE 802.3 Clause 49 |
| P0-009 | — | pma_gtys_wrapper.sv:101-110 vs 205-222 | BEHAVIORAL/真实 primitive 时钟域不对称,真实模式 RX(rxusrclk2_i)→loopback_mux(pcs_clk)多比特 CDC 无约束 | GJB 7400 CDC |
| P0-010 | — | mac_10g.xdc:19 vs pma_gtys_wrapper.xdc:92 vs pma_gtye4_real.sv:7-9 | GT 参考时钟频率矛盾:156.25MHz(xdc) vs 322.27MHz(RTL 注释),QPLL0_FBDIV=66 配置必有一错 | GJB 7400 频率精度 |
| P0-011 | — | phy_adapt_10g.sv:96-104,159-179 | xgmii_txd_o/txc_o 被 posedge+negedge 双驱动(多驱动),64-bit rx 2-FF CDC | 工程约定:无多驱动 |

### C. MAC/MGMT/安全代码走查(18 项)

| 编号 | CRT | 模块:行 | 问题 | GJB 条款 |
|------|-----|--------|------|---------|
| P0-012 | CRT-105 | axi_lite_if.sv:152 | SLVERR 的 bresp 跟随 write_denied 组合逻辑跳变,BRESP 期间不稳定 | AXI4-Lite / 工程约定 |
| P0-013 | CRT-105 | axi_lite_if.sv:186-188 | 读通道恒 OKAY,未映射地址/写只寄存器读访问不返回 SLVERR | 工程约定:SLVERR 覆盖 |
| P0-014 | — | sec_boot/axi_lite/mac_10g_top:707 | 安全校验码 32'h5EC4_A001 三处硬编码,信息泄露 | GJB 5435 信息安全 |
| P0-015 | — | mac_10g_top.sv:738-739 | SVA 引用不存在的 axi_rst_n/gt_rst_n,elaboration 失败 | GJB 5000B 验证 |
| P0-016 | — | mac_10g_top.sv:662-677 | clk_gate_ctrl 输出 mac_core_clk_en 等 4 信号生成后未连接,门控未生效 | GJB 7400 时钟设计 |
| P0-017 | CRT-107 | mac_10g_top.sv:626 | wdt_hb_monitor heartbeat_i=0,看门狗永远超时 | GJB 546A failsafe |
| P0-018 | CRT-107 | mac_10g_top.sv:648 | thermal_protect temp_i=25°C 常数,热保护永远不触发 | GJB 546A failsafe |
| P0-019 | CRT-107 | mac_10g_top.sv:603-609 | stats_collector 输入接常数(0/63),PCS 统计不工作 | GJB 7400 可观测性 |
| P0-020 | CRT-107 | mac_10g_top.sv:313 | mac_core stats_snapshot_i=0,所有 MAC 统计输出恒 0 | GJB 7400 可观测性 |
| P0-021 | CRT-106 | rx_engine_10g.sv:158-173,223-229 | ST_CHECK 从不置 tlast,AXI-Stream 帧边界丢失 | IEEE 802.3 / AXI-Stream |
| P0-022 | CRT-106 | axis_if_rx.sv:66 + mac_10g_top.sv:253 | m_axis_tlast 恒 0,FIFO 未打包 tlast,RX 帧边界全链路丢失 | AXI-Stream |
| P0-023 | CRT-106 | axis_if_tx.sv:35 vs mac_10g_top.sv:240-241 | TX FIFO 打包{tdata,tkeep} vs 解包[tdata=63:0,tkeep=71:64]错位 | 功能正确性 |
| P0-024 | CRT-106 | axis_if_rx.sv:53-54 vs mac_10g_top.sv:253 | RX FIFO 打包{tkeep,tkeep} vs 解包[data=71:8,keep=7:0]错位 | 功能正确性 |
| P0-025 | — | cdc_async_fifo.sv:281 | FWFT 预取地址+1 错误,应=当前指针,首读数据错误 | 工程约定:FWFT |
| P0-026 | — | rx_engine_10g.sv:162,166 | runt 检测 (byte_cnt-4)<MIN 无符号下溢,runt 不检出 | 功能正确性 |
| P0-027 | — | mdio_master_45.sv:218 | C22 模式寄存器地址发送错误(发 dev 而非 reg) | IEEE 802.3 MDIO |
| P0-028 | CRT-107 | mac_10g_top.sv:738-739 | failsafe_combined(wdt/thermal_shutdown)未连接,被优化掉 | GJB 546A failsafe |
| P0-029 | — | mac_10g_top.sv:426, clk_gate_ctrl.sv:51 | link_up_i 跨域(pcs→axi)无同步器 | GJB 7400 CDC |

### D. 文档与开发过程(11 项)

| 编号 | CRT | 文档:章节 | 问题 | GJB 条款 |
|------|-----|----------|------|---------|
| P0-030 | CRT-108 | PRD/RTM/Remediation | WHS/WNS 四套数值(0.077/0.020/0.210/-1.737ns),MI-053 未回灌 | GJB 438C 可追溯性 |
| P0-031 | — | PRD/Power_Spec/纪要 | 功耗预算三套矛盾(30W vs 1.0W vs 0.782W),0.782W 基于 GTY 存根 | GJB 546A 降额 |
| P0-032 | — | Lessons_Learned_Remediation | LL-R-019~027 索引有但正文缺失 9 条 | GJB 5000B OPD |
| P0-033 | — | Development_Plan | 标准基线错配:GJB 5000A/2786A(软件)/Vivado2023.2 vs 评审 5000B/2020.2 | GJB 5000B 过程 |
| P0-034 | — | coverage_report_phase5 | 覆盖率估测未达标(行85/分支82/FSM90),非 UCDB 实测,功能覆盖率"不适用" | GJB 5000B VER |
| P0-035 | CRT-108 | PRD vs Risk | CAM 条目 PRD 标 32✅ vs Risk 记 16,验收门禁失效 | GJB 5000B REQM |
| P0-036 | — | Security_Design_Spec | 器件级安全(Secure Boot/加密/eFUSE)未实现但 CRT-010 声明闭环 | GJB 546A 安全 |
| P0-037 | — | MTBF_Analysis_Report | MTBF 未覆盖 pcs_clk(322MHz)最高频时钟域,可靠性结论不完整 | GJB 7400 可靠性 |
| P0-038 | — | Thermal_Margin_Analysis | θJA=1.0°C/W 严重低估(实际 5~15°C/W),基于存根功耗,19°C 余量不可信 | GJB 546A 热设计 |
| P0-039 | — | REV-INDEX | 整改状态滞后(标 MI-047/049 进行中,实际 MI-053 已完成) | GJB 5000B PMC |
| P0-040 | — | DAR vs Risk | DAR 选自研 RTL,Risk 仍保留被否决 Xilinx IP 方案,矛盾 | GJB 5000B DAR |

---

## 二、P1 严重问题(27 项)

### A. 静态分析门禁(8 项)

| 编号 | 模块/文件 | 问题 | GJB 条款 |
|------|----------|------|---------|
| P1-001 | MI-053 hold 策略 | 两阶段 set_clock_uncertainty -hold 策略:自然 hold 裕量仅 0.010ns,掩盖真实脆弱性,需 GJB 例外审批 | GJB 5310 裕量 |
| P1-002 | Lint_Report | Lint 声称"0 组合环/0 No ASYNC_REG"与 GJB review 数据(24/48)矛盾,基于未验证声明 | GJB 5000B 验证独立性 |
| P1-003 | synth_verify | LL-R-009 前缀匹配过滤 CW,可能掩盖真实设计问题;MI-051 synth_verify 内部自相矛盾(WHS=-1.737 FAIL 但标 PASS) | GJB 5000B 客观性 |
| P1-004 | methodology | I/O delay 缺失 6 input + 11 output(m_axis_rx_tdata 64bit 等关键路径) | GJB 7400 IO 时序 |
| P1-005 | coverage | 全链路集成仿真 0/3 运行;5 个覆盖缺口未关闭 | GJB 5000B 测试 |
| P1-006 | cdc_timing.xdc | 4 处 CDC cell pattern 未匹配(Vivado 12-180),ASYNC_REG 约束未生效 | GJB 7400 CDC |
| P1-007 | methodology | TIMING-24:set_clock_groups 覆盖 set_max_delay -datapath_only | GJB 7400 CDC |
| P1-008 | vivado_run3 | mdio IO 缓冲不完整(DRC RPBF-3) | GJB 7400 IO |

### B. PCS/PMA 代码走查(10 项)

| 编号 | 模块:行 | 问题 | GJB 条款 |
|------|--------|------|---------|
| P1-009 | pma_gtys_wrapper.xdc:33-123 | 真实模式约束全注释,行为模式 get_ports 引用子模块端口失效,XDC 双模式均不起作用 | GJB 约束有效性 |
| P1-010 | pcs_rx_elastic_buffer.sv:47-60 | 3-FF 同步链无 ASYNC_REG,XDC 未备份 | 工程约定 ASYNC_REG |
| P1-011 | pcs_rx_elastic_buffer.sv:99-109 | drain_tick 半速率 + rd_valid 恒高,可能数据重复输出 | 功能正确性 |
| P1-012 | pma_gtye4_real.sv:375-396 | rx_data_o(rxusrclk2)与 rx_valid_o(txusrclk2)时钟域不一致 | GJB 7400 CDC |
| P1-013 | pma_gtye4_real.sv:375-394 | 输出寄存器与 CDC 同步链无异步复位,违反统一复位约定 | 工程约定复位 |
| P1-014 | pma_reset_controller.sv | GTY resetdone→pcs_clk 单比特 CDC 无同步器 | 工程约定 CDC |
| P1-015 | mac_10g.xdc:210-212 | set_clock_uncertainty -hold 0.200 全局施加,钝器掩盖 0 级 hold 根因 | GJB 5310 |
| P1-016 | pcs_block_sync.sv:106 | 变长偏移读 shreg[current_offset +:66] 生成大 MUX,setup/hold 风险 | 时序 |
| P1-017 | pcs_block_sync.sv:106,206 | sync_offset_o(6bit)与 current_offset(7bit,0-65)位宽不匹配,≥64 截断 | 功能正确性 |
| P1-018 | MI-053 流水线 | +2 拍延迟后 SVA/TB 未全部重新校准,$past 断言误报风险 | 工程约定 TB 适配 |

### C. MAC/MGMT/安全代码走查(15 项)

| 编号 | 模块:行 | 问题 | GJB 条款 |
|------|--------|------|---------|
| P1-019 | mac_10g_top.sv:304 | jumbo_enable_i=1 硬编码,jabber 检测永远不触发 | 功能完整性 |
| P1-020 | mac_10g_top.sv:299-300 | fcs_insert/strip=0,CRC 不生成/校验 | IEEE 802.3 |
| P1-021 | crc32_chk/gen | CRC 计算忽略 keep_i,partial beat 引入错误字节 | IEEE 802.3 CRC |
| P1-022 | crc32_gen_10g.sv:58-59 | FCS 字节序与 IEEE 802.3 MSB-first 要求不一致 | IEEE 802.3 |
| P1-023 | mac_core_10g.sv:207-218,289-296 | vlan/flow_ctrl 输出未连接 TX 路径,功能未生效 | 功能完整性 |
| P1-024 | mac_core_10g.sv:269-284 | addr_filter pass_o 未门控 RX 输出,地址不匹配帧仍输出 | 功能完整性 |
| P1-025 | mac_core_10g.sv:326 | rx_jabber_event_i=0,jabber 统计失效 | 功能完整性 |
| P1-026 | csr_reg_map.sv:76,83 | PCS/PMA 保留寄存器复位未初始化,读取返回 X | 代码质量 |
| P1-027 | intr_ctrl.sv:74 | 电平型中断源用边沿检测,状态持续期间仅触发一次 | 功能正确性 |
| P1-028 | mdio_master_45.sv:156-158 | is_read 重复赋值,C45 addr frame 语义不一致 | 代码质量 |
| P1-029 | thermal_protect.sv | HYSTERESIS 参数定义未用,滞回点不跟随阈值 | 功能正确性 |
| P1-030 | mac_10g_top.sv:426 | pma_link_monitor rx_valid 跨域(xgmii→pcs)无同步 | GJB 7400 CDC |
| P1-031 | mac_10g_top.sv:611-614 | stats_collector(xgmii)与 csr_reg_map(axi)读接口无 CDC | GJB 7400 CDC |
| P1-032 | tx_engine_10g.sv:113-114 | ST_FCS txc_o=0x00,高 4 字节 IDLE 当数据发送 | IEEE 802.3 |
| P1-033 | mac_10g_top.sv:512 | csr reset_fsm_state_i=0,PCS 复位 FSM 不可观测 | 可观测性 |

### D. 文档与开发过程(9 项,编号 PQ-012~020 见主文档,此处简列)

| 编号 | 文档 | 问题 |
|------|------|------|
| P1-034 | Power_Derating_Spec | §1.1 余量 28% vs §1.3 21.8% 矛盾 |
| P1-035 | Development_Plan | §1.2 分支≥95% vs §3.1.3 ≥90%;WHS≥0.02ns vs 基线 0.2ns |
| P1-036 | MTBF vs Dev Plan | GJB 7400-2018 vs 2012 版本不一致 |
| P1-037 | Integration_Guide | 资源利用率基于 GTY 存根未声明 |
| P1-038 | PRD/HLD/LLD | GJB 438C 转换未完成 |
| P1-039 | PRD §10.2 | 验收标记 ✅ 与实际不符 |
| P1-040 | Issue_Log | 多条 Open 但 MI 已整改,闭环脱节 |
| P1-041 | Security_Spec | 引用 GJB 5435 未列入基线标准清单 |
| P1-042 | Development_Plan | GJB 2786A(软件)指导 FPGA 项目,标准错配 |

---

## 三、P2 一般问题(18 项,简列)

| 编号 | 范围 | 问题 |
|------|------|------|
| P2-001 | 静态分析 | 各阶段 WNS/WHS 数值波动缺根因分析(P2-001) |
| P2-002 | 功耗 | 功耗置信度 Low,预算 MET 可信度存疑 |
| P2-003 | sim/cdc_report.rpt | 仅含报告头,无实际 CDC 违例数据 |
| P2-004 | verify_report | 文档编码乱码 |
| P2-005 | 覆盖率 | 接口 wrapper/顶层覆盖率 △<70% |
| P2-006 | pcs_scrambler.sv:60-110 | SVA 模块定义在 endmodule 外,死代码 |
| P2-007 | pcs_ber_monitor/elastic_buffer | fifo_mem 未标 ram_style="block" |
| P2-008 | pma_gtye4_real/qpll_wrapper | DONT_TOUCH 用 logic 变量模拟 keep wire |
| P2-009 | pma_link_monitor | 疑似死模块,确认实例化 |
| P2-010 | pma_gtys_wrapper.sv:50 | gty_txp_i 声明为 input,死端口 |
| P2-011 | pcs_pma_wrapper.sv:179-180 | gearbox offset/lock 硬连 0 |
| P2-012 | phy_adapt_10g.sv:145-148 | 时钟块混用 blocking+NBA |
| P2-013 | cdc_timing.xdc:82 | 针对未实例化模块的死约束 |
| P2-014 | pcs_gearbox.sv:101 | SVA $past 逻辑可疑 |
| P2-015 | pma_gtys_behavioral.sv:114-115 | LFSR 无合法 66B 同步头,非环回模式 block_sync 不可锁定 |
| P2-016 | 多文件 | timescale 重复声明两次 |
| P2-017 | mac_10g_top | mac_addr_i/hash_table_i 接 0 |
| P2-018 | 多文档 | AIGC 水印残留未清理;REV-INDEX 阶段递进关系未说明;Micro_Improvement_Log 77KB 无索引 |

---

## 四、问题来源交叉验证

以下问题被多路评审独立发现,可信度高:

| 问题 | 静态分析 | PCS走查 | MAC走查 | 文档分析 |
|------|---------|---------|---------|---------|
| 组合逻辑环路(P0-001) | ✓ LUTLP/TIMING-23 | ✓ phy_adapt 多驱动 | — | — |
| CDC No ASYNC_REG(P0-002) | ✓ 48 endpoints | ✓ 弹性缓冲/GTY | ✓ link_up/MDIO | — |
| GTHE4=0(P0-003) | ✓ utilization | ✓ 频率矛盾 | — | ✓ 功耗存根 |
| WHS 不达标(P0-005) | ✓ 0.020ns | ✓ hold 策略 | — | ✓ 数值不一致 |
| RX 通路悬空(P0-006) | — | ✓ aligned_valid | — | — |
| 安全硬编码(CRT-107) | — | — | ✓ 5 处 | ✓ 器件级缺失 |
| FIFO 错位(CRT-106) | — | — | ✓ TX/RX 双向 | — |
| 数值不一致(CRT-108) | ✓ WHS 四套 | ✓ 频率矛盾 | — | ✓ 全链路 |

---

**附件签发**:TR-10G-MAC-2026-003 评审组

**日期**:2026-08-12
