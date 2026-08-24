# 10G MAC IP FPGA 实现 — TR-2026-006 项目评审意见书

| 项目编号 | TR-10G-MAC-2026-006 |
|---------|---------------------|
| 评审性质 | TR-2026-005 最终闭环（2026-08-24）后的全量独立复核（第六轮 GJB 评审） |
| 评审日期 | 2026-08-24 |
| 评审依据 | GJB 9432-2018、GJB 438C-2021、GJB 9001C-2017、GJB 5000B、GJB 546A-2020、GJB 5310-2010、GJB 7400-2012、GJB/Z 35、GJB 151B-2013、IEEE 802.3-2015 |
| 评审对象 | MI-061 (A~G) 整改后全量产出物：RTL 39 模块 / 约束 2 份 / 46-TB 回归 / synth_verify_mi060j 实现基线 / docs 33 份文档 / GJB_Review_TR-2026-005 闭环档案 |
| 评审方法 | 代码静态分析、逐模块代码走查、工具报告核验（时序/CDC/DRC/Methodology/功耗）、文档交叉验证、回归日志审计、整改闭环真实性抽查 |
| **评审结论** | **有条件通过（P1 项 7 项限期整改后复审）** |
| **表决结果** | **赞成有条件通过 7 / 反对 4（11 角色，一人一票）** |

---

## 一、评审组组成与表决

| # | 角色 | 表决 | 核心理由 |
|---|------|------|---------|
| 1 | FPGA 高级架构师 | 赞成有条件 | 分层架构清晰，CDC 策略规范（格雷码 FIFO/3FF 复位同步/ASYNC_REG 双重标注）；顶层集成功能验证证据缺口（P1-01）须补齐 |
| 2 | FPGA 开发工程师 | 赞成有条件 | 代码质量总体良好、MI-061-B 五项 RTL 根治真实落地；SVA 断言存在过约束缺陷（P2-08） |
| 3 | FPGA 测试工程师 | **反对** | 46-TB 回归无 mac_10g_top 顶层 TB；覆盖率全部为估测值无 UCDB 精确数据；PRD 验收标准（10 万帧/HD=4）与实施严重不匹配 |
| 4 | FPGA 性能专家 | 赞成有条件 | 门禁指标达标（WNS=0.006/WHS=0.210/环路=0/CDC Unsafe=0/DRC=0）；但 WNS 近零裕量依赖 pblock 捆绑布局，军工环境鲁棒性存疑（P1-03） |
| 5 | FPGA 功耗专家 | **反对** | 功耗预算基准矛盾未决（PRD 30W vs 降额文档 1.0W）；结温链计算残留旧值 1.378W；置信度 Low 的提升路径（SAIF 回灌）未落地 |
| 6 | 安全专家 | 赞成有条件 | CRT-202 五处安全硬编码移除经逐行确认；但 clock_monitor/thermal_protect/wdt_hb_monitor/sec_boot_protect 四个安全关键模块无功能 TB（P1-02） |
| 7 | 项目经理 | 赞成有条件 | 五轮"评审-整改-复审"过程记录完整可信；风险管理表更新滞后（P2-11） |
| 8 | 产品经理 | **反对** | PRD 验收标准（F-001 十万帧随机测试、CRC HD=4 检出率）无对应验证证据，产品验收无法闭环 |
| 9 | FPGA 质量经理 | **反对** | MI-061-G 约束未经验证即闭环、bitstream 基线与 XDC 不同步；降额结温残留违背 LL-R-041 教训 |
| 10 | 过程质量管理 | 赞成有条件 | 闭环程序（独立监督组 IS1~IS5 复核）有创新且留痕；MI-061 整改抽查 6/7 真实落地 |
| 11 | 文档工程师 | 赞成有条件 | 文档体系 33 份齐备、supersede 关系清晰；数据一致性残留 2 处（结温链/预算基准） |

---

## 二、MI-061 整改闭环真实性抽查（本评审重点）

评审组对 TR-2026-005 最终闭环决议（Audit_Closure_TR-2026-005.md）声称的整改逐项独立抽查：

| 闭环声称 | 抽查方法 | 结果 |
|---------|---------|------|
| P0-001 回归 46/46 PASS | 审计 sim/mi059b_regression_log.txt：46 TB 逐项 PASS 标记、无 Error 残留、时间戳 2026-08-23 | **属实** ✅（但 4 TB 判定弱化，见 P2-10） |
| P0-002 功耗 1.399W 回灌四文档 | grep 验证 PRD L766（1.399W）、Power_Derating_Spec/Derating/Thermal_Margin | **属实** ✅（但 Derating §2.4 结温链残留 1.378W，见 P1-05） |
| P0-003 SVA disable iff 修正 | 读 mac_10g_top.sv L1007/L1016，均为 `disable iff(!s_axi_rst_n)` 且带 MI-061-A 注释 | **属实** ✅ |
| P0-004 LL-R-039~041 入库 | grep Lessons_Learned_Remediation.md L53-55 索引 + L1460/1482/1504 详情 | **属实** ✅ |
| P0-005 CM 补齐（MI-061-G 约束） | 读 mac_10g.xdc L178-184：temp_sensor_i[15:0]+heartbeat_i false_path 存在 | **约束存在，但未经验证** ⚠️（见 P1-04） |
| P1-002 Tj_max=100°C 回灌 PRD | grep PRD L767：Tj_max=100°C 工业级 | **属实** ✅ |
| P1-003 RTM WNS=0.006 回灌 | timing_summary_impl.rpt L132：WNS=0.006/WHS=0.210 与 RTM 一致 | **属实** ✅ |

**抽查结论**：7 项闭环声称中 6 项完全属实、1 项部分属实（约束存在但验证证据链断裂）。相比 TR-003 时期"闭环验证证据失实"（CRT-205），本项目闭环诚信度显著改善，独立监督组机制有效。

---

## 三、分域评审意见

### 3.1 RTL 代码与架构（高级架构师 + 开发工程师）

**做得好的方面**：
- CDC 设计规范：cdc_async_fifo.sv 采用标准格雷码指针（满判断最高两位取反比较、空判断全位比较）、reset_sync.sv 3 级 FF 同步链 + ASYNC_REG 标注 + 释放 SVA；XDC 与 RTL 双重 ASYNC_REG（defense-in-depth）
- rx_engine_10g.sv MI-061-B 整改真实：CRC_MAGIC 参数化（L25-28）、FCS 拍剥离（L258-279）、状态机含 default 分支
- PMA 双模型切换机制清晰：`ifdef BEHAVIORAL` 走行为模型、综合路径走 GTHE4 真实原语（pma_gtys_wrapper.sv L69-225）
- sec_boot_protect.sv：TAMPER_LOCK 自保持 + tamper_lock_sticky SVA 形式化证据（L232-248）
- 安全硬编码移除 5/5（UNLOCK_CODE→参数、temp_i/heartbeat_i→真实输入、failsafe_combined→组合逻辑、promiscuous→安全默认 1'b0）

**问题**：
- **[P1-01]** 集成验证层级缺口（详见 3.3）
- **[P2-08]** SVA 断言过约束：mac_10g_top.sv L1006-1019（AS-04/AS-05）要求 AXI 握手后下一拍 awvalid/arvalid 必须拉低，**禁止背靠背 AXI 事务**——用户集成侧背靠背写操作将触发断言误报，作为交付 IP 属可用性缺陷；AS-03 a_tx_fifo_no_ovf（L1001）断言 `!fifo_full` 永真约束，FIFO 满为合法反压状态，且 property 形参 fifo_empty 未使用
- **[P3-17]** AS-06 p_link_up_stable（L1024-1027）仅保证一拍稳定，断言强度弱

### 3.2 约束 / 时序 / 功耗 / 可靠性（性能专家 + 功耗专家）

**做得好的方面**：
- 门禁证据链完整：synth_verify_mi060j/ 含综合+实现双阶段 9 类报告 + bitstream + routed DCP，实现后 WNS=0.006ns / WHS=0.210ns / TNS=0 / 22 万端点全通过，与 RTM 回灌数据一致
- CDC 约束策略有据：MI-044 移除 set_clock_groups 改用 set_max_delay -datapath_only 保留 CDC 路径可见性（决策有记录）；clock-as-data 显式 false_path + ASYNC_REG（L155-160）
- hold 裕量工程手段合理：set_clock_uncertainty -hold 0.200 三域全局（L225-227，LL-R-036 教训固化）
- 降额分析框架完整：13 项参数判定、等级 II 降额、100°C 极限 FAIL 如实披露并限部署 ≤85°C
- 资源利用率健康：BRAM 19.96%、GTHE4 1 通道（4.17%），无拥塞风险

**问题**：
- **[P1-03]** WNS=0.006ns 近零裕量鲁棒性风险：pcs_clk 域关键路径（BER monitor FIFO 布线，原 2ps 违例）依赖 pblock 物理捆绑（mac_10g.xdc L239-241）收敛；实测条件为 -2 速度等级 / 结温 26.4°C / 典型电压。军工全温域（-40~+100°C）与 Vccint ±3% 容差下该路径极大概率违例。GJB 5310 要求时序裕量留足环境波动余量。**要求**：提供多工艺角/全温域时序复算报告，或对该路径增加流水级
- **[P1-04]** MI-061-G 约束未经验证即闭环：TIMING-18×17 消除的结论基于"false_path 严格减少受约束端点"的**推理**而非重跑验证；当前交付的 mac_10g_top.bit 基线不含该约束（Audit_Closure_TR-2026-005.md L113 自认"需在下次综合+实现验证中确认"）。闭环证据链断裂，违背 LL-R-039"证据必须归档可复现"
- **[P1-05]** 降额结温链残留旧功耗值：Derating_Analysis_MI050.md §2.3 已回灌 1.399W，但 §2.4 结温计算仍用 1.378W（"85 + 1.378 × 1.0 = 86.378"），正确值应为 86.399°C / 余量 13.601°C。数值影响虽小，但直接违背本项目 LL-R-041"关键参数每次实现后必须触发跨文档交叉校验回灌"教训
- **[P1-06]** 功耗预算基准矛盾：PRD §10.1（L769）称"功耗预算 30W"，Power_Derating_Spec.md 与 Derating_Analysis 称"功耗预算 1.0W（MI-050-A），实测已超预算（余量 -39.9%）"。两处预算定义相差 30 倍且未做预算变更审批。按 GJB 9001C，预算变更应走正式变更控制
- **[P2-09]** CDC Unknown 端点未分析：cdc_impl.rpt 显示 s_axi_aclk→pcs_clk 512 端点中 **478 Unknown**、xgmii_clk→pcs_clk 65 Unknown 等合计约 561 端点工具无法判定结构安全性；门禁仅验证 Unsafe=0 / No ASYNC_REG=0 即通过，Unknown 端点需逐条人工确认或补充 ASYNC_REG 标注
- **[P2-13]** I/O 时序约束值为通用典型值（2.0/1.0ns），无板级器件数据手册与 PCB 走线延迟依据；军工板级联调存在返工风险
- **[P2-15]** 实现后 methodology 残留 39 Warning：SYNTH-6×18（RAM 时序次优）、AVAL-324×3（硬块未 LOC）、TIMING-9×1（Unknown CDC Logic）、TIMING-18×17（待 P1-04 验证消除）
- **[P3-16]** 功耗置信度 Low（翻转率默认估算、I/O 活动率未指定）：SAIF 回灌提升置信度的计划依赖 Phase 2 上板，须纳入板级验证强制项

### 3.3 验证与测试（测试工程师）

**做得好的方面**：
- 回归基础设施完备：run_regression_mi059b.ps1 自动收集 TB、`[FAIL]`/Error 计数自动判定；46 TB 全 PASS 无 Error 残留（2026-08-23 12:13:09–12:19:22）
- 单元级 TB 自检质量良好：tb_rx_engine_10g.sv（L78-203）覆盖正常帧/短帧/错误 FCS/back-to-back/RX 复位/SFD 边界并自动计数判 PASS/FAIL；tb_tx_engine_10g.sv 覆盖六类场景
- 覆盖率能力约束如实声明（WebPACK 无 coverage license），并制定短/中/长期路线图

**问题**：
- **[P1-01]** 集成验证层级缺口：tb_mac_10g.sv 注释自证"mac_10g_top has a totally different interface — instantiating it caused 18 elaboration errors. Use mac_core_10g instead"（L108-111）——**所谓集成 TB 实际 DUT 为 mac_core_10g**；tb_mac_10g_fullchain 为 PCS/PMA 链路级 TB；tb/ 目录下的 mac_10g_top_tb.sv **不在 46-TB 回归清单内**。结论：顶层（CDC FIFO 互连 + mgmt 集成 + 安全逻辑协同）无任何功能仿真证据，仅经静态综合/实现/bitstream 验证。GJB 9432-2018 要求集成测试充分性，模块级通过不能替代集成级（本项目 LL-R-040 自我教训）
- **[P1-02]** 安全关键模块无 TB：mgmt 10 模块中 clock_monitor、thermal_protect、wdt_hb_monitor、sec_boot_protect 四个安全监测模块无功能测试平台（tb/ 目录下 clock_monitor_tb、thermal_protect_tb 存在但未纳入回归）。安全功能仅经 RTL 走查与 SVA 断言覆盖，无激励级验证
- **[P1-07]** PRD 验收标准与验证实施不匹配：PRD F-001 要求"64~16384 字节帧收发 100% 正确，覆盖 10 万帧随机测试"、CRC32 检出率 HD=4 验收；实际 tb_mac_10g 仅 6 个确定性场景（64B/1518B/背靠背×5/PAUSE/VLAN），无 16384B jumbo TC、无随机帧长/内容激励、帧数量级为数十帧、HD=4 检出率无专项测试。RTM 若将该需求标记为"已验证"则构成追溯失实
- **[P2-10]** 回归判定弱化 TB：46 TB 中 4 个（tb_min、tb_rx_debug、tb_pcs_csr_if 为 "PASS (no explicit marker, exit 0)"，tb_stats_collector 为 "PASS (with notes)"）无显式自检标记仅靠退出码判定；tb_min/tb_rx_debug 属调试 TB 混入回归清单
- **[P3-19]** 回归总时长约 6 分钟，集成级 TB 时长偏短；建议 TB 结束打印帧计数/断言命中数自证激励充分性；coverage_report_phase5.md §1.2 集成 TB 状态"待运行"未随 08-23 回归更新

### 3.4 文档 / 配置管理 / 过程质量（文档工程师 + 过程质量管理 + FPGA 质量经理）

**做得好的方面**：
- 文档体系对照 GJB 438C 齐备：SRS(PRD)/SDP/HLD/DD/SUM/STP/RTM/接口文档 33 份，命名规范与 supersede 关系清晰（REV-INDEX）
- 评审档案完整：TR-002~005 四轮 GJB 评审全套留痕，MI-040~061 二十余批次微改进记录可追溯
- 独立监督组（IS1~IS5）复核机制为闭环诚信提供程序保障
- 三处关键参数（功耗 1.399W / Tj_max 100°C / WNS 0.006ns）在 PRD/RTM 主链路回灌到位

**问题**：
- **[P1-05/P1-06]**（同 3.2）结温链残留 1.378W、功耗预算 30W vs 1.0W 矛盾
- **[P2-11]** 风险管理表更新滞后：文档头"最后更新 2026-08-06"，多数风险（RISK-001 时序收敛、RISK-003 CDC 等）状态停留 Open，未随 TR-005 闭环与 MI-061 实绩更新。GJB 9001C 7.1.6 要求风险动态管理。**要求**：按当前实绩刷新全部风险状态与残余风险再评估
- **[P2-12]** GJB 438C 正式格式转换计划（T+30 天，约 2026-09-05 到期）执行风险：全量文档重排+签署链补齐工作集中无缓冲；当前 Markdown 基线审批签署栏不完整（多为单编制人无审核/批准签署）；建议分批转换、优先交付级文档（PRD/RTM/SUM）
- **[P2-14]** 核心文档密级标注不统一（PRD 有"密级: 内部"，其余未逐一核对）；GJB 438C 要求每份文档标注密级

### 3.5 安全设计（安全专家）

**做得好的方面**：
- CRT-202 五处安全硬编码移除经 TR-005 逐行确认（本评审复核属实）：UNLOCK_CODE 改 KEY^MASK 混淆参数、真实传感器输入接入、failsafe 组合逻辑入中断上报、promiscuous 安全默认
- sec_boot_protect 状态机转移逻辑完备，TAMPER_LOCK sticky 经 SVA 形式化验证（须复位方可解除）
- 安全需求→设计→断言链条存在（Security_Design_Spec.md + RTL SVA）

**问题**：
- **[P1-02]**（同 3.3）四个安全模块无激励级功能 TB——篡改注入、过温三级保护、心跳丢失、时钟丢失等安全场景未经仿真验证。GJB 546A failsafe 要求验证充分性不足
- **[P3-18]** 解锁密钥比较（sec_boot_protect.sv L145-163）建议确认恒定时间比较实现，防时序侧信道；32-bit KEY^MASK 密钥强度评估应在 Security_Design_Spec 中给出论证

### 3.6 项目与产品管理（项目经理 + 产品经理）

**做得好的方面**：
- TDD + 微改进开发方法全程贯彻，Phase 1~6 阶段划分与评审点设置满足 GJB 5000B 阶段评审要求
- 经验教训闭环机制成熟：LL-R-039~041 真实入库且转化为检查清单/CI 脚本/门禁

**问题**：
- **[P1-07]**（同 3.3）PRD 验收标准与验证实施不匹配——产品验收无法闭环
- **[P2-11]**（同 3.4）风险表滞后
- **[P3-20]** 板级验证计划应前置到 User_Manual/Integration_Guide 的强制使用条件中，确认两文档已含"部署环境温度 ≤85°C"约束

---

## 四、问题清单汇总

| 级别 | 编号 | 摘要 | 责任域 | 建议期限 |
|------|------|------|--------|---------|
| **P1（严重）** | P1-01 | mac_10g_top 顶层无功能仿真（46TB 无顶层 TB，集成 TB 实为 mac_core 级） | 测试/架构 | T+14d |
| **P1（严重）** | P1-02 | 四个安全关键模块（sec_boot/thermal/wdt/clock_monitor）无 TB | 测试/安全 | T+14d |
| **P1（严重）** | P1-03 | WNS=0.006ns 近零裕量依赖 pblock，全温域/电压容差鲁棒性无证据 | 性能 | T+10d |
| **P1（严重）** | P1-04 | MI-061-G 约束未重跑综合+实现验证即闭环，bitstream 与 XDC 不同步 | 质量/性能 | T+7d |
| **P1（严重）** | P1-05 | Derating §2.4 结温链残留 1.378W，回灌不彻底，违 LL-R-041 | 功耗/文档 | T+3d |
| **P1（严重）** | P1-06 | 功耗预算 30W（PRD）vs 1.0W（降额）矛盾未走变更审批 | PM/功耗 | T+7d |
| **P1（严重）** | P1-07 | PRD 验收标准（10 万帧/HD=4/16384B）与验证实施不匹配 | 产品/测试 | T+14d |
| P2（一般） | P2-08 | SVA 过约束（AS-04/05 禁背靠背 AXI、AS-03 禁 FIFO 满） | 开发 | T+14d |
| P2（一般） | P2-09 | CDC 约 561 Unknown 端点未人工确认 | 性能 | T+14d |
| P2（一般） | P2-10 | 4 个回归 TB 判定弱化（exit-0 判定/调试 TB 充数） | 测试 | T+7d |
| P2（一般） | P2-11 | 风险表滞后（多数停留 2026-08-06 未随实绩更新） | PM | T+7d |
| P2（一般） | P2-12 | GJB 438C 转换 T+30d 到期风险、签署链不完整 | 文档 | T+30d |
| P2（一般） | P2-13 | I/O delay 约束无板级参数依据 | 性能 | 板级前 |
| P2（一般） | P2-15 | methodology 残留 39 Warning（SYNTH-6×18/AVAL-324×3 等） | 开发/性能 | T+14d |
| P3（建议） | P3-16~20 | 功耗置信度提升路径、密钥恒定时间比较、85°C 强制声明、断言强度、TB 激励自证 | 各域 | 板级阶段 |

**统计**：P0 阻断 0 项 / P1 严重 7 项 / P2 一般 7 项 / P3 建议 5 项。

---

## 五、评审结论

1. **总体结论：有条件通过**（7/11 赞成）。相较 TR-2026-005（6/9 赞成、5 项 P0），本项目无 P0 阻断项，MI-061 整改抽查 6/7 真实落地，客观工具证据链（synth_verify_mi060j）完整可信，五轮评审-整改循环过程质量持续提升，予以肯定。

2. **通过前置条件（P1 项全部闭环后由评审组复审确认）**：
   - RC-1：补 mac_10g_top 顶层功能 TB 并纳入回归（含 CDC FIFO 反压、mgmt 通路、安全逻辑协同至少各 1 场景），回归清单据实修正（P1-01/P2-10）
   - RC-2：补四个安全模块 TB（篡改注入/过温三级/心跳丢失/时钟丢失场景），安全回归从"静态移除确认"升级为"激励级验证"（P1-02）
   - RC-3：提交 WNS=0.006ns 路径的全温域/多工艺角时序复算报告，或完成该路径流水线优化后重跑实现（P1-03）
   - RC-4：MI-061-G 约束下重跑综合+实现，确认 TIMING-18×17 消除且 WNS/WHS 不劣化，更新 bitstream 基线（P1-04）
   - RC-5：修正 Derating §2.4 结温链（1.378→1.399W）并全文交叉校验（P1-05）
   - RC-6：统一功耗预算口径（30W vs 1.0W）并走正式变更审批（P1-06）
   - RC-7：PRD 验收标准与验证实施对齐：补 16384B jumbo/随机帧长激励/HD=4 专项 TB，或走需求变更将验收标准修订至可实施水平——二选一，禁止 RTM 虚假追溯（P1-07）

3. **遗留跟踪项**：板级验证（Phase 2）前完成 P2-13（板级 I/O 参数约束）、P3-16（SAIF 功耗置信度）、P3-20（85°C 部署约束入 User_Manual）；GJB 438C 格式转换按计划执行（P2-12）。

4. **对既往评审体系的意见**：TR-003~005 引入的独立监督组复核、"证据必须归档可复现"（LL-R-039）、"关键参数跨文档交叉校验"（LL-R-041）三项机制成效显著，建议固化为项目级标准流程；本次发现的 P1-04/P1-05 恰为该两项机制执行不彻底的残留，应将"约束变更后必须重跑实现验证"增补为 LL 新条目。

---

## 六、附：评审证据索引

| 证据 | 位置 |
|------|------|
| 实现后时序 WNS=0.006/WHS=0.210 | synth/reports/synth_verify_mi060j/timing_summary_impl.rpt L132 |
| 功耗 1.399W/置信度 Low | synth/reports/synth_verify_mi060j/power_impl.rpt L33-41 |
| CDC Unknown 端点 | synth/reports/synth_verify_mi060j/cdc_impl.rpt L17-22 |
| methodology 39 Warning | synth/reports/synth_verify_mi060j/methodology_impl.rpt L26-33 |
| 集成 TB 实为 mac_core 级 | sim/tb_mac_10g.sv L108-111 |
| 回归 46/46 PASS | sim/mi059b_regression_log.txt L111-161 |
| SVA 修正属实 | rtl/top/mac_10g_top.sv L1007/L1016 |
| MI-061-G 约束存在 | constraints/mac_10g.xdc L178-184 |
| pblock 时序捆绑 | constraints/mac_10g.xdc L239-241 |
| 结温链残留 1.378W | docs/Derating_Analysis_MI050.md §2.4（L82-86） |
| 预算 30W 表述 | docs/PRD_10G_MAC_IP.md L769 |
| LL-R-039~041 入库 | docs/Lessons_Learned_Remediation.md L53-55 |
| 覆盖率估测方法 | docs/coverage_report_phase5.md §0.2 |

---

> **本评审意见书由 TR-2026-006 评审组（11 角色）出具，依据现场代码走查、工具报告核验与文档交叉审计证据形成。P1 项整改完成后提交复审，复审通过方视为本评审最终闭环。**
>
> 评审组长（签）：＿＿＿＿＿＿＿　项目经理（签）：＿＿＿＿＿＿＿　质量经理（签）：＿＿＿＿＿＿＿
>
> 日期：2026-08-24
