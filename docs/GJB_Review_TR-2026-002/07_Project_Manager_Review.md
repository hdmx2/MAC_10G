# 10G MAC IP FPGA实现项目 项目经理评审意见（R7）

## 文档信息

| 项目 | 内容 |
|------|------|
| 评审编号 | TR-10G-MAC-2026-002 |
| 评审角色 | R7 项目经理 |
| 评审对象 | c:\work\MAC_10G（10G MAC IP FPGA完整源代码及文档） |
| 目标器件 | xczu15eg-ffvb1156-2-i（Xilinx Zynq UltraScale+ MPSoC，工业级） |
| 综合工具 | Vivado 2020.2 |
| 合规基准 | GJB 5000B + GJB 438C + GJB 546A + GJB 7400 + GJB 151B |
| 顶层模块 | rtl/top/mac_10g_top.sv（21子模块，5时钟域） |
| 评审日期 | 2026-08-12 |

---

## 1. 评审范围与依据

### 1.1 评审范围
本次评审覆盖10G MAC IP FPGA实现项目的项目管理全过程，重点审查WBS分解与进度控制、里程碑达成情况、风险管理、配置管理、资源分配及GJB 5000B项目管理过程域（PP、PMC、RSK、CM、MA）符合性。涉及docs/目录下27份Markdown文档（含Development_Plan.md、Phase4/Phase5/Phase6_Development_Plan.md、Risk_Management_Table.md、Issue_Log.md、Lessons_Learned.md、Micro_Improvement_Log.md、Review_Report.md及Phase系列评审报告等），以及rtl/、sim/、synth/目录下的源代码、仿真与综合产物。

### 1.2 评审依据
- GJB 5000B《军用软件研制能力等级要求》项目管理相关过程域（PP、PMC、RSK、CM、MA）
- GJB 438C《军用软件开发文档通用要求》
- GJB 546A《电子元器件质量保证要求》
- GJB 7400《可编程逻辑器件软件开发要求》
- 项目PRD_10G_MAC_IP.md、Development_Plan.md及各阶段开发计划
- 既有评审：Review_Report.md（TR-001：5 Critical/8 Major/8 minor/6 Observation）及Phase1~Phase5系列评审报告

---

## 2. 评审方法
- **文档审查法**：核查27份文档的WBS编号、版本、日期、作者签署完整性
- **配置审计法**：交叉比对rtl/mac/mac_10g_top.sv（466行旧版本）与rtl/top/mac_10g_top.sv（742行活跃版本）双副本，清点.sv.bak及时间戳副本
- **风险追溯法**：核对Risk_Management_Table（23条风险）与Issue_Log（35条ISS）及Review_Report.md MAJ-008的闭环情况
- **里程碑核查法**：对照Phase1~Phase6开发计划与Issue_Log ISS-019确认交付物
- **综合证据法**：审查synth/reports下综合报告（46 Critical Warnings、101 Warnings、WNS=1.233ns、WHS=0.077ns、2个组合逻辑环、19个timing loops）与cdc.rpt

---

## 3. 评审发现

### 3.1 优势
1. WBS分解较完整，文档头部标注WBS编号（如WBS-5-D.1），与GJB 5000B项目策划要求基本对应
2. 风险管理过程持续运行，Risk_Management_Table记录23条风险并含风险等级、应对措施字段
3. 持续改进意识良好，Lessons_Learned（30+条）、Micro_Improvement_Log（MI-001~039）体现量化管理倾向
4. 多阶段评审已开展（Phase1~Phase5共8+份评审报告），具备过程证据链
5. Issue_Log记录35条问题并编号管理（ISS-001~035），问题追溯能力初步建立

### 3.2 问题分级

#### 3.2.1 关键问题（Critical）

**C-PM-001 残余风险评估缺失（对应MAJ-008）**
Risk_Management_Table登记23条风险，但Review_Report.md MAJ-008明确指出"残余风险评估缺失"，至本次评审仍未补充每条风险的残余风险概率、影响等级及关闭判据，违反GJB 5000B RSK过程域"对每项风险进行残余风险评估并记录"要求，无法证明风险已闭环。

**C-PM-002 配置管理严重违规**
rtl/mac/mac_10g_top.sv（466行旧版本）与rtl/top/mac_10g_top.sv（742行活跃版本）双副本并存且均纳入代码库；rtl/mac/下残留4个.sv.bak（crc32_gen_10g、vlan_tag_10g多版本时间戳副本）；rtl/pcs/下存在pcs_ber_monitor_20260811_144157_566.sv、pcs_rx_elastic_buffer_20260811_144157_549.sv等带时间戳的非基线文件。违反GJB 7400配置标识唯一性要求及GJB 5000B CM基线管理要求，存在编译取错副本的工程风险。

#### 3.2.2 主要问题（Major）

**M-PM-001 ISS-007选型未决影响进度基线**
Issue_Log ISS-007"PCS/PMA自研vs Xilinx IP选型未定"长期挂起，导致开发计划中PMA相关WBS无法锁定工时与交付节点，Phase5/Phase6计划进度基线可信度受损，违反GJB 5000B PMC对基线变更控制要求。

**M-PM-002 ISS-019 mmcm_cfg未交付影响里程碑**
ISS-019"mmcm_cfg模块未交付"，对应Phase计划中时钟管理子任务里程碑未达成，Development_Plan未在里程碑表中标注延期与再计划记录，违反GJB 5000B PMC里程碑监督与纠偏要求。

**M-PM-003 既有评审8+份关系复杂缺索引**
docs/下并存Review_Report.md、Review_Report_V2.md、Review_Report_Phase1_Final.md、Review_Report_Phase4.md、Phase1_Audit_Report.md、Phase2_Batch1/Batch2/ReReview、Phase3/Phase4/Phase5报告共8+份，缺少评审索引与版本演进关系图，无法快速定位最新有效评审结论，影响项目监督证据链可读性。

**M-PM-004 行为模型PMA无法上板风险**
当前PMA为行为模型无法上板验证，对应Phase6/最终交付里程碑存在无法验收风险，应在Risk_Management_Table中升级风险等级并制定缓解措施（如采购GTY IP或对接Xilinx官方PMA），目前未见对应升级记录。

#### 3.2.3 一般问题（Minor）

**m-PM-001 文档未转GJB 438C格式（对应ISS-016）**
27份文档均为Markdown，ISS-016延期至最终封版才转PDF，项目经理需在项目计划中显式预留GJB 438C格式化工作量与责任分配WBS条目，目前未见对应WBS条目。

**m-PM-002 资源分配需确认**
Development_Plan及Phase4/5/6计划中未明确人力投入（人月）、角色分工及关键岗位备份，资源分配表缺失，影响GJB 5000B项目策划完整性。

**m-PM-003 Failsafe输出未连接**
静态分析显示Failsafe输出未连接，需项目层面跟踪是否纳入后续里程碑交付，目前未见对应Issue跟踪条目。

---

## 4. 评审结论
项目在WBS分解、风险登记、持续改进方面具备基础，但配置管理严重违规、残余风险评估缺失、关键选型与交付未决构成项目交付重大风险。综合判定：**有条件通过**。

放行条件：
1. 30日内关闭C-PM-001残余风险评估，对23条风险逐条给出残余概率/影响/关闭判据；
2. 立即清理双副本与备份文件并重建配置基线（C-PM-002）；
3. ISS-007/ISS-019给出明确处置计划与里程碑再计划记录；
4. 建立评审索引文档，明确8+份评审报告的版本演进与最新有效版本；
5. PMA上板风险纳入Risk_Management_Table并升级等级。

未关闭前不得进入最终封版。

---

## 5. 签署

| 角色 | 姓名 | 签字 | 日期 |
|------|------|------|------|
| 评审人（R7 项目经理） |  |  | 2026-08-12 |
| 评审组长 |  |  | 2026-08-12 |
| 被评审方项目经理 |  |  | 2026-08-12 |
