# MAC_10G Phase 4 开发计划

> 版本：V1.0 | 编制日期：2026-08-10 | 编制人：SA | 状态：待评审
>
> 依据文档：Development_Plan.md V1.1, Detailed_Design.md, Phase3_Review_Report.md, Lessons_Learned.md

---

## 1. Phase 4 范围与边界

### 1.1 范围界定

Phase 4 在原始开发计划中定义为"管理子系统（Week 16-18）"，但基于 Phase 3 评审结论及 WBS 实际完成情况，Phase 4 调整为以下三个组成部分：

| 组成部分 | 来源 | 说明 |
|----------|------|------|
| **Part A: PCS 收尾** | Phase 3 审查报告 | 3 项遗留 Minor + WBS-3.3 descrambler（Phase 3"未启动"） |
| **Part B: PMA 层** | 详细设计 §9 | GTY wrapper、复位控制、环回、链路监测，构成 GTY 与 PCS 之间的硬件适配层 |
| **Part C: 管理子系统** | 开发计划 Phase 4 原定义 | CSR 地址映射、Clause 45 MDIO、中断聚合、统计计数器 |

### 1.2 输入

| 输入项 | 路径 | 用途 |
|--------|------|------|
| 开发计划 V1.1 | `docs/Development_Plan.md` | WBS 编号体系、Phase 边界、TDD 流程、质量门禁 |
| 详细设计 | `docs/Detailed_Design.md` | WBS-3.3/4.1-4.4 接口定义、FSM、参数、GTY 配置 |
| Phase 3 审查报告 | `docs/Phase3_Review_Report.md` | 3 项 Minor 遗留项（MIN-3.5-02, MIN-DEC-01, MIN-DEC-02） |
| 经验教训库 | `docs/Lessons_Learned.md` | 风险缓解依据：NBA 竞争（LL-NBA-01）、SVA 误报、mega-commit、XSim 超时 |
| 已完成 RTL | `rtl/pcs/*.sv` | scrambler、block_sync 代码架构参考 |
| 已完成模块接口 | `rtl/pcs/pcs_64b66b_enc.sv` 等 | 上下游接口对齐 |

### 1.3 输出

| 输出项 | 路径 | 说明 |
|--------|------|------|
| descrambler RTL + TB + SVA | `rtl/pcs/pcs_descrambler.sv` | WBS-3.3 |
| PMA 层各模块 RTL | `rtl/pma/*.sv` | WBS-4.1 ~ 4.4 |
| 管理子系统各模块 RTL | `rtl/mgmt/*.sv` | WBS-4.5 ~ 4.9 |
| 集成仿真平台 | `tb/pcs_pma_tb/` | PCS+PMA 环回集成验证 |
| Phase 4 审查报告 | `docs/Phase4_Review_Report.md` | 阶段末 |
| DD 文档同步更新 | `docs/Detailed_Design.md` | DOC-01 处理 3 项 Minor |
| Issue Log 更新 | `docs/Issue_Log.md` | 持续 |
| 微改进日志更新 | `docs/Micro_Improvement_Log.md` | 持续 |

---

## 2. WBS 完整分解

### 2.1 WBS 结构与编号体系

```
Phase 4: PCS 收尾 + PMA 层 + 管理子系统 (计划 5 周, 25 工作日)
├── Part A: PCS 收尾 (Week 1)
│   ├── 4-A.1  Phase 3 遗留 Minor 处理
│   └── 4-A.2  WBS-3.3 pcs_descrambler (补 Phase 3 未启动项)
├── Part B: PMA 层 (Week 2-3)
│   ├── 4-B.1  WBS-4.1 pma_reset_controller
│   ├── 4-B.2  WBS-4.2 pma_gtys_wrapper
│   ├── 4-B.3  WBS-4.3 pma_loopback_mux
│   └── 4-B.4  WBS-4.4 pma_link_monitor
└── Part C: 管理子系统 (Week 3-5)
    ├── 4-C.1  WBS-4.5 pcs_csr_if
    ├── 4-C.2  WBS-4.6 csr_reg_map
    ├── 4-C.3  WBS-4.7 mdio_master_45
    ├── 4-C.4  WBS-4.8 intr_ctrl
    ├── 4-C.5  WBS-4.9 stats_collector
    └── 4-C.6  WBS-4.10 pcs_pma_integration (集成 + 全链路 TB)
```

---

### Part A: PCS 收尾 (Week 1, 5 工作日)

#### 4-A.1 Phase 3 遗留 Minor 处理

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 4-A.1 |
| **任务描述** | 处理 Phase 3 审查报告遗留的 3 项 Minor |
| **子任务** | (1) DOC-01: 同步 DD 中 block_sync FSM 描述 (DD 6 态 vs RTL 7 态, MIN-3.5-02); (2) DOC-01: 同步 DD 中 decoder FSM 描述与流水线实现 (MIN-DEC-01); (3) DEV-02: decoder 增加 xgmii_valid_o 端口 (MIN-DEC-02, 在 PMA 联调阶段处理) |
| **输入** | Phase3_Review_Report.md, Detailed_Design.md, `rtl/pcs/pcs_block_sync.sv`, `rtl/pcs/pcs_64b66b_dec.sv` |
| **输出** | 更新后的 Detailed_Design.md (block_sync/decoder 段), 更新后的 `rtl/pcs/pcs_64b66b_dec.sv` (增加 xgmii_valid_o) |
| **依赖** | 无 |
| **估计工时** | 1.5 天 |
| **验收标准** | DD 中 block_sync FSM 描述与 RTL 一致 (7 态含 BER_INIT)；decoder DD 标注流水线架构；decoder 端口表增加 xgmii_valid_o |
| **责任人** | DOC-01 / DEV-02 |

#### 4-A.2 WBS-3.3 pcs_descrambler

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 4-A.2 (原 WBS-3.3) |
| **模块名称** | `pcs_descrambler` |
| **功能描述** | IEEE 802.3 Clause 49.2.6 自同步解扰器，多项式 G(x)=x^58+x^39+1，与 pcs_scrambler 对称设计。LFSR 由接收到的已加扰数据驱动，58 bit 后自动同步 |
| **设计依据** | Detailed_Design §4（接口信号表、参数、自同步原理均已定义） |
| **参考实现** | `rtl/pcs/pcs_scrambler.sv` (LFSR 结构、并行预测逻辑完全相同) |
| **TDD 流程** | RED: 编写 testbench + SVA → xsim FAIL; GREEN: 实现 RTL → xsim PASS; REFACTOR: 代码清理 + MI 登记 |
| **接口** | `clk/rst_n` / `block_i[65:0]/valid_i/bypass_i` → `block_o[65:0]/valid_o` |
| **关键参数** | `LFSR_WIDTH=58`, `DESCRAMBLE_WIDTH=64` |
| **SVA 需求** | (1) bypass_i=1 → block_o == block_i; (2) 同步头 bit[1:0] 直通不参与 XOR; (3) 加扰→解扰往返数据一致性 (与 scrambler 联测) |
| **输入** | DD §4, `pcs_scrambler.sv` |
| **输出** | `rtl/pcs/pcs_descrambler.sv`, `tb/pcs_descrambler_tb/` (含 SVA) |
| **依赖** | 无 (与 scrambler 对称，但独立开发) |
| **估计工时** | 3.5 天 |
| **验收标准** | RED/GREEN/REFACTOR 三段独立 commit, XSim 回归 PASS, 往返加扰→解扰数据一致性 PASS, SVA 全通过 |
| **责任人** | Dev |

---

### Part B: PMA 层 (Week 2-3, 10 工作日)

#### 4-B.1 WBS-4.1 pma_reset_controller

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 4-B.1 |
| **模块名称** | `pma_reset_controller` |
| **功能描述** | GTY 收发器复位序列控制 FSM，实现 DD §9.5 定义的 6 态复位序列：IDLE→WAIT_PLL→PMA_RST→PCS_RST→WAIT_SYNC→READY |
| **设计依据** | DD §9.5 PCS 复位序列 FSM, Xilinx UG578 GTY Reset 章节 |
| **FSM 状态** | IDLE / WAIT_PLL / PMA_RST / PCS_RST / WAIT_SYNC / READY (6 态) |
| **接口** | 输入: `clk/rst_n/gt_pll_locked/tx_resetdone/rx_resetdone/tx_userrdy_done/rx_userrdy_done/block_lock`; 输出: `tx_reset/rx_reset/tx_userrdy/rx_userrdy/pcs_ready` |
| **关键时序** | WAIT_PLL 超时 1ms; PMA_RST 脉冲 32 周期; WAIT_SYNC 超时可从 CSR 配置 |
| **输入** | DD §9.5, UG578 GTY Reset, `pcs_scrambler.sv` (复位编码风格参考) |
| **输出** | `rtl/pma/pma_reset_controller.sv`, `tb/pma_reset_controller_tb/` |
| **依赖** | 无 |
| **估计工时** | 2.5 天 |
| **验收标准** | 全部 6 态复位序列仿真 PASS, 超时机制功能正确, 失锁→重同步循环验证 |
| **责任人** | Dev |

#### 4-B.2 WBS-4.2 pma_gtys_wrapper

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 4-B.2 |
| **模块名称** | `pma_gtys_wrapper` |
| **功能描述** | 封装 Xilinx GTYE4_CHANNEL primitive，提供 32-bit @322.265625MHz 并行接口。负责 GTY 配置属性设置、参考时钟 BUFG_GT、复位信号路由、BUFG_GT 时钟分发 |
| **设计依据** | DD §9.6 GTY Transceiver 接口适配, UG578 GTYE4_CHANNEL |
| **GTY 关键配置** | 线速率 10.3125Gbps, 参考时钟 322.265625MHz (QPLL), 内部位宽 32-bit, 编码模式 RAW (64B/66B 由自研 RTL 实现), 8B/10B 旁路 |
| **接口** | GTY Primitive: TXDATA/RXDATA/TXCHARISK/RXCHARISK/LOOPBACK/GTREFCLK/TXP/TXN/RXP/RXN 等; 用户侧: `tx_data_i[31:0]/tx_valid_i`, `rx_data_o[31:0]/rx_valid_o`, 控制/状态信号 |
| **关键约束** | BUFG_GT 实例化, TXOUTCLK/RXOUTCLK 经 BUFG_GT 后驱动 pcs_clk, ASYNC_REG 属性标注 |
| **输入** | DD §9.6, UG578, `pma_reset_controller` 接口 |
| **输出** | `rtl/pma/pma_gtys_wrapper.sv`, `rtl/pma/pma_gtys_wrapper.xdc` (时钟约束) |
| **依赖** | WBS-4.1 (需复位控制器接口定义) |
| **估计工时** | 3 天 |
| **验收标准** | GTY primitive 综合无 Error, XDC 约束完整 (create_clock + BUFG_GT + ASYNC_REG), GTY 仿真模型可正确收发 PRBS 码型 |
| **责任人** | Dev + PE |

#### 4-B.3 WBS-4.3 pma_loopback_mux

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 4-B.3 |
| **模块名称** | `pma_loopback_mux` |
| **功能描述** | 环回模式多路选择器，支持 4 种环回模式：正常模式 / PCS 近端环回 (TX编码后 → RX解码前) / PCS 远端环回 (TX加扰后 → RX解扰前) / GTY 内部环回 (LOOPBACK[2:0]) |
| **设计依据** | DD §9.7 设计要点 3 |
| **环回路径** | MUX 插入点: (1) PCS 近端: encoder block_o → decoder block_i; (2) PCS 远端: scrambler block_o → gearbox rx_data_i after offset; (3) GTY 内部: LOOPBACK 端口直接配置 |
| **接口** | `mode_i[1:0]` (CSR配置), 多路 `data_i` / `data_o` 端口对接各 PCS 子模块 |
| **输入** | DD §9.7, PCS 子模块接口信号 |
| **输出** | `rtl/pma/pma_loopback_mux.sv`, `tb/pma_loopback_mux_tb/` |
| **依赖** | PCS 子模块接口稳定 (从已完成 RTL 中提取) |
| **估计工时** | 1.5 天 |
| **验收标准** | 4 种模式切换无毛刺, TB 覆盖所有环回路径数据校验 |
| **责任人** | Dev |

#### 4-B.4 WBS-4.4 pma_link_monitor

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 4-B.4 |
| **模块名称** | `pma_link_monitor` |
| **功能描述** | 监测 GTY 链路状态信号，生成综合链路状态指示 (link_up/link_down)，统计误码率和失锁次数 |
| **设计依据** | GTY 状态信号: rx_start_seq/rx_data_valid/rx_ctrl/block_lock/hi_ber |
| **监测项** | (1) 链路建立: gt_pll_locked AND block_lock → link_up; (2) 链路中断: block_lock 丢失或 hi_ber 持续 > 阈值 → link_down; (3) 误码统计: hi_ber 脉冲计数 |
| **接口** | 输入: `clk/rst_n/pll_locked/block_lock/hi_ber/rx_valid`; 输出: `link_up/link_down_pulse/ber_err_cnt[31:0]/lock_loss_cnt[15:0]` |
| **输入** | DD §6-8 (ber_monitor, block_sync 接口), GTY status signals |
| **输出** | `rtl/pma/pma_link_monitor.sv`, `tb/pma_link_monitor_tb/` |
| **依赖** | WBS-4.2 (GTY wrapper 状态信号接口) |
| **估计工时** | 2 天 |
| **验收标准** | link_up/link_down 时序正确, 误码计数准确, TB 注入故障验证恢复 |
| **责任人** | Dev |

---

### Part C: 管理子系统 (Week 3-5, 15 工作日)

#### 4-C.1 WBS-4.5 pcs_csr_if

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 4-C.1 |
| **模块名称** | `pcs_csr_if` |
| **功能描述** | PCS/PMA 配置与状态寄存器聚合接口。将各子模块的控制/状态寄存器汇集，提供统一的 AXI-Lite 从接口供管理子系统访问 |
| **设计依据** | DD §9 公共模块 (pcs_csr_if 为 wrapper 共享模块) |
| **寄存器分类** | (1) 控制类: loopback_mode, bypass, tx_enable; (2) 状态类: link_up, block_lock, hi_ber, pcs_ready; (3) 统计类: ber_err_cnt, lock_loss_cnt |
| **接口** | AXI-Lite Slave: `s_axi_aclk/s_axi_aresetn/s_axi_aw*` (完整 5 通道), 寄存器侧: 各子模块接线 |
| **AXI-Lite 特性** | 32-bit 数据总线, 单拍读写, AW/AR channel 独立, Ready/Valid 握手 |
| **输入** | PCS/PMA 子模块状态信号, AXI-Lite 协议规范 |
| **输出** | `rtl/mgmt/pcs_csr_if.sv` |
| **依赖** | Part B PMA 模块接口稳定 (可先定义寄存器映射表，RTL 后期对接) |
| **估计工时** | 3 天 |
| **验收标准** | AXI-Lite 读写所有寄存器正确, 地址映射与 CSR Map 文档一致 |
| **责任人** | Dev |

#### 4-C.2 WBS-4.6 csr_reg_map

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 4-C.2 |
| **模块名称** | `csr_reg_map` |
| **功能描述** | Phase 4 统一 CSR 地址映射表，定义管理子系统所有可寻址寄存器的偏移、位定义、访问权限和默认值。作为 pcs_csr_if 及后续 MAC 层 CSR 的地址规范 |
| **设计依据** | Dev Plan §4 (管理子系统设计), DD §9 CSR 相关需求 |
| **CSR 分区** | (1) 0x000~0x0FF: PCS 通用控制/状态; (2) 0x100~0x1FF: PMA/GTY 控制/状态; (3) 0x200~0x2FF: MDIO 控制; (4) 0x300~0x3FF: 中断控制; (5) 0x400~0x5FF: 统计计数器 |
| **输出** | `docs/CSR_Register_Map.md` (寄存器详细定义表) |
| **依赖** | 无 (可独立先行定义) |
| **估计工时** | 1.5 天 |
| **验收标准** | 寄存器映射表完整 (每寄存器含偏移/位宽/访问权限/复位值/描述), 通过设计评审 |
| **责任人** | SA |

#### 4-C.3 WBS-4.7 mdio_master_45

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 4-C.3 |
| **模块名称** | `mdio_master_45` |
| **功能描述** | IEEE 802.3 Clause 45 MDIO 主控，支持 64-bit 间接访问帧格式 (DEVAD + Address 两级寻址)，可配置为 Clause 22 or Clause 45 模式 |
| **设计依据** | LL-10G-10/11/12 (Clause 45 MDIO 复杂度预判), IEEE 802.3 Clause 45 |
| **Clause 45 帧格式** | ST(2b'00) + OP(2b) + PHYADR(5b) + DEVAD(5b) + TA(2b) + ADDR/DATA(16b) |
| **关键参数** | `MDC_DIV_RATIO` 可配置 (支持 Clause 22 的 ~2.5MHz 和 Clause 45 的 ~12.5MHz) |
| **FSM** | IDLE → PREAMBLE → ST+OP → PHYADR+DEVAD → TA → ADDR/DATA → IDLE |
| **接口** | 控制侧: `cmd_valid/op[1:0]/phy_addr[4:0]/devad[4:0]/reg_addr[15:0]/wr_data[15:0]`; MDIO 侧: `mdc_o/mdio_io` (三态); 响应侧: `done_o/rd_data[15:0]/err_o` |
| **输入** | LL-10G-10/11/12, IEEE 802.3 Clause 45 §45.3, MAC_1G mdio_master (Clause 22 参考) |
| **输出** | `rtl/mgmt/mdio_master_45.sv`, `tb/mdio_master_45_tb/` |
| **依赖** | 无 |
| **估计工时** | 3.5 天 |
| **验收标准** | Clause 22/45 双模式读写正确, 地址/数据/TA 时序符合 IEEE 802.3, MDIO 三态驱动正确 |
| **责任人** | Dev |

#### 4-C.4 WBS-4.8 intr_ctrl

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 4-C.4 |
| **模块名称** | `intr_ctrl` |
| **功能描述** | 中断聚合控制器，收集 PCS、PMA、MDIO、统计模块的中断源，聚合为单一中断输出 (intr_out)。支持中断使能、状态、清除寄存器 |
| **设计依据** | Dev Plan §4 管理子系统 (中断子模块) |
| **中断源** | (1) link_up/link_down 状态变化; (2) hi_ber 告警; (3) block_lock 变化; (4) MDIO 操作完成/错误; (5) 统计计数器溢出; (6) PCS 复位序列完成 |
| **寄存器** | `INTR_STATUS[31:0]` (只读-脉冲清除) / `INTR_ENABLE[31:0]` (RW) / `INTR_SET[31:0]` (WO, 测试用) / `INTR_CLEAR[31:0]` (WO) |
| **接口** | 输入: 32 个中断源 `intr_src_i[31:0]`; 输出: `intr_out` (电平输出 = OR(STATUS & ENABLE)) |
| **输入** | Dev Plan §4, PCS/PMA/MDIO 中断源定义 |
| **输出** | `rtl/mgmt/intr_ctrl.sv`, `tb/intr_ctrl_tb/` |
| **依赖** | WBS-4.5 (CSR if 接口), 各模块中断源定义 |
| **估计工时** | 2 天 |
| **验收标准** | 中断使能/屏蔽正确, 边沿→脉冲状态寄存器, 清除后中断输出解除 |
| **责任人** | Dev |

#### 4-C.5 WBS-4.9 stats_collector

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 4-C.5 |
| **模块名称** | `stats_collector` |
| **功能描述** | 64-bit 统计计数器模块，收集 PCS/PMA 层统计信息 (RX 总块数/有效块数/无效块数/HiBER 告警次数/失锁次数/复位次数)，提供原子读取机制 (先锁存再读) |
| **设计依据** | Dev Plan §4 管理子系统 (统计子模块), IEEE 802.3 Clause 30 MIB |
| **计数器列表** | (1) `rx_block_cnt[63:0]`; (2) `rx_valid_block_cnt[63:0]`; (3) `rx_invalid_block_cnt[63:0]`; (4) `hi_ber_cnt[63:0]`; (5) `lock_loss_cnt[63:0]`; (6) `reset_cnt[31:0]`; (7) `link_up_duration[63:0]` (单位: pcs_clk 周期); (8) `rx_total_bytes[63:0]` |
| **原子读取** | 每次 CSR 读触发 `capture` 信号 → 全部 64-bit 计数器锁存到影子寄存器 → 软件分次读出高/低 32-bit 时值不变 |
| **接口** | 输入: 各统计事件脉冲; 输出: 影子寄存器总线 (通过 pcs_csr_if 访问) |
| **输入** | Dev Plan §4, PCS/PMA 统计事件源 |
| **输出** | `rtl/mgmt/stats_collector.sv`, `tb/stats_collector_tb/` |
| **依赖** | WBS-4.1-4.4 (PMA 统计事件源) |
| **估计工时** | 2.5 天 |
| **验收标准** | 64-bit 累加无溢出错误, 原子读取锁定机制正确, 上溢告警输出 |
| **责任人** | Dev |

#### 4-C.6 WBS-4.10 pcs_pma_integration

| 属性 | 内容 |
|------|------|
| **WBS 编号** | 4-C.6 |
| **模块名称** | `pcs_pma_integration` (集成验证平台) |
| **功能描述** | 集成全部 PCS (enc/dec/scrambler/descrambler/gearbox/block_sync/ber_monitor/elastic_buffer) + PMA (reset_controller/gtys_wrapper/loopback_mux/link_monitor) + 管理子系统 (csr_if/intr_ctrl/stats_collector/mdio_master)，搭建全链路环回集成 TB |
| **设计依据** | DD §9 pcs_pma_wrapper 顶层架构图 |
| **集成 TB 场景** | (1) PCS 近端环回: 全 TX→RX 数据路径环回, PRBS 码型测试; (2) PCS 远端环回: 加扰后环回; (3) 复位序列完整流程; (4) 块同步锁定/失锁/恢复; (5) BER 监测阈值告警链路; (6) 管理子系统 CSR 读写 + 中断 |
| **输入** | 全部 Phase 3/4 模块 RTL |
| **输出** | `tb/pcs_pma_tb/` (集成 testbench), `tb/pcs_pma_tb/test_prbs.py` 等测试脚本 |
| **依赖** | WBS-4.1 ~ 4.9 全部完成 |
| **估计工时** | 4 天 |
| **验收标准** | 全链路环回数据完整性 100%, 全部 6 个集成场景 XSim PASS, CSR 读写全寄存器验证通过 |
| **责任人** | Dev + TE |

---

## 3. 关键路径分析

### 3.1 依赖网络

```
                    ┌─────────────────────────────┐
                    │     4-A.1 遗留 Minor 处理     │ (1.5d)
                    │    (无依赖, 立即启动)         │
                    └─────────────────────────────┘
                    ┌─────────────────────────────┐
                    │     4-A.2 descrambler        │ (3.5d)
                    │    (无依赖, 并行启动)         │
                    └─────────────────────────────┘
                              │
                    ┌─────────┴──────────┐
                    ▼                    ▼
          ┌──────────────────┐  ┌──────────────────┐
          │ 4-B.1 reset_ctrl  │  │ 4-C.2 csr_reg_map │
          │    (2.5d)         │  │    (1.5d, 先行)    │
          └────────┬─────────┘  └─────────┬──────────┘
                   │                      │
                   ▼                      │
          ┌──────────────────┐            │
          │ 4-B.2 gtys_wrapper│ (3d)       │
          └──┬───────────┬───┘            │
             │           │                │
             ▼           ▼                │
    ┌──────────┐  ┌──────────┐           │
    │4-B.3     │  │4-B.4     │           │
    │loopback  │  │link_mon  │           │
    │ (1.5d)   │  │ (2d)     │           │
    └────┬─────┘  └────┬─────┘           │
         │             │                  │
         └──────┬──────┘                  │
                │                         │
                ▼                         ▼
        ┌──────────────────┐    ┌──────────────────┐
        │ 4-C.1 pcs_csr_if  │    │ 4-C.3 mdio_master │
        │    (3d)           │    │     (3.5d)        │
        └────────┬─────────┘    └─────────┬──────────┘
                 │                        │
                 ▼                        │
        ┌──────────────────┐              │
        │ 4-C.4 intr_ctrl   │ (2d)         │
        └────────┬─────────┘              │
                 │                        │
                 ▼                        │
        ┌──────────────────┐              │
        │ 4-C.5 stats_col   │ (2.5d)       │
        └────────┬─────────┘              │
                 │                        │
                 └───────────┬────────────┘
                             ▼
                  ┌──────────────────┐
                  │ 4-C.6 集成与验证  │ (4d)
                  └──────────────────┘
```

### 3.2 关键路径

**最长串行链**: 4-A.2 (3.5d) → 4-B.1 (2.5d) → 4-B.2 (3d) → 4-B.4 (2d) → 4-C.1 (3d) → 4-C.4 (2d) → 4-C.5 (2.5d) → 4-C.6 (4d) = **22.5 天**

**次关键链**: 4-C.2 (1.5d, 可提前) → 4-C.3 (3.5d, 与 B 并行) → 聚合到 4-C.6 = **12.5 天** (非瓶颈)

**关键路径判定**: 关键路径为 PMA 层 → CSR/管理 → 集成 这条线，总工期 22.5 天。考虑到缓冲和阻塞，计划按 25 天排期。

### 3.3 可并行化的路径

| 并行对 | 说明 |
|--------|------|
| 4-A.1 + 4-A.2 | 遗留 Minor 处理与 descrambler 无依赖，可并行 |
| 4-B.3 + 4-B.4 | loopback_mux 和 link_monitor 共享 gtys_wrapper 接口但彼此独立 |
| 4-C.2 + 4-B.1/4-B.2 | csr_reg_map 纯文档任务，可与 PMA 开发完全并行 |
| 4-C.3 + 4-B/4-C.2 | mdio_master 独立于 PMA，可与 PMA 并行 |
| 4-C.3 + 4-C.4 + 4-C.5 部分 | mdio/intr/stats 模块接口定义后可三路并行开发 |

---

## 4. 批次划分与进度规划

### 4.1 三批次推进

```
Week 1                    Week 2                    Week 3                    Week 4                    Week 5
│                         │                         │                         │                         │
├─ Batch 1 ──────────────┤                         │                         │                         │
│ 4-A.1 遗留 Minor (1.5d) │                         │                         │                         │
│ 4-A.2 descrambler (3.5d)│                         │                         │                         │
│ QA ═══ 监督节点 R4-1 ═══┤                         │                         │                         │
│                         ├─ Batch 2 ──────────────┤                         │                         │
│                         │ 4-B.1 reset_ctrl(2.5d) │                         │                         │
│                         │ 4-B.2 gtys_wrapper(3d) │                         │                         │
│                         │ 4-B.3 loopback_mux(1.5d)                         │                         │
│                         │ 4-B.4 link_monitor(2d) │                         │                         │
│                         │      QA ══ R4-2 ═══════┤                         │                         │
│                         │ 4-C.2 csr_reg_map(1.5d)│ (并行)                   │                         │
│                         │ 4-C.3 mdio_master(3.5d)│ (并行启动, 跨到W3)       │                         │
│                         │                        ├─ Batch 3 ───────────────┼─────────────────────────┤
│                         │                        │ 4-C.1 pcs_csr_if (3d)   │                         │
│                         │                        │ 4-C.4 intr_ctrl (2d)    │                         │
│                         │                        │ 4-C.5 stats_col (2.5d) │                         │
│                         │                        │ 4-C.3 mdio 收尾          │                         │
│                         │                        │           QA ══ R4-3 ═══┤                         │
│                         │                        │                         │ 4-C.6 集成验证 (4d)      │
│                         │                        │                         │      QA ══ R4-4 (终审) ──┤
```

### 4.2 里程碑与评审节点

| 节点 | 时间 | 评审类型 | 评审对象 | 通过标准 |
|------|------|---------|---------|---------|
| **R4-1** | Week 1 末 | 代码评审 | Part A 全部: descrambler RTL + Minor 处理 + DD 更新 | descrambler RED/GREEN/REFACTOR 三段 commit 齐全, DD 同步完成, XSim PASS |
| **R4-2** | Week 3 中 | 设计评审 + 代码评审 | Part B 全部: 4 个 PMA 模块 RTL + csr_reg_map | reset 序列仿真 PASS, gtys_wrapper 综合无 Error, XDC 约束完整, CSR Map 评审通过 |
| **R4-3** | Week 4 末 | 代码评审 | Part C: csr_if + intr + stats + mdio (不含集成) | 各模块 TB 全部 PASS, AXI-Lite 读写正确, MDIO Clause 45 帧格式验证 |
| **R4-4** | Week 5 末 | 里程碑评审 (M4) | Phase 4 全部产出物 | 全链路集成 XSim PASS, 全部 QG 门禁绿灯, 无 P0 缺陷, DD 文档同步 |

---

## 5. TDD 流程与代码规范

### 5.1 TDD 强制流程 (每模块)

```
┌──────────────────────────────────────────────────────────────┐
│  RED 阶段                    GREEN 阶段          REFACTOR 阶段│
│                                                               │
│  1. 接口定义评审               4. 实现 RTL         7. 代码清理  │
│  2. 编写 TB + Testcase        5. XSim 运行 → PASS  8. 提取公共 │
│  3. 嵌入 SVA 断言             6. git commit       9. MI 登记   │
│  4. XSim 运行 → FAIL           (含模块名+GREEN)   10.git commit│
│  5. git commit                                        (REFACTOR)│
│     (含模块名+RED)                                          │
└──────────────────────────────────────────────────────────────┘
```

### 5.2 强制规则

1. **三段式独立 commit**: 每模块 3 个独立 commit (RED → GREEN → REFACTOR)，禁止合并
2. **Commit message 格式**: `<type>(<scope>): RED/GREEN/REFACTOR - <描述>`
   - 例: `feat(descrambler): RED - add testbench with SVA for self-sync descrambler`
3. **SVA 嵌入 RTL**: 所有断言直接写在模块 RTL 中，非独立的 assertion 文件
4. **XSim 三命令**: `xvlog *.sv` → `xelab <top> -s <snapshot>` → `xsim <snapshot> -R`
5. **NBA 竞争隔离**: 时序逻辑和数据通路分 always_ff 块，禁止混合 (LL-NBA-01)
6. **SVA 寄存器输出**: 对寄存器输出使用 `|=> $past()` 而非 `|->` (MIN-SVA-01 教训)
7. **禁止 mega-commit**: 单模块绝对不能单 commit 提交全部内容

---

## 6. 风险识别与缓解

### 6.1 风险登记表

| 风险编号 | 类别 | 描述 | 概率 | 影响 | 等级 | 触发条件 | 缓解措施 | 负责人 | 状态 |
|----------|------|------|------|------|------|----------|----------|--------|------|
| **RISK-4-01** | 时序 | GTY wrapper BUFG_GT 时钟分发在 XSim 中行为与硬件不一致，仿真通过但上板失败 | 中 | 高 | **HIGH** | XSim 中 BUFG_GT 为行为模型 | 综合后跑 post-synth 仿真验证时钟路径；增加 GTY 仿真 model (secureip) 的行为验证 | PE | Open |
| **RISK-4-02** | 时序 | 322MHz 下 link_monitor 的 hi_ber 统计计数器组合逻辑深度超标 (LL-10G-04) | 中 | 中 | MED | 综合后 WNS < 0 | 计数器拆流水线 (2 级)；hi_ber 去抖动后计数 | Dev | Open |
| **RISK-4-03** | 过程 | 管理子系统模块 (CSR/中断/统计) 间接口在集成阶段才发现不匹配 | 中 | 中 | MED | 各模块接口独立设计未提前对齐 | csr_reg_map 先行定义 (4-C.2)；4-C.1 开发前完成接口评审会 | SA | Open |
| **RISK-4-04** | 过程 | Clause 45 MDIO 帧格式实现后与 PHY 器件兼容性未验证 | 低 | 高 | MED | PHY 仿真模型未集成 | 参考 IEEE 802.3 Clause 45 Figure 45-15/16/17 标准时序图构造 TB；增加 protocol checker SVA | Dev | Open |
| **RISK-4-05** | 架构 | descrambler LFSR 并行预测逻辑与 scrambler 不一致导致往返测试失败 (LL-NBA-01) | 低 | 高 | MED | 预测矩阵 XOR 网络不同 | scrambler/descrambler 共享 LFSR 预测组合逻辑宏 (参数化模块) | Dev | Open |
| **RISK-4-06** | 验证 | XSim 仿真时间过长 (全链路 TB >10 分钟) 导致 TDD 迭代反馈周期过长 (LL-10G-13) | 高 | 低 | MED | 全链路 TB 规模大 | 模块级 TB 用小规模激励 (256 块)；集成 TB 用 PRBS 短码型 (1024 块)；预留夜间回归 | TE | Open |
| **RISK-4-07** | 文档 | Phase 4 期间 DD 文档同步滞后于 RTL 变更，导致 Phase 4 末文档审计不通过 | 中 | 低 | LOW | DD 未随 RTL 增量更新 | 每 2 天检查 DD 同步状态；R4-1/R4-2/R4-3 每个评审节点强制 DD 对齐 | SA | Open |
| **RISK-4-08** | 过程 | 团队成员并行度不足 (单人串行开发多个模块)，关键路径无压缩空间 | 中 | 中 | MED | 资源约束 | 优先完成关键路径模块，可降配模块 (stats_collector) 延后 | PM | Open |

### 6.2 已从 Lessons Learned 纳入的预防措施

| 教训编号 | 在本计划中的体现 |
|----------|-----------------|
| LL-NBA-01 (NBA 竞争) | TDD §5.2 第 5 条: 时序/组合分离 always_ff; RISK-4-05 共享 LFSR 预测宏 |
| MIN-SVA-01 (SVA 误报) | TDD §5.2 第 6 条: 寄存器输出用 `|=> $past()` |
| LL-VER-01 (SVA 早期介入) | TDD §5.1: RED 阶段即嵌入 SVA 断言 |
| LL-PRO-02 (代码规范) | TDD §5.2: 多驱动纪律、异步复位规范、显式 default |
| LL-10G-04 (322MHz 时序) | RISK-4-02: 流水线化计数器; §2.2 各模块估计工时含流水线设计时间 |
| LL-10G-10/11/12 (MDIO) | WBS-4.7: 全新 Clause 45 FSM + 双协议支持 |
| LL-10G-13/14 (TDD 仿真瓶颈) | RISK-4-06: 模块级小规模激励 + 预留夜间回归 |
| LL-PRO-03 (前期评审不足) | §4.2: 4 个评审节点 + §6.1 RISK-4-03 接口评审 |
| LL-REL-06 (信号死码) | 各模块 SVA 断言输入非恒定值 |
| LL-TIM-04 (组合逻辑深度) | RISK-4-02: 关键计数器拆流水线 |

---

## 7. 独立监督节点

### 7.1 监督节点定义

每个批次完成后由独立监督专家组 (QA/Test/Security/PM) 执行审计，审计人员不直接参与该批次开发。

| 监督节点 | 时机 | 审计内容 | 审计依据 | 审计角色 |
|----------|------|---------|---------|----------|
| **QA-G4-1** | Week 1 末 (Batch 1 完成后) | descrambler commit 历史真实性 (时间戳 vs 工期), SVA 断言有效性, DD 文档同步 | GJB 2786A, TDD 流程 §5.1 | QA + SA |
| **QA-G4-2** | Week 3 中 (Batch 2 完成后) | PMA 模块综合结果 (无 Error), XDC 约束完整性, ASYNC_REG 标注, CSR Map 完整性 | GJB 438C, UG949 | QA + PE |
| **QA-G4-3** | Week 4 末 (Batch 3 开发完成后) | AXI-Lite 协议合规性, 中断聚合逻辑, MDIO Clause 45 帧格式, 64-bit 计数器正确性 | IEEE 802.3 Clause 45, AMBA AXI-Lite spec | QA + TE |
| **QA-G4-4** | Week 5 末 (终审, M4 里程碑) | 全链路集成 TB 覆盖, 质量门禁 (QG-02~12), Phase 4 评审报告 | GJB 2786A/438C/5000A, §8 Done Definition | PM + QM + SA + TE + SecE |

### 7.2 审计检查清单

| 检查项 | QA-G4-1 | QA-G4-2 | QA-G4-3 | QA-G4-4 |
|--------|---------|---------|---------|---------|
| TDD 三段 commit 真实性与时间戳跨度 | ✓ | ✓ | ✓ | — |
| SVA 断言 `assert property` 实例化非仅定义 | ✓ | ✓ | ✓ | — |
| RTL lint 检查 (always_ff 单驱动) | ✓ | ✓ | ✓ | ✓ |
| 综合无 Error/无 critical warning | — | ✓ | — | ✓ |
| ASYNC_REG 属性标注完整 | — | ✓ | ✓ | ✓ |
| XSim 回归全部 PASS (含 waveform 对比) | ✓ | ✓ | ✓ | ✓ |
| DD 文档与 RTL 一致性 | ✓ | ✓ | ✓ | ✓ |
| Issue Log 更新 | ✓ | ✓ | ✓ | ✓ |
| 全链路 TB 覆盖率 ≥ 95% | — | — | — | ✓ |
| P0 缺陷清零 | ✓ | ✓ | ✓ | ✓ |

---

## 8. Phase 4 完成定义 (Done Definition)

Phase 4 被判定为"完成"需同时满足以下所有条件：

### 8.1 开发完成

- [ ] WBS-3.3 descrambler RTL + TB + SVA 交付，TDD 三段 commit 齐全
- [ ] WBS-4.1 ~ 4.4 四个 PMA 模块 RTL + TB + SVA 交付
- [ ] WBS-4.5 ~ 4.9 五个管理子系统模块 RTL + TB 交付
- [ ] WBS-4.10 集成 TB 搭建完成，全链路环回测试通过
- [ ] Phase 3 遗留 3 项 Minor 全部关闭

### 8.2 验证完成

- [ ] 所有模块 XSim 仿真通过率 100%
- [ ] 全链路集成 TB 全部 6 个场景 PASS
- [ ] 代码覆盖率 ≥ 95% (行覆盖)
- [ ] 分支覆盖率 ≥ 95%
- [ ] FSM 覆盖率 = 100% (全部状态可达)
- [ ] SVA 断言 0-failure

### 8.3 评审完成

- [ ] R4-1 / R4-2 / R4-3 / R4-4 (M4) 四次评审全部通过
- [ ] QA-G4-1 ~ QA-G4-4 四次监督审计全部通过
- [ ] P0 缺陷清零
- [ ] P1 缺陷 ≤ 3 个且有整改计划
- [ ] DD 文档与全部 RTL 代码一致

### 8.4 交付物完整

| 交付物 | 状态 |
|--------|------|
| `rtl/pcs/pcs_descrambler.sv` | 待开发 |
| `rtl/pma/pma_reset_controller.sv` | 待开发 |
| `rtl/pma/pma_gtys_wrapper.sv` + `.xdc` | 待开发 |
| `rtl/pma/pma_loopback_mux.sv` | 待开发 |
| `rtl/pma/pma_link_monitor.sv` | 待开发 |
| `rtl/mgmt/pcs_csr_if.sv` | 待开发 |
| `rtl/mgmt/mdio_master_45.sv` | 待开发 |
| `rtl/mgmt/intr_ctrl.sv` | 待开发 |
| `rtl/mgmt/stats_collector.sv` | 待开发 |
| `docs/CSR_Register_Map.md` | 待开发 |
| `docs/Detailed_Design.md` (更新) | 待更新 |
| `docs/Phase4_Review_Report.md` | 待生成 |
| `tb/pcs_pma_tb/` (集成 TB) | 待搭建 |
| Issue Log / MI Log (更新) | 持续更新 |

---

## 9. 资料追溯

| 编号 | 文档 | 版本 | 关联章节 |
|------|------|------|---------|
| REF-1 | Development_Plan.md | V1.1 | §3 WBS 编号体系, §5 Phase 阶段划分, §7 TDD 流程, §10 质量门禁 |
| REF-2 | Detailed_Design.md | — | §3 pcs_scrambler, §4 pcs_descrambler, §5-8 gearbox/block_sync/ber_monitor/elastic_buffer, §9 pcs_pma_wrapper |
| REF-3 | Phase3_Review_Report.md | — | §4 遗留 Minor 项, §6 评审结论 |
| REF-4 | Lessons_Learned.md | — | LL-NBA-01/LL-VER-01/LL-TIM-04/LL-10G-04/10/13 |
| REF-5 | IEEE 802.3-2022 | — | Clause 45 MDIO, Clause 46 XGMII, Clause 49 PCS |
| REF-6 | Xilinx UG578 | 2023.2 | GTYE4_CHANNEL primitive, GTY reset sequence, BUFG_GT |
| REF-7 | Xilinx UG949 | 2023.2 | ASYNC_REG, CDC methodology, timing closure |
| REF-8 | GJB 2786A-2009 | — | 文档基线化、评审制度 |
| REF-9 | GJB 5000A-2008 | — | 过程管理、质量门禁 |

---

## 10. 文档签署

| 角色 | 姓名 | 日期 | 签字 |
|------|------|------|------|
| 编制 (SA) | ________ | ________ | ________ |
| 审核 (QM) | ________ | ________ | ________ |
| 批准 (PM) | ________ | ________ | ________ |

---

> **附录**: 本计划基于 Phase 1-3 开发经验和 Phase 3 审查报告结论编制。关键路径 22.5 天，计划周期 5 周 (25 工作日)。风险缓解措施覆盖了 Lessons Learned 中全部 8 项高关联度教训。每批次完成后设有独立监督节点，确保过程合规和产品质量。
