# 10G MAC IP — 信息流安全分析报告

> **文档版本**: v1.0
> **日期**: 2026-08-12
> **WBS**: MI-048-D
> **闭环对象**: MAJ-019 / SEC-MAJ-003 — 无信息流安全分析
> **标准依据**: GJB 5435 军用电子设备安全性设计要求
> **分析对象**: MAC_10G IP 核 (mac_10g_top) 全部数据/控制/管理通路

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
| M-001 | AXI-Lite | PCS CSR (0x000-0x0FF) | PCS 配置 | 非授权改写 PCS 配置 | MI-048-B: boot_locked 写保护 + 解锁码 | ✅ 已控制 |
| M-002 | AXI-Lite | PMA CSR (0x100-0x1FF) | PMA 配置 | 非授权改写 PMA 配置 | MI-048-B: boot_locked 写保护 + 解锁码 | ✅ 已控制 |
| M-003 | AXI-Lite | MDIO CSR (0x200-0x2FF) | MDIO 命令 | 非授权 PHY 配置 | MI-048-C: boot_locked MDIO 写保护 | ✅ 已控制 |
| M-004 | AXI-Lite | INTR CSR (0x300-0x3FF) | 中断配置 | 中断屏蔽 (DoS) | 中断配置不属安全关键, 不受限 | ⚠️ 接受 |
| M-005 | AXI-Lite | STATS CSR (0x400-0x5FF) | 统计读取 | 统计信息泄露 | 统计数据只读, 无安全风险 | ✅ 无风险 |
| M-006 | AXI-Lite | SEC_UNLOCK (0xFF0) | 解锁码 | 暴力破解解锁码 | 解锁码 32-bit, 错误尝试不产生副作用 | ✅ 已控制 |
| M-007 | CSR | TX/RX Engine | 配置信号 | 配置篡改影响数据通路 | boot_locked 时配置不可改写 | ✅ 已控制 |

### 3.3 PHY 管理通路信息流

| 流ID | 源 | 宿 | 数据类型 | 安全风险 | 控制措施 | 状态 |
|------|---|---|---------|---------|---------|------|
| P-001 | MDIO Master | PHY 寄存器 (写) | PHY 配置 | 非授权 PHY 篡改 | MI-048-C: boot_locked 写保护 | ✅ 已控制 |
| P-002 | PHY 寄存器 | MDIO Master (读) | PHY 状态 | PHY 状态泄露 | 状态数据只读, 无安全风险 | ✅ 无风险 |
| P-003 | MDIO Master | CSR | MDIO 响应 | — | MDIO 响应仅传递状态, 无反向控制 | ✅ 无风险 |

### 3.4 安全通路信息流

| 流ID | 源 | 宿 | 数据类型 | 安全风险 | 控制措施 | 状态 |
|------|---|---|---------|---------|---------|------|
| S-001 | cfg_done_i | sec_boot_protect | 配置完成 | — | 异步输入, false_path 约束 | ✅ 已控制 |
| S-002 | sec_boot_ok_i | sec_boot_protect | 启动校验 | 伪造启动成功 | 来自 PMU/FSBL, 硬件信任根 | ✅ 已控制 |
| S-003 | tamper_detect_i | sec_boot_protect | 篡改告警 | 篡改告警丢失 | 锁存型告警, 需复位清除 | ✅ 已控制 |
| S-004 | vccint/vccaux_alarm_i | sec_boot_protect | 电压告警 | Glitch 注入 | 锁存型告警 + TAMPER_LOCK | ✅ 已控制 |
| S-005 | sec_boot_protect | Failsafe 输出 | 安全故障 | 故障未传播 | sec_fault_o → failsafe_o → 板级 | ✅ 已控制 |
| S-006 | sec_boot_protect | AXI-Lite IF | boot_locked | 锁定信号被绕过 | 硬件信号, 不可通过软件绕过 | ✅ 已控制 |
| S-007 | sec_boot_protect | MDIO Master | boot_locked | 锁定信号被绕过 | 硬件信号, 不可通过软件绕过 | ✅ 已控制 |

### 3.5 跨通路信息流检查

| 检查项 | 描述 | 风险 | 结论 |
|--------|------|------|------|
| RX→TX 直接旁路 | RX 数据是否可不经处理直接进入 TX | 非法帧反射 | ✅ 无风险: RX→CDC FIFO→RX Engine→用户 AXI-S, TX←用户 AXI-S←CDC FIFO←TX Engine, RX 和 TX 之间无直接数据通路 |
| 调试通路旁路安全检查 | 是否存在可绕过安全检查的调试通路 | 安全检查被绕过 | ✅ 无风险: 无独立调试通路, 所有配置必须通过 AXI-Lite (受 boot_locked 保护) |
| RX 注入影响 TX | RX 侧接收的恶意帧是否可影响 TX 行为 | TX 行为被篡改 | ✅ 无风险: RX 数据经 CRC 校验 + Addr Filter, 不影响 TX 配置 |
| MDIO 反向控制 | PHY 是否可通过 MDIO 反向控制 MAC | PHY 攻击 MAC | ✅ 无风险: MDIO 响应仅传递状态数据, 无反向控制通路 |
| 统计通路泄露配置 | 统计寄存器是否可泄露安全配置 | 配置信息泄露 | ✅ 无风险: 统计寄存器仅含性能计数器, 不含配置数据 |
| 安全通路被管理通路篡改 | AXI-Lite 是否可篡改安全状态 | 安全状态被篡改 | ✅ 无风险: sec_boot_protect 状态由硬件信号驱动, AXI-Lite 仅可读取 sec_status |

---

## 4. 非法信息流检测结果

### 4.1 检测结论

**未发现非法信息流**。所有信息流路径均经过安全分析, 控制措施已落地:

1. **数据通路**: RX 数据经 PCS 解码 + CRC 校验 + Addr Filter 三重过滤, 无 RX→TX 直接旁路
2. **管理通路**: AXI-Lite 安全关键寄存器受 boot_locked 写保护, 需解锁码才能写入
3. **PHY 管理通路**: MDIO 写操作受 boot_locked 保护, 启动锁定时禁止 PHY 配置改写
4. **安全通路**: 安全信号为硬件信号, 不可通过软件绕过; 告警锁存型, 需复位清除
5. **调试通路**: 无独立调试通路, 不存在旁路安全检查的风险
6. **统计通路**: 统计寄存器只读, 不含配置数据, 无泄露风险

### 4.2 残余风险

| 残余风险 | 等级 | 描述 | 缓解措施 |
|---------|------|------|---------|
| 链路明文传输 | 低 | GTY 串行链路未加密 (SEC-OBS-001) | 按应用场景安全等级评估, 涉密场景需链路层加密 |
| 中断屏蔽 DoS | 低 | AXI-Lite 可屏蔽中断导致 DoS | 中断屏蔽不属安全关键, 需应用层监控 |
| 解锁码暴力破解 | 极低 | 32-bit 解锁码可被暴力破解 | 解锁码仅控制运行时配置改写, 不影响安全启动/篡改检测 |

---

## 5. 闭环声明

> **MAJ-019 / SEC-MAJ-003 闭环**: 信息流安全分析已完成, 识别 7 类通路 30+ 条信息流, 未发现非法信息流。所有安全关键信息流均已落地控制措施 (boot_locked 写保护 + 解锁码 + MDIO 写保护 + 硬件安全信号)。残余风险均为低/极低等级, 可接受。
>
> 待独立监督审计团队审核确认后正式闭环。

---

## 6. 附录: 信息流控制措施与 RTL 对应关系

| 控制措施 | RTL 模块 | 实现位置 |
|---------|---------|---------|
| boot_locked 写保护 (AXI-Lite) | axi_lite_if.sv | MI-048-B: is_sec_critical + write_denied + bresp=SLVERR |
| 安全解锁码 | axi_lite_if.sv + sec_boot_protect.sv | MI-048-B: SEC_UNLOCK_ADDR=0xFF0, SEC_UNLOCK_CODE=0x5EC4_A001 |
| MDIO 写保护 | mdio_master_45.sv | MI-048-C: wr_protect_en_i + write_blocked |
| 安全启动锁定 | sec_boot_protect.sv | MI-048-A: boot_state FSM (BOOT_LOCK→BOOT_WAIT→BOOT_OK) |
| 篡改检测 | sec_boot_protect.sv | MI-048-A: tamper_detect_i → tamper_latched → TAMPER_LOCK |
| 故障注入防护 | sec_boot_protect.sv | MI-048-A: vccint/vccaux_alarm_i → glitch_latched |
| Failsafe 故障传播 | mac_10g_top.sv | MI-048-A: failsafe_o = clk_mon_failsafe \| clk_lost_o \| sec_fault_o |
| RX 帧过滤 | rx_engine_10g.sv + addr_filter_10g.sv | CRC 校验 + Addr Filter |
| TX CRC 自动计算 | tx_engine_10g.sv + crc32_gen_10g.sv | CRC32 不可旁路 |
