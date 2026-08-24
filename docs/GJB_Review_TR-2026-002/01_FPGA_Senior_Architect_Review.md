# 国军标GJB FPGA项目评审意见

## 文件1: FPGA高级架构师评审意见 (R1)

| 项目 | 内容 |
|------|------|
| 评审编号 | TR-10G-MAC-2026-002 |
| 评审对象 | 10G MAC IP FPGA完整源代码及文档 |
| 目标器件 | xczu15eg-ffvb1156-2-i (Xilinx Zynq UltraScale+ MPSoC, 工业级) |
| 综合工具 | Vivado 2020.2 |
| 顶层模块 | rtl/top/mac_10g_top.sv (742行, 21个子模块, 5时钟域) |
| 评审角色 | FPGA高级架构师 (R1) |
| 评审日期 | 2026-08-12 |
| 评审依据 | GJB 5000B, GJB 438C, GJB 546A, GJB 7400, GJB 5435 |

---

### 1. 评审范围与依据

#### 1.1 评审范围
本评审覆盖10G MAC IP FPGA实现的架构设计层面,包括:时钟树架构、原语选择(GTYE4/MMCM/BUFG)、分层模块架构、跨时钟域(CDC)拓扑、IP选型决策、可靠性设计(Failsafe三件套)、配置管理及约束文件架构一致性。

#### 1.2 评审依据
- GJB 5000B 软件开发与设计工程
- GJB 438C 软件研制文档要求
- GJB 546A 电子元器件降额准则
- GJB 7400 可靠性设计与评估
- GJB 5435 失效安全设计与监控
- 项目PRD/HLD/DD及Issue_Log/Risk_Management_Table

---

### 2. 评审方法

- **静态审查**: 审查RTL顶层文件 rtl/top/mac_10g_top.sv 及21个子模块实例化关系
- **证据核对**: 比对综合报告 (synth/reports/gjb_review_2026-002/) 与RTL/XDC一致性
- **约束审查**: 检查 constraints/mac_10g.xdc 端口定义、CDC约束、时钟约束完整性
- **配置管理审查**: 检查备份文件残留及双副本问题
- **过程证据审查**: 核对Issue_Log(35条)、Risk_Management_Table(23条)中架构相关条目

---

### 3. 评审发现

#### 3.1 优势

1. **分层架构清晰**: 顶层742行代码实例化21个子模块,采用PMA/PCS/MAC/CDC/AXI清晰分层,模块职责划分合理
2. **时钟域隔离完整**: 5时钟域(xgmii_clk 156.25MHz, pcs_clk 322.266MHz, s_axi_aclk 100MHz, gt_refclk 156.25MHz, gt_rx_clk)每域配置独立reset_sync(共4个)
3. **CDC FIFO深度设计合理**: TX FIFO 8192×72位, RX FIFO 65536×72位, 满足10Gbps线速突发需求
4. **可靠性三件套已部署**: wdt_hb_monitor, thermal_protect, clock_monitor 模块均已实例化

#### 3.2 问题清单

##### Critical级问题

**ARC-C01: GTYE4行为模型导致设计无法上板验证**
- 描述: rtl/pma/pma_gtys_wrapper.sv 为行为模型,未使用真实GTYE4原语,设计无法在目标器件上完成比特流生成与上板验证
- 证据: rtl/pma/pma_gtys_wrapper.sv; 资源利用率极低(CLB LUTs 0.26%, 寄存器0.11%)证实PMA未综合实际GTYE4
- GJB条款: GJB 7400(可靠性设计验证), GJB 5000B(产品集成验证)
- 整改建议: 立即替换为Xilinx GTYE4原语实例化,完成GTY通道配置(参考UG578),重新综合并验证资源利用率符合预期
- 优先级: P0 (阻断性)

**ARC-C02: 5时钟域CDC无ASYNC_REG属性标注**
- 描述: CDC报告显示5个跨时钟域交叉共48个端点,全部标注"No ASYNC_REG",同步器寄存器未做约束标注,存在亚稳态传播风险
- 证据: synth/reports/gjb_review_2026-002/cdc报告; 48个端点(含xgmii_clk↔s_axi_aclk 45端点)均无ASYNC_REG
- GJB条款: GJB 7400(可靠性设计), GJB 5435(失效安全)
- 整改建议: 对所有两级同步器寄存器添加ASYNC_REG=TRUE属性,并在XDC中set_property ASYNC_REG约束,重新生成CDC报告验证
- 优先级: P0 (高可靠性风险)

**ARC-C03: Failsafe三件套输出在顶层未连接**
- 描述: wdt_hb_monitor, thermal_protect, clock_monitor 的告警输出在顶层未连接到任何中断/复位/状态端口,可靠性监控失效
- 证据: rtl/top/mac_10g_top.sv (Failsafe实例化段); mac_irq_o仅连接MAC中断,未含Failsafe告警
- GJB条款: GJB 5435(失效安全设计), GJB 7400(可靠性监控)
- 整改建议: 将Failsafe告警聚合到mac_irq_o或新增failsafe_alert_o端口,并连接至系统复位逻辑
- 优先级: P0 (失效安全设计违背)

##### Major级问题

**ARC-M01: mmcm_cfg模块未交付,clk_gen占位**
- 描述: 时钟生成模块mmcm_cfg未交付,clk_gen为占位实现,实际MMCM原语未配置
- 证据: Issue_Log ISS-019; rtl顶层clk_gen实例化
- GJB条款: GJB 5000B(产品集成), GJB 7400
- 整改建议: 完成MMCM原语实例化,配置5时钟域所需输出频率,更新HLD/DD
- 优先级: P1

**ARC-M02: mac_10g_top.sv双副本配置管理违规**
- 描述: 存在 rtl/top/mac_10g_top.sv (742行当前版) 与 rtl/mac/mac_10g_top.sv (466行旧副本) 两份顶层文件,违反配置管理单一可信源原则
- 证据: rtl/top/mac_10g_top.sv; rtl/mac/mac_10g_top.sv
- GJB条款: GJB 5000B(配置管理), GJB 438C(文档一致性)
- 整改建议: 删除旧副本及4个.sv.bak文件,建立唯一顶层路径,纳入版本控制
- 优先级: P1

**ARC-M03: XDC端口名与RTL严重不匹配**
- 描述: constraints/mac_10g.xdc 引用大量RTL中不存在的端口(m_axis_rx_tuser, s_axis_tx_tuser, mdio_out/mdio_oe/mdio_in, gty_rxp_in[*]等),导致46个Critical Warnings
- 证据: constraints/mac_10g.xdc 第42-43, 52-53, 62, 69-70行; RTL中mdio为inout wire, gty端口为单比特非总线
- GJB条款: GJB 438C(接口设计文档), GJB 5000B
- 整改建议: 全面核对XDC端口名与RTL端口定义,修正所有不匹配项,消除Critical Warnings
- 优先级: P1

**ARC-M04: cdc_timing.xdc与pma_gtys_wrapper.xdc未加载**
- 描述: synth/run_vivado.tcl 未加载 constraints/cdc_timing.xdc 和 rtl/pma/pma_gtys_wrapper.xdc,导致CDC约束与PMA约束未生效
- 证据: synth/run_vivado.tcl; constraints/cdc_timing.xdc存在但未引用
- GJB条款: GJB 5000B(构建配置)
- 整改建议: 在run_vivado.tcl中添加read_xdc语句加载两份约束文件,重新综合验证
- 优先级: P1

##### Minor级问题

**ARC-m01: PCS/PMA自研vs Xilinx IP选型未定**
- 描述: ISS-007显示PCS/PMA自研与Xilinx IP选型未决策,无DAR(Decision Analysis Record)记录
- 证据: Issue_Log ISS-007
- GJB条款: GJB 5000B(决策分析)
- 整改建议: 召开DAR会议,记录选型依据并归档

**ARC-m02: 27份文档未转GJB 438C格式**
- 描述: 项目文档为Markdown格式,未转换为GJB 438C要求的正式交付格式
- 证据: docs/目录27份.md文件
- GJB条款: GJB 438C
- 整改建议: 按GJB 438C模板转换关键文档

##### Observation级问题

**ARC-O01: 备份文件残留影响配置洁净度**
- 描述: 存在 pcs_ber_monitor_20260811_144157_566.sv, pcs_rx_elastic_buffer_20260811_144157_549.sv 及4个.sv.bak文件
- 证据: rtl/pcs/目录
- 整改建议: 清理备份文件,建立定期清理机制

---

### 4. 评审结论

本设计架构分层清晰,CDC FIFO深度设计合理,但存在**3项Critical级阻断性问题**:GTYE4行为模型使设计无法上板验证、5时钟域CDC无ASYNC_REG标注存在亚稳态风险、Failsafe输出未连接违背GJB 5435失效安全要求。同时存在4项Major级配置管理与约束完整性问题。

**综合评定: 不通过**,需完成Critical与Major问题整改后重新评审。

| 问题统计 | 数量 |
|----------|------|
| Critical | 3 |
| Major | 4 |
| Minor | 2 |
| Observation | 1 |

---

### 5. 签署

| 角色 | 姓名 | 签字 | 日期 |
|------|------|------|------|
| FPGA高级架构师(R1) | _________ | _________ | 2026-08-12 |
| 评审组长 | _________ | _________ | 2026-08-12 |
