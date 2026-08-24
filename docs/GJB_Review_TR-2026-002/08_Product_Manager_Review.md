# 10G MAC IP FPGA实现项目 产品经理评审意见（R8）

## 文档信息

| 项目 | 内容 |
|------|------|
| 评审编号 | TR-10G-MAC-2026-002 |
| 评审角色 | R8 产品经理 |
| 评审对象 | c:\work\MAC_10G（10G MAC IP FPGA完整源代码及文档） |
| 目标器件 | xczu15eg-ffvb1156-2-i（Xilinx Zynq UltraScale+ MPSoC，工业级） |
| 综合工具 | Vivado 2020.2 |
| 合规基准 | GJB 5000B + GJB 438C + GJB 546A + GJB 7400 + GJB 151B |
| 顶层模块 | rtl/top/mac_10g_top.sv（21子模块，5时钟域） |
| 评审日期 | 2026-08-12 |

---

## 1. 评审范围与依据

### 1.1 评审范围
本次评审从产品需求与验收维度审查10G MAC IP FPGA实现项目，重点包括需求追溯链路完整性（PRD→HLD→DD→code→test）、需求完整性、验收准则可测性、需求变更管理及IEEE 802.3 Clause 49合规性确认。涉及PRD_10G_MAC_IP.md、High_Level_Design.md、Detailed_Design.md、CSR_Register_Map.md、PCS_Verification_Plan.md、coverage_report_phase5.md、User_Manual_10G_MAC_IP.md、Integration_Guide_10G_MAC_IP.md及Issue_Log.md等。

### 1.2 评审依据
- GJB 5000B需求开发与管理过程域（RDM）
- GJB 438C软件需求规格说明与接口需求规格要求
- IEEE 802.3 Clause 49（10GBASE-R PCS）标准
- PRD_10G_MAC_IP.md产品需求基线
- Issue_Log.md ISS-007/ISS-019/ISS-020

---

## 2. 评审方法
- **需求追溯矩阵法**：核查PRD需求号→HLD设计项→DD模块→TB用例双向追溯链路
- **验收准则可测性分析**：审查PRD验收条款是否含定量指标与测试方法
- **变更影响分析法**：核对ISS-007/ISS-019对需求实现的影响范围
- **标准合规比对法**：将PCS模块设计文档与IEEE 802.3 Clause 49条款逐项比对
- **矛盾证据比对法**：交叉核对coverage_report_phase5.md与Issue_Log ISS-020

---

## 3. 评审发现

### 3.1 优势
1. 已建立PRD→HLD→DD→code→test的文档层级，需求分解路径初步成型
2. CSR_Register_Map.md提供完整寄存器映射，便于需求与实现对应
3. PCS_Verification_Plan.md针对64B/66B编解码、自同步加扰、块同步、Gearbox、弹性缓冲、BER监测制定验证计划，覆盖IEEE 802.3 Clause 49核心条款
4. User_Manual_10G_MAC_IP.md与Integration_Guide_10G_MAC_IP.md已交付，具备产品交付维度的用户文档
5. Issue_Log对需求实现风险（ISS-007/ISS-019）有显式记录

### 3.2 问题分级

#### 3.2.1 关键问题（Critical）

**C-PD-001 需求追溯链路完整性未确认（P0）**
PRD→HLD→DD→code→test双向追溯矩阵未见独立文档化呈现，无法证明每条PRD需求均有对应HLD设计项、DD模块、代码实现与测试用例，亦无法证明每个测试用例均反向追溯到PRD需求。违反GJB 5000B RDM"维护需求与产品部件和工作产品之间的双向追溯"要求，是产品验收判定的根本性障碍。

**C-PD-002 需求未完全实现（ISS-019 mmcm_cfg未交付）**
Issue_Log ISS-019"mmcm_cfg模块未交付"，对应PRD中时钟管理需求未实现，产品需求未完整交付，直接影响验收基线成立，需明确为需求变更或纳入延期交付清单。

#### 3.2.2 主要问题（Major）

**M-PD-001 ISS-007选型未决影响需求实现**
ISS-007"PCS/PMA自研vs Xilinx IP选型未定"，PCS/PMA是10G MAC IP核心功能，选型未决导致PRD中相关需求实现路径、边界条件与性能指标无法锁定，存在需求实现不收敛风险。

**M-PD-002 验收准则明确性不足**
PRD_10G_MAC_IP.md验收准则需确认是否含定量指标（如吞吐率≥9.8Gbps、BER≤1E-12、时延上限）及对应测试方法，目前可测性证据不充分，无法支撑GJB 5000B验收与确认要求。

**M-PD-003 coverage_report_phase5.md与ISS-020矛盾**
coverage_report_phase5.md已交付覆盖率报告，但Issue_Log ISS-020称"覆盖率缺失"，两份证据直接矛盾，需求验证完整性存疑，需产品经理牵头澄清实际覆盖率状态与需求覆盖映射关系。

**M-PD-004 IEEE 802.3 Clause 49合规性确认不足**
Detailed_Design.md与PCS_Verification_Plan.md覆盖64B/66B编解码、自同步加扰、块同步、Gearbox、弹性缓冲、BER监测，但缺少逐条款合规性比对矩阵，无法证明对Clause 49全部适用条款的满足，影响产品标准符合性验收。

#### 3.2.3 一般问题（Minor）

**m-PD-001 需求变更管理规范性不足**
ISS-007/ISS-019涉及需求实现变更，但未见需求变更申请单、变更影响分析、CCB批准记录，需求变更过程证据链不完整，违反GJB 5000B需求变更管理要求。

**m-PD-002 行为模型PMA影响验收边界**
当前PMA为行为模型无法上板，产品最终验收（含实链路BER、抖动、互操作性）存在风险，需在验收准则中区分仿真验收与上板验收边界。

---

## 4. 评审结论
项目在需求分层与PCS验证规划方面具备基础，但需求追溯链路完整性未确认、关键模块未交付、选型未决构成产品验收重大风险。综合判定：**有条件通过**。

放行条件：
1. 30日内交付完整需求追溯矩阵（PRD→HLD→DD→code→test）并闭环C-PD-001；
2. ISS-019 mmcm_cfg交付或纳入正式变更基线；
3. 澄清coverage_report_phase5.md与ISS-020矛盾并修订其中一份；
4. 补充IEEE 802.3 Clause 49合规比对矩阵与可测验收准则；
5. ISS-007选型给出明确决议与需求影响分析。

未关闭前不得进入产品验收。

---

## 5. 签署

| 角色 | 姓名 | 签字 | 日期 |
|------|------|------|------|
| 评审人（R8 产品经理） |  |  | 2026-08-12 |
| 评审组长 |  |  | 2026-08-12 |
| 被评审方产品经理 |  |  | 2026-08-12 |
