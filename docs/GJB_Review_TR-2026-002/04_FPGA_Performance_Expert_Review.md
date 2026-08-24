# 国军标GJB FPGA项目评审意见

## 文件2: FPGA性能专家评审意见 (R4)

| 项目 | 内容 |
|------|------|
| 评审编号 | TR-10G-MAC-2026-002 |
| 评审对象 | 10G MAC IP FPGA完整源代码及文档 |
| 目标器件 | xczu15eg-ffvb1156-2-i (Xilinx Zynq UltraScale+ MPSoC, 工业级) |
| 综合工具 | Vivado 2020.2 |
| 顶层模块 | rtl/top/mac_10g_top.sv (742行, 5时钟域) |
| 评审角色 | FPGA性能专家 (R4) |
| 评审日期 | 2026-08-12 |
| 评审依据 | GJB 5000B, GJB 438C, GJB 7400(性能评估) |

---

### 1. 评审范围与依据

#### 1.1 评审范围
本评审覆盖10G MAC IP FPGA实现的性能层面,包括:时序收敛(WNS/TNS/WHS)、关键路径深度、时钟频率可达性、吞吐/延迟指标、布线资源利用、CDC时序完整性,以及综合实现流程完备性。

#### 1.2 评审依据
- GJB 7400 可靠性设计与评估(性能评估条款)
- GJB 5000B 验证与确认
- Vivado综合实际重跑报告 (synth/reports/gjb_review_2026-002/)
- 项目PRD性能指标要求

---

### 2. 评审方法

- **时序报告分析**: 审查综合后WNS(setup)=1.233ns, WHS(hold)=0.077ns及TNS结果
- **DRC分析**: 核对2个组合逻辑环(LUTLP-1)及19个timing loops的成因与影响
- **CDC时序审查**: 检查48个CDC端点的约束覆盖与ASYNC_REG标注情况
- **方法论报告审查**: 分析83个TIMING违例(TIMING-10/18/23/24)
- **时钟交互报告审查**: 核对5时钟域间交互路径的Timed/Ignored状态
- **流程审查**: 检查综合/实现/比特流脚本完备性

---

### 3. 评审发现

#### 3.1 优势

1. **同域时序裕量充足**: xgmii_clk域内WNS=3.21ns, s_axi_aclk域内WNS=7.54ns, pcs_clk域内WNS=1.23ns,各同源时钟域时序收敛
2. **pcs_clk高频设计可行**: 322.266MHz时钟域WNS=1.23ns,满足PCS子层高速处理需求
3. **CDC路径已设异步时钟组约束**: xgmii_clk↔s_axi_aclk 设置 set_clock_groups -asynchronous,避免虚假路径干扰

#### 3.2 问题清单

##### Critical级问题

**PER-C01: 2个组合逻辑环导致时序分析不可信**
- 描述: DRC报告LUTLP-1检出2个组合逻辑环,时序分析器无法对其路径进行有效分析,WNS/WHS结果可信度存疑
  - 环1: u_tx_cdc/u_rptr_sync路径, 21个LUT形成环, 关键网络 tx_fifo_full / s_axis_tx_tready
  - 环2: u_mac_core/u_tx路径, 26个LUT形成环, 关键网络 gen_fwft.rd_addr_prefetch1
- 证据: synth/reports/gjb_review_2026-002/DRC报告(LUTLP-1 Critical Warning); 方法论报告TIMING-23(3个组合逻辑环违例)
- GJB条款: GJB 7400(性能评估可信度), GJB 5000B(验证完整性)
- 整改建议: 拆解组合逻辑环,在CDC FIFO读指针同步路径插入寄存器断环,rd_addr_prefetch1路径改用流水寄存器,重新综合验证无LUTLP-1告警
- 优先级: P0 (时序结果不可信,阻断)

**PER-C02: CDC 48端点无ASYNC_REG,亚稳态风险导致性能不可预测**
- 描述: 全部48个CDC端点(含xgmii_clk↔s_axi_aclk 45端点)无ASYNC_REG属性,同步器MTBF无法评估,亚稳态可能导致功能失效与时序退化
- 证据: synth/reports/gjb_review_2026-002/CDC报告(No ASYNC_REG); 方法论报告TIMING-10(1个同步器缺ASYNC_REG)
- GJB条款: GJB 7400(可靠性性能)
- 整改建议: 标注ASYNC_REG并重跑CDC报告,计算同步器MTBF应>10年
- 优先级: P0

##### Major级问题

**PER-M01: 19个timing loops未消除**
- 描述: check_timing检出19个timing loops,表明存在组合反馈或自反馈逻辑,时序路径分析覆盖率不足
- 证据: synth/reports/gjb_review_2026-002/check_timing报告(19个timing loops)
- GJB条款: GJB 7400
- 整改建议: 逐一分析19个timing loops成因,插入断点寄存器或设置set_disable_timing消除,确保时序分析覆盖完整
- 优先级: P1

**PER-M02: WHS=0.077ns保持时间裕量过小**
- 描述: 保持时间裕量WHS仅0.077ns,远低于工程经验推荐值(>0.2ns),存在保持时间违例风险,尤其在不同工艺角/电压/温度下
- 证据: 综合汇总WHS=0.077ns
- GJB条款: GJB 7400(性能余量)
- 整改建议: 审查保持时间关键路径,增加布线延迟或插入缓冲,目标WHS>0.2ns;工业级器件需考虑PVT变化
- 优先级: P1

**PER-M03: 77个端口缺少input/output delay约束**
- 描述: 方法论报告TIMING-18显示77个违例,涉及m_axis_rx_tready, s_axis_tx_tvalid, m_axis_rx_tdata[*]等关键AXI-Stream端口缺少input/output delay约束,外部接口时序无法保证
- 证据: 方法论报告TIMING-18(77个); constraints/mac_10g.xdc中set_input_delay/set_output_delay因端口名错误未生效
- GJB条款: GJB 7400(接口时序), GJB 5000B
- 整改建议: 修正XDC端口名后补充完整input/output delay约束,依据PCB与对端器件数据手册设定延迟值
- 优先级: P1

**PER-M04: set_clock_groups与set_max_delay约束冲突**
- 描述: XDC中同时使用set_clock_groups -asynchronous(4组)与set_max_delay -datapath_only(4条),两者对同一路径可能产生约束冲突,导致时序分析结果不确定
- 证据: constraints/mac_10g.xdc(CDC约束段); 时钟交互报告s_axi_aclk↔xgmii_clk显示"Ignored, Asynchronous Groups"
- GJB条款: GJB 5000B(约束一致性)
- 整改建议: 统一CDC约束策略,推荐保留set_max_delay -datapath_only并移除冲突的set_clock_groups,或采用Xilinx官方CDC约束模板
- 优先级: P1

**PER-M05: 仅综合无实现/比特流脚本**
- 描述: synth/目录仅含综合脚本,无implementation(OPT/PLACE/ROUTE)与bitstream生成脚本,WNS/WHS仅为综合后估计值,布线后真实时序未验证
- 证据: synth/run_vivado.tcl(仅综合); 无impl脚本
- GJB条款: GJB 5000B(验证完整性), GJB 7400
- 整改建议: 补充impl脚本(opt_design/place_design/route_design/report_timing_summary),生成布线后时序报告,确认WNS>0且WHS>0.2ns
- 优先级: P1

##### Minor级问题

**PER-m01: 关键路径深度未分析**
- 描述: 综合报告未提供关键路径逻辑级数分析,难以评估时序优化空间
- 证据: synth/reports/无关键路径报告
- 整改建议: 生成report_timing -max_paths 10并分析逻辑级数

**PER-m02: 吞吐/延迟指标未量化验证**
- 描述: PRD要求10Gbps线速,但无仿真或综合证据证明实际吞吐与延迟达标
- 证据: 无仿真活动文件
- 整改建议: 补充线速仿真与帧延迟测量

##### Observation级问题

**PER-O01: 时序路径覆盖范围受限**
- 描述: 因PMA为行为模型,真实GTYE4路径未参与时序分析,布线资源利用率(0.26%)不具参考价值
- 证据: 资源利用率报告
- 整改建议: 替换真实GTYE4后重新评估

---

### 4. 评审结论

本设计同源时钟域内时序裕量尚可,但存在**2项Critical级阻断性问题**:2个组合逻辑环使时序分析结果不可信、48个CDC端点无ASYNC_REG标注存在亚稳态风险。同时存在5项Major级问题,包括19个timing loops、WHS过小、77端口缺约束、CDC约束冲突及缺少实现脚本。当前时序结果仅基于综合阶段,布线后真实时序未验证。

**综合评定: 不通过**,需消除组合逻辑环、补全CDC约束与实现脚本后重新评审。

| 问题统计 | 数量 |
|----------|------|
| Critical | 2 |
| Major | 5 |
| Minor | 2 |
| Observation | 1 |

---

### 5. 签署

| 角色 | 姓名 | 签字 | 日期 |
|------|------|------|------|
| FPGA性能专家(R4) | _________ | _________ | 2026-08-12 |
| 评审组长 | _________ | _________ | 2026-08-12 |
