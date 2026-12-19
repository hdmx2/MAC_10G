# MAC_10G 文档与代码一致性核验报告

> 核验对象：团队仓库 MAC_10G（GitHub: hdmx2/MAC_10G，默认分支 master，当前 HEAD `64b02cc` TR-2026-008 整改批次全量一致性门禁）
> 核验性质：静态只读审查（无 Vivado / XSim，未编译、未仿真、未综合）
> 核验日期：2026-12-20
> 核验人：文档工程师
> 核验基线：`rtl/` 49 个 `.sv` 文件（实测 49）、`docs/` 87 份文档（实测 87）、`sim/` TB、`constraints/` 2 份 XDC
> 核验范围：PRD、HLD、DD、RTM、Integration Guide、User Manual、CSR Register Map、REV-INDEX、TR-2026-008 评审意见
> 输出性质：**本报告为新增文件，未修改仓库内任何既有文档/代码，未执行 git 提交**

---

## 0. 结论摘要

| 项 | 结果 |
|----|------|
| 偏差总数 | 30 项（P0 4 项 / P1 15 项 / P2 11 项） |
| 追溯断点 | 12 项（P0 2 项 / P1 6 项 / P2 4 项） |
| 总体判定 | **文档体系与 RTL 实际实现存在系统性偏离**，主要集中于三类：① 功能边界（TOE 协议栈）按"已交付"描述，RTL 零实现；② 接口/寄存器文档（User Manual、Integration Guide、CSR Map）与实际 12-bit CSR 与顶层端口两套体系并存；③ RTM 状态与代码事实背离（多处 ✅ 实为未实现/部分实现），CR-063-001 回灌仅覆盖局部章节 |
| 可直接闭环项 | 文档侧描述性偏差（P2 多数）可由文档工程师直接修正 |
| 需角色确认项 | CSR 控制串联、中断使能通路、PCS 环回配置等 4 项属疑似功能缺陷（见 §4），需 D1/D2 确认后再定文档口径 |

**核验基线事实（代码侧，已逐项确认）**

- 顶层模块 `mac_10g_top` **无 parameter**，端口共 60 个（`rtl/top/mac_10g_top.sv` L35–L144）。
- 模块文件 49 个，其中 **5 个从未被实例化**：`xgmii_if`、`phy_adapt_10g`、`pcs_csr_if`、`clk_gen`、`pcs_scrambler_sva`。
- 顶层实例化链实际集成 **44 个模块**，时钟域 4 个输入时钟（`xgmii_clk` / `pcs_clk` / `s_axi_aclk` / `gt_refclk_p,n`）+ GTY 恢复时钟。
- `rtl/` 中 `grep -i "tcp|udp|arp|ipv4|icmp"` 命中数 = **0**。
- CSR 地址位宽 = **12 bit**，译码区 0x000 PCS / 0x100 PMA / 0x200 MDIO / 0x300 INTR / 0x400–0x5FF STATS / 0x600 MAC（4 个寄存器）。

---

## 1. 偏差清单（DEV）

级别定义：**P0** 影响产品边界认定或交付物真实性；**P1** 影响集成可用性/追溯有效性；**P2** 文档准确性/数值一致性。

### 1.1 功能边界（TOE 与"已实现"表述）

| 编号 | 级别 | 文档位置 | 代码位置 | 偏差事实 | 影响 | 修正建议 |
|------|------|---------|---------|---------|------|---------|
| DEV-001 | P0 | PRD §1.1（L17–L19）产品名"MAC + TCP/UDP/IP 协议栈"、§1.2（L23）"传输层（TCP/UDP）硬件卸载"、§1.3（L33）SmartNIC 场景、§2.2 引用 RFC 9293/6298/5681/7323、§4.3 表（L414）"TCP TOE 延迟 ≤2μs"、§4.4（L421–424）"TCP 吞吐 ≥9.4Gbps/64 连接"、§11.1 AC-007（L821）、§11.2 AC-103/AC-104（L832–833）；HLD §1.2.1（L88）L3/L4 列入包含范围、§3.1（L438–459）完整列出 `tcp_udp_ip/l3_stack/tcp_toe/conn_table/tcp_rx/tcp_tx/udp_rx/udp_tx`、§3.2.7（L524–535） | `rtl/` 无任何 TCP/UDP/ARP/IPv4/ICMP 模块（grep 命中 0）；`rtl/` 顶层仅到 MAC + PCS/PMA + MGMT；DD 无协议栈章节；RTM 无对应需求行 | IP 核被描述为"MAC + TOE 一体交付"，实际交付物仅至 L2；对外接口、性能指标、验收项（AC-007/AC-103/104）无法验证，构成交付范围失真 | PRD 增加"本期不实现 L3/L4"的显式范围声明（或将 §1.1 产品名改为"10G 以太网 MAC + 10GBASE-R PCS/PMA"）；HLD §1.2.1 将 L3/L4 移入 §1.2.2 不包含范围、§3.1 树中删除协议栈分支（或整体标注"规划项、无 RTL"）；RTM 增列 L3/L4 需求行状态 ❌；AC-007/AC-103/AC-104 标注"不适用于本期基线" |
| DEV-002 | P0 | PRD §5.2（L479）`m_axis_rx_filter_tuser` 32-bit CAM 命中位图；F-007.5（L215）"每 CAM 条目命中产生 1-bit 命中指示，随 frame_last 锁存输出" | `rtl/mac/addr_filter_10g.sv` L29–L42 仅 `addr_hit_o`（1 bit）+ `addr_type_o[1:0]`，无 32-bit 位图；顶层无 `m_axis_rx_filter_tuser` 端口 | 文档定义的 32 条目 CAM 命中位图接口不存在 | 上层驱动按文档无法取得逐条目命中信息；与 F-007.1（CAM ≥32 条目）同源缺口 | 接口表删除该信号（或标注"规划，当前未实现"）；F-007.5 同步降级为"1 bit 命中指示" |

### 1.2 接口与位宽

| 编号 | 级别 | 文档位置 | 代码位置 | 偏差事实 | 影响 | 修正建议 |
|------|------|---------|---------|---------|------|---------|
| DEV-003 | P0 | PRD F-012.1（L319）"地址位宽 ≥16-bit"、F-012.3（L321）"0x0000–0xFFFF"、§5.3（L487/L497）`s_axi_awaddr/araddr` 16-bit；HLD §6.4.1（L1291–1292）16-bit、§6.4.2（L1297–1305）64KB 分区（含 0x2000–0x3FFF CAM 区、0x8000–0xFFFF 厂商区） | `rtl/top/mac_10g_top.sv` L67/L77 `s_axi_awaddr[11:0]`/`s_axi_araddr[11:0]`；`rtl/mgmt/csr_reg_map.sv` L20 / L66–L80 全部 12-bit 译码，最高区 0x600–0x6FF | 文档宣称 16-bit/64KB 地址空间，实现为 12-bit/4KB，且无 CAM 区/厂商区 | 文档中 0x6A0、0x6E0、0xA00、0xE04、0x2000+ 等全部地址不可访问；软件驱动按文档初始化必然失败（§1.5 DEV-019 为其后果） | PRD F-012.1/F-012.3 与 §5.3 改为 12-bit/0x000–0xFFF（或登记 CR 将地址空间扩展列入后续版本）；HLD §6.4.2 按 RTL 六分区重写 |
| DEV-004 | P1 | PRD §5.4（L509–L514）`mdc/mdio_o/mdio_t/mdio_i` 四信号；HLD §6.5.1（L1313–L1320）"4 管脚" | `rtl/top/mac_10g_top.sv` L96–L97 仅 `mdc` + `inout wire mdio`，L744–L749 用 `IOBUF` 产生三态 | 文档为 4 线分开的 MDIO，实现为单 inout 双向 pad | PCB 引脚规划与 IP 集成方式不一致；若按文档布 4 线，`mdio_t` 无对应输出 | 两文档接口表改为 `mdc` + `mdio`（inout，内部 IOBUF），或说明"三态由 IOBUF 内部实现，不对外暴露" |
| DEV-005 | P1 | PRD F-015.1（L372）"支持 Clause 22"、HLD §6.5.2（L1326–1331）C22 opcode=10、RTM §2.11（L101）"Clause 22/45 混合" | `rtl/top/mac_10g_top.sv` L728 `clause45_en(1'b1)` 硬连；`rtl/mgmt/mdio_master_45.sv` L108 依 `clause45_en` 选择帧格式 | 模块具备 C22 能力，但顶层硬连 C45，**Clause 22 在集成后不可达** | 无法对接仅支持 C22 的 PHY；与 F-015.1 验收（C22/C45 双向读写）冲突 | 顶层将 `clause45_en` 接 CSR 位（当前 `mdio_ctrl_reg[30]` 已存在但未下传）；RTM F-015 备注改为"C45 已连通 / C22 待顶层开通" |
| DEV-006 | P1 | PRD §5.2（L471/L477）`s_axis_tx_tuser` / `m_axis_rx_tuser`；HLD §6.3.1（L1250/L1261）同；User Manual §3.1.2（L151/L157）；Integration Guide §3.1（L113/L120） | `rtl/top/mac_10g_top.sv` L49–L62 无 tuser 端口；L329 `axis_tuser_i(1'b0)`、L334 `axis_tuser_o()` 悬空 | 双向 tuser sideband 在顶层被裁掉 | 用户侧无法上报/下发帧错误；与"RX 帧错误标记"（F-001.2、HLD §6.3.2）配套的软件可见性缺失 | 顶层补 `s_axis_tx_tuser` / `m_axis_rx_tuser` 端口并贯通 `mac_core`；或在 PRD/HLD/UM/IG 同步删除该信号并说明错误经 CSR 统计上报 |
| DEV-007 | P1 | PRD §4.2（L399–L406）6 个时钟域含 `usr_clk`、`mdio_clk`；§5.5（L520–L530）`glbl_rstn`、`s_axi_resetn`、`wdt_reset_n`、`speed_cfg`、`temp_i[11:0]`、`phy_mode`；User Manual §2.1（L93–L99）、§3.1.1（L133–L139）`serdes_ref_clk`/`glbl_rstn` | `rtl/top/mac_10g_top.sv` L39–L44 仅 `xgmii_clk/pcs_clk/s_axi_aclk/gt_refclk_p/gt_refclk_n/rst_n`；L129 `temp_sensor_i[15:0]`；无 `usr_clk`（AXIS 在 `s_axi_aclk` 域，L186/L233）、无 `s_axi_resetn`、无 `wdt_reset_n`（仅有 `wdt_timeout_o`）、无 `speed_cfg`、无 `phy_mode`、无 `temp_valid_i` | 时钟/复位/系统信号名称与位宽大面积不一致（≥10 个信号） | 集成按文档连线会大量悬空/宽度不匹配 | 以顶层端口为唯一基线重写 PRD §4.2/§5.5 与 UM §2.1/§3.1；`temp_sensor_i` 位宽统一为 16-bit（PRD R-002.3 亦为 12-bit，需一并对齐） |
| DEV-008 | P1 | Integration Guide §1.1（L22）、§3.2（L168）、User Manual §2.1（L97）、PRD F-004.3（L162）均称 GTY 参考时钟 322.265625 MHz | `constraints/mac_10g.xdc` L19 `create_clock -period 6.400 -name gt_refclk [get_ports gt_refclk_p]`（=156.25 MHz）；IG §5.1（L239）自身亦写 6.400 | 同一文档内与跨文档对参考时钟频率存在 156.25 / 322.265625 两套值 | 板级时钟选型与约束不一致，可导致 GTY PLL 无法锁定或时序误判 | 由 D1 确认 GTY REFCLK 实际频点后，统一 PRD/HLD/UM/IG/XDC 四处；IG §1.1 与 §5.1 先自洽 |
| DEV-009 | P1 | Integration Guide §3.1（L96–L156）实例化模板：`#(.DATA_WIDTH(64),.MAC_ADDR(...))` 及端口 `serdes_ref_clk`、`glbl_rstn`、`s_axis_tuser`、`m_axis_tuser`、`gty_ref_clk_p/n` | `rtl/top/mac_10g_top.sv` L35–L144：**无 parameter**；端口为 `gt_refclk_p/n`、`rst_n`、`s_axis_tx_*`、`m_axis_rx_*` | 模板中 2 个参数、6 个端口名在 RTL 中不存在；同时漏列 `pcs_ready_o`、`link_up_o`、`failsafe_o`、`wdt_timeout_o`、`hb_warning_o`、`thermal_alarm_o`、`thermal_shutdown_o`、`clk_lost_o`、`boot_locked_o`、`tamper_alarm_o`、`glitch_alarm_o`、`sec_fault_o`、`cfg_done_i`、`sec_boot_ok_i`、`tamper_detect_i`、`vccint_alarm_i`、`vccaux_alarm_i`、`temp_sensor_i`、`heartbeat_i` 共 19 个必需端口 | **该模板直接编译报错**；按模板集成的用户无法上电 | 用顶层 RTL 端口逐行重写模板（建议附 `mac_10g_top` 端口表与最小连线示例）；安全/failsafe 端口须显式列出并注明不得悬空 |
| DEV-010 | P2 | Integration Guide §2.2（L65–L76）目录清单含 `rtl/phy/`、`rtl/xgmii/`、`rtl/axis/`、`rtl/util/`、`rtl/pkg/` | 实际目录：`rtl/{top,mac,pcs,pma,mgmt,cdc,interface}`，无上述 5 个目录 | 集成指引指向 5 个不存在的源码目录 | 用户按图添加源文件会失败/漏文件 | 按实际 7 个目录重写 §2.2 |
| DEV-011 | P2 | Integration Guide §5.3（L256–L270）`set_input_delay ... [get_ports xgmii_rxd_*]`、`xgmii_rxc_*`，并将 `s_axis_*` / `m_axis_*` 约束到 `xgmii_clk` | 顶层无 `xgmii_rxd_*`/`xgmii_rxc_*` 端口（XGMII 为内部信号 L299–L301）；AXIS 实际在 `s_axi_aclk` 域；`constraints/mac_10g.xdc` L52–L80 已正确约束到 `s_axi_aclk` | 约束示例引用不存在端口，且域归属错误 | 若照抄，将引入错误 I/O 时序或约束 Tcl 报错 | 删除 XGMII I/O 延迟段（IP 内 XGMII 不引出），AXIS 约束改为 `s_axi_aclk` 并直接引用 `mac_10g.xdc` |
| DEV-012 | P2 | Integration Guide §9.1（L444–L479）RTL 清单 32 项，含 `clk_gen`、`phy_adapt_10g` | `rtl/` 实有 49 文件；`clk_gen`、`phy_adapt_10g` 从未实例化；清单漏列 `mac_core_10g`、`mac_10g_pkg`、`pcs_pma_wrapper`、`pma_gtys_behavioral`、`pma_qpll_wrapper`、`pma_link_monitor`、`stats_collector`、`stats_cdc_bridge`、`sec_boot_protect`、`clk_gate_ctrl`、`clock_monitor`、`cdc_pulse_sync`、`axis_if_tx/rx`、`axi_lite_if`、`xgmii_if`、`pcs_csr_if` 等 | 清单既含死代码又漏列在用的关键模块 | 交付物清单与实物不符（D-007 交付项失真） | 以 `find rtl -name '*.sv'` 输出为准重建清单，并加"是否实例化"列 |
| DEV-013 | P1 | PRD §5.2（L463）"TX/RX FIFO 打包为 72-bit"；HLD §3.1（L370–371）、§4.3（L738–739）72-bit；PRD 附录 A（L977–978）8192/65536×(72-bit) | `rtl/top/mac_10g_top.sv` L182/L199、L216/L220：`DATA_WIDTH(73)`，`{tlast,tkeep,tdata}`（L255–L273） | FIFO 实际 73-bit（MI-055 增 tlast），文档仍为 72-bit | 位宽口径不一致，影响 FIFO 资源核算与接口复核 | 统一为 73-bit（64 data + 8 keep + 1 tlast），并注明 tlast 为 MI-055 新增 |

### 1.3 参数与管理配置

| 编号 | 级别 | 文档位置 | 代码位置 | 偏差事实 | 影响 | 修正建议 |
|------|------|---------|---------|---------|------|---------|
| DEV-014 | P0 | PRD F-001.5（L100）IFG 可 CSR 配置、F-007.4（L214）混杂模式 CSR 使能、F-009.2/F-009.3（L258–259）VLAN 插入/剥离 CSR 配置、F-010（L274–278）最大帧长/jumbo CSR 配置、S-002.4（L646）"TX/RX 默认禁止（tx_enable/rx_enable=0），需软件显式使能"、F-005.4（L181）流控水位 CSR；User Manual §4.2（L216）`MAC_CONTROL` 默认 0x3；IG §7.2 步骤 5（L362）"写 0x400=0x3 使能 MAC" | `rtl/top/mac_10g_top.sv` L342–L352：`tx_enable_i(1'b1)`、`rx_enable_i(1'b1)`、`promiscuous_i(1'b0)`、`max_frame_len_i(16'd1518)`、`jumbo_enable_i(1'b0)`、`ifg_delay_i(8'd12)`、`vlan_mode_i(2'b00)`、`vlan_tag_i(16'h0000)`、`fcs_insert_i/fcs_strip_i/pad_enable_i(1'b1)`；`rtl/mgmt/csr_reg_map.sv` 无任何对应输出端口 | 7 类"CSR 可配置"能力在顶层全部硬连常值，寄存器只在 `pcs_regs/mac_addr` 中存储而无控制出口 | ① 文档承诺的可配置项不可用；② S-002.4 failsafe"默认禁止"与 RTL 常使能**方向相反**，属安全口径失真；③ User Manual"默认 0x3"与 S-002.4"默认 0"自相矛盾 | 二选一：由 D1/D2 决定是否把配置项接入 CSR（工作量评估后定），或由文档侧把 F-001.5/F-007.4/F-009.2/F-009.3/F-010/S-002.4 降级为"固定配置（编译期常量）"；User Manual §4.2 与 IG §7.2 必须与实际地址/默认值一致后再发布 |
| DEV-015 | P1 | CSR Register Map §2.1（L27–L38 `PCS_CTRL` 含 tx_enable/bypass_scrambler/bypass_gearbox/loopback_mode；L63–L69 `PCS_BER_CONFIG` 阈值可配）；PRD F-003.3.7（L147）"窗口大小可配置、阈值可配置"；User Manual §5.4（L402）环回测试；IG §7.2 步骤 7（L370）"LOOPBACK_MODE=1 内部环回" | `rtl/mgmt/csr_reg_map.sv` L143–L147 仅把 `PCS_CTRL/PCS_BER_CONFIG` 存入 `pcs_regs[0]/pcs_regs[3]`，无输出端口；`rtl/top/mac_10g_top.sv` L432 `loopback_i(2'b00)` 硬连；`rtl/pcs/pcs_pma_wrapper.sv` L350 `ber_threshold_i(16'd16)` 硬连 | PCS 控制/环回/BER 阈值三类寄存器"可写不可用"，无任何控制通路 | 文档宣称的环回测试、加扰旁路、BER 阈值调整均无效；调试章节流程不可执行 | 登记为文档-代码偏差（若确认为 RTL 缺口则转 Issue）；文档侧在完成串联前应将 CSR §2.1 相关位标注"预留/未连通"，并撤回 IG §7.2 环回步骤与 UM §5.4 |
| DEV-016 | P1 | PRD F-011.1（L293）"计数器位宽 ≥40-bit"、F-011.2（L294–L302）"≥24 个计数器"、F-011.3（L303）"AXI4-Lite 可读"；CSR Map §2.5（L234–L237）统计区 0x400–0x5FF 原子快照；RTM §2.8（L82）状态 ✅ | `rtl/mac/stats_block_10g.sv` L22–L36/L52–L58：frame 32-bit、byte 48-bit、错误类 16-bit，共 10 个计数器；`rtl/mgmt/stats_collector.sv` L39–L69：8 个 **PCS 块** 64-bit 计数器，窗口 0x00–0x3B（64B）；`rtl/top/mac_10g_top.sv` L303–L306、L361–L370 中 9 组 MAC 计数器信号**无任何下游消费者** | ① 位宽 16/32/48 而非 ≥40；② 计数器总数 8（PCS）+10（MAC，不可读）≠ ≥24；③ MAC 帧/字节/FCS/runt/jabber 计数器已计算但**未接入 CSR**，软件不可读 | F-011 与 T-003 的"Axi4-Lite 可读 + 原子快照"对 MAC 侧不成立；RMON/MIB-II 验收（AC-010）无实现基础 | D2 确认是否把 `mac_*_cnt` 接入 stats 通路；在此之前 RTM F-011 由 ✅ 降为 ⚠️/🔄，PRD F-011 增列实际计数清单与位宽表 |
| DEV-017 | P2 | CSR Register Map §2.1（L40–L53）`PCS_STATUS` 位序（[3]=pll_locked、[4]=tx_resetdone、[5]=rx_resetdone、[6]=link_up、[7]=rx_valid、[15:8]=fsm_state）；§2.2（L93–L104）`PMA_STATUS`（[3]=tx_userrdy_done、[4]=rx_userrdy_done、[5]=tx_ready、[7:6]=reset_state）；L67 `PCS_BER_CONFIG` 复位 16'd100/window 8'd100 | `rtl/mgmt/csr_reg_map.sv` L158–L172：`[0]block_lock [1]hi_ber [2]pcs_ready [3]tx_resetdone [4]pll_locked [5]rx_resetdone [6]=0 [7]link_up [18:16]fsm_state`；L186–L192 `PMA_STATUS`：`[0]tx_resetdone [1]rx_resetdone [2]pll_locked [3]pcs_ready` 其余为 0；L137 `pcs_regs[3] <= 32'h0000_0064`（window=0） | 位定义（3/4 互换、6/7 移位、fsm_state 位置）、复位值均与 RTL 不符 | 驱动按文档解析状态位将读错（如把 tx_resetdone 当 pll_locked） | 以 RTL 为准重写 CSR Map §2.1/§2.2 位表与复位值；`fsm_state` 位置一并修正 |
| DEV-018 | P2 | CSR Register Map §2.3（L135–L188）MDIO 7 个寄存器（0x200 CTRL / 0x204 PHYADR / 0x208 REGADR / 0x20C WRDATA / 0x210 RDDATA / 0x214 STATUS / 0x218 CLKDIV），`MDIO_CTRL` 位域 `[0]start [2:1]op [3]c45_en`，`MDCLK 2.5MHz`、div 默认 25 | `rtl/mgmt/csr_reg_map.sv` L234–L262：仅 3 个地址（0/1/2），`MDIO_CTRL` 位域 `[31]start [30]c45_en [29:28]op [20:16]phy [15:0]reg_addr`；`mdio_data_reg`（idx1）兼作写/读数据；`rtl/mgmt/mdio_master_45.sv` L14 `MDC_DIV=50`（100MHz/(2×50) = **1 MHz**） | 寄存器数量 7→3、位域完全重排、MDC 频率 2.5 MHz→1 MHz、分频寄存器（0x218）不存在 | 驱动无法按文档操作 MDIO；示波器实测 MDC 为 1 MHz 与 IG §7.4"应为 2.5MHz"判定标准冲突 | CSR Map §2.3 按 RTL 重写；IG §7.4 排查表 MDC 期望值改为 1 MHz（或由 D1 决定改 `MDC_DIV=20` 达成 2.5MHz 后再统一文档） |
| DEV-019 | P2 | User Manual §4（L202–L345）：CAM 0x420–0x51F、MDIO 0x520–0x55F、VLAN 0x640–0x65F、流控 0x660–0x69F、PCS 状态 0x6A0–0x6DF、统计 0x6E0–0x7FF、中断 0xA00–0xA3F、WDT/过温 0xA40–0xA7F、调试 0xE00–0xFFF；IG §7.2/§7.3/§8（L354–L412）PCS_STATUS 0x6A0、STATS_CONTROL 0x6E0、LOOPBACK_MODE 0xE04、IRQ 0xA00–0xA10 | `rtl/mgmt/csr_reg_map.sv` L66–L80 实际分区：PCS 0x000、PMA 0x100、MDIO 0x200、INTR 0x300、STATS 0x400–0x5FF、MAC 0x600（仅 4 个寄存器，L204–L219）；无 CAM/CAM 表/IRQ 0xA00/调试 0xE00 区 | User Manual 与 IG 使用了一套**仓库中不存在的寄存器映射**（两份文档彼此自洽但与 RTL 完全不符） | 文档是用户唯一的编程依据，该偏差直接导致驱动开发失败；且与 CSR Register Map 互相矛盾（三套映射） | 以 CSR Map（修正后）+ RTL 为唯一权威重建 UM §4 与 IG §7.3/§8；建立"寄存器映射唯一源"规则，三份文档只允许一处定义、其余引用 |
| DEV-020 | P2 | PRD F-005.1（L178）"RX FIFO 高水位自动发送 PAUSE 帧"、F-005.3（L180）"PAUSE 独立快速发送通道"、F-005.4 水位阈值 CSR；RTM §2.3（L51）F-005 ✅ "SIM-01 已闭环" | `rtl/mac/mac_core_10g.sv` L355 `tx_pause_event_i(1'b0)`、L317–L320 `flow_ctrl_10g` 仅做"解析 RX PAUSE → 门控 TX"；`rtl/mac/tx_engine_10g.sv` 无 pause 逻辑（grep 0 命中）；`rtl/mac/flow_ctrl_10g.sv` 无水位输入 | 只实现"受控端"（接收 PAUSE 并停发），未实现"发送端"（生成 PAUSE 帧） | 双向流控只完成一半；RX FIFO 溢出保护能力缺失；RTM ✅ 不成立 | RTM F-005 改为 ⚠️ 并注明"仅 RX 侧 PAUSE 解析与 TX 门控"；PRD F-005.1/F-005.3 标注未实现或补规划 |
| DEV-021 | P1 | PRD F-009.4（L260）"VID 过滤最多 32 条"、F-009.5（L261）"双 VLAN Tag（Q-in-Q，TPID=0x88A8）"；RTM §2.6（L70）F-009 ✅ "单/双 VLAN 验证" | `rtl/mac/vlan_tag_10g.sv` L19–L32 端口仅 `vlan_mode_i[1:0]/vlan_tag_i[15:0]`，L39 `vlan_word` 中 TPID 固定 `8'h81`（0x8100），无 VID 比较器、无 0x88A8 分支、无 VLAN 统计 | 仅单层 0x8100 Tag 插入/剥离；Q-in-Q 与 VID 过滤未实现 | F-009 三项子需求（4/5 及双 Tag）无实现；RTM ✅ 属虚高 | RTM F-009 降为 ⚠️ 并列出未覆盖子项；PRD F-009.4/F-009.5 标注"未实现/规划" |
| DEV-022 | P2 | PRD F-008.3（L240）"残余值对比 0xDEBB20E3"；HLD §3.2.4（L503）"残余=0xDEBB20E3 为校验通过" | `rtl/mac/mac_10g_pkg.sv` L73 `CRC32_MAGIC = 32'hC704DD7B`（L68–L71 注释说明其为 `rev32(0xDEBB20E3)`） | 文档与代码魔数取值不同（位序约定差异，未注明） | 第三方按文档实现校验会失配；跨团队复核易误判为缺陷 | 文档改为 `0xC704DD7B（= rev32(0xDEBB20E3)）`，并注明位序约定 |
| DEV-023 | P2 | PRD F-003.3.7（L147）"窗口默认 10^12 比特、阈值默认 10^-4"；DD §7.3 | `rtl/pcs/pcs_ber_monitor.sv` L4–L7 `WINDOW_GRANULARITY=1048576`、`WINDOW_DEPTH=65536`；`rtl/pcs/pcs_pma_wrapper.sv` L345–L355 `ber_threshold_i(16'd16)`、`ctrl_err_i/block_format_err_i(1'b0)` | 窗口量级（~10^6 周期）与 10^12 差 6 个数量级；阈值固定 16；控制字符/块格式错误输入恒 0 | BER 监测灵敏度与覆盖面与文档不符（仅同步头错误参与统计） | 文档按 RTL 参数重写；若 10^12 为需求，登记为 RTL 缺口而非改文档 |
| DEV-024 | P2 | PRD F-003.3.6（L146）、§11.7 49.2.16（L930）"7 态 FSM：LOCK_0→LOCK_1→LOCK_2→LOCK_3→64_GOOD→64_BAD"；DD §6.4（L550）"完整七态 FSM" | `rtl/pcs/pcs_block_sync.sv` L26–L32 定义 `LOCK_0..LOCK_5 + UNLOCK`，但 L98–L145 仅 `LOCK_0→LOCK_1`、`LOCK_1..LOCK_5→UNLOCK`、`UNLOCK→LOCK_0`；**LOCK_2–LOCK_5 无转入路径（不可达）** | 状态名与状态数均不符；实际可达 3 态（LOCK_0/LOCK_1/UNLOCK） | 合规矩阵"7 态与图 49-12 一致"的结论缺乏代码支撑；失锁/重锁行为需按 3 态复核 | 文档按实际可达状态重绘 FSM（并说明 LOCK_2–5 为预留）；如与 Clause 49 图 49-12 不一致，由 D1 判定是否需 RTL 补齐 |

### 1.4 模块清单与层级

| 编号 | 级别 | 文档位置 | 代码位置 | 偏差事实 | 影响 | 修正建议 |
|------|------|---------|---------|---------|------|---------|
| DEV-025 | P0 | HLD §3.1（L361–L460）、§3.2（L464–L536）模块树与功能表 | 实际 `rtl/` 49 文件（见附录 A 对照表） | HLD 列出的 15+ 模块名在 RTL 中**不存在或名称不同**：`crc32_gen_64b`/`crc32_chk_64b`（实为 `crc32_gen_10g`/`crc32_chk_10g`）、`preamble_gen`、`sfd_detect_64b`、`vlan_processor`（实为 `vlan_tag_10g`）、`flow_ctrl_pfc`（实为 `flow_ctrl_10g`）、`loopback_ctrl`（实为 `pma_loopback_mux`）、`prbs_gen_chk`（**无**）、`elastic_buffer_mgmt`（实为 `pcs_rx_elastic_buffer`）、`pcs_status`（**无**）、`reset_controller`（实为 `pma_reset_controller`）、`csr_reg`（实为 `csr_reg_map`）、`irq_gen`（实为 `intr_ctrl`）、`wdt_heartbeat_monitor`（实为 `wdt_hb_monitor`）、`iss_lfsr`（**无**） | 概要设计的模块划分与代码实现不是同一套命名；PRBS/ISN 等模块无任何实现 | HLD §3.1/§3.2 按 RTL 模块名重写（标注"规划未实现"者移出树或加标记），并补"模块名 ↔ 文件 ↔ DD 章节"三列对照 |
| DEV-026 | P1 | DD 全文；DD 追溯矩阵（L11–L30） | `rtl/` 49 模块 | ① DD 覆盖 22 个模块，其中 5 个名称与 RTL 不符：`vlan_processor_10g`（§5.2，实 `vlan_tag_10g`）、`csr_reg_10g`（§5.5，实 `csr_reg_map`）、`mdio_master_10g`（§5.6，实 `mdio_master_45`）、`irq_gen_10g`（§5.7，实 `intr_ctrl`）、`cdc_async_fifo_10g`（§5.8，实 `cdc_async_fifo`）；② 未覆盖 27 个模块（`mac_10g_top`、`mac_core_10g`、`axis_if_tx/rx`、`axi_lite_if`、`xgmii_if`、`pcs_csr_if`、`clk_gen`、`reset_sync`、`cdc_sync_2ff`、`cdc_pulse_sync`、`cdc_handshake_sync`、`stats_cdc_bridge`、`stats_collector`、`clock_monitor`、`wdt_hb_monitor`、`thermal_protect`、`sec_boot_protect`、`clk_gate_ctrl`、`pma_*` 6 个等） | 详细设计覆盖率约 45%（22/49），且含错名，无法作为编码与复核基线 | 建立 DD 模块清单并按 RTL 实际补齐/正名；未覆盖模块在 RTM 中不得引用 DD 章节号 |
| DEV-027 | P1 | PRD §11.7 合规矩阵 49.2.1（L915）"phy_adapt_10g RTL + 10 TC 仿真通过"；RTM §2.1 F-002（L38）RTL 列 `xgmii_if.sv, phy_adapt_10g.sv`、§7 I-001（L157）；CSR Map 抬头（L5）"适用范围：PCS + PMA 管理层（`pcs_csr_if` 聚合接口）" | `rtl/top/mac_10g_top.sv` L176 注释 u_rst_gt_ref 已移除、L381 注释"phy_adapt_10g excluded: 32b DDR ↔ 64b SDR width mismatch"；`phy_adapt_10g`/`xgmii_if`/`pcs_csr_if`/`clk_gen`/`pcs_scrambler_sva` 在 RTL 中**零实例化**（grep 确认只有定义与注释） | 5 个孤儿模块仍被文档当作已交付证据引用；实际数据通路为 `mac_core ↔ pcs_pma_wrapper` 直连 | ① Clause 49.2.1 的合规证据指向未集成模块，合规结论不可信；② RTM F-002/I-001 的 RTL 依据无效；③ CSR Map 的"聚合接口"归属错误（实际聚合在 `csr_reg_map`） | 文档改为引用实际路径（`mac_core_10g` 内部 XGMII + `pcs_pma_wrapper`）；`xgmii_if`/`phy_adapt_10g` 标注"已实现但未集成（保留）"或移出交付清单；CSR Map 抬头改为 `csr_reg_map` |
| DEV-028 | P1 | HLD §3.1（L365–L391）、§4.3（L736–L752）、§4.3.1（L756–L764）实例数量与 CDC 通道：`reset_sync ×4`、`cdc_async_fifo ×5`（含 `tx_fifo_10g`/`rx_fifo_10g` 66bit×512、`mdio_cdc_fifo`）、`cdc_handshake_sync ×6`、`cdc_sync_2ff ×20+`、CDC 通道 C01–C15 | 实际：`reset_sync` 3 实例（`gt_ref` 已按 MI-052-G 移除，L176）；`cdc_async_fifo` 4 实例（top 2 + `pcs_pma_wrapper` 2，深度 8192/65536/72bit）；`cdc_handshake_sync` **1** 实例（L484）；`cdc_sync_2ff` 27 实例；C05/C09/C12（PRBS）/C13（环回）/C14（PCS CSR）通道无对应 RTL | 概设的 CDC 策略矩阵与实例规模明显大于实现（CDC 通道 15 → 实测约 9） | GJB 7400 CDC 证据链（AC-204）若按 HLD 核对将发现缺失通道；集成资源估算偏高 | HLD §3.1/§4.3 按实测实例数与真实通道重写；删除或标注 PRBS/环回/PCS-CSR 三条未实现通道；`reset_sync ×4→×3`、FIFO 72→73bit |
| DEV-029 | P2 | HLD §3.2.3（L491）`tx_engine_10g` "8 态状态机"、§3.1（L399）`IDLE→PREAMBLE→DATA→STALL→PADDING→FCS→IFG`；PRD F-001.6（L101）TX STALL 防帧分割 | `rtl/mac/tx_engine_10g.sv` L46–L52 实际 5 态：`ST_IDLE/ST_PREAMBLE/ST_DATA/ST_FCS/ST_IFG`（无 STALL、无 PADDING）；`rtl/mac/rx_engine_10g.sv` L58–L64 实际 5 态：`ST_IDLE/ST_PREAMBLE/ST_DATA/ST_CHECK/ST_DROP` | TX 状态机少 3 态（STALL/PADDING 未独立），与 F-001.6 及 RTM ISS-027（tx_underrun 占位）一致 | 文档状态机图与代码不符；STALL 防帧分割能力实际未实现 | HLD §3.1/§3.2.3 按 5 态重绘并注明"STALL/PADDING 合并入 DATA/FCS"；F-001.6 标注"未实现（ISS-027）" |
| DEV-030 | P2 | PRD §10.2/C-002.3、§4.5 表（L436）"GTH/GTY"、§5.1 USXGMII 段"GTH/GTY 收发器"；User Manual §3.1.3（L164–L165）`gty_txp/n` 位宽 4（4 lanes） | `rtl/top/mac_10g_top.sv` L88–L91 `gty_txp/gty_txn/gty_rxp/gty_rxn` 均为 1-bit 标量（单通道）；`rtl/pma/pma_gtye4_real.sv` 内 `module pma_gthe4_real`（文件名 GTY**E**4 与模块名 GTH**E**4 不一致），实例化 `GTHE4_CHANNEL/GTHE4_COMMON` | ① 通道数 4→1；② GTY/GTHE4 命名混用（器件 xczu15eg 仅有 GTHE4，MI-057-B 已确认）；③ 文件名与模块名不一致 | 引脚规划（IG §4.1 表首列 `gty_txp[0]`）与实物不符；检索/引用模块易失败 | 文档统一为 GTHE4、单通道；User Manual 位宽改 1；建议后续重命名文件与模块（需 D2 评估，文档侧先登记偏差） |

### 1.5 时钟域与时钟描述

| 编号 | 级别 | 文档位置 | 代码位置 | 偏差事实 | 影响 | 修正建议 |
|------|------|---------|---------|---------|------|---------|
| DEV-031 | P1 | HLD §4.1（L646–L658）"pcs_clk 由 GTH Quad PLL 输出、ref_clk 为专用晶振独立域、共 5 域（含 gty_cdr_clk）"、§4.2 架构图（L662–L729） | `rtl/top/mac_10g_top.sv` L40–L43：`pcs_clk` 与 `gt_refclk_p/n` **均为顶输入端口**；L441–L442 `txusrclk2_i(pcs_clk)`、注释"真实实现需 BUFG_GT 从 TXOUTCLK/RXOUTCLK 生成"；`pcs_pma_wrapper` L24/L48 使用 `gt_refclk` | 时钟来源描述（PLL 内部产生 vs 外部输入）与实现不同；`ref_clk` 域仅驱动 GTY 原语，不在用户逻辑中形成 CDC 域 | 时钟树/约束评审结论与实际不符；BUFG_GT 缺失属已知简化，但文档未披露 | HLD §4.1/§4.2 改为"pcs_clk 与 gt_refclk 由上层提供"，并显式记录"txusrclk2 直连 pcs_clk（待 BUFG_GT 完善）"的技术债 |
| DEV-032 | P2 | User Manual §2.1（L96）`pcs_clk = 390.625 MHz / 2.56 ns`；§3.1.1（L136）同 | 实际 `pcs_clk = 322.265625 MHz / 3.103 ns`（`constraints/mac_10g.xdc` L12–13；IG §3.2 L166 已按 MI-058-D 修正为 322.266） | User Manual 保留已被 MI-058-D 修正的旧值 390.625 MHz（且仍作为端口频率说明） | 用户按 390.625MHz 供时钟将导致 PCS 全链路失效 | 改为 322.265625 MHz / 3.103 ns（与 XDC、IG、PRD 一致） |
| DEV-033 | P2 | User Manual §2.2（L106–L109）复位树含第 4 个 `reset_sync → gty_rst_n`；§2.3（L119–L123）`MAC_CONTROL[31]`/`PCS_CONTROL[31]` 软复位 | `rtl/top/mac_10g_top.sv` L156–L176 仅 3 个 `reset_sync`，L176 明示 `u_rst_gt_ref 已移除（MI-052-G）`；无软复位寄存器（`pcs_regs[0][31]` 无消费者） | 复位树多画 1 支、软复位能力无实现 | 复位序列说明失真；软复位章节不可执行 | UM §2.2 删除 gty 分支；§2.3 改为"当前无软复位，需整机复位"或按 RTL 补实现后更新 |
| DEV-034 | P2 | HLD §3.2.1（L469）`clock_monitor`"xgmii_clk 与 s_axi_aclk 互检"；PRD R-003（L583–L590）双向检测 | `rtl/mgmt/clock_monitor.sv` 端口含 `clk_i/xgmii_clk_i/pcs_clk_i`（3 路监控，`rtl/top/mac_10g_top.sv` L911–L922），`clk_lost_o[2:0]` 为 xgmii/pcs/axi 状态 | 监控范围 2 域 → 3 域；输出位宽 1 → 3（顶层再 OR 成 1 位） | 文档 R-003 验收（"任一停振 ≤10 周期检出"）未覆盖 pcs_clk 项 | 文档补 pcs_clk 监控项与 3-bit 状态说明 |

---

## 2. 追溯断点清单（TRC）

| 编号 | 级别 | 断点位置 | 断点事实 | 影响范围 | 闭环建议 |
|------|------|---------|---------|---------|---------|
| TRC-001 | P0 | PRD §3（F-001~F-015）→ HLD §3.1 → DD → RTM → `sim/` | PRD 的 L3/L4 主张（§1.1/§1.3/§2.2/§4.3/§4.4/§11 AC-007/AC-103/AC-104）**在 PRD §3 中无对应 F 编号**；HLD 有完整模块树但 RTL 无实现；DD 无章节；RTM 无行；`sim/` 无 TB。五段链条全断 | 交付范围、性能验收、产品定位 | 按 DEV-001 统一范围声明；若确需 TOE，须新建 F-016+ 需求族并走 CR，不得沿用现有"已实现"表述 |
| TRC-002 | P0 | `docs/RTM_10G_MAC_2026-002.md` "DD 模块" 列（L36–L160）→ `docs/Detailed_Design.md` 章节号 | RTM 引用 DD §13–§28，DD 实际最大编号为 `## 14. crc32_chk_10g`；DD 另有 `## 5.1 ~ ## 5.9` 重复编号章节与 `## 9 / ## 10` 缺父章节 6/7/8。逐行核对：F-005/F-006→DD §13（实为 crc32_gen）、F-007→§14（实为 crc32_chk）、F-008→§15（不存在）、F-009→§16（不存在，实为 §5.2）、F-011→§17（不存在，实为 §5.4）、F-012→§18（不存在，实为 §5.5）、F-014→§19（不存在，实为 §5.7）、F-015→§20（不存在，实为 §5.6）、R-001~R-008→§21–24（不存在）、S-001/002→§24/25（不存在）、T-001/002→§26/27（不存在）、I-002→§28（不存在）、F-004→§3（实为 pcs_scrambler） | RTM 全部功能/可靠性/安全/可测试性行 | ① 先修 DD 编号体系（连续章节号，消除 5.1–5.9 与 1–14 冲突）；② RTM 全表重挂 DD 章节号；③ 建 CI 校验"RTM 引用的 DD 章节存在" |
| TRC-003 | P1 | RTM §2.2（L42–L45）F-004 行 | PRD F-004 = **USXGMII 接口（可选）**（PRD §3.2 L155–L167，含 F-004.1~F-004.4、`PHY_MODE` 参数）；RTM 把 F-004 映射为"PMA SerDes"并挂 6 个 PMA 模块（属 F-003 范围）。USXGMII 本体无 RTL、无 HLD 参数、无接口、无 TB | F-004 需求实际缺失追溯；PMA 模块追溯挂到了错误需求号 | RTM F-004 行改为 USXGMII（状态 ❌，"当前基线仅 10GBASE-R"）；PMA 模块追溯并入 F-003 或单列 F-003.x |
| TRC-004 | P1 | `docs/RTM_10G_MAC_2026-002.md` L11–L30（DD 追溯矩阵）；`docs/Detailed_Design.md` L11–L30 | DD 矩阵把 `pcs_64b66b_enc` 与 `pcs_64b66b_dec` **同挂 F-003.3.1**；`scrambler/descrambler → F-003.3.2`、`gearbox → F-003.3.3`、`block_sync → F-003.3.4`、`ber_monitor → F-003.3.5`、`elastic_buffer → F-003.3.6`、`wrapper → F-003.3`；而 PRD F-003.3.1~.7 为 enc / dec / scrambler / descrambler / gearbox / block_sync / ber 严格一一对应（PRD L141–L147） | PRD↔DD 子需求级追溯全部错位（-1 偏移 + enc/dec 合并） | DD L11–L30 按 PRD L141–L147 逐条重挂，并补 `pcs_rx_elastic_buffer`（PRD 未单列，应挂 F-003.4）与 `pcs_pma_wrapper`（F-003） |
| TRC-005 | P1 | PRD F-001 验收标准（L104–L109）已按 CR-063-001 降级；RTM F-001（L36）+ 变更记录 V1.3（L220）已登记 | **CR-063-001 回灌仅完成一半**：PRD 内以下章节仍保留降级前的 16384B/10 万帧/HD=4 验收要求，未联动：<br>① §4.1 性能表（L394）"最大帧（16384B）吞吐 ≥99.99%"；<br>② F-010（L269–L282）"最大帧长 ≥16384 字节"+"16384 字节巨帧收发正确率 100%"；<br>③ §11.1 AC-001（L815）"64B~16384B 帧 10 万次收发正确率 100%"；<br>④ §11.1 AC-002（L816）"仿真注入错误"；<br>⑤ §11.6.2 功能门禁（L879）"100% (10万帧, 64B~16384B 全覆盖)"、L880 CRC32"✅ 验证通过"；<br>⑥ §11.6.1 阶段划分（L871）Phase 1 含 AC-001~010 | 同一 PRD 内 F-001 与其验收项**互相矛盾**；下游板级验证清单无法从文档唯一确定；GJB 9001C 8.5.6 变更受控不完整 | 以 CR-063-001 为准，把 ①~⑥ 同步标注"降级为板级验证项"（保留原文并加变更批注，不删除历史）；同步更新 `PCS_Verification_Plan.md`、`coverage_report_phase5.md` 中的对应验收口径 |
| TRC-006 | P1 | RTM 状态列 | 5 处状态与代码事实背离：<br>① §2.6 F-009 ✅"单/双 VLAN 验证"（RTL 仅单 Tag，见 DEV-021）；<br>② §2.8 F-011 ✅（MAC 计数器不可读，见 DEV-016）；<br>③ §2.11 F-015 ✅"Clause 22/45 混合"（C22 不可达，见 DEV-005）；<br>④ §2.10 F-014 ⚠️"中断聚合未实现"（`intr_ctrl` 已例化 8 源，L771–L783，状态**反向滞后**）；<br>⑤ §4 R-001/R-002/R-003 "TB 待补"（`sim/` 已有 `tb_wdt_hb_monitor_mi062.sv`、`tb_thermal_protect_mi062.sv`、`tb_clock_monitor_mi062.sv`）；<br>⑥ §6 T-003 ✅"AXI4-Lite 可读"（同上②） | RTM 作为 GJB 5000B RDM 双向追溯载体，状态失真使下游无法识别真实缺口 | 逐行按代码事实重定状态并在备注写明证据（RTL 行号 / TB 文件名）；建议 CI 增加"RTM 状态 ↔ 证据文件存在性"检查 |
| TRC-007 | P1 | PRD F-014.1（L352–L354）中断源列表 / `docs/CSR_Register_Map.md` §2.4（L196–L206）中断源映射 / `rtl/top/mac_10g_top.sv` L760–L769 `intr_sources` | 三套互不相同的 8 源定义：<br>① PRD：tx_underrun / rx_frame_err / link_status_change / wdt_timeout / wdt_hb_timeout / wdt_hb_alarm / temp_alarm / temp_shutdown / rx_fifo_overflow / pause_frame_rx / pfc_class_pause（≥8，按功能域）；<br>② CSR Map：LINK_UP / LINK_DOWN / HI_BER / BLOCK_LOCK_CHG / MDIO_DONE / MDIO_ERR / STATS_OVF / RESET_SEQ_DONE；<br>③ RTL：`[0]!pcs_ready [1]rx_lol [2]hi_ber [3]link_down [4]tx_fifo_empty [5]rx_fifo_full [6]failsafe_combined [7]rsv` | 中断编号无唯一权威定义；驱动无法确定位序（PRD C-001.4 还要求保持 1G 的 [0]=tx_underrun、[1]=rx_frame_err、[2]=link_fall、[3]=wdt_timeout——与 RTL 完全不符） | 以 RTL 为当前基线重写 CSR Map §2.4 与 PRD F-014.1，并说明与 1G 兼容性（C-001.4）已放弃或如何映射 |
| TRC-008 | P1 | `rtl/mgmt/intr_ctrl.sv` L43–L46 / `rtl/mgmt/csr_reg_map.sv` L120、L272–L285 | **疑似功能断链（需 RTL 确认）**：`intr_ctrl` 用 `csr_addr == 0x000/0x004/0x008/0x00C` 比较，而 `csr_reg_map` 转发的是 `{20'h0, bus_addr}`（0x300–0x30F）。→ `INTR_ENABLE(0x304)` 永远写不到 `intr_ctrl.enable`；`intr_ctrl` 的 `intr_out = |(status & enable)` 因 enable 恒 0 而恒为 0。`csr_reg_map` 本地另有 `intr_enable_reg`（L273–L281）但未下传 | F-014 / CSR Map §2.4 / AC-009 全部受影响；`mac_irq_o` 可能恒为低 | 提交 D2 走查确认；若确认，登记 Issue（P0 功能缺陷）。文档侧在结论明确前不得声明"中断可软件使能" |
| TRC-009 | P1 | `docs/REV-INDEX-10G-MAC.md` L50–L60、§4（L123–L192） | 索引中"最新有效评审"仍为 **TR-2026-005**（2026-08-23），而仓库已有 `GJB_Review_TR-2026-006/007/008` 三轮评审目录；§4 MI 台账止于 MI-061，无 MI-062/MI-063 批次 | 版本演进链断裂；TR-2026-008（11/11 有条件通过，C-1~C-5 未闭环）未被登记为当前基线 | REV-INDEX 升版：追加 TR-006/007/008 行与 supersede 关系，标明"当前有效 = TR-2026-008（有条件通过，C-1~C-5 待闭环）"；§4 补 MI-062/MI-063 |
| TRC-010 | P2 | 全部文档内链（REV-INDEX L38–L58、RTM L36–L160 等） | 链接统一为 `file:///c:/work/MAC_10G/...` Windows 绝对路径，仓库内不可解析 | GJB 追溯证据的可核查性 | 批量改为仓库相对路径（`../rtl/mac/tx_engine_10g.sv` 等），并加链接有效性检查 |
| TRC-011 | P2 | `docs/GJB_Review_TR-2026-007/Audit_Closure_TR-2026-007.md` L91 vs `docs/GJB_Review_TR-2026-008/Review_Opinion_TR-2026-008.md` P2-19（L111–L115） | 闭环声明"TIMING-18×17=0"，评审实测 `methodology_synth.rpt L34`/`methodology_impl.rpt L33` 为 **count=1**（mdio 缺输入延迟）；IG §5.3 亦未给 `mdio` 输入延迟约束 | 闭环证据可信度；与 DEV-011 同源 | 更正闭环声明为实测值；在 `mac_10g.xdc` 补 `mdio` 输入延迟/false_path 或出豁免说明（需 D1 决策） |
| TRC-012 | P2 | PRD §11.6.3（L903–L905）"AC-xxx 与 F/R/S 的双向追溯详见 RTM" | RTM 全表**无任何 AC-xxx 行**，也未建立 AC→F 映射；因此 AC-004（PAUSE）、AC-005（PFC）、AC-006（CAM）、AC-009（中断）、AC-010（统计）无追溯目标与用例证据；PRD §11.7 合规矩阵 23 项"合规"亦无 TB 名与用例号支撑（仅笼统"10 TC/12 TC 通过"） | 验收准则→验证用例链断裂（GJB 438C 验证追溯） | RTM 增设"AC 追溯表"（AC-xxx → F/R/S → TB 文件 → 用例 ID → 结论）；PRD §11.7 每行补 TB 文件名与用例数 |

---

## 3. 参数一致性（16 处旧值残留）核验

`sim/check_param_consistency_mi063e_log.txt` 末尾已输出 `RESULT: PASS`，但脚本扫描范围仅 **5 份文档 × 8 个参数**（`sim/check_param_consistency_mi063e.ps1` L40–L58），其中 `WNS_setup` 仅扫描 RTM（L54–L55）。实测仍存在下列现行值残留：

| 参数 | 权威值（MI-062-C / synth_verify_mi062c_0824） | 残留位置 | 残留值 |
|------|------------------------------------------|---------|--------|
| WNS（setup） | 0.004 ns | `docs/PRD_10G_MAC_IP.md` L887 | 0.100 ns（MI-057） |
| WNS | 0.004 ns | `docs/Integration_Guide_10G_MAC_IP.md` L279–L281 | pcs 0.810 / s_axi 7.539 / xgmii "MET"（MI-053） |
| WNS | 0.004 ns | `docs/Risk_Management_Table.md` L149、L152 | 0.100 ns |
| WNS | 0.004 ns | `docs/Detailed_Design.md` L4120 | 0.100 ns |
| pcs_clk 频率 | 322.265625 MHz | `docs/User_Manual_10G_MAC_IP.md` L96、L136 | 390.625 MHz |
| 功耗 | 1.393 W | `docs/PRD_10G_MAC_IP.md` L773–L777（MI-061-C 注释段）、`docs/Power_Derating_Spec.md` | 1.399 W 未加"历史值"批注 |
| MDC 频率 | 1 MHz（100MHz/(2×50)） | `docs/Integration_Guide_10G_MAC_IP.md` L393 | 2.5 MHz |

> 结论：CI 的 `PASS` 只证明"被扫描的 5 份文档 0 残留"，不证明全库一致。建议将 `Docs` 范围扩展到 PRD/HLD/DD/RTM/IG/UM/Risk/Power/Thermal 全量，并把 `WNS/WHS/pcs_clk/MDC/功耗/温度` 全部纳入（对应 TR-2026-008 P1-12/P2-20 的整改要求）。

---

## 4. 需技术角色确认项（不属于文档侧可自行修正）

| 序号 | 事项 | 依据 | 建议责任角色 |
|------|------|------|------------|
| C-1 | `INTR_ENABLE` 地址域不匹配，中断使能是否真的不可写 | TRC-008（`intr_ctrl.sv` L43–L46 vs `csr_reg_map.sv` L284） | D2 FPGA 开发 |
| C-2 | MAC 统计计数器（9 组）是否计划接入 CSR | DEV-016 | D1 架构 / D2 开发 |
| C-3 | `clause45_en` 是否开放 CSR 位以恢复 Clause 22 | DEV-005 | D1 架构 |
| C-4 | PCS 控制/环回/BER 阈值是否需要串联（决定文档口径是"未连通"还是"缺失实现"） | DEV-015 | D1 架构 / D2 开发 |
| C-5 | `pcs_block_sync` 的 LOCK_2–LOCK_5 不可达是否需补齐 Clause 49 状态机 | DEV-024 | D1 架构 |
| C-6 | GTY REFCLK 实际频点（156.25 / 322.265625 MHz） | DEV-008 | D1 架构 / 硬件 |
| C-7 | 顶层 `pma_reset_controller`（`u_pma_reset`）输出全部悬空，CSR `fsm_state` 取自该实例 | DEV-017 关联；`rtl/top/mac_10g_top.sv` L448–L463 vs L282（wrapper 内 `u_reset_ctrl`） | D2 开发 |

---

## 5. 建议整改顺序（文档侧）

1. **先定基线口径（P0）**：DEV-001（TOE 范围）、DEV-003（12-bit CSR）、DEV-025（模块名）、DEV-014（CSR 可配置 vs 编译期常量）——这 4 项决定其余文档的改写方向，需 D1/PM 确认后再动笔。
2. **修追溯骨架（P0/P1）**：DD 编号体系 → TRC-002；RTM 全表重挂 + 状态按代码事实重定（TRC-003/006/007）；补 AC 追溯表（TRC-012）。
3. **CR-063-001 全量联动（P1）**：TRC-005 列的 6 处 PRD 章节 + 验证计划/覆盖率报告。
4. **接口文档重写（P0/P1）**：DEV-009（IG 模板）、DEV-019（UM/IG 寄存器映射）、DEV-007/DEV-032/DEV-033（UM 时钟复位）。
5. **数值回灌与 CI 扩围（P1/P2）**：§3 清单 + 脚本扫描范围扩展。
6. **证据链修补（P2）**：TRC-010 内链、TRC-011 TIMING-18、DEV-027 孤儿模块引用。

---

## 附录 A：HLD/DD 模块名 ↔ RTL 实际对照（节选）

| 文档名称 | 文档位置 | RTL 实际 | 状态 |
|---------|---------|---------|------|
| crc32_gen_64b | HLD §3.1 L397 / §3.2.3 L492 | `crc32_gen_10g` | 名称不符 |
| crc32_chk_64b | HLD §3.1 L407 / §3.2.4 L503 | `crc32_chk_10g` | 名称不符 |
| preamble_gen | HLD §3.1 L398 | 无（功能在 `tx_engine_10g` 内） | 不存在 |
| sfd_detect_64b | HLD §3.1 L408 | 无（功能在 `rx_engine_10g` 内） | 不存在 |
| vlan_processor / vlan_processor_10g | HLD §3.2.3 L494、§3.2.4 L505；DD §5.2 L2160 | `vlan_tag_10g` | 名称不符 |
| flow_ctrl_pfc | HLD §3.2.3 L495 | `flow_ctrl_10g`（无 PFC） | 名称不符 + 功能缺 |
| loopback_ctrl | HLD §3.2.5 L513 | `pma_loopback_mux`（仅 PMA 环回，顶层未接） | 名称不符 + 未集成 |
| prbs_gen_chk | HLD §3.2.5 L514 | 无 | 不存在 |
| elastic_buffer_mgmt | HLD §3.1 L434 | `pcs_rx_elastic_buffer` | 名称不符 |
| pcs_status | HLD §3.1 L435 | 无（状态在 `csr_reg_map`） | 不存在 |
| reset_controller | HLD §3.1 L436 | `pma_reset_controller`（2 处实例） | 名称不符 |
| csr_reg / csr_reg_10g | HLD §3.2.2 L479；DD §5.5 L2597 | `csr_reg_map` | 名称不符 |
| irq_gen / irq_gen_10g | HLD §3.2.2 L481；DD §5.7 L3044 | `intr_ctrl` | 名称不符 |
| wdt_heartbeat_monitor | HLD §3.2.2 L483 | `wdt_hb_monitor` | 名称不符 |
| iss_lfsr | HLD §3.2.2 L484 | 无 | 不存在 |
| mdio_master / mdio_master_10g | HLD §3.2.2 L480；DD §5.6 L2867 | `mdio_master_45` | 名称不符 |
| cdc_async_fifo_10g | DD §5.8 L3172 | `cdc_async_fifo` | 名称不符 |

## 附录 B：孤儿模块（定义存在、零实例化）

| 模块 | 文件 | 文档引用位置 | 说明 |
|------|------|-------------|------|
| `xgmii_if` | `rtl/interface/xgmii_if.sv` | RTM F-002 / I-001；IG §9.1 | 顶层未使用，XGMII 为 `mac_core` 与 `pcs_pma_wrapper` 间内部信号 |
| `phy_adapt_10g` | `rtl/pcs/phy_adapt_10g.sv` | PRD §11.7 49.2.1 合规证据；RTM F-002 / I-001；IG §9.1 | 顶层注释明确排除（32b DDR ↔ 64b SDR 位宽不匹配） |
| `pcs_csr_if` | `rtl/mgmt/pcs_csr_if.sv` | CSR Map 抬头（L5）"聚合接口" | 实际聚合由 `csr_reg_map` 完成 |
| `clk_gen` | `rtl/cdc/clk_gen.sv` | IG §9.1 | 未使用（时钟由上层提供） |
| `pcs_scrambler_sva` | `rtl/pcs/pcs_scrambler.sv` L64 | — | 断言绑定模块，可计入 IP 但非功能模块 |

## 附录 C：核验方法与边界

- **方法**：`grep` 模块定义/实例化、逐文件读取端口与 localparam、逐文档章节比对、交叉核对 XDC 与 CI 脚本。
- **已覆盖**：PRD 全文（1020 行）、HLD 第 1–6 章、DD 结构与追溯矩阵、RTM 全文、IG 全文、UM §2–§4、CSR Map §2、REV-INDEX 全文、TR-2026-008 评审意见；RTL 顶层全文 + 21 个关键模块头/FSM/参数；2 份 XDC；CI 参数脚本。
- **未覆盖（受环境限制）**：动态仿真、综合/实现时序与资源复核、CDC 报告核对、覆盖率数据复核；DD 第 9/10 章（PMA 接口规格、管理子系统）仅做目录级核对；PRD §11.7 各行合规性未逐条重判。
- **未修改**：仓库内所有既有文件保持原状，未执行 `git add/commit`。

---

*报告生成：文档工程师｜基线 HEAD `64b02cc`｜2026-12-20*
