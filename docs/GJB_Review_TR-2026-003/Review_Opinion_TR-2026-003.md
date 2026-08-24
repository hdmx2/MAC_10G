# 10G MAC IP FPGA 实现 — GJB 项目评审意见

| 项目编号 | TR-10G-MAC-2026-003 |
|---------|---------------------|
| 评审性质 | 独立复审(区别于 TR-2026-002 及 MI-040~MI-053 整改组) |
| 评审日期 | 2026-08-12 |
| 评审地点 | 研发中心 |
| 评审依据 | GJB 7400-2012/2018、GJB 546A、GJB 5310、GJB 438C、GJB 5000B、GJB 151B、IEEE 802.3-2015 |
| 评审对象 | 10G MAC IP FPGA 实现产出物及开发过程(MI-040~MI-053 整改后) |
| 评审结论 | **不通过(需整改后复审)** |
| 反对票数 | 11 / 11(全票反对通过) |

---

## 一、评审概述

应项目办要求,组建**全新独立评审组**(与 TR-2026-002 评审组及 MI-040~MI-053 整改组无人员重叠),以国军标对 FPGA 开发项目的要求为基础,对 10G MAC IP FPGA 项目的产出物及开发过程进行严格评审。

本次评审采用静态代码分析、代码走查、文档分析、时序报告复核、CDC 分析、覆盖率审查、安全合规分析、过程一致性核查等手段,覆盖 RTL 源码(40+ 文件)、约束(2 XDC)、测试平台(40+)、文档体系(35+ 文件)、综合/实现报告(多阶段)、整改轨迹(MI-040~MI-053)全部产出物。

## 二、评审依据

| 标准 | 适用范围 |
|------|---------|
| GJB 7400-2012/2018 | 军用电子元器件 FPGA 设计、可靠性、时序、CDC、PHY |
| GJB 546A | 电子元器件质量保证、降额、failsafe、热设计 |
| GJB 5310 | FPGA 时序约束(setup/hold/CDC) |
| GJB 438C | 软件与 FPGA 文档格式规范 |
| GJB 5000B | 军用软件研制能力成熟度模型(过程管理、需求、验证、配置) |
| GJB 151B | 电磁兼容(适用板级) |
| GJB 5435 | 信息安全(评审组据此补充) |
| IEEE 802.3-2015 | 10GBASE-R / 64B/66B / XGMII / MDIO Clause 22/45 协议符合性 |

## 三、评审组队(11 角色,全部为新一轮独立专家)

| 编号 | 角色 | 职责 |
|------|------|------|
| RV-A | FPGA 高级架构师 | 架构合理性、模块划分、接口完整性、GTYE4 集成 |
| RV-B | FPGA 开发工程师 | RTL 代码质量、可实现性、复位/CDC/时序编码风格 |
| RV-C | FPGA 测试工程师 | TB 完备性、覆盖率、边界用例、回归 |
| RV-D | FPGA 性能专家 | WNS/WHS、关键路径、吞吐、延迟 |
| RV-E | FPGA 功耗专家 | 功耗预算、降额、热裕量、置信度 |
| RV-F | 安全专家 | RTL 级 + 器件级分层安全、信息流、访问控制 |
| RV-G | 项目经理 | 计划、风险、里程碑、过程合规 |
| RV-H | 产品经理 | 需求满足度、验收准则、PRD 一致性 |
| RV-I | FPGA 质量经理 | 门禁指标、Lint、DRC、Critical Warning |
| RV-J | 过程质量管理 | GJB 5000B 过程、DAR、RTM、配置管理 |
| RV-K | 文档工程师 | 文档完整性、438C、可追溯性、一致性 |

## 四、评审方法与输入

### 4.1 评审方法
1. **静态代码分析**:Vivado 2020.2 综合/实现报告、DRC、methodology、CDC、Lint、时序摘要
2. **代码走查**:逐模块 RTL 走查(架构/编码风格/CDC/复位/协议合规/安全)
3. **文档分析**:PRD/HLD/LLD/RTM/DAR/Risk/Lessons/Power/Thermal/MTBF 完整性与一致性
4. **交叉验证**:多源数据比对(synth vs impl、Lint vs GJB review、PRD vs RTM vs 代码)

### 4.2 评审输入(产出物清单)
- RTL:rtl/{cdc,interface,mac,mgmt,pcs,pma,top}/*.sv 共 40+ 文件
- 约束:constraints/{mac_10g.xdc, cdc_timing.xdc} + rtl/pma/pma_gtys_wrapper.xdc
- 测试平台:sim/*.sv + tb/*.sv 共 40+ 文件
- 文档:docs/*.md 共 35+ 文件
- 报告:synth/reports/{gjb_review_2026-002, impl_mi051, impl_mi053, lint_mi047, synth_verify_*}/
- 整改轨迹:MI-040~MI-053(Remediation_Plan + Micro_Improvement_Log + Lessons_Learned_Remediation)

## 五、评审结论

### **不通过(需整改后复审)**

**全票反对通过(11/11)。**

### 结论依据
本次评审共发现 **110 项问题**,经去重合并后形成 **83 项独立问题**,其中:
- **P0(阻断性,必须整改)**:38 项
- **P1(严重,应整改)**:27 项
- **P2(一般,建议改进)**:18 项

P0 问题中有 **8 项核心阻断项(CRT-101~CRT-108)**,任一项未闭环均不得进入下一次复审。

### 与 TR-2026-002 对比
TR-2026-002 发现 57 项问题(11 P0),经 MI-040~MI-053 整改。本次复审发现:
- **TR-002 P0 回归**:MI-041 声称修复的组合环路、MI-042 声称修复的 CDC ASYNC_REG,**在 GJB review 数据中仍存在**(组合环路 2+3+19 处、No ASYNC_REG 48 处),整改未实际闭环或回归。
- **新增 P0**:MI-053 流水线重构引入 RX 通路悬空(P0-06)、频率矛盾(P0-09)等;MAC 层发现 18 项功能 P0(SLVERR/tlast/FIFO 错位/安全硬编码)此前未识别。
- **门禁数据矛盾**:Lint 报告声称"0 组合环/0 No ASYNC_REG",但 GJB review 同期数据分别为 24 处/48 处,LL-R-009 前缀匹配过滤技术存在掩盖真实问题风险。

## 六、问题统计汇总

| 维度 | P0 | P1 | P2 | 小计 |
|------|----|----|----|----|
| 静态分析门禁 | 5 | 8 | 5 | 18 |
| PCS/PMA 代码走查 | 6 | 10 | 10 | 26 |
| MAC/MGMT/安全代码走查 | 18 | 15 | 8 | 41 |
| 文档与开发过程 | 11 | 9 | 5 | 25 |
| **去重合并前合计** | **40** | **42** | **28** | **110** |
| **去重合并后** | **38** | **27** | **18** | **83** |

## 七、核心阻断项(P0 摘要)

详细问题清单见附件 [Issue_List_TR-2026-003.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-003/Issue_List_TR-2026-003.md)。以下为 8 项核心阻断项:

### CRT-101 组合逻辑环路未消除(违反 GJB 硬约束"组合逻辑环路=0")
- 证据:`synth/reports/gjb_review_2026-002/drc.rpt` LUTLP-1 × 2(21+26 LUT);`methodology.rpt` TIMING-23 × 3;check_timing loops × 19
- 矛盾:MI-041/Lint 报告声称"0 组合环已修复",GJB review 同期数据显示仍存在
- 风险:时序弧被禁用但硬件环路未消除,可能产生竞争条件
- 条款:GJB 7400 / GJB 5310

### CRT-102 CDC No ASYNC_REG = 48(违反 GJB 硬约束"CDC No ASYNC_REG=0")
- 证据:`synth/reports/gjb_review_2026-002/cdc.rpt` 48 个 No ASYNC_REG endpoints
- 矛盾:MI-042 声称"0 No ASYNC_REG 已修复",同期数据 48 处;XDC 4 处 cell pattern 未匹配(Vivado 12-180)
- 风险:同步器寄存器未被约束,可能被优化移动,MTBF 下降
- 条款:GJB 7400 CDC 设计

### CRT-103 GTHE4 收发器实例 = 0(10G MAC 物理层缺失)
- 证据:`impl_mi051/utilization.rpt`、`impl_mi053/utilization.rpt` 均 GTHE4_CHANNEL=0/24, GTHE4_COMMON=0/6
- 矛盾:`synth_verify_mi052` 声称 GTYE4=1,impl 显示 0;MI-052 声称"真实 primitive 替换闭环"
- 风险:无 GT 收发器,10G MAC 物理层完全缺失,无法实现 10G 以太网
- 条款:GJB 5000B 功能完整性

### CRT-104 RX 数据通路在 PCS 层被切断(block_sync aligned_valid_o 悬空)
- 证据:`rtl/pcs/pcs_pma_wrapper.sv` `bs_block_valid` 声明未驱动,block_sync 实例遗漏 `.aligned_valid_o` 连接
- 风险:descrambler/dec/elastic_buffer 永远收不到 valid,XGMII RX 恒无效,10G RX 不可用
- 条款:GJB 7400 功能正确性

### CRT-105 AXI-Lite SLVERR 不稳定 + 读通道无错误响应(安全合规缺陷)
- 证据:`rtl/interface/axi_lite_if.sv:152` BRESP 跟随组合逻辑跳变;`:186-188` 读通道恒 OKAY
- 风险:违反 AXI4-Lite 协议;非法访问/未映射地址不报错,访问控制失效
- 条款:工程约定"SLVERR 覆盖所有非法访问" / GJB 5435

### CRT-106 TX/RX FIFO 打包解包错位 + tlast 全链路缺失(帧边界丢失)
- 证据:`axis_if_tx.sv:35` vs `mac_10g_top.sv:240-241` 打包格式错位;`axis_if_rx.sv:66` tlast 恒 0;`rx_engine_10g.sv` ST_CHECK 不置 tlast
- 风险:TX/RX 数据全部错位,帧边界信息丢失,AXI-Stream 下游无法识别帧
- 条款:IEEE 802.3 / AXI-Stream 协议

### CRT-107 安全保护输入硬编码(看门狗/热保护/统计形同虚设)
- 证据:`mac_10g_top.sv:626` heartbeat=0;`:648` temp=25°C 常数;`:603-609` stats_collector 输入接常数;`:313` stats_snapshot=0;`:738` failsafe_combined 未连接
- 风险:看门狗永远超时/热保护永远不触发/统计恒为 0/failsafe 不上报,GJB 安全设计失效
- 条款:GJB 546A failsafe / GJB 7400 安全性

### CRT-108 时序/功耗/CAM 数值多文档不一致,追溯链断裂
- 证据:WHS 四套数值(0.077/0.020/0.210/-1.737ns);功耗三套预算(30W/1.0W/0.782W);CAM 16 vs 32 条目;MI-053 结论未回灌 PRD/RTM
- 风险:需求→设计→验证追溯链不可采信,验收门禁自证失效
- 条款:GJB 438C 可追溯性 / GJB 5000B REQM/CM

## 八、各角色评审意见

### RV-A FPGA 高级架构师
**意见:反对通过。** 架构层面存在系统性缺陷:(1)GTYE4 收发器实例为 0,物理层缺失,10G MAC 核心功能无法实现(CRT-103);(2)block_sync→descrambler 的 valid 通路悬空,RX 数据通路被切断(CRT-104);(3)BEHAVIORAL/真实 primitive 时钟域不对称,真实模式 RX 数据存在未约束 CDC;(4)GT 参考时钟频率 156.25MHz vs 322.27MHz 矛盾,QPLL 配置必有一错;(5)phy_adapt DDR 输出多驱动。架构完整性不满足交付条件。

### RV-B FPGA 开发工程师
**意见:反对通过。** RTL 代码质量存在大量 P0 功能缺陷:TX 64-bit 多比特 2-FF CDC(数据撕裂)、enc_block1 恒 0 注入伪零块、FWFT 预取地址错误、runt 无符号下溢、MDIO C22 寄存器地址错误、clk_gate_ctrl 输出悬空、多处复位风格不一致(pma_gtye4_real 输出寄存器无异步复位)、弹性缓冲 3-FF 同步链无 ASYNC_REG。代码未达到 GJB 可交付质量。

### RV-C FPGA 测试工程师
**意见:反对通过。** 测试覆盖严重不足:(1)覆盖率为估测值(行 85%/分支 82%/FSM 90%),均未达标,且非 UCDB 实测;(2)全链路集成仿真 0/3 运行(tb_fullchain/tb_mgmt/mac_10g_top_tb);(3)SVA 断言引用不存在的信号 axi_rst_n/gt_rst_n,elaboration 失败;(4)MI-053 流水线 +2 拍延迟后 SVA/TB 未全部重新校准;(5)pcs_scrambler 的 SVA 模块定义在 endmodule 外,为死代码。测试无法证明功能正确性。

### RV-D FPGA 性能专家
**意见:反对通过。** 时序存在重大问题:(1)MI-051 WHS=0.020ns,远低于 0.2ns 阈值(CRT-108);(2)MI-053 通过"两阶段 hold uncertainty"策略获得 WHS=0.210ns,实际自然 hold 裕量仅 0.010ns,路由中间阶段曾出现 THS=-164.642ns 大规模违例,策略掩盖真实脆弱性;(3)综合阶段 WHS=0.077ns 仍不达标;(4)I/O delay 缺失 6 input + 11 output;(5)set_clock_groups 覆盖 set_max_delay -datapath_only。时序裕量不可信。

### RV-E FPGA 功耗专家
**意见:反对通过。** 功耗与热分析失真:(1)功耗预算三套基线矛盾(30W vs 1.0W vs 0.782W);(2)0.782W 实测基于 GTYE4 未激活存根,GTY 激活后功耗将大幅上升;(3)功耗置信度 Low(I/O 节点 >75% 缺用户指定);(4)热分析 θJA=1.0°C/W 严重低估(xczu15eg BGA 实际 5~15°C/W),基于存根功耗的 19°C 余量不可信;(5)MTBF 未覆盖 pcs_clk(322MHz)最高频时钟域。可靠性结论不成立。

### RV-F 安全专家
**意见:反对通过。** 安全设计存在重大缺陷:(1)安全解锁码 32'h5EC4_A001 在三处硬编码,信息泄露风险(CRT-105);(2)看门狗 heartbeat=0 永远超时、热保护 temp=25°C 永远不触发、failsafe_combined 未连接(CRT-107);(3)AXI-Lite SLVERR 不稳定且读通道无错误响应(CRT-105);(4)器件级安全(Secure Boot/Bitstream 加密/eFUSE)未实现但 CRT-010 声明闭环;(5)clk_gate_ctrl link_up 跨域无同步器;(6)统计/snapshot 输入接常数,安全可观测性为 0。不满足 GJB 546A/5435 安全要求。

### RV-G 项目经理
**意见:反对通过。** 过程管理失控:(1)Development_Plan 引用 GJB 5000A(旧版)/GJB 2786A(软件类)/Vivado 2023.2,与评审基线 GJB 5000B/Vivado 2020.2 错配;(2)REV-INDEX 状态滞后(仍标 MI-047/049 进行中,实际 MI-053 已完成);(3)Issue Log 多条 Open 但 MI 已整改,闭环脱节;(4)DAR 选定自研 RTL 但 Risk 表仍保留被否决的 Xilinx IP 方案;(5)MI-053 hold uncertainty 策略需 GJB 例外审批但未留档。过程合规性不满足 GJB 5000B。

### RV-H 产品经理
**意见:反对通过。** 需求满足度存疑:(1)CAM 条目 PRD 标 32 已验证,Risk 表记 16,需求未满足但验收标 ✅(CRT-108);(2)WHS 数值 PRD 标 0.077ns ✅,实际 MI-051 为 0.020ns,MI-053 为 0.210ns(策略性),验收门禁自证失效;(3)GJB 438C 文档转换未完成(此前 P0 放行条件);(4)VLAN/PAUSE 流控/地址过滤功能模块存在但输出未连接,功能未生效;(5)FCS insert/strip 默认关闭。产品功能完整性不满足 PRD。

### RV-I FPGA 质量经理
**意见:反对通过。** 门禁全面不通过:(1)综合 Critical Warnings=46(含 2 个 LUTLP-1 组合环路 CW),远超 0 阈值(CRT-101);(2)组合逻辑环路 2+3+19 处(CRT-101);(3)CDC No ASYNC_REG=48(CRT-102);(4)GTHE4=0(CRT-103);(5)MI-051 WHS=0.020ns(CRT-108);(6)XDC 4 处约束未匹配;(7)mdio IO 缓冲不完整(RPBF-3);(8)LL-R-009 前缀匹配过滤技术可能掩盖真实 CW,需重新评估。质量门禁不满足 GJB 7400。

### RV-J 过程质量管理
**意见:反对通过。** 过程合规性断裂:(1)开发计划标准基线与评审基线不符(PQ-004);(2)Lessons Learned LL-R-019~027 索引有但正文缺失 9 条(PQ-003);(3)RTM 数值与代码/报告不一致(WNS=0.000ns);(4)覆盖率量化门禁失效(估测值未达标);(5)DAR 与 Risk 矛盾;(6)Issue Log 状态未同步;(7)Micro_Improvement_Log 77KB 无索引。不满足 GJB 5000B 过程管理要求。

### RV-K 文档工程师
**意见:反对通过。** 文档体系不完整:(1)GJB 438C 转换未完成(P0 放行条件);(2)WHS/WNS/功耗/CAM 数值多文档不一致(CRT-108);(3)LL-R-019~027 正文缺失;(4)verify_report 存在乱码;(5)多文档 AIGC 水印残留未清理;(6)REV-INDEX 状态滞后;(7)PRD 验收标记与实际不符;(8)Integration_Guide 资源利用率基于存根未声明。文档不满足 GJB 438C 交付要求。

## 九、投票结果

| 角色 | 投票 | 理由摘要 |
|------|------|---------|
| RV-A FPGA 高级架构师 | **反对** | GTYE4=0、RX 通路悬空、时钟域不对称 |
| RV-B FPGA 开发工程师 | **反对** | 18 项 MAC P0 + CDC/复位/编码缺陷 |
| RV-C FPGA 测试工程师 | **反对** | 覆盖率未达标、SVA 编译失败、集成仿真未运行 |
| RV-D FPGA 性能专家 | **反对** | WHS 策略掩盖真实脆弱性、I/O delay 缺失 |
| RV-E FPGA 功耗专家 | **反对** | 功耗/热分析基于存根、MTBF 不完整 |
| RV-F 安全专家 | **反对** | 解锁码硬编码、failsafe 未连接、器件级安全缺失 |
| RV-G 项目经理 | **反对** | 标准基线错配、状态滞后、DAR/Risk 矛盾 |
| RV-H 产品经理 | **反对** | CAM/功能未生效、验收门禁失效 |
| RV-I FPGA 质量经理 | **反对** | 门禁 5 项 P0 不通过 |
| RV-J 过程质量管理 | **反对** | LL 正文缺失、RTM 断裂、覆盖率失效 |
| RV-K 文档工程师 | **反对** | 438C 未转换、数值不一致、乱码/水印 |

**合计:反对 11 票,赞成 0 票,弃权 0 票。**

## 十、整改要求与复审条件

### 10.1 复审前必须闭环的核心阻断项(CRT-101~CRT-108)
1. **CRT-101**:消除全部组合逻辑环路(LUTLP-1/TIMING-23/check_timing),DRC 报告 0 处
2. **CRT-102**:全部 CDC 同步器标注 ASYNC_REG + XDC 备份,report_cdc No ASYNC_REG=0
3. **CRT-103**:GTYE4 收发器实际例化(非行为模型),impl utilization ≥1;或明确声明行为模型交付并降级
4. **CRT-104**:修复 block_sync aligned_valid_o 连接,RX 全通路 valid 打通
5. **CRT-105**:AXI-Lite SLVERR 锁存稳定 + 读通道覆盖非法地址
6. **CRT-106**:统一 TX/RX FIFO 打包解包格式,补全 tlast 全链路
7. **CRT-107**:连接看门狗/热保护/统计/snapshot/failsafe 真实输入,删除硬编码常数
8. **CRT-108**:统一 WHS/WNS/功耗/CAM 数值至 PRD/RTM/HLD/LLD 全链路,追溯一致

### 10.2 复审前应整改项(P1 摘要)
- MI-053 hold uncertainty 策略:GJB 例外审批留档 + 同时报告 with/without uncertainty + 跨工艺角分析
- 覆盖率:获取 UCDB license 实测,或引入第三方工具(SpyGlass/Verilator),达目标
- GT 参考时钟频率矛盾:对照 PCB 晶振确认,统一 RTL/XDC
- 真实模式 RX 数据 CDC:插入异步 FIFO 或显式同步
- 器件级安全:Secure Boot/Bitstream 加密/eFUSE 落地或降级声明
- GJB 438C 文档转换
- LL-R-019~027 正文补全
- Development_Plan 标准基线统一至 GJB 5000B/Vivado 2020.2
- LL-R-009 前缀匹配过滤技术重新评估

### 10.3 复审条件
- CRT-101~CRT-108 全部闭环
- P0 问题(38 项)全部闭环
- P1 问题(27 项)至少 80% 闭环,其余有明确计划
- 提交整改报告 + 独立验证证据(非自证)
- 全量回归测试通过

## 十一、附件

1. [Issue_List_TR-2026-003.md](file:///c:/work/MAC_10G/docs/GJB_Review_TR-2026-003/Issue_List_TR-2026-003.md) — 详细问题清单(P0/P1/P2,83 项)
2. `synth/reports/gjb_review_2026-002/` — 静态分析原始报告
3. `synth/reports/impl_mi051/`、`synth/reports/impl_mi053/` — 实现时序报告
4. `docs/Remediation_Plan_TR-10G-MAC-2026-002.md` — 此前整改轨迹(MI-040~MI-053)

---

**评审组签字**:RV-A ~ RV-K(11 名独立专家)

**评审结论签发**:TR-10G-MAC-2026-003 评审组

**日期**:2026-08-12
