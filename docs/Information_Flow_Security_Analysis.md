# 10G MAC IP — 信息流安全分析报告

> **文档编号**: 待配置管理员确认
> **文档版本**: v1.1（2026-12-21 安全整改文档同步；上一版 v1.0 / 2026-08-12）
> **日期**: 2026-12-21
> **WBS**: MI-048-D（本次修订对应 MI-068-SEC，TR-2026-009 P1-06 / P1-07 / P1-08 文档同步）
> **闭环对象**: MAJ-019 / SEC-MAJ-003 — 无信息流安全分析
> **标准依据**: GJB 5435 军用电子设备安全性设计要求
> **分析对象**: MAC_10G IP 核 (mac_10g_top) 全部数据/控制/管理通路
> **代码基线**: `64b02cc` + 整改树 `c934c7741e186cc4b212ae6990efab61146f4fe4`（本地分支 `fix/security-doc-options`；未推送、未打 tag）
> **签署状态**: **未签署**；编制 / 审核 / 批准与日期一律待人工填写，本文件与其修订过程不代签
> **验证状态**: 仅静态审查；仿真、综合、上板全部 **NOT RUN**（沙箱无 Vivado 2020.2）

---

## 1. 分析目的与方法

### 1.1 分析目的

识别 MAC_10G IP 核中所有信息流路径, 评估每条信息流的安全属性, 确认不存在非法信息流 (如调试通路旁路安全检查、RX 注入影响 TX), 建立信息流安全矩阵。

### 1.2 分析方法

1. **通路识别**: 梳理 TX/RX 数据通路、管理通路、调试通路、安全通路之间的所有信息流向
2. **安全属性标注**: 每条信息流标注源/宿/数据类型/安全等级/控制措施
3. **非法流检测**: 检查是否存在未受控的信息流 (如 RX→TX 直接旁路、调试通路可改写安全配置)
4. **控制措施验证**: 验证每条信息流的控制措施是否已落地

---

## 2. 信息流通路识别

### 2.1 MAC_10G 信息流通路总览

```
┌─────────────┐     ┌──────────────────────────────────────────┐     ┌─────────────┐
│  用户 TX    │────→│  axis_if_tx → CDC FIFO → TX Engine       │────→│  GTY TX     │
│  (AXI-S)    │     │                          ↓               │     │  (串行链路)  │
└─────────────┘     │                    CRC32 Gen              │     └─────────────┘
                    │                    VLAN Tag               │
┌─────────────┐     │                          ↓               │     ┌─────────────┐
│  GTY RX     │────→│  PCS RX → CDC FIFO → RX Engine           │────→│  用户 RX    │
│  (串行链路)  │     │              ↓                           │     │  (AXI-S)    │
└─────────────┘     │         CRC32 Chk / Addr Filter           │     └─────────────┘
                    └──────────────────────────────────────────┘
┌─────────────┐     ┌──────────────────────────────────────────┐
│  AXI-Lite   │────→│  AXI-Lite IF → CSR Reg Map               │
│  (管理)     │←────│              ↓                           │
└─────────────┘     │  PCS/PMA/MDIO/INTR/STATS 子模块          │
                    └──────────────────────────────────────────┘
┌─────────────┐     ┌──────────────────────────────────────────┐
│  MDIO       │────→│  MDIO Master → PHY 寄存器                │
│  (PHY 管理) │←────│                                          │
└─────────────┘     └──────────────────────────────────────────┘
┌─────────────┐     ┌──────────────────────────────────────────┐
│  安全输入   │────→│  sec_boot_protect → Failsafe 输出        │
│  (Tamper等) │     │              ↓                           │
└─────────────┘     │  WDT / Thermal / Clock Monitor           │
                    └──────────────────────────────────────────┘
```

### 2.2 信息流分类

| 通路类别 | 源域 | 宿域 | 数据类型 | 安全等级 |
|---------|------|------|---------|---------|
| **TX 数据通路** | 用户 AXI-S | GTY 串行链路 | 以太网帧数据 | 中 (明文) |
| **RX 数据通路** | GTY 串行链路 | 用户 AXI-S | 以太网帧数据 | 中 (明文, 需过滤) |
| **管理通路** | AXI-Lite | CSR 寄存器 | 配置/控制数据 | 高 (安全关键) |
| **PHY 管理通路** | MDIO | PHY 寄存器 | PHY 配置数据 | 高 (安全关键) |
| **安全通路** | 安全输入 | Failsafe 输出 | 安全状态/告警 | 最高 |
| **调试通路** | (无独立调试通路) | — | — | — |
| **统计通路** | 各子模块 | 统计寄存器 | 性能计数器 | 低 |

---

## 3. 信息流安全矩阵

### 3.1 数据通路信息流

| 流ID | 源 | 宿 | 数据类型 | 安全风险 | 控制措施 | 状态 |
|------|---|---|---------|---------|---------|------|
| D-001 | 用户 AXI-S TX | TX Engine | 以太网帧 | 帧注入 (恶意帧) | TX Engine 源 MAC 过滤 (可选) | ✅ 已控制 |
| D-002 | TX Engine | CRC32 Gen | 帧数据 | — | CRC32 自动计算, 不可旁路 | ✅ 已控制 |
| D-003 | TX Engine | VLAN Tag | 帧数据 | VLAN 伪造 | VLAN Tag 由配置控制, 非用户直接写入 | ✅ 已控制 |
| D-004 | TX Engine | GTY TX | 串行数据 | 明文传输 | 链路层加密待应用层评估 (SEC-OBS-001) | ⚠️ 观察 |
| D-005 | GTY RX | PCS RX | 串行数据 | RX 注入攻击 | PCS Block Sync + BER 监测 + CRC 校验 | ✅ 已控制 |
| D-006 | PCS RX | RX Engine | 帧数据 | — | 64B/66B 解码 + 解扰 + 弹性缓冲 | ✅ 已控制 |
| D-007 | RX Engine | CRC32 Chk | 帧数据 | CRC 伪造 | CRC32 校验自动执行, 错误帧丢弃 | ✅ 已控制 |
| D-008 | RX Engine | Addr Filter | 帧数据 | 目的 MAC 伪造 | Addr Filter 过滤 (单播/多播/广播/混杂) | ✅ 已控制 |
| D-009 | RX Engine | 用户 AXI-S RX | 帧数据 | 恶意帧送达用户 | Addr Filter + CRC 校验双重过滤 | ✅ 已控制 |

### 3.2 管理通路信息流

| 流ID | 源 | 宿 | 数据类型 | 安全风险 | 控制措施 | 状态 |
|------|---|---|---------|---------|---------|------|
| M-001 | AXI-Lite | PCS CSR (0x000-0x0FF) | PCS 配置 | 非授权改写 PCS 配置 | MI-048-B + P1-06: boot_locked 写保护 (BRESP=SLVERR) + 解锁码 + 窗口/显式重锁 | ✅ 已控制 |
| M-002 | AXI-Lite | PMA CSR (0x100-0x1FF) | PMA 配置 | 非授权改写 PMA 配置 | MI-048-B + P1-06: boot_locked 写保护 (BRESP=SLVERR) + 解锁码 + 窗口/显式重锁 | ✅ 已控制 |
| M-003 | AXI-Lite | MDIO CSR (0x200-0x2FF) | MDIO 命令 | 非授权 PHY 配置 | MI-048-C: boot_locked MDIO 写保护 (`mdio_wr_denied_o` 上报, 不经 AXI SLVERR) | ✅ 已控制 |
| M-004 | AXI-Lite | INTR CSR (0x300-0x3FF) | 中断配置 | 中断屏蔽/注入 (DoS) | **P1-06 修订**: 纳入锁定写保护, 锁定态写返回 SLVERR 并审计; 解锁态可写 | ✅ 已控制 (本版修订) |
| M-005 | AXI-Lite | STATS CSR (0x400-0x5FF) | 统计读取/控制 | 统计篡改或侧信道泄露 | **P1-06 修订**: 读不受限 (状态可观测); 写 (含 STATS_CTRL 0x660) 纳入锁定写保护 | ✅ 已控制 (本版修订) |
| M-006 | AXI-Lite | SEC_UNLOCK (0xFF0) | 解锁码 | 暴力破解解锁码 / 静默失败 | **P1-07 修订**: 错误码 BRESP=SLVERR; 连续 `UNLOCK_FAIL_MAX`=8 次错误 → 锁定 ≈100 ms (正确码亦拒绝); 状态经 `sec_status[19:15]` 上报 | ⚠️ 部分控制 (凭据强度 BLOCKED) |
| M-007 | CSR | TX/RX Engine | 配置信号 | 配置篡改影响数据通路 | boot_locked 时配置不可改写 | ✅ 已控制 |
| M-008 | AXI-Lite | SEC_LOCK (0xFF4) | 重锁命令 | 锁定态被长期维持 / 反复 re-lock | **P1-06 新增**: 写 bit0=1 下一拍重锁; 只收紧不放开; 任何总线主控可写 (已知残留) | ⚠️ 受控但需身份认证 |
| M-009 | sec_boot_protect | 解锁窗口计数 | 窗口活动 | 解锁窗口被无限续期 | **P1-06 新增**: 无受保护管理写 `UNLOCK_HOLD_CYCLES`(≈100 ms) 即自动重锁; 续期需真实管理写 | ⚠️ 受控但需身份认证 |

### 3.3 PHY 管理通路信息流

| 流ID | 源 | 宿 | 数据类型 | 安全风险 | 控制措施 | 状态 |
|------|---|---|---------|---------|---------|------|
| P-001 | MDIO Master | PHY 寄存器 (写) | PHY 配置 | 非授权 PHY 篡改 | MI-048-C: boot_locked 写保护 | ✅ 已控制 |
| P-002 | PHY 寄存器 | MDIO Master (读) | PHY 状态 | PHY 状态泄露 | 状态数据只读, 无安全风险 | ✅ 无风险 |
| P-003 | MDIO Master | CSR | MDIO 响应 | — | MDIO 响应仅传递状态, 无反向控制 | ✅ 无风险 |

### 3.4 安全通路信息流

| 流ID | 源 | 宿 | 数据类型 | 安全风险 | 控制措施 | 状态 |
|------|---|---|---------|---------|---------|------|
| S-001 | cfg_done_i | sec_boot_protect | 配置完成 | — | 异步输入, false_path 约束; **P1-08: BOOT_OK 期间须持续有效** | ✅ 已控制 |
| S-002 | sec_boot_ok_i | sec_boot_protect | 启动校验 | 伪造启动成功 | 来自 PMU/FSBL; **P1-08: 连续稳定 8 拍才认账, BOOT_OK 后持续校验, 失效即 TAMPER_LOCK**；产生方与判据 **BLOCKED** | ⚠️ 部分控制 (信任根 BLOCKED) |
| S-003 | tamper_detect_i | sec_boot_protect | 篡改告警 | 篡改告警丢失 | **修订**: 无复位取证位 `tamper_forensic`, 系统复位不清除; 仅显式正确解锁码可清除 | ✅ 已控制 |
| S-004 | vccint/vccaux_alarm_i | sec_boot_protect | 电压告警 | Glitch 注入 | **修订**: 无复位取证位 `glitch_forensic` + TAMPER_LOCK | ✅ 已控制 |
| S-005 | sec_boot_protect | Failsafe 输出 | 安全故障 | 故障未传播 | sec_fault_o → failsafe_o → 板级 | ✅ 已控制 |
| S-006 | sec_boot_protect | AXI-Lite IF | boot_locked | 锁定信号被绕过 | 硬件信号, 不可通过软件绕过; **P1-06 扩展至 0x000-0x6FF** | ✅ 已控制 |
| S-007 | sec_boot_protect | MDIO Master | boot_locked | 锁定信号被绕过 | 硬件信号, 不可通过软件绕过 | ✅ 已控制 |
| S-008 | cfg_done_i / sec_boot_ok_i | trust_lost_forensic | 信任根丢失 | 启动后拔除信任根继续运行 | **P1-08 新增**: 连续失效 8 拍 → 无复位取证位 → TAMPER_LOCK + `pcs_lock_o` + `sec_fault_o` | ✅ 已控制 (静态) |
| S-009 | sec_boot_protect | boot_fail_o / sec_fault_o | 启动失败 | 超时后仍放行 | MI-065-SEC: 超时 fail-closed, PCS/PMA 保持复位 | ✅ 已控制 |

### 3.5 跨通路信息流检查

| 检查项 | 描述 | 风险 | 结论 |
|--------|------|------|------|
| RX→TX 直接旁路 | RX 数据是否可不经处理直接进入 TX | 非法帧反射 | ✅ 无风险: RX→CDC FIFO→RX Engine→用户 AXI-S, TX←用户 AXI-S←CDC FIFO←TX Engine, RX 和 TX 之间无直接数据通路 |
| 调试通路旁路安全检查 | 是否存在可绕过安全检查的调试通路 | 安全检查被绕过 | ✅ 无风险: 无独立调试通路, 所有配置必须通过 AXI-Lite (受 boot_locked 保护) |
| RX 注入影响 TX | RX 侧接收的恶意帧是否可影响 TX 行为 | TX 行为被篡改 | ✅ 无风险: RX 数据经 CRC 校验 + Addr Filter, 不影响 TX 配置 |
| MDIO 反向控制 | PHY 是否可通过 MDIO 反向控制 MAC | PHY 攻击 MAC | ✅ 无风险: MDIO 响应仅传递状态数据, 无反向控制通路 |
| 统计通路泄露配置 | 统计寄存器是否可泄露安全配置 | 配置信息泄露 | ✅ 无风险: 统计寄存器仅含性能计数器, 不含配置数据 |
| 安全通路被管理通路篡改 | AXI-Lite 是否可篡改安全状态 | 安全状态被篡改 | ✅ 无风险: sec_boot_protect 状态由硬件信号驱动, AXI-Lite 仅可读取 sec_status; 0xFF0/0xFF4 只能切换"运行时解锁", 不能改写取证位/状态机状态 |
| 解锁窗口长期占用 | 攻击者能否保持解锁态不失效 | 长期非授权改写 | ⚠️ 部分控制: 窗口在无管理写 ≈100 ms 后自动重锁 (P1-06), 但具备总线主控能力的实体可周期性续期; 根治需身份认证 (BLOCKED) |
| 0xFF4 被滥用反复重锁 | 任一主控可反复 re-lock | 管理面 DoS | ⚠️ 接受 (有记录): 0xFF4 只收紧权限, 不影响数据面; 无身份认证时无法与合法维护区分 |
| 解锁码离线提取 | 从 bitstream/网表提取固定码 | 解锁凭据泄露 | ❌ **BLOCKED**: 固定常量属混淆非密钥; 需每器件唯一密钥/OTP/挑战-响应, 见 [Security_Options_2026-12-21.md](Security_Options_2026-12-21.md) |
| 镜像完整性与身份 | 攻击者替换 bitstream/FSBL | 信任根伪造 | ❌ **BLOCKED**: RTL 仅消费 `cfg_done`/`sec_boot_ok` 布尔输入, 无签名/哈希校验 |

---

## 4. 非法信息流检测结果

### 4.1 检测结论

**未发现非法信息流**。所有信息流路径均经过安全分析, 控制措施已落地:

1. **数据通路**: RX 数据经 PCS 解码 + CRC 校验 + Addr Filter 三重过滤, 无 RX→TX 直接旁路
2. **管理通路**: AXI-Lite 0x000-0x6FF 全部可写管理区受 boot_locked 写保护 (P1-06 扩展至 INTR/STATS/MAC/VLAN/STATS_CTRL), 需解锁码才能写入, 被拒写返回 BRESP=SLVERR
3. **PHY 管理通路**: MDIO 写操作受 boot_locked 保护, 启动锁定时禁止 PHY 配置改写
4. **安全通路**: 安全信号为硬件信号, 不可通过软件绕过; 告警/取证位为**无复位**寄存器, 系统复位不清除, 仅显式正确解锁码可清除 (本版修订)
5. **调试通路**: 无独立调试通路, 不存在旁路安全检查的风险
6. **统计通路**: 统计读取不受限 (可观测性需要), 统计/STATS_CTRL 写入受锁定保护, 不含配置数据

> **限定**: 上表结论成立于"威胁模型仅覆盖软件/总线侧非授权改写"的前提；对具备 bitstream 读取、复位控制或配置载入能力的攻击者, 见 §4.2 与 §5 的 BLOCKED 项。

### 4.2 残余风险

| 残余风险 | 等级 | 描述 | 缓解措施 |
|---------|------|------|---------|
| 链路明文传输 | 低 | GTY 串行链路未加密 (SEC-OBS-001) | 按应用场景安全等级评估, 涉密场景需链路层加密 |
| 中断屏蔽 DoS | 低 | 解锁态仍可屏蔽中断导致 DoS | **本版修订**: 锁定态中断配置写被拒 (SLVERR + 审计); 解锁态仍需应用层监控 |
| 解锁请求无限速之外的保护 | 中 | 限次仅降低尝试速率, 无身份认证 | 8 次错误 → ≈100 ms 锁定; 根治需密钥/挑战-响应 (P1-07 **BLOCKED**) |
| 固定解锁码可离线提取 | 高 | 凭据为 RTL 常量, 可从 bitstream/网表提取 | 无 (需每器件唯一密钥 + OTP, **BLOCKED**) |
| 复位可清计数/锁定 | 中 | 能控制复位的攻击者可重置尝试计数 | 无 RTL 侧缓解 (需单调计数/OTP, **BLOCKED**) |
| 取证位重配置即清零 | 高 | 取证位依赖寄存器 INIT, 重载 bitstream 即丢失 | 无 (需 OTP/BBRAM/外部安全 MCU, **BLOCKED**) |
| 启动输入可被伪造 | 高 | `cfg_done`/`sec_boot_ok` 仅为布尔脚, 无签名/度量链 | 连续稳定 + BOOT_OK 后持续校验 + fail-closed; 根信任 **BLOCKED** |
| BOOT_OK 后输入语义变更 | 中 | 要求 `sec_boot_ok` 在 BOOT_OK 期间持续有效, 单拍脉冲将触发粘滞锁定 | 板级规范/集成指南固化并上板确认 (**NOT RUN**) |

> 原表中"解锁码暴力破解 = 极低"的评级作废: 在无限次尝试且可离线提取常量码的前提下, 该评级不成立, 现按"可离线提取 = 高"与"无限速 = 中"分列。

---

## 5. 闭环声明

> **MAJ-019 / SEC-MAJ-003 闭环**: 信息流安全分析已完成, 识别 7 类通路 30+ 条信息流, 未发现非法信息流。安全关键信息流已落地控制措施 (boot_locked 写保护 + 解锁码 + MDIO 写保护 + 硬件安全信号)。
>
> **范围限定（本版新增）**: 闭环仅覆盖"IP 内软件/总线侧信息流"。以下安全信息流因缺少片外信任根而**不闭环**, 状态 **BLOCKED**:
>
> - 镜像完整性/签名校验、measured boot（S-002 链路的根信任）；
> - 设备身份认证与解锁凭据强度（M-006/M-008/M-009）；
> - 取证位掉电/跨重配置保持（S-003/S-004/S-008）；
> - 防回滚与版本计数。
>
> 选项与所需外部输入见 [Security_Options_2026-12-21.md](Security_Options_2026-12-21.md)。**不得**以本条闭环声明推定"安全启动已通过"。
>
> 待独立监督审计团队审核确认后正式闭环。

---

## 6. 附录: 信息流控制措施与 RTL 对应关系

| 控制措施 | RTL 模块 | 实现位置 |
|---------|---------|---------|
| boot_locked 写保护 (AXI-Lite) | axi_lite_if.sv | MI-048-B + P1-06: `is_sec_critical`(0x000-0x6FF) + `write_denied` + BRESP=SLVERR (`axi_lite_if.sv:133-157, 230-251, 279`) |
| 安全解锁/重锁寄存器 | axi_lite_if.sv + sec_boot_protect.sv | 0xFF0 解锁、0xFF4 重锁 (`axi_lite_if.sv:123-124, 268-275`; `sec_boot_protect.sv:330-345`) |
| 解锁窗口超时 | sec_boot_protect.sv | `UNLOCK_HOLD_CYCLES` 空闲计数 + 自动重锁 (`sec_boot_protect.sv:159-160, 240-250`) |
| 解锁错误限次/锁定 | sec_boot_protect.sv | `UNLOCK_FAIL_MAX`=8 / `UNLOCK_LOCKOUT_CYCLES`≈100 ms (`sec_boot_protect.sv:207-235`) |
| 错误上报 | axi_lite_if.sv + sec_boot_protect.sv | BRESP=SLVERR (`axi_lite_if.sv:143, 157`) + `sec_status[19:15]` (`sec_boot_protect.sv:399`) |
| MDIO 写保护 | mdio_master_45.sv | MI-048-C: wr_protect_en_i + write_blocked |
| 安全启动锁定 | sec_boot_protect.sv | MI-048-A: boot_state FSM (BOOT_LOCK→BOOT_WAIT→BOOT_OK) |
| 信任根持续校验 | sec_boot_protect.sv | P1-08: BOOT_OK 后 `cfg_done && sec_boot_ok` 连续失效 8 拍 → `trust_lost_forensic` (`sec_boot_protect.sv:256-265, 290-300`) |
| 篡改检测 | sec_boot_protect.sv | MI-048-A/065-SEC: tamper_detect_i → `tamper_forensic`(无复位) → TAMPER_LOCK |
| 故障注入防护 | sec_boot_protect.sv | MI-048-A/065-SEC: vccint/vccaux_alarm_i → `glitch_forensic`(无复位) |
| 失效保护 (PCS 锁) | mac_10g_top.sv | P1-08: `pcs_lock_o` → `cdc_sync_2ff` → `pcs_rst_n_eff` (`mac_10g_top.sv:313-320`) |
| Failsafe 故障传播 | mac_10g_top.sv | MI-048-A: failsafe_o = clk_mon_failsafe \| clk_lost_o \| sec_fault_o |
| RX 帧过滤 | rx_engine_10g.sv + addr_filter_10g.sv | CRC 校验 + Addr Filter |
| TX CRC 自动计算 | tx_engine_10g.sv + crc32_gen_10g.sv | CRC32 不可旁路 |

---

## 7. 文档签署

| 角色 | 姓名 / 代号 | 日期 | 签字 | 状态 |
|------|------------|------|------|------|
| 编制 | 待填 | 待填 | 待签 | **未签** |
| 审核 | 待填 | 待填 | 待签 | **未签** |
| 批准 | 待填 | 待填 | 待签 | **未签** |

> 本文件为修订草案（v1.1）；姓名、日期与签字一律由对应角色人工填写，文件本身、脚本与代理均不代填、不代签。
