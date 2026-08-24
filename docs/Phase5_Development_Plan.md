# MAC_10G Phase 5 开发计划

> 版本：V1.0 | 编制日期：2026-08-11 | 编制人：SA | 状态：待评审
>
> 依据文档：Development_Plan.md V1.1, Phase4_Development_Plan.md, Detailed_Design.md, Review_Report_Phase4.md, Issue_Log.md, Lessons_Learned.md

---

## 1. Phase 5 范围与边界

### 1.1 范围界定

Phase 5 在原始开发计划中定义为"可靠性安全功能（Week 15-16）"，但基于 Phase 4 评审结论及实际交付状态，Phase 5 扩展为以下五个组成部分：

| 组成部分 | 来源 | 说明 |
|----------|------|------|
| **Part A: PCS 未完成模块** | DD trace matrix | 5 个 DD 已定义但未实现的 PCS/PHY 模块 |
| **Part B: 可靠性安全功能** | 开发计划 Phase 5 原定义 | WDT 心跳监测器、过温保护、时钟丢失检测 |
| **Part C: 顶层集成与综合** | Phase 4 评审建议 | mac_10g_top 全集成 wrapper、Vivado 综合、时序收敛、CDC 报告 |
| **Part D: 遗留项关闭** | Issue_Log + Review_Report | MIN-DEC-02、覆盖率补充、Lint 检查、Open Issues 收割 |
| **Part E: 文档完善** | 开发计划 Phase 7 前移 | 用户手册、集成手册、MTBF 报告 |

### 1.2 输入

| 输入项 | 路径 | 用途 |
|--------|------|------|
| 开发计划 V1.1 | `docs/Development_Plan.md` | Phase 5 原定义（可靠性）、WBS 编号体系、TDD 流程 |
| Phase 4 开发计划 | `docs/Phase4_Development_Plan.md` | WBS 编号体系延续 |
| 详细设计 | `docs/Detailed_Design.md` | Part A 5 模块接口/FSM/参数定义 |
| Phase 4 审查报告 | `docs/Review_Report_Phase4.md` | 6 Minor 建议、4 Open 风险、覆盖率/综合/CDC 建议 |
| Issue Log | `docs/Issue_Log.md` | 25 Open Issues 需评估收割 |
| 经验教训库 | `docs/Lessons_Learned.md` | LL-016~030 缓解依据 |
| 已完成 RTL (34 .sv) | `rtl/*/*.sv` | 接口信号提取、模块实例化参考 |
| mac_10g_top 骨架 | `rtl/top/mac_10g_top.sv` (9.3KB) | 顶层集成起点 |

### 1.3 输出

| 输出项 | 路径 | 说明 |
|--------|------|------|
| pcs_gearbox RTL + TB + SVA | `rtl/pcs/pcs_gearbox.sv` | WBS-5-A.1 |
| pcs_ber_monitor RTL + TB + SVA | `rtl/pcs/pcs_ber_monitor.sv` | WBS-5-A.2 |
| pcs_rx_elastic_buffer RTL + TB + SVA | `rtl/pcs/pcs_rx_elastic_buffer.sv` | WBS-5-A.3 |
| pcs_pma_wrapper RTL + TB + SVA | `rtl/pcs/pcs_pma_wrapper.sv` | WBS-5-B.1 |
| phy_adapt_10g RTL + TB + SVA | `rtl/pcs/phy_adapt_10g.sv` | WBS-5-B.2 |
| 可靠性模块 x 3 | `rtl/mgmt/wdt_hb_monitor.sv` / `thermal_protect.sv` / `clock_monitor.sv` | WBS-5-C.1~3 |
| mac_10g_top 完整 wrapper | `rtl/top/mac_10g_top.sv` | WBS-5-D.1 |
| Vivado 综合 Tcl + 约束 | `synth/run_vivado.tcl`, `constraints/*.xdc` | WBS-5-D.2 |
| CDC 报告 | `docs/CDC_Report_Phase5.md` | WBS-5-D.3 |
| 覆盖率报告 | `docs/Coverage_Report_Phase5.md` | WBS-5-D.4 |
| 用户手册 | `docs/User_Manual.md` | WBS-5-E.1 |
| 集成手册 | `docs/Integration_Guide.md` | WBS-5-E.2 |
| Phase 5 审查报告 | `docs/Phase5_Review_Report.md` | 阶段末 |
| 文档同步更新 | `docs/Detailed_Design.md` / `docs/Issue_Log.md` | 持续 |

---

## 2. WBS 完整分解

### 2.1 WBS 结构与编号体系

```
Phase 5: PCS 收尾 + 可靠性 + 集成综合 + 文档 (计划 6 周, 30 工作日)
├── Part A: PCS 未完成模块 (Week 1-2)
│   ├── 5-A.1  WBS-5.1 pcs_gearbox (66-bit→32-bit 双向位宽转换)
│   ├── 5-A.2  WBS-5.2 pcs_ber_monitor (滑动窗口 BER 监测)
│   └── 5-A.3  WBS-5.3 pcs_rx_elastic_buffer (±100ppm 时钟补偿)
├── Part B: PCS/PMA 集成 + PHY 适配 (Week 2-3)
│   ├── 5-B.1  WBS-5.4 pcs_pma_wrapper (PCS 10 模块集成 + GTY 对接)
│   └── 5-B.2  WBS-5.5 phy_adapt_10g (XGMII 32-bit DDR → GMII 64-bit 转换)
├── Part C: 可靠性安全功能 (Week 3-4)
│   ├── 5-C.1  WBS-5.6 wdt_hb_monitor (WDT 心跳监测 + 活动超时)
│   ├── 5-C.2  WBS-5.7 thermal_protect (三级过温保护 + 迟滞)
│   └── 5-C.3  WBS-5.8 clock_monitor (时钟丢失检测 + failsafe)
├── Part D: 顶层集成与综合 (Week 4-6)
│   ├── 5-D.1  WBS-5.9 mac_10g_top 完整集成 (PCS+PMA+MAC+MGMT+RELIABILITY)
│   ├── 5-D.2  WBS-5.10 Vivado 综合 + 时序收敛
│   ├── 5-D.3  WBS-5.11 CDC 验证与约束
│   └── 5-D.4  WBS-5.12 代码覆盖率量化验证
└── Part E: 文档与遗留项 (Week 5-6)
    ├── 5-E.1  WBS-5.13 用户手册
    ├── 5-E.2  WBS-5.14 集成手册
    └── 5-E.3  WBS-5.15 遗留 Issue 收割 + MIN-DEC-02 处置
```

### 2.2 总工量

| 项目 | 内容 |
|------|------|
| **总工期** | 6 周 / 30 工作日 |
| **TDD 模块数** | 12 个新模块（含 5 PCS + 3 可靠性 + 2 集成 + 1 顶层 + 1 综合） |
| **预期 Commit** | 36+ (12 模块 x 3 TDD 阶段) + 文档/修复 |
| **预期 TC** | 150+ (新模块 ~120 + 全链路回归 ~30) |
| **预期 SVA** | 80+ 条 |

---

## 3. Part A: PCS 未完成模块详细 WBS

### 3.1 WBS-5.1 pcs_gearbox (WBS-5-A.1)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 5-A.1 |
| **模块名称** | `pcs_gearbox` |
| **功能描述** | PCS 内部 66-bit 数据与 GTY SerDes 32-bit 接口之间的双向位宽转换。TX: 66-bit→32-bit x 2 拼接；RX: 32-bit x 2→66-bit 提取，含 66 候选偏移的块边界恢复 |
| **设计依据** | DD §5（接口信号表、Gearbox ratio 66:32=33:16、TX/RX 时序波形图、ELASTIC_BUFFER_DEPTH 参数） |
| **参考实现** | pcs_pma_wrapper 内部 gearbox 时序约束（来自 GTY 对接） |
| **关键挑战** | 66:32 非整数比（33:16），需跨 PCS 时钟域管理块对齐；RX 侧 66 候选偏移自动检测 |
| **TDD 流程** | RED→GREEN→REFACTOR，三段独立 commit |
| **接口** | TX: `tx_block_i[65:0]/tx_valid_i` → `tx_data_o[31:0]/tx_valid_o`; RX: `rx_data_i[31:0]/rx_valid_i` → `rx_block_o[65:0]/rx_valid_o`; 控制: `block_lock_i/pcs_rst_i` |
| **SVA 需求** | (1) TX gearbox ratio 33:16 位宽守恒; (2) RX block_lock=0 时 66 候选偏移全覆盖; (3) block_lock=1 时输出块对齐锁定 |
| **输入** | DD §5, `pcs_64b66b_enc.sv`/`pcs_64b66b_dec.sv` 接口 |
| **输出** | `rtl/pcs/pcs_gearbox.sv`, `tb/pcs_gearbox_tb/` |
| **依赖** | 无 |
| **估计工时** | 4 天 |
| **验收标准** | RED/GREEN/REFACTOR 三段独立 commit; XSim 回归 PASS (≥12 TC); SVA 全通过; TX→RX 往返数据一致性 |
| **责任人** | Dev |

### 3.2 WBS-5.2 pcs_ber_monitor (WBS-5-A.2)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 5-A.2 |
| **模块名称** | `pcs_ber_monitor` |
| **功能描述** | 基于滑动窗口算法监测接收链路误码率（BER）。统计窗口内无效同步头（sh_err_o 脉冲）数量，与可配置阈值比较产生 hi_ber 告警 |
| **设计依据** | DD §7（sh_err_i/bip_err_i 输入、BER_WINDOW_SIZE/BER_HI_THRESHOLD 参数、hi_ber_o 输出时序） |
| **滑动窗口机制** | 可配置窗口大小（默认 2^16 周期），窗口内 sh_err 计数 > 阈值 → hi_ber_o=1；窗口滑动时自动复位计数器 |
| **TDD 流程** | RED→GREEN→REFACTOR，三段独立 commit |
| **接口** | `clk/rst_n/sh_err_i/bip_err_i/ber_mon_en_i` → `hi_ber_o/sh_err_cnt_o[15:0]/ber_window_o[15:0]` |
| **参数** | `BER_WINDOW_SIZE=16'd65535`, `BER_HI_THRESHOLD=16'd16` |
| **SVA 需求** | (1) hi_ber_o 仅在 ber_mon_en_i=1 时有效; (2) 窗口到期后计数器自动复位; (3) hi_ber 阈值交叉验证 |
| **输入** | DD §7, `pcs_64b66b_dec.sv` sh_err_o 接口 |
| **输出** | `rtl/pcs/pcs_ber_monitor.sv`, `tb/pcs_ber_monitor_tb/` |
| **依赖** | 无（独立于其他 PCS 模块） |
| **估计工时** | 2 天 |
| **验收标准** | RED/GREEN/REFACTOR 三段 commit; XSim 回归 PASS (≥8 TC); 滑动窗口 + 阈值交叉 + 告警保持验证 |
| **责任人** | Dev |

### 3.3 WBS-5.3 pcs_rx_elastic_buffer (WBS-5-A.3)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 5-A.3 |
| **模块名称** | `pcs_rx_elastic_buffer` |
| **功能描述** | RX 路径弹性缓冲，补偿 XGMII 时钟域（156.25MHz）与 PCS 恢复时钟域（~322.265625MHz ±100ppm）的频率偏差。通过 FIFO + 水位管理实现时钟域隔离 |
| **设计依据** | DD §8（FIFO 深度 = ELASTIC_BUFFER_DEPTH、afull/empty 水位管理、IDLE 插入/删除策略、TX 侧 pcs_pma_wrapper 内嵌 TX buffer） |
| **关键机制** | afull 时插入 IDLE 控制字（/I/），empty 时删除 IDLE；IPG 期间操作避免影响帧内容（参考 Clause 49.2.7） |
| **TDD 流程** | RED→GREEN→REFACTOR，三段独立 commit |
| **接口** | 写侧: `wr_clk/wr_data_i[65:0]/wr_en_i`; 读侧: `rd_clk/rd_data_o[65:0]/rd_en_o`; 状态: `afull_o/empty_o/overflow_o` |
| **参数** | `ELASTIC_BUFFER_DEPTH=512`, `AFULL_THRESH=480`, `EMPTY_THRESH=32` |
| **SVA 需求** | (1) afull→IDLE 插入; (2) empty→IDLE 删除; (3) overflow 不会静默丢数据; (4) 跨时钟域安全（写指针/读指针 CDC） |
| **输入** | DD §8, `pcs_gearbox` rx_data 接口 |
| **输出** | `rtl/pcs/pcs_rx_elastic_buffer.sv`, `tb/pcs_rx_elastic_buffer_tb/` |
| **依赖** | WBS-5.1 gearbox (接口定义) |
| **估计工时** | 3 天 |
| **验收标准** | 三段 commit; XSim PASS (≥10 TC, 含 ±200ppm 频率偏差); CDC 安全验证; IDLE 操作不影响帧数据 |
| **责任人** | Dev |

---

## 4. Part B: PCS/PMA 集成详细 WBS

### 4.1 WBS-5.4 pcs_pma_wrapper (WBS-5-B.1)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 5-B.1 |
| **模块名称** | `pcs_pma_wrapper` |
| **功能描述** | PCS 子系统顶层封装，实例化全部 10 个 PCS 模块（enc/dec/scrambler/descrambler/gearbox/block_sync/ber_monitor/elastic_buffer/pma_reset/pma_loopback_mux），提供统一的 PCS→PMA 接口（TX_CLK/RX_CLK 对齐到 pma_gtys_wrapper） |
| **设计依据** | DD §9（PCS 内部数据流图、12 模块实例化层次、pma_reset_controller 接入、pcs_ready 信号树、TX/RX 弹性缓冲内嵌、PRBS 测试接口） |
| **实例化层次** | (1) pcs_64b66b_enc → pcs_scrambler → TX gearbox → pma_loopback_mux → pma_gtys_wrapper; (2) pma_gtys_wrapper → pma_loopback_mux → RX gearbox → pcs_block_sync → pcs_descrambler → pcs_64b66b_dec → elastic_buffer |
| **关键挑战** | 12 模块信号对齐（clk/rst_n 统一、valid 握手链完整性、环回路径 MUX 插入点确保数据路径不截断） |
| **TDD 流程** | RED: stub + 接口 TB（至少验证 12 模块实例化无端口不匹配）; GREEN: 完整互联 → 数据流环回 TB; REFACTOR: SVA+cover |
| **接口** | 用户侧: `xgmii_txd_i[63:0]/txc_i[7:0]/valid_i` → `xgmii_rxd_o[63:0]/rxc_o[7:0]/valid_o`; PMA 侧: GTY 32-bit TX/RX + 控制信号; 环回: mode_i[1:0]; 状态: block_lock_o/hi_ber_o/pcs_ready_o |
| **SVA 需求** | (1) 全路径数据一致性（enc→dec 往返、scrambler→descrambler 往返）; (2) pcs_ready_o 仅在所有子模块就绪后拉起; (3) 环回模式切换无毛刺 |
| **输入** | DD §9, 已完成 PCS/PMA 全部 .sv 文件接口 |
| **输出** | `rtl/pcs/pcs_pma_wrapper.sv` |
| **依赖** | WBS-5.1 gearbox + WBS-5.3 elastic_buffer (端口定义) |
| **估计工时** | 3 天 |
| **验收标准** | XSim 集成回归 PASS (≥16 TC); 往返数据一致性; 环回 4 模式全验证; SVA 全通过 |
| **责任人** | Dev |

### 4.2 WBS-5.5 phy_adapt_10g (WBS-5-B.2)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 5-B.2 |
| **模块名称** | `phy_adapt_10g` |
| **功能描述** | XGMII 32-bit DDR (156.25MHz) → 内部 GMII 64-bit (156.25MHz) 接口适配。实现 DDR 双边沿数据捕获与生成，CDC 到内部 GMII 时钟域 |
| **设计依据** | DD §10（XGMII DDR 采样时序、xgmii_txd/rxd 双边沿寄存器、txc 控制位 DDR 编码、XGMII→GMII 转换映射表） |
| **核心机制** | TX: 64-bit SDR → 32-bit DDR (posedge data + negedge data); RX: 32-bit DDR → 64-bit SDR (IDDR 原语或手工双边沿捕获); txc 位扩展 8→4（每 bit 对应一个 lane） |
| **TDD 流程** | RED→GREEN→REFACTOR |
| **接口** | PHY 侧: `xgmii_txd_o[31:0]/txc_o[3:0]/xgmii_rxd_i[31:0]/rxc_i[3:0]`; MAC 侧: `gmii_txd_o[63:0]/txc_o[7:0]/gmii_rxd_i[63:0]/rxc_i[7:0]`; 控制: xgmii_clk/rst_n |
| **参数** | `DDR_PIPE_STAGES=2` |
| **SVA 需求** | (1) DDR→SDR 数据完整性; (2) txc 位宽扩展 4→8 正确映射; (3) 双边沿采样无亚稳态（时序假设） |
| **输入** | DD §10, `xgmii_if.sv` 接口 |
| **输出** | `rtl/pcs/phy_adapt_10g.sv`, `tb/phy_adapt_10g_tb/` |
| **依赖** | 无 |
| **估计工时** | 2.5 天 |
| **验收标准** | XSim PASS (≥8 TC); DDR→SDR 数据一致性; txc 映射验证 |
| **责任人** | Dev |

---

## 5. Part C: 可靠性安全功能详细 WBS

### 5.1 WBS-5.6 wdt_hb_monitor (WBS-5-C.1)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 5-C.1 |
| **模块名称** | `wdt_hb_monitor` |
| **功能描述** | WDT 心跳监测器，监控系统心跳（heartbeat）是否在超时周期内到达，防止活锁/死锁。含活动超时检测 + 异常心跳频率告警 |
| **设计依据** | Dev_Plan §5.6, DD §5.5 CSR 0xA40~0xA4F, Mac_1G WDT 架构复用 |
| **核心机制** | 活动超时：心跳超时未到 → wdt_timeout_o=1; 心跳频率异常：心跳间隔 > HB_THRESH → hb_warning_o=1; 超时后复位可选（CSR WDT_CTRL.reset_en） |
| **参考实现** | Mac_1G `wdt_hb_monitor.sv`（V7 已验证），适配 10G 时钟 |
| **TDD 流程** | RED→GREEN→REFACTOR |
| **接口** | `clk/rst_n/heartbeat_i` → `wdt_timeout_o/hb_warning_o/hb_count_o[31:0]`; CSR: `timeout_i[31:0]/hb_thresh_i[31:0]/ctrl_i[1:0]` |
| **参数** | `DEFAULT_TIMEOUT=125000000` (1s@125MHz), `DEFAULT_HB_THRESH=100` |
| **SVA 需求** | (1) wdt_timeout 仅在无 heartbeat 时触发; (2) hb_warning 频率检测精度; (3) timeout 后不自动恢复直到 heartbeat 到达 |
| **输入** | Dev_Plan §5.6, Mac_1G wdt_hb_monitor 代码 |
| **输出** | `rtl/mgmt/wdt_hb_monitor.sv`, `tb/wdt_hb_monitor_tb/` |
| **依赖** | 无 |
| **估计工时** | 1.5 天 |
| **验收标准** | RED/GREEN/REFACTOR; XSim PASS (≥6 TC); 10G 时钟适配验证 |
| **责任人** | Dev |

### 5.2 WBS-5.7 thermal_protect (WBS-5-C.2)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 5-C.2 |
| **模块名称** | `thermal_protect` |
| **功能描述** | 三级过温保护：T1 告警（85°C）、T2 降频（动态时钟门控）、T3 关断（95°C），含 10°C 迟滞、75°C 恢复 |
| **设计依据** | Dev_Plan §5.6, DD CSR 0xA50~0xA5F, Mac_1G thermal_protect 架构复用 |
| **参考实现** | Mac_1G `thermal_protect.sv`（V7 三级保护已稳定） |
| **TDD 流程** | RED→GREEN→REFACTOR |
| **接口** | `clk/rst_n/temp_i[15:0]` → `alarm_o/throttle_o/shutdown_o`; CSR: `thresh_high_i/thresh_low_i/thresh_crit_i/ctrl_i` |
| **参数** | `TEMP_ALARM=850` (85.0°Cx10), `TEMP_CRIT=950`, `TEMP_RECOVER=750`, `HYSTERESIS=100` (10.0°Cx10) |
| **SVA 需求** | (1) 三级阈值交叉正确; (2) 迟滞不回弹; (3) shutdown 不可自动恢复 |
| **输入** | Dev_Plan §5.6, Mac_1G thermal_protect |
| **输出** | `rtl/mgmt/thermal_protect.sv`, `tb/thermal_protect_tb/` |
| **依赖** | 无 |
| **估计工时** | 1.5 天 |
| **验收标准** | XSim PASS (≥8 TC); 三级阈值 + 迟滞全覆盖 |
| **责任人** | Dev |

### 5.3 WBS-5.8 clock_monitor (WBS-5-C.3)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 5-C.3 |
| **模块名称** | `clock_monitor` |
| **功能描述** | 时钟丢失检测器，监控关键时钟（xgmii_clk/pcs_clk/s_axi_aclk）是否停止翻转，丢失时触发 failsafe 默认值切换 |
| **设计依据** | Dev_Plan §5.6, Mac_1G clock_monitor 架构 |
| **核心机制** | 各时钟独立检测（计数器在目标时钟域递增，监控时钟域定期采样）；连续 N 次检测到计数器未递增 → 时钟丢失告警 |
| **TDD 流程** | RED→GREEN→REFACTOR |
| **接口** | `s_axi_aclk/xgmii_clk/pcs_clk/rst_n` → `clk_lost_o[2:0]/failsafe_o` |
| **参数** | `CLK_LOST_THRESH=100`, `MONITOR_PERIOD=1000` |
| **SVA 需求** | (1) clk_lost 仅在时钟真实停止时触发; (2) failsafe 在任意时钟丢失时自动生效; (3) 时钟恢复后自动解除 |
| **输入** | Dev_Plan §5.6, Mac_1G clock_monitor |
| **输出** | `rtl/mgmt/clock_monitor.sv`, `tb/clock_monitor_tb/` |
| **依赖** | 无 |
| **估计工时** | 2 天 |
| **验收标准** | XSim PASS (≥6 TC); 三时钟独立检测; failsafe 自动恢复 |
| **责任人** | Dev |

---

## 6. Part D: 顶层集成与综合详细 WBS

### 6.1 WBS-5.9 mac_10g_top 完整集成 (WBS-5-D.1)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 5-D.1 |
| **模块名称** | `mac_10g_top` (完整顶层 wrapper) |
| **功能描述** | 全 IP 顶层集成，实例化：phy_adapt_10g + pcs_pma_wrapper（含全部 10 PCS/PMA 模块）+ mac_10g_top(rtl/mac/) + csr_reg_map + mdio_master_45 + intr_ctrl + stats_collector + wdt_hb_monitor + thermal_protect + clock_monitor。统一时钟/复位分发、AXI4-Lite CSR 总线桥接、中断聚合 |
| **实例化清单** | 20+ 子模块，5 个时钟域（xgmii_clk/pcs_clk/s_axi_aclk/xgmii_ddr_clk/mdc） |
| **关键挑战** | 时钟域交叉信号一致性（特别是 pcs_clk → xgmii_clk 的 valid 握手链）；复位树正确性（pma_reset_controller → 全局 pcs_ready） |
| **TDD 流程** | RED: stub 顶层 + 接口 TB（验证 20+ 模块实例化无端口不匹配）; GREEN: 完整互联→全链路环回 TB; REFACTOR: SVA+cover |
| **接口** | PHY 侧: `xgmii_txp/n[0:0]` x 4 lanes / `xgmii_rxp/n[0:0]` x 4 lanes; CSR 侧: AXI4-Lite slave; 中断: `mac_irq_o`; 用户侧: AXI-Stream TX/RX |
| **SVA 需求** | (1) 所有模块实例化端口连通性; (2) pcs_ready→数据路径有效时序; (3) 中断聚合 OR 逻辑正确; (4) CSR 总线跨模块地址无冲突 |
| **输入** | 全部已完成 RTL 文件, `rtl/top/mac_10g_top.sv` 骨架, `rtl/mac/mac_10g_top.sv` |
| **输出** | `rtl/top/mac_10g_top.sv` (完整版) |
| **依赖** | WBS-5.4 (pcs_pma_wrapper) + WBS-5.5 (phy_adapt_10g) + Part C 全部 |
| **估计工时** | 4 天 |
| **验收标准** | 全模块实例化无 Error; AXI4-Lite 全地址可访问; 全链路环回数据一致性; 集成 TB ≥4 TC PASS |
| **责任人** | Dev |

### 6.2 WBS-5.10 Vivado 综合 + 时序收敛 (WBS-5-D.2)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 5-D.2 |
| **任务描述** | Vivado 2020.2 综合/实现/时序收敛，目标器件 xczu15eg-ffvb1156-2-i |
| **子任务** | (1) 编写 `synth/run_vivado.tcl`（全流程：read_verilog→synth_design→opt_design→place_design→route_design→report_timing）; (2) 创建完整约束 `constraints/mac_10g.xdc`（时钟、IO、CDC、false_path）; (3) 修复综合 Warning/Error; (4) 关键路径时序优化（目标 clk=322MHz, period=3.1ns）; (5) 资源利用率报告 |
| **约束清单** | create_clock (xgmii/pcs/s_axi)、set_clock_groups -asynchronous (5 域)、set_input_delay/set_output_delay (XGMII IO)、BUFG_GT + ASYNC_REG、CDC set_max_delay -datapath_only |
| **验收标准** | 综合 0 Error; WNS ≥ 0ns; WHS ≥ 0ns; 资源利用率 < 80% |
| **依赖** | WBS-5.9 (顶层 RTL 完整) |
| **估计工时** | 5 天 |
| **责任人** | Dev + PE |

### 6.3 WBS-5.11 CDC 验证与约束 (WBS-5-D.3)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 5-D.3 |
| **任务描述** | Vivado report_cdc 生成 CDC 报告，验证全部 CDC 路径已正确同步 |
| **子任务** | (1) 运行 report_cdc -details; (2) 审查未同步路径并分配同步方法; (3) 写入 `constraints/cdc_timing.xdc`; (4) 输出 CDC 报告文档 |
| **验收标准** | CDC 报告 0 unsynchronized paths; 所有多比特 CDC 识别并标注 handshake/fifo 同步; 文档化 |
| **依赖** | WBS-5.10 (综合通过) |
| **估计工时** | 2 天 |
| **责任人** | SEC-01 |

### 6.4 WBS-5.12 代码覆盖率量化验证 (WBS-5-D.4)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 5-D.4 |
| **任务描述** | XSim 覆盖率收集：行覆盖率 ≥ 95%、分支覆盖率 ≥ 95%、FSM 覆盖率 = 100% |
| **子任务** | (1) 在 `run_xsim_tdd.py` 增加 `xelab -coverage all` + `xcrg` 指令; (2) 全量回归收集覆盖率; (3) 生成覆盖率报告; (4) 未覆盖分支根因分析及 TB 补充 |
| **验收标准** | 行覆盖 ≥ 95%, 分支覆盖 ≥ 95%, FSM 覆盖 = 100% |
| **依赖** | Part A/B/C 模块 TB 完成 |
| **估计工时** | 2 天 |
| **责任人** | VER-01 |

---

## 7. Part E: 文档与遗留项详细 WBS

### 7.1 WBS-5.13 用户手册 (WBS-5-E.1)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 5-E.1 |
| **任务描述** | 编写 MAC_10G IP 用户手册，含：概述/架构/接口信号/寄存器映射/配置流程/典型用例/FAQ |
| **参考** | Mac_1G User_Manual 结构、DD 全部章节、CSR 寄存器映射表（DD §5.5） |
| **输出** | `docs/User_Manual.md` |
| **依赖** | CSR 结构稳定（DD §5.5 已完善） |
| **估计工时** | 3 天 |
| **责任人** | DOC-01 |

### 7.2 WBS-5.14 集成手册 (WBS-5-E.2)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 5-E.2 |
| **任务描述** | 编写集成手册：IP 实例化模板、时钟/复位连接图、约束文件说明、Vivado 工程创建步骤、调试指南 |
| **参考** | mac_10g_top 实例化接口、pma_gtys_wrapper GTY 配置、XDC 约束文件 |
| **输出** | `docs/Integration_Guide.md` |
| **依赖** | WBS-5.9 (顶层接口稳定) + WBS-5.10 (综合 Tcl 脚本就绪) |
| **估计工时** | 2.5 天 |
| **责任人** | DOC-01 |

### 7.3 WBS-5.15 遗留 Issue 收割 + MIN-DEC-02 (WBS-5-E.3)

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 5-E.3 |
| **任务描述** | 逐条评估 Issue_Log 中 25 条 Open Issue，关闭已自动解决或不再适用的，标记仍待处理的；完成 MIN-DEC-02（decoder xgmii_valid_o 端口补充 + block_valid_i→rx_valid_i 重命名） |
| **子任务** | (1) MIN-DEC-02 RTL 修改（decoder 增加 xgmii_valid_o 端口，统一命名）; (2) Issue 分类收割（适配 10G 后已解决/不再适用/仍需跟踪）; (3) Issue_Log 统计更新 |
| **输出** | 更新后的 `rtl/pcs/pcs_64b66b_dec.sv`, `docs/Issue_Log.md` |
| **依赖** | 无 |
| **估计工时** | 2 天 |
| **责任人** | DEV-02 / QA-01 |

---

## 8. 批次划分与关键路径

### 8.1 批次划分

| 批次 | 内容 | WBS | 工期 | 并行度 |
|------|------|-----|------|--------|
| **Batch 1** (Week 1) | gearbox + ber_monitor + elastic_buffer (Part A) | 5-A.1~3 | 5 天 | 3 模块可并行 |
| **Batch 2** (Week 2) | pcs_pma_wrapper + phy_adapt_10g (Part B) | 5-B.1~2 | 5 天 | 依赖 Batch 1 接口 |
| **Batch 3** (Week 3) | wdt_hb_monitor + thermal_protect + clock_monitor (Part C) | 5-C.1~3 | 5 天 | 3 模块可并行 |
| **Batch 4** (Week 4) | mac_10g_top 完整集成 + 遗留 Issue 收割 | 5-D.1 + 5-E.3 | 5 天 | 依赖 Batch 2+3 |
| **Batch 5** (Week 5) | Vivado 综合 + 时序收敛 + CDC 验证 + 覆盖率 | 5-D.2~4 | 5 天 | 依赖 Batch 4 |
| **Batch 6** (Week 6) | 用户手册 + 集成手册 + 评审准备 | 5-E.1~2 | 5 天 | 依赖 Batch 5 综合结果 |

### 8.2 关键路径分析

```
Batch 1 (gearbox) ──▶ Batch 2 (pcs_pma_wrapper) ──▶ Batch 4 (mac_10g_top) ──▶ Batch 5 (综合) ──▶ Batch 6 (文档)
       5d                          5d                           4d                    5d                 5d
                                                                                                       
       Batch 1 (ber_monitor) ──▶ Batch 3 (可靠性) ──▶ Batch 4 ──▶ ...                          
       (并行)                      (并行, 无依赖)      (汇合)                                    

关键路径总长: 5 + 5 + 4 + 5 + 5 = 24 工作日 ≈ 5 周
```

**关键路径说明**：
- gearbox 是 pcs_pma_wrapper 的硬依赖（端口定义），pcs_pma_wrapper 是 mac_10g_top 的硬依赖
- 可靠性模块（Batch 3）与 Part B 无依赖，可与 Batch 2 并行，不增加关键路径
- 综合（Batch 5）是整个 Phase 5 的最终验证节点，阻塞文档交付的时序数据
- 总关键路径 24 天 + 1 周 buffer = 6 周计划，含集成 Buffer 合理

### 8.3 评审节点

| 节点 | 时间 | 内容 | 门禁条件 |
|------|------|------|----------|
| **R5-1** | Week 2 末 | PCS 未完成模块 + PCS/PMA 集成评审 | Part A + B 全部模块 TDD 三段 commit + XSim PASS |
| **R5-2** | Week 4 末 | 可靠性 + 顶层集成评审 | Part C + D.1 完成，mac_10g_top 全链路环回 TB PASS |
| **R5-3** | Week 6 末 | Phase 5 最终评审（M5 里程碑） | 综合 WNS≥0 + CDC 报告 0 unsync + 覆盖率≥95% + 文档完整 |

---

## 9. 风险管理表

### 9.1 新增风险

| 编号 | 风险描述 | 类型 | 概率 | 影响 | 缓解措施 | 状态 |
|------|---------|------|------|------|---------|------|
| **RISK-5-01** | gearbox 66:32 非整数比位宽转换逻辑复杂，RX 侧 66 候选偏移验证可能遗漏边界 case | 技术 | M | H | 基于 DD §5 时序波形编写 TB，覆盖 66 偏移全量 + 块边界抖动 scenario；参考 Clause 49 gearbox ratio 经验 | Open |
| **RISK-5-02** | pcs_pma_wrapper 12 模块实例化层次深，信号对齐容易出错（valid 握手链断裂、clk/rst_n 不一致） | 集成 | M | H | DD §9 数据流图逐信号对照；TB 增加断言验证全路径 valid 握手完整性；LL-028 fullchain 集成教训复用 | Open |
| **RISK-5-03** | 322MHz 时序闭合不确定性（PCS 内部逻辑深度 + GTY 对接路径延迟），综合 WNS 可能为负 | 时序 | H | H | 综合→识别关键路径→流水线拆分（LL-NBA-01 NBA 竞争经验）；提前评估 gearbox/elastic_buffer 组合逻辑深度 | Open |
| **RISK-5-04** | 5 个时钟域 CDC 路径复杂，多比特 CDC 遗漏风险（参考 ISS-002 根因） | 安全 | M | H | CDC 策略矩阵（ISS-003 方案逐路径分配同步方法）；Vivado report_cdc 全覆盖验证；复用 cdc_handshake_sync | Open |
| **RISK-5-05** | elastic_buffer ±100ppm 频率偏差仿真需要长时间运行（2^16 周期 x 100ppm ≈ 6.5x10^8 周期），仿真时间成本高 | 验证 | M | M | 缩短窗口参数用于功能验证（如 2^10 周期）；全规模验证用快速频率偏差注入（TB 中动态调整读时钟周期） | Open |
| **RISK-5-06** | phy_adapt_10g XGMII DDR 接口在纯 RTL 仿真中无法建模真实双边沿时序，仅能验证逻辑功能 | 验证 | L | M | 功能验证用手工双边沿仿真（posedge/negedge 数据分离）；时序验证推迟至硬件测试 | Open |
| **RISK-5-07** | mac_10g_top 全链路集成 TB 规模大（20+ 模块），XSim 编译/运行可能超时或内存溢出 | 工具 | M | H | 分批集成（先 PCS-only TB→PCS+PMA TB→全链路 TB）；LL-029 XSim 性能优化经验；-O3 编译选项 | Open |
| **RISK-5-08** | Issue_Log 25 条 Open 中部分为 Phase 1/2 设计阶段预填（ISS-001~015），10G 实际实现已偏离原假设，需逐条重新评估 | 管理 | M | L | WBS-5-E.3 单独安排 2 天 Issue 收割任务；Issue 分类：自动解决/不再适用/仍需跟踪 | Open |

### 9.2 延续自 Phase 4 的遗留风险

| 编号 | 风险描述 | Phase 4 状态 | Phase 5 处理 |
|------|---------|-------------|-------------|
| RISK-4-01 | GTY 硬件验证 | Open → Phase 6 | 综合阶段用 behavioral model，硬件验证推迟至 Phase 6 |
| RISK-4-02 | 322MHz 时序闭合 | Open → Phase 5 | 纳入 RISK-5-03，在综合迭代中处理 |
| RISK-4-04 | MDIO Clause 45 兼容性 | Open → Phase 7 | 推迟至上板验证 |

---

## 10. 质量目标

### 10.1 Done Definition (每个 WBS 模块)

| 维度 | 标准 | 验证方法 |
|------|------|----------|
| **TDD 合规** | RED→GREEN→REFACTOR 三段独立 commit，严禁 mega-commit | `git log --oneline` 逐模块检查 |
| **测试覆盖** | 所有 TC 在 XSim PASS，无 FAIL/SKIP | `run_xsim_tdd.py` 回归脚本 |
| **SVA 覆盖** | 关键属性全覆盖（接口协议/FSM 安全/数据完整性） | SVA 0-failure 断言报告 |
| **代码规范** | SystemVerilog IEEE 1800-2017，always_ff/always_comb 规范使用 | Code Review |
| **文档同步** | MI 编号登记、LL 经验记录、DD 接口表同步 | MI Log / LL Log / DD 更新 |
| **Issue 联动** | 修复的 Issue 在 Issue_Log 中标记 Closed 或 Link 到 commit | Issue_Log.md |

### 10.2 阶段质量门禁 (QG)

| 编号 | 门禁项 | 阈值 | 验证阶段 |
|------|--------|------|----------|
| **QG-01** | 行覆盖率 | ≥ 95% | Batch 5 末 (WBS-5-D.4) |
| **QG-02** | 分支覆盖率 | ≥ 95% | Batch 5 末 |
| **QG-03** | FSM 覆盖率 | = 100% | Batch 5 末 |
| **QG-04** | 综合 Error | 0 | Batch 5 中 (WBS-5-D.2) |
| **QG-05** | 综合 WNS/WHS | ≥ 0ns | Batch 5 末 |
| **QG-06** | CDC unsynchronized paths | 0 | Batch 5 末 (WBS-5-D.3) |
| **QG-07** | Lint / synth_design Error | 0 | Batch 5 中 |
| **QG-08** | TDD commit 合规 | 100% 三段独立 | 每个评审节点 |
| **QG-09** | SVA 0-failure | 全部 PASS | 每个模块 REFACTOR 阶段 |

### 10.3 微改进目标

| MI 编号范围 | MI-029 ~ MI-050 | 预计新增 22 条 |
| LL 编号范围 | LL-031 ~ LL-052 | 预计新增 22 条 |

---

## 11. 监督计划

### 11.1 独立 QA 审计

| 审计点 | 时间 | 审计内容 |
|--------|------|---------|
| **QA-5-1** | 每个 Batch 结束 | 逐模块 TDD commit 合规审计（三段独立 history） |
| **QA-5-2** | R5-1 节点 | Part A+B 模块 SVA 完整性、TB 覆盖率、接口一致性 |
| **QA-5-3** | R5-2 节点 | 全链路集成 TB 回归、Issue 收割审计 |
| **QA-5-4** | R5-3 节点 | 综合报告审计、CDC 报告审计、文档完整性 |

### 11.2 独立 Test 审计

| 审计点 | 时间 | 审计内容 |
|--------|------|---------|
| **TEST-5-1** | 每模块 REFACTOR | TB 用例充分性（正常+异常+边界+随机） |
| **TEST-5-2** | Batch 4 | 全链路集成 TB 场景覆盖（正常帧收发/PAUSE/环回/错误注入/CDC 压力） |

### 11.3 独立 Security 审计

| 审计点 | 时间 | 审计内容 |
|--------|------|---------|
| **SEC-5-1** | Batch 3 完成 | 可靠性模块 failsafe 机制完整性 |
| **SEC-5-2** | Batch 5 完成 | CDC 报告审计（unsynchronized paths、多比特 CDC 同步方法分配） |
| **SEC-5-3** | Batch 5 完成 | 复位树完整性（所有域独立 reset_sync） |

### 11.4 PM 进度跟踪

| 跟踪点 | 时间 | 内容 |
|--------|------|------|
| **PM-5-1** | 每周一 | Sprint 进度更新、风险状态刷新、Issue 状态刷新 |
| **PM-5-2** | 每个里程碑 | 实际 vs 计划工期偏差分析、buffer 消耗状态 |

---

## 12. 文档结构索引

| 文档 | 路径 | 状态 | Phase 5 操作 |
|------|------|------|-------------|
| 开发计划 | `docs/Development_Plan.md` | V1.1 | 追加 Phase 5 实际 vs 计划差异说明 |
| 详细设计 | `docs/Detailed_Design.md` | V0.1 | 同步 Part A/B/C 模块实现细节 + MIN-DEC-01 遗留 DD 修正 |
| Issue Log | `docs/Issue_Log.md` | V1.4 | 收割 25 Open→评估分类 |
| 经验教训库 | `docs/Lessons_Learned.md` | 含 LL-030 | 新增 LL-031~052 |
| 微改进日志 | `docs/Micro_Improvement_Log.md` | 含 MI-028 | 新增 MI-029~050 |
| Phase 4 开发计划 | `docs/Phase4_Development_Plan.md` | V1.0 | 归档（不再修改） |
| Phase 4 审查报告 | `docs/Review_Report_Phase4.md` | V1.0 | 归档（不再修改） |
| **Phase 5 开发计划** | **`docs/Phase5_Development_Plan.md`** | **V1.0** | **本文档** |
| 用户手册 | `docs/User_Manual.md` | 待创建 | WBS-5-E.1 |
| 集成手册 | `docs/Integration_Guide.md` | 待创建 | WBS-5-E.2 |
| CDC 报告 | `docs/CDC_Report_Phase5.md` | 待创建 | WBS-5-D.3 |
| 覆盖率报告 | `docs/Coverage_Report_Phase5.md` | 待创建 | WBS-5-D.4 |
| Phase 5 审查报告 | `docs/Phase5_Review_Report.md` | 待创建 | 阶段末 |

---

## 13. 版本记录

| 日期 | 版本 | 变更说明 | 作者 |
|------|------|---------|------|
| 2026-08-11 | V1.0 | Phase 5 开发计划初始版本，覆盖 5 部分 15 个 WBS、6 批次、8 条风险、9 项质量门禁 | File Agent |

---

> **依据标准**: GJB 2786A-2009 / GJB 438C-2021 / GJB 5000A-2008 ML3 / GJB 546A-2020 / GJB 7400-2011 / IEEE 802.3-2022
>
> **关联文档**:
> - [开发计划 V1.1](C:\work\MAC_10G\docs\Development_Plan.md)
> - [详细设计](C:\work\MAC_10G\docs\Detailed_Design.md)
> - [Phase 4 审查报告](C:\work\MAC_10G\docs\Review_Report_Phase4.md)
> - [Issue Log](C:\work\MAC_10G\docs\Issue_Log.md)
> - [经验教训库](C:\work\MAC_10G\docs\Lessons_Learned.md)
>
> *（Phase 5 计划是动态文档，随开发迭代持续更新。建议每个 Batch 结束后刷新进度与风险状态。）*
