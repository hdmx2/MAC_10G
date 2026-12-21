# TR-2026-004 评审意见 — 产品经理+FPGA质量经理+文档工程师

> **评审编号**: TR-2026-004
> **评审角色**: D8 产品经理 / D5 FPGA 质量经理 / D11 文档工程师（联合）
> **评审依据**: GJB 438C《军用软件开发文档通用要求》、GJB 5000B-2021《军用软件研制能力成熟度模型》、GJB 7400-2012《军用网络设备可靠性要求》、GJB 546A-2020《军用电子设备 failsafe 设计要求》、GJB 5435
> **评审日期**: 2026-08-13
> **被评项目**: 10G MAC IP FPGA（MAC_10G，xczu15eg-ffvb1156-2-i，工业级）
> **前序评审**: TR-2026-003 已于 2026-08-13 闭环通过；本次为新一轮文档体系/GJB 合规/可追溯性评审
> **评审方法**: 全量阅读 17 份指定文档 + 3 份实测报告（synth_verify_mi059f）交叉验证 + RTL csr_reg_map.sv 抽查 + 仿真日志核验

---

## 一、评审范围

本次评审覆盖以下 17 份文档与 3 份 Vivado 实测报告，并抽查 RTL 与仿真日志：

| 类别 | 文档/报告 |
|------|----------|
| 核心需求/设计 | PRD_10G_MAC_IP.md、High_Level_Design.md、Detailed_Design.md、Development_Plan.md |
| 接口/用户文档 | Integration_Guide_10G_MAC_IP.md、User_Manual_10G_MAC_IP.md、CSR_Register_Map.md |
| 追溯/修订 | RTM_10G_MAC_2026-002.md、REV-INDEX-10G-MAC.md |
| 功耗/热/安全/可靠性 | Power_Derating_Spec.md、Thermal_Margin_Analysis_MI050.md、Security_Design_Spec.md、MTBF_Analysis_Report.md |
| 验证 | coverage_report_phase5.md |
| 实测数据 | power_impl.rpt、utilization_impl.rpt、timing_summary_impl.rpt（synth_verify_mi059f） |
| RTL/日志抽查 | rtl/mgmt/csr_reg_map.sv、sim/tb_mgmt/xsim.log、sim/tb_fullchain/xsim.log |

评审重点聚焦任务指定的 12 项：GJB 438C 转换状态、功耗数值一致性（CRT-108 回归）、热分析 Tjmax 基准、资源利用率一致性、CAM 验收标记、RTM 可追溯性、PRD 质量目标、文档版本一致性、修订索引完整性、覆盖率报告真实性、CSR 寄存器映射、User Manual 完整性。

---

## 二、GJB 合规性检查（重点 1–12 逐项验证结论）

### 重点 1：GJB 438C 转换状态（RT-2）— **不通过**
- PRD 文首声明 GJB 438C 转换计划在 MI-049-D 中制定（T+30d 完成），但**全仓库检索未发现 MI-049-D 文件**，转换计划实际不存在，RT-2 仍为开放项。
- 当前 PRD/HLD/DD/RTM 均为 Markdown，**缺 GJB 438C 规定的正式要素**：签署页为空白占位符（`________`）、修改记录不完整（多数文档仅 1–2 行）、无标准化审查栏、无术语定义统一页（PRD 附录 B 有术语但未按 438C 模板）、无版次/密级/页眉页脚规范化。
- 直接影响 Phase 3 认证验收（AC 全部 + GJB 438C 合规），无法通过第三方审查。

### 重点 2：功耗数值一致性（CRT-108 回归验证）— **回归未闭环（P0）**
实测 `power_impl.rpt`（synth_verify_mi059f, 2026-08-13）权威值：

| 参数 | 实测值 |
|------|--------|
| Total On-Chip Power | **1.378 W** |
| Dynamic / Device Static | 0.642 W / 0.736 W |
| GTH（1×GTHE4） | 0.130 W |
| Junction Temperature | 26.4°C |
| Confidence Level | **Low** |
| Max Ambient | 98.6°C |

文档数值矛盾汇总（**确认第一批评审 CRT-108 回归**）：

| 文档 | 引用功耗 | 问题 |
|------|---------|------|
| Power_Derating_Spec §1.1/§1.2 | 0.782 W | GTY 存根期旧值，GTY 收发器 0.000W（未激活） |
| Power_Derating_Spec §2.4 | 1.209 W | MI-057 回灌值，与 §1.1 自相矛盾 |
| Thermal_Margin_Analysis §2.1 | 0.782 W | 全报告基于旧值，热计算失效 |
| PRD §10.1 MI-057-D 注 | 1.209 W | 过时 |
| RTM R-005 | "余量 0.146W"（隐含 0.854W） | 与上述均不符 |
| **power_impl.rpt（实测）** | **1.378 W** | 权威值 |

- **Power_Derating_Spec 内部出现 0.782/1.209/1.378W 三值矛盾**，证实第一批评审发现 #1。
- **功耗预算 1.0W（MI-050-A）被实测 1.378W 超出 37.8%**，但 Power_Derating_Spec §1.3 仍判定 PASS（基于 0.782W 的 21.8% 余量）——判定结论错误。
- **置信度矛盾**：实测为 Low，Power_Derating_Spec §2.4 声称已提升至 Medium（MI-057-E），与实测不符。

### 重点 3：热分析 Tjmax 基准 — **基准错误（P0）**
- 器件 `xczu15eg-ffvb1156-2-i` 末缀 `-i` = 工业级，timing_summary_impl.rpt 标注 `Temperature Grade: I`，工业级 Tjmax = **100°C**。
- Thermal_Margin_Analysis §1.1 采用 `Tj_abs=125°C（器件规格）` —— **125°C 为扩展级（Extended）值，工业级错误**；其 `Tj_limit=105°C（GJB 546A 等级II）` 已超过工业级器件绝对上限 100°C，降额基准本身无效。
- PRD §10.1 MI-057-D 注同样采用 `Tj_max=125°C`（错误）。
- **MTBF_Analysis_Report §2 正确采用"工业级最坏 +100°C"**，与 Thermal_Margin_Analysis 直接冲突——同项目两份文档对同一器件 Tjmax 取值不一致。
- 以实测 1.378W、θJA=1.0°C/W 重算：100°C 环境下 Tj=101.4°C，已**超过工业级 100°C 绝对限**；power_impl 给出 Max Ambient=98.6°C，与 100°C Tj 一致，反证 Thermal 文档 125°C 基准错误。

### 重点 4：资源利用率一致性 — **部分通过/部分严重不符（P0/P1）**
实测 `utilization_impl.rpt`（synth_verify_mi059f）权威值：

| 资源 | 实测 | 可用 | 利用率 |
|------|------|------|--------|
| CLB LUTs | **4,170** | 341,280 | 1.22% |
| CLB Registers | **5,898** | 682,560 | 0.86% |
| Block RAM Tile | **188.5** | 744 | **25.34%** |
| GTHE4_CHANNEL | 1 | 24 | 4.17% |
| GTHE4_COMMON | 1 | 6 | 16.67% |

- **Integration_Guide §1.2 已声明 GTY 存根前提（MI-058-D 修复验证通过）**， pcs_clk 频率 390.625→322.266MHz 已修正（§3.2）——此两项 MI-058-D 修复确认有效。
- **但 Integration_Guide §1.2"MI-057 实测"列 LUT~21,000 / FF~26,000 为估算值，与实测 4,170/5,898 偏差约 5 倍**，不可作为资源规划依据（文档自注"估算值"，但仍写入集成手册误导集成方）。
- **User_Manual §1.3 仍引用 GTY 存根旧值"889 LUT / 756 FF / 128 BRAM / WNS=+1.233ns"**，MI-058-D 未回灌用户手册。
- **BRAM 资源门禁造假（P0）**：PRD §11.6.2 / AC-106 门禁"BRAM ≤ 100"，实测 **188.5 > 100**，超限 88.5%，但 PRD §11.6.2 该行标记 ✅。
- **User_Manual §2.1 pcs_clk 仍标 390.625MHz**，未随 Integration_Guide 一并修正。

### 重点 5：CAM 验收标记 — **标记修正但实现未完成（P1）**
- PRD §11.6.2 / RTM F-007 已由 MI-058-D 修正为 ⚠️（"当前 1 精确匹配 + 64-bit hash 过滤，完整 32 条目 CAM 阵列待 MI-059 P1 整改"）——**标记修正验证通过**。
- **但完整 32 条目 CAM 阵列仍未实现**：RTL csr_reg_map.sv 第 223 行 `hash_table_o = {hash_table_high_reg, hash_table_low_reg}` 证实为 hash 过滤方案；MI-059 未补齐 CAM 阵列。
- **Detailed_Design §5.1 虚假文档**：仍描述"32 条目 CAM 并行匹配""CAM_ENTRIES=32""cam_wr_addr_i[5]（0–31）""32 路地址比较器并行"——与实际 hash 实现完全不符，文档超前于实现。
- HLD（§3.4/§9）、User_Manual §1.1/§4.3（"32 条目 CAM + 64-bit Hash""共 32 条目 n=0..31"）均过度宣称 32 条目已实现。

### 重点 6：RTM 可追溯性 — **存在断链与编号错位（P1）**
- **F 编号错位**：RTM §2.10 标"F-013: 中断聚合"、§2.11 标"F-014: Clause45 MDIO"；但 PRD §3.10=F-014 中断、§3.11=F-015 MDIO、§3.9=F-013 AXI4。**RTM 将中断/MDIO 的 F 编号整体错位**，导致 PRD↔RTM 追溯链断裂。
- **时序值错误且 WNS/WHS 搞反**：RTM §3 P-001 标"WNS=0.100ns / WHS=0.010ns"；实测 timing_summary 为 **WNS=0.010ns / WHS=0.210ns**——RTM 把 WNS 与 WHS 数值互换且均与实测不符。
- **状态自相矛盾**：RTM §5 S-003/S-004 标 ✅，但备注列"RTL（待实现）/TB（待补充）"——✅ 与"待实现"矛盾，统计 §8"18 项 ✅"含此两项，占比失真。
- RTM R-005 功耗"1.0W MET 余量 0.146W"与所有功耗文档均不符（见重点 2）。
- T-001 BIST 标 ❌（PRD §8.1 为强制需求），属未实现需求未闭环。

### 重点 7：PRD 质量目标 — **多处门禁状态不实（P0/P1）**
- **BRAM 门禁 ≤100 标 ✅，实测 188.5 超限（P0，见重点 4）**。
- **WNS 门禁标"WNS=0.100ns"，实测 0.010ns**（数值错 10 倍，虽仍 ≥0 但裕量极小，1 个 corner 抖动即可能违例）。
- **WHS 门禁标"WHS=0.010ns（MI-057）"，实测 0.210ns**——数值错误（WHS 实际满足 0.2ns 目标，但 PRD 引用值错）。
- CAM 门禁 ⚠️（正确，见重点 5）。
- §11.6.2"模块级 56 TC 100% 通过"措辞易被理解为全设计覆盖，实际仅 5 个 PCS/PHY 模块（见重点 10）。

### 重点 8：文档版本一致性 — **GJB 版本未统一（P1）**
- DevPlan / MTBF 经 MI-058-D 统一为 GJB 7400-2012、GJB 546A-2020、GJB 5000B-2021（验证通过）。
- **但 PRD §2.1 仍写"GJB 7400 | 军用网络设备可靠性通用要求"（无年份，且标题错为"通用要求"，正确为《军用网络设备可靠性要求》）、"GJB 546A"（无年份）**；HLD、Power_Derating_Spec、Thermal_Margin_Analysis、Security_Design_Spec 同样无年份。
- PRD §2.1 GJB 引用清单**缺失 GJB 5435（安全）、GJB 5000B（过程）**，而 Security_Design_Spec / DevPlan / RTM 均引用 GJB 5435。
- **MI-058-D 版本统一工作不完整**，仅覆盖 DevPlan/MTBF，未回灌 PRD/HLD/Power/Thermal/Security。

### 重点 9：修订索引完整性 — **未同步 TR-003 闭环（P1）**
- REV-INDEX §2.2"当前有效评审"仍为 TR-2026-002"不通过（需整改后复审）"，**未记录 TR-2026-003 已于 2026-08-13 闭环通过**。
- §4 MI-059 状态仍为"🔄 进行中"，与 TR-003 闭环事实不符。
- **无 TR-2026-004 条目**，MI-058-D/MI-059 的逐项修正未入索引（仅 §4 一张状态汇总表，无修正明细）。

### 重点 10：覆盖率报告真实性 — **声称失实（P0）**
- coverage_report_phase5.md §1.1 声称"56/56 100% PASS"。
- **实测仿真日志核验**：
  - `sim/tb_mgmt/xsim.log`（2026-08-13 运行）明确记录 `=== RESULT: 28 PASS, 1 FAIL ===`，TC14 `[TC FAIL] TC14 — PCS_CTRL unaffected by MAC write`（CSR 地址别名 bug）。**第一批评审"实际有失败"发现确认**。
  - `sim/tb_fullchain/xsim.log` 记录 `=== FULLCHAIN RESULT: 18 PASS, 0 FAIL ===`，但 coverage_report §1.2 仍标 tb_fullchain"待运行"——报告未更新。
- **"56/56"统计范围仅 5 个 PCS/PHY 模块**（pcs_gearbox/ber_monitor/elastic_buffer/pma_wrapper/phy_adapt），**排除管理域（csr_reg_map/intr/mdio/stats）、MAC 核、全链路**，却以"模块级"措辞呈现，误导性强。
- §2.3 覆盖率估测 行~85%/分支~82%/FSM~90% 均**未达标**（目标 95/95/100）。
- 分支覆盖率目标 DevPlan=90% vs coverage_report=95%，MI-058-D 改 90% 未同步至覆盖率报告。

### 重点 11：CSR 寄存器映射 — **多套方案冲突 + RTL bug（P0）**
- **两套地址方案并存冲突**：
  - 方案 A（RTL csr_reg_map.sv 第 66–72 行 + CSR_Register_Map.md）：PCS 0x000 / PMA 0x100 / MDIO 0x200 / INTR 0x300 / STATS 0x400 / MAC 0x600。
  - 方案 B（User_Manual §4 + Detailed_Design §5.5.3/§5.5.4；2026-12-21 勘误：原引 §2681/§2724 实为 DD 文件行号，DD 无该编号章节，改按实际章节引用）：MAC_CONTROL 0x400 / CAM 0x420 / MDIO 0x520 / PCS_STATUS 0x6A0 / STATS 0x6E0 / IRQ 0xA00 / WDT 0xA40。
  - 两套方案 MDIO 地址（0x200 vs 0x520）、MAC 地址（0x600 vs 0x410）完全不同，文档与 RTL 无法对齐。
- **MDIO_CTRL 位定义三处矛盾**：
  - RTL csr_reg_map.sv 第 235 行：bit31=start, bit30=clause45_en, bits[29:28]=op, bits[20:16]=phy_addr, bits[4:0]=devad。
  - CSR_Register_Map.md 0x200：bit0=cmd_start, bits[2:1]=op, bit3=clause45_en。
  - User_Manual §4.4 0x524：bit[4:0]=op, bit[12:8]=phyad, bit[20:16]=regad。
  - 三者位定义完全不兼容。
- **AXI4-Lite 地址位宽冲突**：PRD §5.3 = 16-bit；User_Manual §3.1.4 = 12-bit（awaddr/araddr 均标 12）。
- **RTL CSR 地址别名 bug（P0）**：TC14 失败"PCS_CTRL unaffected by MAC write"，证明 MAC 地址写操作影响了 PCS_CTRL，CSR 地址译码存在别名/隔离缺陷。
- **GTY 通道数**：User_Manual §3.1.3 标"gty_txp/n | 4 | 4 lanes"，实测仅 1 个 GTHE4_CHANNEL。

### 重点 12：User Manual 完整性 — **多处过时/失实（P1）**
- §1.3 关键指标仍为 GTY 存根旧值（889 LUT / 756 FF / 128 BRAM / WNS=+1.233ns），未回灌 MI-057/MI-059 实测。
- §2.1 pcs_clk=390.625MHz（未修正）。
- §3.1.4 AXI4-Lite 地址 12-bit（与 PRD 16-bit 冲突）。
- §1.1/§4.3 宣称"32 条目 CAM"（实际未实现）。
- §4.2 MAC_CONTROL 默认值 `0x0000_0003`（tx_en=1, rx_en=1）——**违反 PRD S-002.4 failsafe"TX/RX 路径默认禁止"**（P0，见问题 P0-4）。
- §4.9 文档化 11 路中断聚合，但 RTM F-013 备注ISS-015"中断聚合未实现"——文档描述了未实现功能。
- §7 故障排查仅覆盖 6 类常见现象，缺 CAM 更新冲突、CDC 反压、热保护恢复等场景；无 failsafe 默认值一览表。

---

## 三、发现的问题（P0/P1/P2 分级）

### P0 级（致命，阻塞交付）

#### P0-1 功耗实测超预算且 CRT-108 回归未闭环
- **描述**：实测 1.378W 超 1.0W 预算 37.8%，Power_Derating_Spec/Thermal_Margin_Analysis 仍引用 0.782W，Power_Derating_Spec 内部三值矛盾（0.782/1.209/1.378W），判定结论 PASS 错误。
- **GJB 依据**：GJB 546A 降额准则、GJB 7400-2012 §5.2 功耗与热设计。
- **证据**：power_impl.rpt（1.378W, Confidence Low）；Power_Derating_Spec §1.1/§1.3/§2.4；Thermal_Margin_Analysis §2.1；PRD §10.1；RTM R-005。
- **整改建议**：① 全部功耗/热文档回灌 1.378W；② 重算预算余量（实际为负，FAIL），重做降额判定；③ 重新评估 1.0W 预算合理性或优化动态功耗；④ 置信度恢复 Low 并制定 SAIF 回灌计划；⑤ CRT-108 不得宣告闭环。

#### P0-2 热分析 Tjmax 基准错误（工业级误用扩展级 125°C）
- **描述**：工业级器件 Tjmax=100°C，Thermal_Margin_Analysis 采用 125°C（扩展级），降额限值 105°C 已超工业级绝对上限，热裕量全报告失效。
- **GJB 依据**：GJB 546A 降额准则、GJB 7400-2012 §5.4。
- **证据**：Thermal_Margin_Analysis §1.1（Tj_abs=125, Tj_limit=105）；PRD §10.1（Tj_max=125）；MTBF §2（正确用 100°C，反证冲突）；timing_summary（Grade I）；power_impl（Max Ambient 98.6°C）。
- **整改建议**：① Tj_abs 改为 100°C，重算降额限值（等级II 应 ≤90°C）；② 以 1.378W 重做全温域结温表；③ 统一 MTBF/Thermal/PRD 三处 Tjmax；④ 评估 100°C 环境下 Tj 是否超限并加严散热。

#### P0-3 BRAM 资源门禁超限但标记通过
- **描述**：PRD §11.6.2 / AC-106 门禁 BRAM ≤ 100，实测 188.5 超限 88.5%，仍标 ✅。
- **GJB 依据**：GJB 7400-2012 验收门禁、GJB 5000B-2021 VER 验证过程域。
- **证据**：utilization_impl.rpt（Block RAM Tile 188.5, 25.34%）；PRD §11.6.2（BRAM 行 ✅）；PRD §4.5（预算 ~80）。
- **整改建议**：① 修正门禁状态为 ❌/⚠️；② 核查 BRAM 用量来源（FIFO 深度/CAM 阵列），优化或修订门禁阈值；③ 同步 RTM/Integration Guide。

#### P0-4 User Manual MAC_CONTROL 默认值违反 failsafe
- **描述**：User_Manual §4.2 MAC_CONTROL 默认 `0x0000_0003`（tx_en=1, rx_en=1），违反 PRD S-002.4"TX/RX 路径默认禁止（tx_enable/rx_enable=0）"。
- **GJB 依据**：GJB 546A-2020 §4.2 failsafe 默认值、GJB 5435 §5.2。
- **证据**：User_Manual §4.2；PRD §7.2 S-002.4；Security_Design_Spec §4（CSR 默认值声明）。
- **整改建议**：① 核对 RTL csr_reg_map MAC_CONTROL 复位值，确认实际默认；② 文档默认值改 0x0；③ 若 RTL 默认非 0 需改 RTL 并补 SVA 断言。

#### P0-5 CSR 地址方案冲突 + MDIO_CTRL 位定义三处矛盾
- **描述**：RTL/CSR_Register_Map 与 User_Manual/Detailed_Design 两套地址方案冲突；MDIO_CTRL 位定义 RTL/CSR_Register_Map/User_Manual 三处互不兼容。
- **GJB 依据**：GJB 438C 接口设计文档一致性、GJB 5000B-2021 RDM 配置项基线。
- **证据**：csr_reg_map.sv 第 66–72/235 行；CSR_Register_Map.md §2.3；User_Manual §4.4；Detailed_Design §5.5.3（2026-12-21 勘误：原引 §2681 实为 DD 文件行号，DD 无该编号章节）。
- **整改建议**：① 确定唯一权威 CSR 地址方案并全文档统一；② 生成 CSR 映射的 RTL↔文档自动化比对脚本；③ MDIO_CTRL 位定义以 RTL 为准回灌文档。

#### P0-6 RTL CSR 地址别名 bug（TC14 失败）
- **描述**：tb_csr_reg_map_dbg TC14 失败"PCS_CTRL unaffected by MAC write"，CSR 地址译码存在别名，MAC 写操作影响 PCS_CTRL。
- **GJB 依据**：GJB 5000B-2021 VER/PI 产品集成、GJB 7400-2012 接口正确性。
- **证据**：sim/tb_mgmt/xsim.log（`=== RESULT: 28 PASS, 1 FAIL ===`，TC14 FAIL）。
- **整改建议**：① 修复 csr_reg_map 地址译码隔离；② 补全 CSR 地址别名全覆盖测试；③ TC14 转绿后纳入回归基线。

#### P0-7 覆盖率报告"100% PASS"失实且隐瞒失败
- **描述**：coverage_report 声称 56/56 100% PASS，实测 tb_mgmt 28 PASS 1 FAIL；统计范围仅 5 个 PCS/PHY 模块却以"模块级"呈现；tb_fullchain 已运行 18 PASS 但报告标"待运行"。
- **GJB 依据**：GJB 5000B-2021 VER 验证过程域、GJB 438C 测试报告真实性。
- **证据**：coverage_report_phase5.md §1.1/§1.2；sim/tb_mgmt/xsim.log；sim/tb_fullchain/xsim.log。
- **整改建议**：① 报告如实纳入 tb_mgmt 失败与全链路结果；② 重统"模块级"定义，列明覆盖范围；③ 修复 TC14 后重出报告；④ 区分"通过率"与"覆盖率"，不得以通过率代替覆盖率达标。

### P1 级（严重，影响合规与一致性）

#### P1-1 GJB 438C 转换计划缺失（RT-2 未闭环）
- **描述**：MI-049-D 文件不存在；当前 Markdown 缺签署页/修改记录/标准化审查栏/术语统一页。
- **GJB 依据**：GJB 438C 全文格式要求。
- **证据**：全仓库 Glob `**/MI-049*` / `**/*438C*` 无结果；各文档签署页 `________` 占位。
- **整改建议**：① 落地 MI-049-D 转换计划（模板/签署页/修改记录/术语/标准化审查栏/版次）；② T+30d 内完成 PRD/HLD/DD/RTM 转换；③ RT-2 转闭环前不得进入 Phase 3 认证。

#### P1-2 过温关断阈值跨文档四值矛盾
- **描述**：关断阈值 PRD/HLD(line482/1999)/DD/UserManual/Security=95°C，HLD §9.4.5=105°C，Thermal_Margin §4.1=100°C；降频阈值 Thermal=70°C vs HLD §9.4.5=95°C vs PRD=持续告警N秒。
- **GJB 依据**：GJB 546A-2020 failsafe 一致性、GJB 438C 设计文档一致性。
- **证据**：PRD §6.2；HLD §9.4.5（105°C）与 line 482/1999（95°C）自相矛盾；Detailed_Design §5.5.3（0xA58 `TEMP_THRESH_CRIT` 默认 0x0000_03B6 = 950，即 95.0°C；2026-12-21 勘误：原引 §2726 实为 DD 文件行号，DD 无该编号章节）；User_Manual §4.10；Thermal_Margin §4.1（100°C）。
- **整改建议**：① 确定唯一三级阈值表（告警/降频/关断）；② 全文档统一；③ HLD §9.4.5 关断 105°C 超工业级 100°C，必须下修。

#### P1-3 RTM 需求 F 编号错位（追溯链断裂）
- **描述**：RTM F-013=中断、F-014=MDIO，PRD F-013=AXI4、F-014=中断、F-015=MDIO，编号错位。
- **GJB 依据**：GJB 5000B-2021 RDM 双向追溯要求。
- **证据**：RTM §2.10/§2.11；PRD §3.9/§3.10/§3.11。
- **整改建议**：① RTM 全表 F 编号对齐 PRD；② 重生成正向/反向追溯链并校验无断链。

#### P1-4 RTM/PRD 时序值错误（WNS/WHS 互换）
- **描述**：RTM/PRD 标 WNS=0.100/WHS=0.010，实测 WNS=0.010/WHS=0.210，数值互换且均错。
- **GJB 依据**：GJB 438C 数据真实性、GJB 5000B-2021 VER。
- **证据**：timing_summary_impl.rpt（WNS 0.010 / WHS 0.210 / TNS 0 / THS 0）；RTM §3；PRD §11.6.2。
- **整改建议**：① 回灌实测 WNS=0.010/WHS=0.210；② 评估 WNS=0.010ns 极小裕量的生产风险（建议 ≥0.05ns）；③ pcs_clk 域 WNS=0.032 也需披露。

#### P1-5 CAM 32 条目未实现但 DD/HLD/UserManual 虚假文档
- **描述**：实际仅 1 精确匹配 + 64-bit hash，DD §5.1 仍描述 32 条目 CAM 阵列（CAM_ENTRIES=32、5-bit 地址、32 路并行比较器）。
- **GJB 依据**：GJB 438C 详细设计文档与实现一致性、GJB 5000B-2021 RDM。
- **证据**：csr_reg_map.sv 第 223 行 hash_table_o；DD §5.1；HLD §3.4；User_Manual §1.1/§4.3；PRD/RTM F-007 ⚠️。
- **整改建议**：① DD §5.1 改写为实际 hash 方案或补齐 32 条目 CAM RTL；② 二选一不得"文档超前实现"；③ User_Manual 同步。

#### P1-6 GJB 标准版本未统一（MI-058-D 不完整）
- **描述**：PRD/HLD/Power/Thermal/Security 仍无年份；PRD §2.1 标题错"通用要求"；PRD 缺 GJB 5435/5000B 引用。
- **GJB 依据**：GJB 438C 引用文件规范性、GJB 5000B-2021 配置管理。
- **证据**：PRD §2.1；HLD §2；Power_Derating_Spec §1；Thermal_Margin §1；Security_Design_Spec §4；DevPlan/MTBF（已统一为对照）。
- **整改建议**：① 全文档统一 GJB 7400-2012 / GJB 546A-2020 / GJB 5435 / GJB 5000B-2021；② PRD 标题改"可靠性要求"；③ PRD 补 GJB 5435/5000B 引用。

#### P1-7 REV-INDEX 未同步 TR-003 闭环
- **描述**：REV-INDEX 仍以 TR-002 为最新有效，未记录 TR-003 闭环，MI-059 仍"进行中"，无 TR-004 条目。
- **GJB 依据**：GJB 438C 修改记录、GJB 5000B-2021 CM 配置管理。
- **证据**：REV-INDEX §2.2/§4。
- **整改建议**：① 更新最新有效评审为 TR-003 闭环；② MI-059 状态改完成；③ 增 TR-004 条目与 MI 修正明细。

#### P1-8 User Manual 多处过时失实
- **描述**：资源 889 LUT/WNS 1.233ns（GTY 存根）、pcs_clk 390.625MHz、AXI 地址 12-bit、GTY 4 lanes、32 CAM、中断聚合（未实现却文档化）均过时/失实。
- **GJB 依据**：GJB 438C 用户文档 SUM 一致性。
- **证据**：User_Manual §1.3/§2.1/§3.1.3/§3.1.4/§1.1/§4.9；RTM F-013（ISS-015 未实现）；utilization_impl.rpt。
- **整改建议**：① 全量回灌 MI-059 实测；② 删除/修正未实现功能描述；③ 补 failsafe 默认值表与故障排查场景。

#### P1-9 Vivado 版本冲突
- **描述**：PRD/DevPlan 要求 Vivado 2023.2+，实测工具与 Integration_Guide/coverage_report 均为 2020.2。
- **GJB 依据**：GJB 438C 开发环境一致性、GJB 5000B-2021 供应商管理。
- **证据**：power_impl/utilization/timing rpt（v.2020.2）；Integration_Guide §1；coverage_report §0；PRD §10.4；DevPlan §1.2。
- **整改建议**：① 统一工具版本声明（以实际 2020.2 为基线，或升级工具）；② 评估 2020.2 对 coverage license/GTHE4 支持影响。

#### P1-10 Integration Guide 资源估算值与实测差 5 倍
- **描述**：§1.2"MI-057 实测"LUT~21,000/FF~26,000（自注估算），实测 4,170/5,898。
- **GJB 依据**：GJB 438C 接口需求规格准确性。
- **证据**：Integration_Guide §1.2；utilization_impl.rpt。
- **整改建议**：① 回灌实测 4,170/5,898/188.5；② 删除"估算值"或明确标注不可作规划依据。

#### P1-11 AXI4-Lite 地址位宽冲突
- **描述**：PRD=16-bit，User_Manual=12-bit，CSR_Register_Map 未明示。
- **GJB 依据**：GJB 438C 接口设计一致性。
- **证据**：PRD §5.3（16-bit）；User_Manual §3.1.4（12-bit）。
- **整改建议**：① 以 RTL 为准统一（PRD 声明扩展至 16-bit）；② User_Manual 改 16-bit。

#### P1-12 功耗置信度声明与实测不符
- **描述**：Power_Derating_Spec §2.4 声称 Medium（MI-057-E），实测 Low。
- **GJB 依据**：GJB 546A 降额置信度、GJB 7400-2012 §5.4。
- **证据**：power_impl.rpt（Confidence Low）；Power_Derating_Spec §2.4。
- **整改建议**：① 恢复 Low 声明；② SAIF 回灌计划纳入 P2-003 板级实测前不得提升。

#### P1-13 分支覆盖率目标未同步
- **描述**：DevPlan=分支≥90%（MI-058-D P1-035），coverage_report=分支≥95%。
- **GJB 依据**：GJB 5000B-2021 VER 验证目标一致性。
- **证据**：DevPlan §1.2；coverage_report §2.3。
- **整改建议**：① coverage_report 目标改 90%；② 或 DevPlan 回调 95%——二选一统一。

### P2 级（一般，建议改进）

#### P2-1 IEEE 802.3 版本不一致
- 描述：PRD §2.2=IEEE 802.3-2022，PRD §11.7=IEEE 802.3-2018，User_Manual/CSR_Register_Map=2022。
- 证据：PRD §2.2/§11.7；User_Manual §1；CSR_Register_Map REF-7。
- 建议：统一为 IEEE 802.3-2022。

#### P2-2 HLD 功耗估算与实测偏差 7 倍
- 描述：HLD §9.4.2 按 34,900 LUT 估算 ~25W，实测 LUT 4,170、功耗 1.378W。
- 证据：HLD §9.4.2/§9.4.3；utilization_impl.rpt；power_impl.rpt。
- 建议：HLD §9.4 标注估算前提（含 4ch GTY 全负载），回灌实测对照。

#### P2-3 Security_Design_Spec 待办过时
- 描述：§5 待办 #7"GTYE4 原语替换 MI-052 Phase2 替换行为模型"，MI-057 已完成 GTHE4 真实 primitive 替换。
- 证据：Security_Design_Spec §5；REV-INDEX §4（MI-057 ✅）。
- 建议：删除/更新该待办项。

#### P2-4 RTM R-005 功耗余量数值孤立
- 描述：RTM R-005"余量 0.146W"与 Power_Derating 0.218W/实测 1.378W 均不符。
- 证据：RTM §4 R-005；Power_Derating_Spec §1.3。
- 建议：随 P0-1 一并回灌。

#### P2-5 IRQ_MASK 默认值语义冲突
- 描述：User_Manual §4.9 IRQ_MASK 默认 0x7FF（全使能），与 PRD S-002.5"中断全部默认禁止"语义冲突（虽 IRQ_ENABLE=0，但掩码语义需澄清）。
- 证据：User_Manual §4.9；PRD §7.2 S-002.5。
- 建议：澄清 mask/enable 优先级语义并统一默认值表述。

#### P2-6 PRD §11.6.2"56 TC"措辞易误解
- 描述："模块级 56 TC 100% 通过"未限定模块范围。
- 证据：PRD §11.6.2；coverage_report §1.1。
- 建议：改为"PCS/PHY 模块级 56 TC"。

#### P2-7 coverage_report 全链路状态过时
- 描述：§1.2 标 tb_fullchain"待运行"，实测已运行 18 PASS 0 FAIL。
- 证据：coverage_report §1.2；sim/tb_fullchain/xsim.log。
- 建议：更新全链路仿真结果。

---

## 四、评审结论

### 结论：**反对通过（需整改后复审）**

### 理由

1. **存在 7 项 P0 致命问题，直接违反 GJB 强制要求且影响交付正确性**：
   - 功耗实测 1.378W 超预算 37.8% 而 CRT-108 回归未闭环，三值矛盾（P0-1）；
   - 热分析 Tjmax 基准错误（工业级误用 125°C），热裕量全报告失效（P0-2）；
   - BRAM 门禁超限却标记通过，验收门禁造假（P0-3）；
   - User Manual failsafe 默认值违反 PRD（P0-4）；
   - CSR 两套地址方案冲突 + MDIO_CTRL 三处矛盾（P0-5）；
   - RTL CSR 地址别名 bug 致 TC14 失败（P0-6）；
   - 覆盖率报告"100% PASS"失实并隐瞒失败（P0-7）。

2. **GJB 合规性硬伤**：GJB 438C 转换计划 MI-049-D 文件不存在（RT-2 未闭环），当前文档缺签署页/修改记录/标准化审查栏，无法通过 Phase 3 认证验收；GJB 标准版本未统一（PRD/HLD/Power/Thermal/Security 仍无年份）。

3. **可追溯性断裂**：RTM 需求 F 编号错位、WNS/WHS 数值互换、S-003/S-004 状态自相矛盾，PRD↔HLD↔DD↔RTL↔TB 追溯链多处断链，不满足 GJB 5000B-2021 RDM 双向追溯要求。

4. **文档一致性系统性问题**：功耗（3 值）、热关断阈值（4 值）、CSR 地址（2 套）、MDIO 位定义（3 处）、CAM 实现状态（文档超前实现）、Vivado 版本（2 版）、资源数（3 套）、时序值（错位）等 8 类数值跨文档冲突，反映 MI-058-D/MI-059 数值回灌不彻底、配置管理失控。

5. **第一批评审 5 项发现复核**：①功耗回归（确认）；②Tjmax 错误（确认）；③资源 GTY 存根声明（Integration Guide 已修，User Manual 未修）；④CAM 验收标记（已修 ⚠️，但 32 条目仍未实现且 DD 虚假文档）；⑤覆盖率 100% PASS 失实（确认，实测 1 FAIL）——5 项中 4 项未真正闭环。

### 整改前置条件（复审前必须完成）
- 全部 7 项 P0 闭环，特别是功耗/热文档全量回灌 1.378W + Tjmax 改 100°C + 重做降额判定；
- 修复 RTL CSR 地址别名 bug（TC14 转绿）；
- 覆盖率报告如实纳入 tb_mgmt 失败与全链路结果；
- 落地 MI-049-D GJB 438C 转换计划并启动转换；
- RTM F 编号对齐 PRD、时序值回灌实测；
- CAM 二选一（补齐 32 条目 RTL 或改写 DD §5.1）。

### 建议后续动作
- 整改完成后申请 TR-2026-005 复审；
- 建立"RTL↔文档"自动化一致性比对（CSR 映射/资源/时序/功耗），纳入 CI，防止数值回灌遗漏再发；
- GJB 438C 转换与 GJB 版本统一作为 Phase 3 认证验收前置门槛。

---

> **评审签署（占位，待 GJB 438C 正式签署页）**
>
> | 角色 | 代号 | 签署 | 日期 |
> |------|------|------|------|
> | D8 产品经理 | — | ________ | 2026-08-13 |
> | D5 FPGA 质量经理 | — | ________ | 2026-08-13 |
> | D11 文档工程师 | — | ________ | 2026-08-13 |
