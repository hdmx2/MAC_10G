# 10G MAC IP 阻塞项决策选项（2026-12-21）

> **文档状态**：**AWAITING_USER（待用户决策）** — 本文件只做分析与选项列举，**不含任何已生效的实现或需求变更**。
> **文档类型**：决策支持材料（非受控需求基线，非变更申请，不替代 CR/评审记录）
> **基线**：`master` @ `64b02cc`（tree `87108dd`）+ `remediation-tree-2f414c5.patch`
> → tree `c934c7741e186cc4b212ae6990efab61146f4fe4`（= 整改分支 HEAD `2f414c5` 的树，已复现核对）
> **分支**：`fix/blocked-options`（本地；未推送、未打 tag、未动 `master`）
> **日期**：2026-12-21
> **证据等级**：本文件所有结论只分两级 —— `静态已核对`（读代码/文档并逐项推导，给出 file:line）
> 与 **NOT RUN**（需 Vivado 2020.2 / XSim，本沙箱无 `vivado`/`xvlog`/`xelab`/`xsim`/`iverilog`/`verilator`）。
> **无任何仿真、综合、时序、DRC、CDC 结论**。

---

## 0. 定位与边界

### 0.1 本文件回答什么

把当前整改批次中**无法由工程侧自行决定**的 5 项，整理成"阻塞原因 → 可选方案 → 影响 → 推荐 → 决策角色 → 还缺什么证据"的决策材料，交用户拍板。

| 编号 | 对应 finding | 一句话阻塞原因 |
|---|---|---|
| **DC-01** | `P1-01-R1` | RX VLAN 剥离在真实 RX 流上不生效（帧首拍 `keep=0x0F` 使 `pos==8` 定位永不命中），修法有两条互斥路线，且其中一条会改变用户可见 AXI-S 流形状 |
| **DC-02** | `P1-02a` | RX 用户时钟拓扑"静态已闭环、DRC/GT 参数未验证"，且代码内参考时钟/分频注释与实际 XDC 相互矛盾，是否切换独立 RX 时钟需先有 Vivado 证据 |
| **DC-03** | `P1-05` | RX 丢帧策略（整帧丢弃 + tuser + 计数）与"恢复上游背压"是系统契约选择；FCS 错误 tuser 是否上送属接口语义选择 |
| **DC-04** | `P0-05` / `repo_hygiene 2539` | 2466 个被跟踪构建产物如何处置（allowlist 清理 / 签署偏差接受 / 维持现状），牵动门禁有效性与评审口径 |
| **DC-05** | `P0-01` | TOE/`0x8000` 范围声明与 RTL 断裂，已有 `CR-2026-001` 的 A/B/C，**本文件只引用、不新增意见** |

### 0.2 本文件明确没有做的事

- 未改任何 RTL / 约束 / TB / `ci/` 脚本（`git diff` 仅本文件）。
- 未改 `docs/PRD_10G_MAC_IP.md`、`docs/High_Level_Design.md`、`docs/Detailed_Design.md`、RTM。
- 未对 TOE / TCP-UDP-IP 协议栈 / `0x8000` 双子系统范围作任何裁剪、标注或意见。
- 未签批、未代填任何姓名/日期/结论，未打 tag、未推送。
- 未删除、未 `git rm --cached` 任何构建产物（DC-04 只给方案）。

### 0.3 复现

```bash
git clone <团队仓库> MAC_10G && cd MAC_10G
git checkout 64b02cc
git apply <共享目录>/mac10g-remediation/remediation-tree-2f414c5.patch
git checkout -b fix/blocked-options
# 期望: git write-tree == c934c7741e186cc4b212ae6990efab61146f4fe4
```

---

## 1. 决策项总览

| 编号 | 阻塞原因分类 | 备选方案 | 本文推荐 | 决策角色（主） | 关键证据缺口 | 状态 |
|---|---|---|---|---|---|---|
| DC-01 | 设计路线冲突（AXI-S 对齐责任归属）+ 缺仿真 | A / B / C | **B（近期）+ A（Phase-2）** | 用户 + D1 架构师 | `strip_cnt` 实测、对齐后下游回归 | **AWAITING_USER** |
| DC-02 | 工具证据缺失（DRC/时序）+ 注释与约束矛盾 | A / B / C | **A（统一时钟）+ 分频参数核对** | 用户 + D1 架构师 + 硬件 | `report_clocks`/`report_drc`/`report_cdc` + 板级参考时钟 | **AWAITING_USER**（DRC **NOT RUN**） |
| DC-03 | 系统契约选择（丢弃 vs 背压）+ 接口语义 | A / B / C | **A（维持整帧丢弃）+ 系统层 PAUSE** | 用户 + D8 产品经理 + D1 | 真实吞吐场景、FCS tuser 是否上送 | **AWAITING_USER** |
| DC-04 | 配置管理/流程（仓库卫生） | A / B / C | **A（allowlist + 分批 `git rm --cached`）** | 用户 + 配置管理员 + QA | 清理后门禁实测、外部引用清单 | **AWAITING_USER** |
| DC-05 | 范围/合同（已有 CR 覆盖） | 引用 CR-2026-001 A/B/C | **本文件不新增意见** | 用户（最终）+ D8 产品经理 | CR-2026-001 §6 Q-01~Q-10 签署 | **AWAITING_USER** |

> 五个编号的 `AWAITING_USER` 互不阻塞：可按任意顺序决策；DC-04 与其余四项无技术耦合（只影响门禁与仓库）。

---

## 2. DC-01 / `P1-01-R1` — RX VLAN 剥离与 AXI-S 拍对齐

### 2.1 事实与依据（`静态已核对`）

**结论先行**：当前 RX 路径上 VLAN 剥离**从未触发**。根因不在 `vlan_tag_10g` 的位宽逻辑（P1-01 本体已修），而在"帧首拍只有 4 字节"这一上游事实，与本模块"字节 12..15 恒位于某拍 lane 4..7"的隐含前提冲突。

| # | 事实 | 依据（file:line） |
|---|---|---|
| F1 | `fcs_strip_i=1` 时，RX 数据流被 4 字节尾缓冲**整体后移 4 字节** | [rx_engine_10g.sv](file:///workspace/MAC_10G-ehyiu8i3/rtl/mac/rx_engine_10g.sv#L98-L140)：`dl_emit = dl_total-4`、`pre_emit = pre_n-4` |
| F2 | 帧首拍恒输出 4 字节：`pre_n=8 → pre_emit=4 → keep=mask(4)=0x0F`，且 `tlast=0` | [rx_engine_10g.sv](file:///workspace/MAC_10G-ehyiu8i3/rtl/mac/rx_engine_10g.sv#L143-L153)、[:251-L263](file:///workspace/MAC_10G-ehyiu8i3/rtl/mac/rx_engine_10g.sv#L251-L263) |
| F3 | 帧首拍起，每拍输出 `emit = 已收字节-4` 字节；帧内数据拍 `tlast` 恒 0 | [rx_engine_10g.sv](file:///workspace/MAC_10G-ehyiu8i3/rtl/mac/rx_engine_10g.sv#L276-L288) |
| F4 | 唯一 `tlast=1` 的拍是 `ST_CHECK` 的 **0 字节空尾拍**（`tkeep=0`） | [rx_engine_10g.sv](file:///workspace/MAC_10G-ehyiu8i3/rtl/mac/rx_engine_10g.sv#L302-L320) |
| F5 | 剥离判定要求 `r0_pos==8` 且 `r0_nb==8` 且 TPID 位于 `r0_data[39:32]/[47:40]`（即 lane 4..5） | [vlan_tag_10g.sv](file:///workspace/MAC_10G-ehyiu8i3/rtl/mac/vlan_tag_10g.sv#L99)、[:169-L179](file:///workspace/MAC_10G-ehyiu8i3/rtl/mac/vlan_tag_10g.sv#L169-L179) |
| F6 | 拍内字节偏移按 `popc8(tkeep)` 累加：`s_pos_d = s_pos + s_nb`、`r0_pos_d = s_pos` | [vlan_tag_10g.sv](file:///workspace/MAC_10G-ehyiu8i3/rtl/mac/vlan_tag_10g.sv#L365)、[:391](file:///workspace/MAC_10G-ehyiu8i3/rtl/mac/vlan_tag_10g.sv#L391) |

**由 F2 + F6 静态推导**（无需仿真）：帧首拍 `tkeep=0x0F → s_nb=4`，故 `r0_pos` 序列为 `0, 4, 12, 20, 28, …`，**永不等于 8**；因此 F5 的 `r0_at_tag` 恒 0，`str_here` 恒 0。整改报告 §6 的仿真证据（`strip_cnt=0`、`rx_vlan_detected=0`、TCI 未捕获）与此推导一致。

**用户可见面**：`strip_en_i=0`（CSR 复位默认）时 `vlan_tag_10g` 是纯透传，因此**当前交付的 RX AXI-S 流本身就是"帧首半拍"形状**（首拍 `tkeep=0x0F`，其余满拍，末拍为 0 字节 `tlast` 拍）。这一点决定了方案 A 属于**对外接口形状变更**，而方案 B 不是。

**与 DD 的矛盾**（文档侧，需并入相应方案）：[Detailed_Design.md](file:///workspace/MAC_10G-ehyiu8i3/docs/Detailed_Design.md#L2344) §5.2.5 写"帧内输出恒为满 8 字节拍（1 拍/周期）"，与 F2 冲突；[:2329-L2330](file:///workspace/MAC_10G-ehyiu8i3/docs/Detailed_Design.md#L2329-L2330) 又写"EtherType 在拍 1 或拍 2（取决于前导码长度）"，与 F5 的固定 `pos==8` 冲突。

### 2.2 阻塞原因分类

- **主因**：设计路线冲突 —— "AXI-S 帧首对齐"由哪一级负责（`rx_engine_10g` 输出层 vs `vlan_tag_10g` 消费层），属模块边界与接口契约决策，超出 P1-01 位宽修复范围。
- **次因**：证据缺失 —— 无 XSim，无法在集成环境验证任一路线的回归面。
- **非阻塞**：功能当前"缺失但不损坏"（剥离不触发时整帧原样透传，不会写坏数据）；严重度是"能力未交付"，不是"数据损坏"。

### 2.3 可选方案

#### 方案 A —— 在 `rx_engine_10g` 侧改为"帧首对齐 + 帧尾裁剪"

做法：把现有"整体后移 4 字节"的 FCS 尾缓冲，改为**帧首立即输出（lane0 = 帧字节 0）+ 帧尾 1 拍存储转发裁剪 4 字节**。即保留 `ST_CHECK` 的空尾拍语义，但最后一拍数据被裁掉 4 字节后以 `keep=mask(n-4)` 输出；若裁剪后余 0 字节则不发该数据拍。

| 维度 | 影响 |
|---|---|
| RTL | 改动集中在 `rx_engine_10g.sv`（新增 1 拍尾部 skid + 裁剪 FSM，约 70~100 FF + 比较/移位逻辑）；`vlan_tag_10g` 不动 |
| 文档 | DD §5.2.5"帧内恒满拍"变为**成立**，但需新增"RX 帧尾裁剪"说明；DD §5.2.2 EtherType 位置说明改为"恒在 pos==8"；HLD 若有 RX 流形状描述需同步 |
| TB | 必跑：`tb_rx_engine_10g`、`tb_rx_boundary_mi047d`、`tb_mac_10g`、`tb_mac_10g_top_integ`、`tb_mac_pcs_loopback`、`tb_vlan_tag_10g`（其输入需改为真实 RX 形状）、`tb_min`；`sim/cases_manifest.json` 的期望字节/拍数需重算（**当前全部 RX 用例的拍数都会变**） |
| 时序 | **高风险**：`rx_engine` 在 `xgmii_clk`(156.25 MHz) 域，团队基线 WNS 仅约 0.004 ns；新增尾部存储转发与裁剪选择器直接落在此域关键路径上（**NOT RUN，未验证**） |
| 资源 | +1 拍 64-bit 数据/keep 寄存器（约 72 FF）+ 裁剪 mask 逻辑（约 20~40 LUT） |
| 合同/接口 | **变更对外契约**：用户侧 RX AXI-S 从"帧首半拍"变为"帧尾半拍"。若外部 DMA 驱动/软件按当前形状实现（例如依赖 `tlast` 前的固定满拍数），需同步变更并重新验收 |
| 风险 | 逆风险最高的一项：改动落在所有人的 RX 数据面上，且无仿真兜底 |

#### 方案 B —— 在 `vlan_tag_10g` 侧支持任意 lane 偏移（按绝对字节窗口定位）

做法：不再假设"字节 12..15 在 pos==8 的 lane 4..7"，而是按帧内绝对字节偏移窗口（`[r0_pos, r0_pos+nb)` 覆盖 12..15）定位 TPID/TCI，跨拍时用现有的 `r0_ff` 前转机制拼接；剥离后同样用 carry 链重组满拍。

| 维度 | 影响 |
|---|---|
| RTL | 仅改 `vlan_tag_10g.sv`（检测窗口泛化 + 剥离跨拍拼接复用 `r0_ff`/`tail` 机制，约 40~80 LUT + 少量 FF）；`rx_engine` 与用户可见 RX 流**完全不变** |
| 文档 | DD §5.2.5"帧内恒满拍"需改为"**仅 TX 插入路径**成立；RX 剥离路径按绝对字节偏移处理，允许上游帧首半拍"；DD §5.2.2 的 EtherType 位置描述改为"按帧内偏移 12..15 定位，与 lane 对齐无关"；`vlan_tag_10g.sv` 头部注释（现已声明该前提偏离）转正 |
| TB | `tb_vlan_tag_10g` 增加"帧首 4 字节拍"输入用例（TC11~TC13 已有插入方向的长帧覆盖，剥离方向需对称补 24/64/128/1500 B）；`tb_rx_engine_10g`/顶层 TB 不需改期望值 |
| 时序 | 中低风险：改动全部在 `vlan_tag_10g` 的单级流水组合路径上（156.25 MHz 域），窗口比较器深度增加约 1~2 级（**NOT RUN，未验证**） |
| 资源 | +少量 LUT/FF（无新增整拍缓冲，复用既有 `r0_ff`/`tail`） |
| 合同/接口 | **不改对外契约**：用户可见 RX 流形状不变；仅使 `vlan_strip_en=1` 从"无效"变为"有效" |
| 风险 | 中：①RX 流的"帧首半拍"事实被固化进模块前提，未来若做方案 A 需回退本方案前提；②Q-in-Q 串两级时窗口逻辑需按层复用（DD §5.2.7 已有两级规划，本方案不阻碍） |

#### 方案 C —— 暂缓 RX 剥离（只保留 TX 插入），把 RX 剥离移出本批

做法：`VLAN_CONTROL[1]`（rx_strip）保持默认 0，并在文档/CSR 说明中明确"本期 RX 剥离不生效"；`vlan_tag_10g` 的 RX 例化保留（passthru 行为），不修改对齐前提。

| 维度 | 影响 |
|---|---|
| RTL | 无改动（可只把 `strip_en_i` 在 `mac_core_10g` 侧常量接 0，或维持 CSR 可写但不承诺功能） |
| 文档 | PRD `F-009` 家族中"RX 剥离"相关条文需标注"本期未实现/待决策"——**属需求侧标注，需产品经理执行，本文件不代做**；DD §5.2.5 需加"RX 剥离前提与上游不符"的实际状态说明 |
| TB | 无新增；`tb_vlan_tag_10g` 的剥离用例因单元 TB 输入为 8 字节对齐，仍会 PASS，**会掩盖集成侧失效**——必须显式标注"单元通过≠集成可用" |
| 时序 | 无影响 |
| 资源 | 无影响 |
| 合同/接口 | 不改接口；但若合同/任务书把"VLAN 剥离"作为交付能力，则构成**能力缺口**（需走 DC-05 同类的范围处置流程） |
| 风险 | ①交付能力缺项；②单元 TB 绿灯造成误判；③问题继续挂账 |

### 2.4 推荐

**近期（本批合并前）：方案 B。中期（Phase-2）：方案 A + 接口变更单。**

理由：
1. 方案 B 是唯一**不改变用户可见 RX 流形状**的修法。当前交付的 RX 流已是"帧首半拍"，方案 A 会把它整形成"帧尾半拍"——这是对外契约变更，需要下游 DMA/驱动同步验收，成本远超本 finding。
2. 方案 B 影响面收敛到 1 个模块 + 1 个单元 TB + DD 两处说明，可在无 Vivado 的条件下把验收点写得非常具体（见 §2.6），符合"小步、可验证"。
3. 方案 A 在架构上更"正统"（AXI-S 惯例是 lane0 对齐、仅末拍稀疏），但它同时是**时序风险最高**的一项（156.25 MHz 域 + WNS 0.004 ns + 新增尾部存储转发），在没有时序证据的前提下不应先做。
4. 方案 C 不可取：把一个"已实现但失效"的能力改为"明确不交付"，属于范围变更，必须走 CR，不能由整改批次顺手裁掉。

### 2.5 决策角色

| 角色 | 需要决定的内容 |
|---|---|
| **用户（最终）** | 选 A / B / C；若选 A，是否接受"用户侧 RX AXI-S 流形状变更" |
| D1 FPGA 架构师 | 提出 A/B 技术方案与验收点（本文件） |
| D8 产品经理 | 若选 C 或选 A 导致能力/接口声明变化，需同步 PRD 标注与对外说明 |
| 配置管理员 | 若涉及接口契约变更，登记配置项与版本 |

### 2.6 还需什么证据（选定方案后作为验收入口）

| 证据 | 方法 | 判定 |
|---|---|---|
| RX 剥离在集成路径上确实失效（复现基线） | XSim：`rx_engine_10g`→`vlan_tag_10g(strip_en=1)` 串接，64 B 带 `81 00 xx xx` 帧 | `rx_vlan_detected_o=0`、`strip_cnt_o=0`（**NOT RUN**；整改报告已用等价模型复现） |
| 方案 B 生效 | `tb_vlan_tag_10g` 新增"帧首 4 字节拍 + TPID"用例（4/8/12/... 覆盖 4 种 lane 相位） | 剥离后逐字节一致、帧长 -4、`strip_cnt=1`、无半拍气泡 |
| 方案 B 不误剥 | TPID 不在字节 12..15 的帧、0x88A8 帧、短帧（<16 B） | 整帧透传、`strip_evt=0` |
| 方案 A 回归 | 5 个 RX TB + `cases_manifest.json` 期望拍数重算 | 全部 PASS，且用户侧 `tkeep` 形状与变更说明一致 |
| 时序 | Vivado 2020.2 `report_timing_summary`（综合后 + impl） | WNS ≥ 0 且相对基线 **不退化**（基线约 0.004 ns，**NOT RUN**） |

---

## 3. DC-02 / `P1-02a` — RX 用户时钟拓扑

### 3.1 事实与依据（`静态已核对`）

| # | 事实 | 依据 |
|---|---|---|
| G1 | 现状为**统一用户时钟**：`RXBUF_EN="TRUE"`，`TXUSRCLK2=RXUSRCLK2=txusrclk2`（BUFG_GT 输出），RXOUTCLK 不参与时钟树 | [mac_10g_top.sv](file:///workspace/MAC_10G-ehyiu8i3/rtl/top/mac_10g_top.sv#L162-L210)、[:780-L792](file:///workspace/MAC_10G-ehyiu8i3/rtl/top/mac_10g_top.sv#L780-L792) |
| G2 | RX 弹性缓冲在 GT 内部（`RXBUF_EN="TRUE"`），因此同源是**受支持的配置** | [pma_gtye4_real.sv](file:///workspace/MAC_10G-ehyiu8i3/rtl/pma/pma_gtye4_real.sv#L129-L138) |
| G3 | BUFG_GT 用量由 2 降 1；XDC 已删除 `rxusrclk2` 生成时钟与相关时钟组 | [mac_10g.xdc](file:///workspace/MAC_10G-ehyiu8i3/constraints/mac_10g.xdc#L19-L56) |
| G4 | XDC 中 `gt_refclk` 为 **156.25 MHz**（`-period 6.400`） | [mac_10g.xdc](file:///workspace/MAC_10G-ehyiu8i3/constraints/mac_10g.xdc#L19) |
| G5 | 代码注释写参考时钟 **322.265625 MHz**（3 处） | [pma_gtye4_real.sv:8](file:///workspace/MAC_10G-ehyiu8i3/rtl/pma/pma_gtye4_real.sv#L8)、[pma_qpll_wrapper.sv:8,61,66](file:///workspace/MAC_10G-ehyiu8i3/rtl/pma/pma_qpll_wrapper.sv#L8) |
| G6 | `TXOUT_DIV=4` / `RXOUT_DIV=4`，`TX/RX_DATA_WIDTH=32`，`BUFG_GT DIV=3'b000`(DIV=1)，注释称"322.265625 MHz" | [pma_gtye4_real.sv:129-138](file:///workspace/MAC_10G-ehyiu8i3/rtl/pma/pma_gtye4_real.sv#L129-L138)、[mac_10g_top.sv:190-197](file:///workspace/MAC_10G-ehyiu8i3/rtl/top/mac_10g_top.sv#L190-L197) |

**可确定的算术（不依赖工具）**：
- 10.3125 Gbps ÷ 32 bit = **322.265625 MHz** —— 与"32-bit 用户位宽"自洽（用户时钟 = 线速率/位宽）。
- 156.25 MHz × 66 = **10.3125 GHz**（恰好等于线速率）→ `QPLL0_FBDIV=66` 只与 **156.25 MHz 参考时钟**自洽。
- 322.265625 MHz × 66 = 21.26953125 GHz（= 2× 线速率）→ 注释里的"322.265625 MHz 参考时钟 + FBDIV=66"**不能同时成立**。

**不能静态确定、必须 Vivado 实测的部分**：
- `TXOUT_DIV=4` 与 `BUFG_GT DIV=1` 的组合能否产出 322.265625 MHz。按 `TXOUTCLK = VCO / TXOUT_DIV`，取 GTHE4 两种通行 VCO 口径分别得 **1.2890625 GHz**（VCO = 线速率/2）与 **2.578125 GHz**（VCO = 线速率），**都远高于 322.265625 MHz**；若结论如此，则正确的组合可能是 `TXOUT_DIV=16` + `BUFG_GT DIV=2`（644.53125 MHz ÷ 2），或 `TXOUT_DIV=8` + `DIV=4`。**此为待验证假设，不得当作结论**。
- 若分频链确实不匹配，则"统一时钟"与"独立 RX 时钟"的比较前提会改变（当前所有时序约束以 `txusrclk2 = 3.103 ns` 为前提，见 [mac_10g.xdc:40-41](file:///workspace/MAC_10G-ehyiu8i3/constraints/mac_10g.xdc#L40-L41)）。

### 3.2 阻塞原因分类

- **主因**：工具证据缺失 —— 用户时钟合法性、分频链正确性只能由 Vivado DRC/时钟报告回答；本沙箱 **NOT RUN**。
- **次因**：注释与约束矛盾（G4/G5/G6）—— 至少有一处文字错误，究竟是"注释错"还是"GT IP 参数错/板级时钟错"，静态无法判定。
- **非阻塞**：现状 RTL 已删除死时钟树，拓扑本身自洽，不存在悬空时钟。

### 3.3 可选方案

#### 方案 A —— 维持统一用户时钟（`RXBUF_EN="TRUE"`，TXUSRCLK2 = RXUSRCLK2 = txusrclk2）

| 维度 | 影响 |
|---|---|
| RTL | 无改动（现状）；只需按 DRC 结论修正 `TXOUT_DIV`/`BUFG_GT DIV` 参数与 3 处注释 |
| 文档 | HLD CDC 矩阵 C0x 中 `gt_rx_clk` 域描述需与"RX 无独立用户时钟域"一致；DD/GT 章节的参考时钟数值需统一为板级实际值 |
| TB | XSIM 分支不涉及 GT，无改动 |
| 时序 | 时钟域由 5 个降为 4 个（`gt_rx_clk` 仅作观测）；P1-04 的 `set_max_delay`/hold uncertainty 全部引用 `txusrclk2`（**NOT RUN**） |
| 资源 | BUFG_GT 2 → 1（约省 1 BUFG_GT；**需综合确认**） |
| 合同/接口 | 不改用户接口；`gty_rxusrclk2_o` 上报值语义变化（由"RXOUTCLK 派生"变为"TX 用户时钟"），需在用户手册说明 |
| 风险 | 若 DRC 判定统一时钟不可行（例如 RXBUF 旁路或 ppm 超限），本方案失效 → 转 B；若只是分频参数错，本方案下修参数即可，代价最小 |

#### 方案 B —— 独立 RX 用户时钟（RXOUTCLK → BUFG_GT → rxusrclk2 + gearbox 双时钟 + loopback mux 拆分）

| 维度 | 影响 |
|---|---|
| RTL | **跨 6 个模块的时钟域重构**：`pcs_gearbox`（读写双时钟）、`pcs_block_sync`、`pcs_ber_monitor`、`pcs_descrambler`、`pcs_64b66b_dec`、`pcs_rx_elastic_buffer` 写侧、`pma_loopback_mux` 拆分、`pma_gtye4_real` RX 数据出口 —— 否则会出现 32-bit 多比特异步 CDC |
| 文档 | DD 全部 PCS 章节的时钟域表（`clk=pcs_clk` 的十余处）需重写；HLD CDC 矩阵新增 `rxusrclk2` 域与跨域通道 |
| TB | `tb_pcs_gearbox`、`tb_pcs_block_sync*`、`tb_pcs_ber_monitor`、`tb_pcs_descrambler`、`tb_pcs_64b66b_dec`、`tb_pcs_rx_elastic_buffer`、`tb_pcs_pma_wrapper`、`tb_mac_pcs_loopback` 全部需改（多数 TB 目前单时钟激励） |
| 时序 | 新增 2 个真实异步域（`rxusrclk2 ↔ txusrclk2`、`rxusrclk2 ↔ xgmii_clk`），必须补 `set_max_delay`/灰码同步/CDC 报告清零；WNS 0.004 ns 前提下风险高（**NOT RUN**） |
| 资源 | +1 BUFG_GT、+若干 CDC 寄存器；gearbox 双时钟 FIFO 可能 +RAM |
| 合同/接口 | 不改用户接口 |
| 风险 | **最高工作量与最高时序风险**；无仿真条件下不可交付，只应作为 DRC 否定统一时钟后的回退 |

#### 方案 C —— 调整 GT 位宽/分频（不改时钟域拓扑）

做法：保持单一用户时钟，但把 `TX/RX_DATA_WIDTH` 改为 64（用户时钟 161.1328125 MHz）或修正 `TXOUT_DIV`/`BUFG_GT DIV` 使分频链自洽；必要时同步调整 PCS gearbox 的 66→32/64 折算与 XGMII 侧位宽。

| 维度 | 影响 |
|---|---|
| RTL | 分频参数修正 = 极小改动；**位宽改 64 则是 PCS 数据通路重构**（`pcs_gearbox`、`pcs_64b66b_enc/dec`、`pcs_pma_wrapper`、`axis_if_*` 位宽与折算全部变） |
| 文档 | 位宽改 64 → DD §5 全章（"每 pcs_clk 处理 2 个 66-bit 块"等）与 HLD 时钟/位宽矩阵需重写 |
| TB | 位宽改 64 → PCS 全部 TB 的激励与期望重写 |
| 时序 | 用户时钟降为 161.13 MHz 对 WNS 有利（可显著缓解 0.004 ns 余量），但域数量与结构变化需重新约束（**NOT RUN**） |
| 资源 | 位宽改 64 可能省去部分并行度（64 并行比较器 → 32），资源可能下降（**未验证**） |
| 合同/接口 | 不改顶层用户接口（AXI-S 仍 64-bit @100 MHz），但 PCS 内部与调试观测口变化 |
| 风险 | 中高：若只是分频参数错，用本方案"全量位宽重构"是过度反应；建议先做分频参数核对，仅在 DRC 证明 32-bit 模式不可行时才考虑位宽 |

### 3.4 推荐

**方案 A（维持统一时钟）+ 先做"分频参数与参考时钟"核对；仅当 DRC 否定统一时钟时转 B。**

理由：
1. `RXBUF_EN="TRUE"` 使同源配置在原理上成立（G2），且现状已删除死时钟树，不存在悬空时钟。
2. 方案 B 是 6 个模块的时钟域重构，在无仿真/无时序证据时属"不可验证的大改"，与本团队"小步可验证"原则冲突。
3. G4/G5/G6 的矛盾**可能只是注释错误**（156.25 MHz × 66 = 10.3125 GHz 完全自洽），此时方案 A 只需改参数与注释，代价最小。
4. 方案 C 的"位宽改 64"只有在 DRC 证明 32-bit 用户位宽 + 现有分频不可行时才有必要，现阶段属过度设计。

### 3.5 决策角色

| 角色 | 需要决定的内容 |
|---|---|
| **用户（最终）** | 是否接受"统一用户时钟"作为本版基线；DRC 若否定，是否批准方案 B 的跨模块重构 |
| D1 FPGA 架构师 | 方案 A/B/C 技术判断与验收点（本文件）；分频参数核对结论 |
| 硬件/板级 | 提供 GT 参考时钟实际频率（156.25 或 322.265625 MHz）与时钟芯片配置 |
| D3 验证 | XSim/Vivado 复跑与证据归档 |

### 3.6 还需什么证据（Vivado 2020.2，**全部 NOT RUN**）

| 报告/动作 | 必须确认的点 | 判定 |
|---|---|---|
| `report_clocks` | ① `txusrclk2` 存在且 period = 3.103 ns；② 其 master 为 `gt_txoutclk`；③ **不再出现** `rxusrclk2`；④ 端口 `pcs_clk` 仍作为独立主时钟存在（仅 XSIM/监测用） | 全满足 |
| `report_clocks`（GT 内部） | `TXOUTCLK`/`RXOUTCLK` 的实际频率是否 = 322.265625 MHz；`TXOUT_DIV=4` 是否与之自洽（对照 G6 的两种 VCO 口径） | 频率与注释一致 |
| `report_drc` | ① RXBUF + 同源 `TXUSRCLK2/RXUSRCLK2` 无 error；② `RXOUTCLK` 未使用时无 critical warning 影响；③ `TX_DATA_WIDTH=32` 与 `TXUSRCLK/TXUSRCLK2` 连接合法性；④ 无 BUFG_GT 相关 error | 0 critical |
| `report_cdc -details` | ① `txusrclk2 ↔ xgmii_clk`、`txusrclk2 ↔ s_axi_aclk` 带 Max Delay，无 Unsafe；② 弹性缓冲 `wr_gray_s1/s2/s3_reg` 被识别为同步器；③ 无 `pcs_clk` 未约束路径（除已 false_path 的 monitor 采样） | 0 Unsafe |
| `report_clock_networks` / `report_utilization` | `txusrclk2` 扇出覆盖 PCS/GT 用户时钟；BUFG_GT 用量 = 1 | 与预期一致 |
| `report_timing_summary` | WNS/WHS ≥ 0 且相对基线（WNS≈0.004 ns）不退化，重点看 hold（uncertainty 已改挂 `txusrclk2`） | 不退化 |
| 板级核对 | GT 参考时钟实际频率与 `gt_refclk` 端口/XDC 一致 | 与 G4 一致 |

> 反证项：若 `report_clocks` 显示 `TXOUTCLK` ≠ 322.265625 MHz（例如 1.289 GHz），则 **DC-02 从"时钟拓扑决策"降级为"GT 分频参数缺陷"**，应按方案 A + 参数修正处理，并重跑 6.1 全部验收点。

---

## 4. DC-03 / `P1-05` — RX 丢帧策略与 tuser 语义

### 4.1 事实与依据（`静态已核对`）

| # | 事实 | 依据 |
|---|---|---|
| H1 | 顶层 MAC RX 不做上游背压：`mac_rx_axis_tready = 1'b1`（恒 1） | [mac_10g_top.sv](file:///workspace/MAC_10G-ehyiu8i3/rtl/top/mac_10g_top.sv#L481-L496) |
| H2 | 唯一丢弃点在 CDC 写级：门限 `almost_full`（提前 64 条目），帧内丢一拍 → 本帧余拍全丢，帧尾后补 1 个界标 `{tuser=1,tlast=1,tkeep=0,tdata=0}` | [mac_10g_top.sv:496-L532](file:///workspace/MAC_10G-ehyiu8i3/rtl/top/mac_10g_top.sv#L496-L532) |
| H3 | 丢弃计数 `rx_drop_cnt` 每帧 +1（按帧首丢拍计），溢出置 `rx_drop_ovf` | [mac_10g_top.sv:536-L560](file:///workspace/MAC_10G-ehyiu8i3/rtl/top/mac_10g_top.sv#L536-L560) |
| H4 | FIFO 条目 74 bit（`[73]=tuser`），深度 16384，`ALMOST_FULL_THRESH=64` | [mac_10g_top.sv:406-L424](file:///workspace/MAC_10G-ehyiu8i3/rtl/top/mac_10g_top.sv#L406-L424)、[mac_10g_pkg.sv:22](file:///workspace/MAC_10G-ehyiu8i3/rtl/mac/mac_10g_pkg.sv#L22) |
| H5 | `axis_if_rx` 把 `[73]` 打拍输出为 `m_axis_tuser`，与 `tdata/tkeep/tlast` 同拍 | [axis_if_rx.sv:13,28,43,65,80](file:///workspace/MAC_10G-ehyiu8i3/rtl/interface/axis_if_rx.sv#L28-L80) |
| H6 | `rx_engine` 在帧尾空拍（`ST_CHECK`）输出 `tuser = FCS 错误 \| bp_err` | [rx_engine_10g.sv:302-L320](file:///workspace/MAC_10G-ehyiu8i3/rtl/mac/rx_engine_10g.sv#L302-L320) |
| H7 | **但 `mac_core_10g.axis_tuser_o` 在顶层悬空**（`.axis_tuser_o()`）—— FCS 错误标志根本没进入 FIFO | [mac_10g_top.sv:654](file:///workspace/MAC_10G-ehyiu8i3/rtl/top/mac_10g_top.sv#L654) |
| H8 | `vlan_tag_10g` **没有 tuser 端口**（仅 data/keep/last + sideband），因此即使接线也无法透传 | [vlan_tag_10g.sv:60-L86](file:///workspace/MAC_10G-ehyiu8i3/rtl/mac/vlan_tag_10g.sv#L60-L86) |
| H9 | HLD 已把 `m_axis_rx_tuser` 定义为"整帧丢弃"，并注明 FCS 错误经 CSR；条目 74 bit | [High_Level_Design.md:750,1281,1295-1296](file:///workspace/MAC_10G-ehyiu8i3/docs/High_Level_Design.md#L1281-L1296) |
| H10 | HLD §5.4.2：写侧 10 Gbps、读侧 `s_axi_aclk` 100 MHz × 64 bit = **6.4 Gbps**，写 > 读，FIFO 趋满 | [High_Level_Design.md:1061-L1101](file:///workspace/MAC_10G-ehyiu8i3/docs/High_Level_Design.md#L1061-L1101) |

**由 H6+H7+H8 得到的语义缺口**（静态已核对）：

1. FCS 错误当前**只有 CSR 计数**（`rx_fcs_err_cnt`），`m_axis_rx_tuser` 上永远看不到。
2. 若将来把 `mac_core.axis_tuser_o` 接到 FIFO，会与 H2 的界标**语义冲突**：两者都是"1 拍 `tlast=1,tkeep=0,tuser=1`"，下游无法区分"整帧丢弃"与"FCS 错误的正常帧"。
3. 整改报告 §4 的契约表第 2 行（"正常帧最后数据拍 `tlast=1, tkeep≠0"）与 RTL 不符：RTL 的帧内数据拍 `tlast` 恒 0，**唯一** `tlast=1` 的数据面拍是 0 字节空尾拍（H6/F4）。契约文本需按 RTL 更正 —— 这是 DC-03 必须先定文本、再定实现的部分。

**系统层事实（决定策略上限）**：H10 表明在 `s_axi_aclk=100 MHz × 64 bit` 的用户侧，**持续线速必然溢出**；FIFO 深度只决定"多久之后开始丢"，不改变"会丢"。因此"丢弃策略"本质是**系统吞吐契约**问题，不是 MAC 内部实现选择。

### 4.2 阻塞原因分类

- **主因**：系统契约选择 —— 用户侧吞吐 < 线速时，溢出用"丢整帧并标记"还是"背压/流控"承担，属系统级约定（涉及软件、DMA、链路对端）。
- **次因**：接口语义选择 —— `m_axis_rx_tuser` 是"单一含义（整帧丢弃）"还是"编码多类错误（丢弃 + FCS）"。
- **非阻塞**：当前策略是**有界、可计数、下游可见**的，不存在静默丢数据（这正是 P1-05 修掉的问题）。

### 4.3 可选方案

#### 方案 A —— 维持"MAC RX 边界整帧丢弃 + tuser 界标 + 计数"（现状）

| 维度 | 影响 |
|---|---|
| RTL | 无改动（现状） |
| 文档 | HLD §5.4.2 需补"用户侧 6.4 Gbps < 线速 → 持续线速必丢，丢帧以 tuser 标记 + `rx_drop_cnt`（0x470）计数"系统声明；用户手册需写清下游处置义务；整改报告契约表第 2 行按 RTL 更正 |
| TB | 需新增/加固：`almost_full` 注入（缩小 FIFO 或降 `tready`）后，界标每帧 1 条、`rx_drop_cnt` 每帧 +1、0 字节正常帧 `tuser=0`（**NOT RUN**） |
| 时序 | 无影响 |
| 资源 | 无影响 |
| 合同/接口 | 契约明确：`tuser=1 & tlast=1 & tkeep=0` = 丢弃该帧（含已收半帧）；正常帧 `tuser=0` |
| 风险 | ①应用层必须处理"半帧 + 界标"；②FCS 错误仍不可见（仅 CSR 轮询）；③高负载下丢帧率需在系统验收中量化 |

#### 方案 B —— 恢复上游背压（`almost_full` → `axis_tready` 反压 MAC/PCS）

| 维度 | 影响 |
|---|---|
| RTL | 需让 `rx_engine` 真正可停顿（skid/暂停 XGMII 取数语义）；但 **PCS 弹性缓冲无 ready**，XGMII 仍按线速到达 → 只能"丢在更上游、且无标记"，若无 PAUSE 配合即为**静默丢包**（P1-05 已证明这条路的后果：拍被覆盖且顶层只认 `full`，丢弃逻辑不触发） |
| 文档 | 需重写 P1-05 的语义章节与 HLD 数据流；且需说明"背压对线速源无效" |
| TB | RX 全链路 TB 期望值重算（停顿会改变拍序/时延） |
| 时序 | 新增组合反压路径（`almost_full` 跨到 `rx_engine`/`vlan_tag` 的 ready 链），在 156.25 MHz + WNS 0.004 ns 下属高风险（**NOT RUN**） |
| 资源 | +skid 缓冲（约 1 拍） |
| 合同/接口 | 不改 tuser 语义，但**删除界标**意味着下游失去"这帧是坏的"信号 |
| 风险 | 高：在线速源上"背压"实际退化为"更早、更隐蔽地丢"，与 P1-05 的整改目标相反 |

#### 方案 C —— 可配置策略 + 更大 FIFO（并按水位触发 802.3x PAUSE）

| 维度 | 影响 |
|---|---|
| RTL | ①CSR 增加"策略选择"位（丢帧/丢拍/告警）；②可选把 `RX_CDC_FIFO_DEPTH` 16384 → 32768（或按用户侧时钟重新核算）；③把 `almost_full` 接到 `flow_ctrl_10g` 触发 PAUSE 帧（已有 `flow_ctrl_10g` 模块与 TX 通路） |
| 文档 | CSR 寄存器表（`csr_reg_map`/CSR 手册）新增字段；HLD §5.4.2 重算并明确"PAUSE 是唯一能真正抑制线速源的手段"；用户手册写清策略默认值 |
| TB | 新增策略切换用例、PAUSE 触发/恢复用例、`rx_drop_cnt` 与新策略的一致性用例 |
| 时序 | PAUSE 触发路径跨域（`xgmii_clk` 内可闭环），风险中等；扩 FIFO 只影响 BRAM 用量与布线（**NOT RUN**） |
| 资源 | 深度翻倍 → BRAM 约 +2 倍 RX FIFO（16384×74 bit ≈ 148 KB → 约 +18~20 个 RAMB36，**未验证**）；策略逻辑少量 LUT |
| 合同/接口 | 新增 CSR 与行为开关，需版本变更与回归 |
| 风险 | ①"更大 FIFO"只是延后丢弃，不解决 6.4 Gbps < 10 Gbps 的结构矛盾；②PAUSE 依赖链路对端配合（交换机需尊重 PAUSE），GJB 场景需确认对端行为 |

> **FCS 错误 tuser 透传的独立子决策**（三种都不改变"5 选 1"主决策）：
> - **F-1 仅 CSR（现状，HLD 现行文本）**：`m_axis_rx_tuser` 单一语义 = 整帧丢弃。
> - **F-2 tuser 编码多类错误**（如 `tuser[1:0]`：bit0=丢弃、bit1=FCS）：需把 `vlan_tag_10g` 增加 tuser 侧带（插入/剥离/透传三路都要带），`axis_if_rx`/FIFO 位宽 74→75，HLD/用户手册/CSR 语义全改，属**接口契约变更**。
> - **F-3 tuser 单比特"任意错误"**（丢弃或 FCS 都置 1）：实现最小（只需接 `mac_core.axis_tuser_o` + vlan 透传），但下游无法区分"被丢弃"与"收到完整但校验错的帧"，会退回 P1-05 修掉的原问题。

### 4.4 推荐

**方案 A（维持整帧丢弃）+ 系统层用 PAUSE 作为主手段；FCS tuser 采用 F-1（仅 CSR），把 F-2 登记为下一次接口变更。**

理由：
1. 方案 A 是唯一"有界 + 可计数 + 下游可判"的策略，且已在 HLD 中定义了契约（H9）。
2. 方案 B 在线速源上不能真正停流，只会把丢弃提前并去掉标记，与 P1-05 的整改方向相反。
3. 方案 C 的"更大 FIFO"不改变结构矛盾（H10），单独实施只是延后；其有价值的部分是 PAUSE 联动，可作为**系统层**增强（不属于 MAC 内部策略改造），建议与本项分开决策。
4. F-2 是一次接口契约变更（位宽 + CSR + 文档 + TB），不应搭在整改批次里顺手做；F-3 会造成语义回退。因此本版维持 F-1。

### 4.5 决策角色

| 角色 | 需要决定的内容 |
|---|---|
| **用户（最终）** | 选 A/B/C；FCS 错误是否必须实时上送（决定 F-1/F-2/F-3） |
| D8 产品经理 | 用户侧吞吐契约（是否承诺持续线速 10 Gbps）、PAUSE 支持是否进需求 |
| D1 FPGA 架构师 | 方案可行性与资源/时序影响（本文件） |
| 系统/软件 | 下游对"半帧 + 界标"的处置实现；PAUSE 对端配合 |

### 4.6 还需什么证据

| 证据 | 方法与判定 | 状态 |
|---|---|---|
| 界标语义正确 | XSim：注入 `almost_full`，界标每帧 1 条、`tuser` 只在界标拍为 1、0 字节正常帧 `tuser=0` | **NOT RUN** |
| `rx_drop_cnt` 与界标一一对应 | 同上，计数每帧 +1；`0x470` 回读与注入帧数一致 | **NOT RUN** |
| 持续线速下的实际丢帧率 | 全链路 TB 或上板：`m_axis_rx_tready` 按 100 MHz 满读，统计 `rx_drop_cnt` 增长率 | **NOT RUN** |
| 契约文本一致性 | 代码走查：整改报告契约表第 2 行与 RTL（F4/H6）对齐 | **静态已核对：不一致，需更正文本** |
| PAUSE 联动（若选 C） | `flow_ctrl_10g` 触发 → TX 发 PAUSE → 对端停流；需对端模型 | **NOT RUN** |

---

## 5. DC-04 / `P0-05` / `repo_hygiene` 2539 — 构建产物处置

### 5.1 事实与依据（`静态已核对`，本沙箱实跑）

`python3 ci/run_all.py` → `repo_hygiene: FAIL (2539)`、`param_consistency: PASS`、`doc_traceability: FAIL (57)`，合计 **2596**。2539 项构成（用 `ci/repo_hygiene.py` 的 `ARTIFACT_RULES` 逐文件分类统计）：

| 类别 | 数量 | 说明 |
|---|---:|---|
| `artifact-tracked-unignored` | **2115** | 被 Git 跟踪且 `.gitignore` 未覆盖 |
| `artifact-tracked-ignored` | **351** | `.gitignore` 已覆盖但仍在索引中（应 `git rm --cached`） |
| 小计（产物文件） | **2466** | 去重后的文件数 |
| `hardcoded-path-script` | 38 | `sim/*.ps1`/`*.tcl`/`*.bat`/`*.py` 等脚本内的 Windows 绝对路径 |
| `hardcoded-path-doc` | 35 | 文档内的 Windows 绝对路径 |
| 合计 | **2539** | = 2466 + 73 |

产物按目录/规则分布（前几类）：`synth/` 1096、`sim/` 949、`xsim.dir/` 256、`tb/` 78、根目录零散约 10；按规则：`vivado-project` 1173、`vivado-log` 510、`vivado-checkpoint` 228、`vivado-report` 211、`vivado-journal` 167、`xsim-waveform` 139、`sim-text-output` 20、`root-text-output` 12、`temp-source` 6。

**误判核对（关键，决定方案 A 是否安全）**：把 2466 个被判为产物的文件按后缀过滤，源码类（`.sv/.svh/.v/.md/.py/.xdc/.ps1/.bat/.sh/.tcl`）共 125 个，逐个看过：全部是 XSim 生成的 `xsim_script.tcl`（在 `xsim.dir/` 内）、Vivado 生成的 `runme.bat/ISEWrap.sh`（在 `*.runs/` 内），以及仓库根的 6 个 `temp_B*_full.sv`（真·临时文件）。**`rtl/**`、`sim/tb_*.sv`、`ci/*.py`、`constraints/*.xdc` 无一项被误判**。

### 5.2 阻塞原因分类

- **主因**：配置管理/流程决策 —— 清理范围（allowlist 白名单口径）、分批策略、历史证据保留方式需由用户/配置管理员批准，工程侧不应自行删改被跟踪文件。
- **次因**：与 P0-04 证据目录耦合 —— `evidence/` 允许 `*.log/*.rpt` 入库，而 `repo_hygiene` 把任意被跟踪 `*.log/*.rpt` 计为产物；不改规则则"归档证据"必然增加 finding（`ci/README.md:218-221` 已显式登记该冲突）。
- **非阻塞**：产物不影响 RTL 功能，只影响门禁可信度与仓库体积。

### 5.3 可选方案

#### 方案 A —— allowlist + 分批 `git rm --cached`

做法：①把 `repo_hygiene` 的判定改为"源码 allowlist 优先，其余按规则"或对 `evidence/` 加显式放行；②按目录分 3~4 批执行 `git rm --cached`（`synth/` → `sim/` → 根目录 → `tb/`），每批单独提交、可单独回退；③同步补 `.gitignore` 覆盖 2115 个未覆盖项；④`temp_*.sv` 6 个直接删除（不保留）。

| 维度 | 影响 |
|---|---|
| 门禁 | `repo_hygiene` 2466 → **0**，总计 2539 → **73**（余量为硬编码路径，属另一项）；门禁从"永久红"回到"可用的红"（73 项真实可整改） |
| 仓库 | 索引体积显著下降（bundle 约 196 MB 量级，其中大部分为产物）；`git clone` 变快 |
| 评审 | 需要一次"大删除"评审：必须证明删除项不含源码/证据唯一副本 |
| RTL/TB/时序/资源 | **无影响** |
| 合同/交付 | 若历史构建产物被当作"过程证据"，删除会影响 GJB 证据链 → 需在删除前把需保留的 `*.rpt/*.log` 移入 `evidence/<日期>-<批次>/`（P0-04 已定义目录） |
| 风险 | ①`git rm --cached` 只移出索引、**工作区文件仍在**，本地脚本仍可跑，但**新克隆者拿不到**；若某脚本读取历史 `sim/*_log.txt` 作基线，需先确认（本沙箱无 Vivado，无法验证脚本运行依赖）②22 个提交历史中的产物仍在历史里，仓库体积不会即刻下降（需 `filter-repo` 才真正瘦身，属另一决策） |

#### 方案 B —— 签署偏差接受（判定"产物入库"为已批准的偏差）

做法：不改门禁规则、不清理；在配置管理/评审记录中签署"本仓库允许跟踪构建产物"的偏差单，并把 `repo_hygiene` 的 2466 项标注为"已接受偏差"。

| 维度 | 影响 |
|---|---|
| 门禁 | `repo_hygiene` 仍需在代码里把 2466 项降级为 INFO，否则永远 FAIL；一旦降级，门禁对该类问题**永久失效**（P0-05 的原判定正是"门禁失去意义"） |
| 仓库 | 体积与 clone 成本不变 |
| 评审 | 需一份偏差单 + 用户批准；GJB 9001C §8.5.6 下属"接受不符合"，后续每次评审都要复述 |
| 风险 | 高：与 P0-05 finding 的整改目标直接冲突，等于把 finding 转成"永久豁免" |

#### 方案 C —— 维持现状（继续 FAIL 2539）

| 维度 | 影响 |
|---|---|
| 门禁 | 保持 FAIL；所有后续整改的真实进展被 2466 项噪声淹没，无法用"finding 数下降"作为验收证据 |
| 仓库 | 不变 |
| 评审 | 每轮评审重复登记同一批 finding，浪费评审资源 |
| 风险 | 中：事实清楚但不处置；可作为"等用户决策"的短期状态，不宜跨版本 |

### 5.4 推荐

**方案 A（allowlist + 分批 `git rm --cached`），并按"先归档证据、再清索引"的顺序执行。**

理由：
1. 误判核对表明源码零误伤（§5.1），清理在技术上安全。
2. 方案 B 把门禁对该类问题永久豁免，与本轮 P0-05 的整改目标相反；方案 C 会让门禁数字失去意义。
3. 分批 + 每批可回退，符合"小步可验证"；`git rm --cached` 不删工作区文件，本地可继续用 Vivado 复跑。
4. 前置动作必须做：把需要留存的 `*.rpt/*.log` 按 `evidence/README.md` 归档，否则"删除"与"证据保留"冲突。

### 5.5 决策角色

| 角色 | 需要决定的内容 |
|---|---|
| **用户（最终）** | 选 A/B/C；批准"删除被跟踪构建产物"这一不可逆（在历史中仍存在）动作 |
| 配置管理员 | 分批清单、批次顺序、证据归档范围、tag 计划（`Configuration_Item_List_2026-12-21.md:177-195` 已有未执行计划） |
| QA-01 | 门禁规则改动是否保持"FAIL=阻断"语义；偏差单是否必要 |
| D1 FPGA 架构师 | 确认清理不触及 RTL/约束/TB（本文件 §5.1 已核对） |

### 5.6 还需什么证据

| 证据 | 判定 | 状态 |
|---|---|---|
| 清理批次清单（路径 + 规则 + 是否含证据） | 2466 项逐条可查，源码 0 项 | **静态已核对**（规则分类可复算） |
| 清理后门禁实测 | `repo_hygiene` 2466 → 0，总计 2539 → 73 | **NOT RUN**（需在真实清理分支上跑） |
| 脚本运行依赖核对 | 22 个 `sim/run_*.ps1|tcl` 是否读取历史 `*.log/*.txt`（本沙箱无 Vivado，无法实跑） | **NOT RUN** |
| 证据归档完整性 | 归档目录内 CSV/LOG/RPT 覆盖评审所需批次 | **NOT RUN**（需 Vivado 实跑产生） |
| `evidence/` 放行后的计数 | 归档后 `pack` 仍 PASS、`repo_hygiene` 不因证据入库反弹 | **NOT RUN** |

---

## 6. DC-05 / `P0-01` — TOE / `0x8000` 范围声明

### 6.1 本项只做引用（不新增意见）

- 已有文件：[CR-2026-001-L3L4-Scope.md](file:///workspace/MAC_10G-ehyiu8i3/docs/CR-2026-001-L3L4-Scope.md)（状态：**待用户批准（DRAFT）**，非生效文档），其中：
  - **选项 A = 范围裁剪**（本期基线 = MAC + PCS/PMA，TOE/64 连接/`0x8000` 移出本期，转 Phase-2 变更单）—— CR §3.1；
  - **选项 B = 分期实现**（保留声明，加 Phase-2 标注，RTM 标"Phase-2 未开始"）—— CR §3.2；
  - **选项 C = 维持声明并挂起**（PRD/HLD 原样，Issue/风险台账挂 open）—— CR §3.3；
  - CR §5 已给出推荐（A + 分期记录），CR §6 列 Q-01~Q-10 待决问题与决策角色。
- **本文件不对 A/B/C 作任何新意见**，也不改 `docs/PRD_10G_MAC_IP.md` / `docs/High_Level_Design.md` / RTM 的任何一行；TOE、TCP/UDP/IP 协议栈、64 连接、TOE 延迟与吞吐指标、`0x8000` 双子系统映射与 16-bit 地址空间**全部保持现状**（`doc_traceability` 的 57 项 TOE 相关 finding 如实保留）。

### 6.2 阻塞原因分类

- 范围/合同级决策（GJB 9001C §8.5.6 更改控制）：只有经批准的 CR 才能裁剪或改写已发布需求基线。
- 与 DC-01~DC-04 无技术耦合；本项不阻塞其余四项。

### 6.3 决策角色

| 角色 | 需要决定的内容 |
|---|---|
| **用户（最终）** | CR-2026-001 §6 Q-01（A/B/C）与 Q-08（合同是否已承诺 TOE） |
| D8 产品经理 | 需求基线变更（Q-03~Q-06） |
| D1 FPGA 架构师 | Q-02（地址位宽 12 vs 16 bit）、Q-07（Phase-2 复用外部资产）、Q-10（资源/功耗重算） |
| QA-01 / 配置管理员 | 生效条件、基线与 tag |

### 6.4 还需什么证据

| 证据 | 状态 |
|---|---|
| `rtl/` 无 TCP/UDP/TOE 实现（CR §2.1 R-01~R-06） | **静态已核对**（`ci/doc_traceability.py` 报 57 项 TOE 相关 finding，如实保留） |
| 合同/任务书是否把 TOE 写成交付项 | **待用户提供**（CR Q-08） |
| CR 四角色签署（用户 / 产品经理 / 架构师 / QA / 配置管理员） | **未签**（CR §8 表格全空） |
| 仿真/综合 | **NOT RUN**（本项不涉 RTL 改动） |

---

## 7. 决策记录表（待用户签署，本文件不代填）

| 编号 | 决策项 | 候选 | 用户决定 | 批准人 | 日期 | 备注 |
|---|---|---|---|---|---|---|
| DC-01 | RX VLAN 剥离对齐路线 | A / B / C | 待定 | | | |
| DC-02 | RX 用户时钟拓扑 | A / B / C | 待定 | | | DRC 结论回填后生效 |
| DC-03 | RX 丢帧策略 + FCS tuser 语义 | A / B / C（+ F-1/F-2/F-3） | 待定 | | | |
| DC-04 | 构建产物处置 | A / B / C | 待定 | | | 需配置管理员分批清单 |
| DC-05 | TOE/`0x8000` 范围 | 见 CR-2026-001 §3 | 待定 | | | 本文件不新增意见 |

> 五项状态均为 **AWAITING_USER**。本表为空是**预期状态**：任何签名、日期或结论都必须由对应角色本人填写。

---

## 8. 本文件生成时执行的静态核对

| 检查 | 方法 | 结果 |
|---|---|---|
| 整改树复现 | `git apply remediation-tree-2f414c5.patch` + `git write-tree` | `c934c7741e186cc4b212ae6990efab61146f4fe4`，与 `2f414c5` 的树一致 ✅ |
| RX 帧首拍形状 | 读 `rx_engine_10g.sv:143-153, 251-263` 推导 `pre_emit = pre_n-4 = 4` → `keep=mask(4)=0x0F` | 与整改报告仿真证据一致 |
| `r0_pos` 序列 | 读 `vlan_tag_10g.sv:365, 391`：`s_pos += popc8(tkeep)` | 首拍 `tkeep=0x0F` → 序列 `0,4,12,20,…`，永不等于 8 → 剥离不触发 |
| FCS tuser 是否上送 | 读 `mac_10g_top.sv:654`（`.axis_tuser_o()`）+ `vlan_tag_10g.sv:60-86`（无 tuser 端口） | 未上送；仅 CSR 计数（`rx_fcs_err_cnt`） |
| 契约表与 RTL 一致性 | 读 `rx_engine_10g.sv:276-320`（数据拍 `tlast=0`，唯一 `tlast=1` 为 0 字节空尾拍） | 整改报告契约表第 2 行与 RTL 不符，需更正文本 |
| 参考时钟矛盾 | XDC `-period 6.400`（156.25 MHz）vs 注释 322.265625 MHz；`156.25×66=10.3125 GHz` | 注释组内部矛盾（`322.265625×66=21.26953125 GHz`） |
| 分频链 | `TXOUT_DIV=4` + `BUFG_GT DIV=1` 两种 VCO 口径分别得 1.2890625 / 2.578125 GHz | **不能静态判定为 322.265625 MHz** → Vivado `report_clocks`（NOT RUN） |
| 仓库卫生计数 | `python3 ci/repo_hygiene.py` + 逐文件规则分类 | 2539 = 2466 产物（2115 未忽略 + 351 已忽略） + 73 硬编码路径 |
| 产物误判 | 对 125 个源码类后缀的被判产物文件逐个核对 | 全部为 XSim/Vivado 生成物 + 6 个 `temp_*.sv`；`rtl/`、`sim/tb_*.sv`、`ci/`、`constraints/` **零误判** |
| 门禁计数未变 | `python3 ci/run_all.py`（加本文件前后各一次） | 见交付报告：均为 `2539 / 0 / 57 = 2596` |
| 未改实现 | `git show --stat` 本分支提交 | 仅新增 `docs/Decision_Options_2026-12-21.md`；RTL/约束/TB/`ci/`/PRD/HLD 零改动 |

> 所有需要 Vivado 2020.2 / XSim 的项目均为 **NOT RUN**；本文件不据此得出任何"通过/收敛/可放行"的结论。

---

## 9. 附：本文件与整改报告的口径差异（需在合并时同步）

| 项 | 整改报告 | 本文核对结果 | 处理建议 |
|---|---|---|---|
| P1-05 契约表第 2 行"正常帧最后数据拍 tlast=1, tkeep≠0" | 报告 §4 表格 | RTL 帧内数据拍 `tlast` 恒 0，唯一 `tlast=1` 为 0 字节空尾拍（`rx_engine_10g.sv:276-320`） | 合并前更正报告/HLD 文本（属 DC-03 的文本部分，不改 RTL） |
| `RX_CDC_FIFO_DEPTH` 注释"73bit 条目" | `mac_10g_pkg.sv:22` | 实际例化为 `DATA_WIDTH(74)`（`mac_10g_top.sv:416`） | 注释更正（非决策项，登记为文档清洁） |
| `mac_core_10g.sv:288-291`"VLAN 数据通路未接入" | 报告已登记为过期注释 | 属实：`u_vlan_tx`/`u_vlan_rx` 均已例化 | 注释清理（非决策项） |

---

*本文件由 FPGA 架构师起草，仅记录事实、选项与影响，不含任何已生效的技术或范围决定；所有待决项状态为 AWAITING_USER，需 Vivado 证据的项为 NOT RUN。*
