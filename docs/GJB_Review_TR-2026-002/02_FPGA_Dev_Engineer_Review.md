# R2 FPGA开发工程师评审意见

> **评审编号**：TR-10G-MAC-2026-002
> **评审角色**：R2 FPGA开发工程师
> **评审日期**：2026年8月12日
> **评审对象**：`c:\work\MAC_10G`（10G MAC IP FPGA RTL源代码及约束）
> **文档版本**：V1.0

---

## 1. 评审范围与依据

### 1.1 评审范围

本次评审聚焦 RTL 编码实现质量，覆盖 `rtl/` 下 cdc / interface / mac / mgmt / pcs / pma / top 七个子域共 42 个活跃 `.sv` 文件（约 8316 行），顶层模块 `rtl/top/mac_10g_top.sv`（742 行，21 子模块，5 时钟域），SystemVerilog 包 `rtl/mac/mac_10g_pkg.sv`，以及约束文件 `constraints/mac_10g.xdc`、`cdc_timing.xdc`、`rtl/pma/pma_gtys_wrapper.xdc`。

### 1.2 评审依据

| 标准/规范 | 适用领域 |
|----------|---------|
| GJB 5000B | 工程过程、配置管理、质量保证 |
| GJB 438C | 软件设计文档通用要求 |
| GJB 546A | 电子设备质量保证与可靠性 |
| GJB 7400 | 网络设备可靠性（failsafe 默认使能） |
| IEEE 802.3-2018 Clause 4/46/49 | 10G MAC/PCS 实现合规 |
| Xilinx UG949 / UG903 | RTL 编码与约束方法论 |

---

## 2. 评审方法

采用静态分析+代码走查相结合的方法：

1. **综合静态分析**：复核 Vivado 2020.2 综合日志（46 Critical Warnings / 101 Warnings / 0 Errors，WNS=1.233ns，WHS=0.077ns）及方法论报告（83 违例）。
2. **代码走查**：逐模块审查 RTL 编码规范、FSM 设计、复位策略、多驱动、流水线、SystemVerilog 包/参数使用。
3. **CDC 审查**：核查 5 跨时钟域、48 端点（全部 No ASYNC_REG）、组合逻辑环（2 处 LUTLP-1）与时序环路（19 处）。
4. **配置管理核查**：检查同名模块、备份文件、时间戳副本残留。

---

## 3. 评审发现

### 3.1 优势

- **架构分层清晰**：cdc/interface/mac/mgmt/pcs/pma/top 七子域划分合理，模块职责单一，符合 GJB 5000B 工程化要求。
- **SystemVerilog 规范应用**：采用 `mac_10g_pkg.sv` 集中定义参数与类型，`import` 引入，避免魔法数字散布。
- **TDD 痕迹可见**：顶层及关键模块内嵌 SVA 断言与 cover 属性（如 `a_tx_fifo_no_ovf`），回归可追溯。
- **Failsafe 三件套齐备**：wdt_hb_monitor / thermal_protect / clock_monitor 已实例化，体现 GJB 7400 可靠性设计意识。
- **时序裕量尚可**：WNS=1.233ns 在 156.25/322.266 MHz 域下为正，初步满足时序收敛门槛。

### 3.2 问题清单

#### Critical 级

| 编号 | 描述 | 证据 | GJB条款 | 整改建议 | 优先级 |
|------|------|------|--------|---------|--------|
| DEV-C01 | **顶层模块同名双副本致 module 重定义**：`rtl/top/mac_10g_top.sv`（742行活跃版）与 `rtl/mac/mac_10g_top.sv`（466行旧副本）同名并存，综合触发 CRITICAL WARNING [Synth 8-2490]，可能导致综合器选用错误版本 | `rtl/top/mac_10g_top.sv:33` / `rtl/mac/mac_10g_top.sv` | GJB 5000B CM/配置管理；GJB 438C | 删除 `rtl/mac/mac_10g_top.sv` 旧副本，统一归档至版本库基线，综合脚本中 filelist 仅保留活跃路径 | P0 |
| DEV-C02 | **组合逻辑环**：TX 路径 `mac_tx_axis_tvalid = !tx_fifo_empty` 与 `tx_fifo_rd_en = mac_tx_axis_tready && !tx_fifo_empty` 形成 empty/full 与 valid/ready 组合反馈，综合报 LUTLP-1（26 LUTs） | `rtl/top/mac_10g_top.sv:218,220` | GJB 546A 可靠性；UG949 | 将 FIFO empty 状态寄存一拍，或采用 ready/valid 标准握手中断反馈环 | P0 |
| DEV-C03 | **CDC 端点全部缺失 ASYNC_REG**：5 跨时钟域 48 端点均为 No ASYNC_REG，同步寄存器未约束，存在亚稳态传播风险 | 综合方法论报告 CDC 段 | GJB 546A；UG949 | 对所有 CDC 同步链第一级寄存器加 `(* ASYNC_REG = "TRUE" *)` 并在 XDC 中 `set_property ASYNC_REG` | P0 |

#### Major 级

| 编号 | 描述 | 证据 | GJB条款 | 整改建议 | 优先级 |
|------|------|------|--------|---------|--------|
| DEV-M01 | **备份/时间戳副本残留违反 CM**：`.sv.bak`（crc32_gen_10g_20260808_174025_330.sv.bak、vlan_tag_10g_20260808_214829_806.sv.bak 等 4 个）及时间戳副本（pcs_ber_monitor_20260811_144157_566.sv、pcs_rx_elastic_buffer_20260811_144157_549.sv）残留于源码树，综合日志第 23-24 行触发 module 重定义 CRITICAL WARNING | `rtl/mac/*.sv.bak` / `rtl/pcs/*_20260811_*.sv` | GJB 5000B CM | 删除所有 `.bak` 与时间戳副本，统一由版本库管理历史，禁止文件系统级备份入库 | P1 |
| DEV-M02 | **复位风格不统一**：735 寄存器带 CE+异步 Reset、18 带异步 Set、3 带同步 Reset，异步/同步混用，违反单一复位策略 | 综合资源报告复位统计 | GJB 546A；UG949 | 全局统一为异步复位同步释放（经 reset_sync），消除 3 处同步 Reset 分支 | P1 |
| DEV-M03 | **Failsafe 三件套输出未连接**：wdt_hb_monitor / thermal_protect / clock_monitor 输出端口未接到顶层输出，安全事件无法上送 | `rtl/top/mac_10g_top.sv` 实例化段 | GJB 7400；GJB 546A | 将三模块告警输出聚合到 intr_ctrl 或独立状态输出端口，确保可观测 | P1 |
| DEV-M04 | **XDC 端口名与 RTL 不匹配**：XDC 中 `m_axis_rx_tuser`/`s_axis_tx_tuser` RTL 无此端口；`mdio_out/mdio_oe/mdio_in` RTL 为 `inout wire mdio`；`gty_rxp_in[*]/gty_txn_out[*]` RTL 为单比特 `gty_rxp/gty_txn` | `constraints/mac_10g.xdc` vs `rtl/top/mac_10g_top.sv:33+` | GJB 438C；UG903 | 同步 XDC 端口名与 RTL 一致，删除/补全 tuser，MDIO 改为三态约束，GTY 总线位宽对齐 | P1 |
| DEV-M05 | **XDC 方向约束错误**：对输出端口 `m_axis_rx_tdata` 用 `set_input_delay`，对输入端口 `s_axis_tx_tdata` 用 `set_output_delay`，方向颠倒 | `constraints/mac_10g.xdc` | UG903 | 纠正 IO 延迟约束方向 | P1 |
| DEV-M06 | **cdc_timing.xdc / pma_gtys_wrapper.xdc 未加载**：两约束文件未纳入综合脚本 filelist，CDC 与 PMA 时序约束实际未生效 | 综合脚本 / `rtl/pma/pma_gtys_wrapper.xdc` | UG903；GJB 438C | 在综合/实现流程中 `read_xdc` 加载全部约束文件 | P1 |
| DEV-M07 | **PMA 为行为模型非 GTYE4 原语**：`rtl/pma/pma_gtys_wrapper.sv` 为行为模型，未使用 GTYE4 原语，硅前不可综合、无法真实评估时序与链路 | `rtl/pma/pma_gtys_wrapper.sv` | GJB 546A；GJB 7400 | 提供基于 GTYE4 原语的可综合版本，行为模型仅用于仿真并明确标注 | P1 |

#### Minor 级

| 编号 | 描述 | 证据 | GJB条款 | 整改建议 | 优先级 |
|------|------|------|--------|---------|--------|
| DEV-m01 | **方法论 83 违例**：TIMING-10/18/23/24 大量违例，反映 CDC 约束与 false_path/multicycle_path 配置不完整 | 方法论报告 | UG949 | 补全 CDC 约束，逐项关闭方法论违例 | P2 |
| DEV-m02 | **BRAM 占比偏高**：BRAM 17.20% 而 LUT 0.26%/Register 0.11%，BRAM 与逻辑资源比例异常，疑似弹性缓冲/统计 FIFO 实现需复核 | 综合资源报告 | GJB 546A | 复核 BRAM 用途与深度配置 | P2 |

#### Observation 级

| 编号 | 描述 | 证据 | 建议 | 优先级 |
|------|------|------|------|--------|
| DEV-O01 | 顶层 742 行偏长，实例化与连线交织，可读性下降 | `rtl/top/mac_10g_top.sv` | 后续按子域拆分 `*_top` 子层 | P3 |
| DEV-O02 | 27 份文档为 Markdown 未转 GJB 438C 格式（ISS-016 延期） | `docs/*.md` | 转阶段前完成格式转换 | P3 |
| DEV-O03 | Lint 检查缺失（ISS-022），未引入 SpyGlass/Verilator | Issue_Log | 引入静态 Lint 工具纳入 CI | P3 |

---

## 4. 评审结论

**结论：有条件通过（Conditional Pass），须先关闭 3 项 Critical（P0）后方可转阶段。**

RTL 架构分层与 TDD 意识良好，但存在 3 项阻断性缺陷：顶层同名双副本导致综合不确定性、TX 路径组合逻辑环、CDC 全端点缺 ASYNC_REG。三者均直接影响硅前可综合性与可靠性，必须在进入实现阶段前完成整改。Major 级 CM 残留与 XDC 不匹配问题亦应同步清理。整改完成后由 R2 复核签字。

---

## 5. 签署

| 角色 | 姓名/代号 | 签字 | 日期 |
|------|---------|------|------|
| R2 FPGA开发工程师 | ________ | ________ | 2026-08-12 |
| 评审组长 | ________ | ________ | 2026-08-12 |
