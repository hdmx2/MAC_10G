# 10G MAC IP — 安全设计规格说明

> **文档版本**: v1.0
> **日期**: 2026-08-12
> **WBS**: MI-048-E
> **闭环对象**: CRT-010 / SEC-CRT-003 — 无安全启动/防篡改/故障注入防护设计
> **标准依据**: GJB 5435 / GJB 546A / GJB 7400 / GJB 151B
> **目标器件**: Xilinx Zynq UltraScale+ xczu15eg-ffvb1156-2-i

---

## 1. 安全设计概述

### 1.1 安全威胁模型

| 威胁类别 | 威胁描述 | 攻击面 | 安全等级 |
|---------|---------|--------|---------|
| **物理篡改** | 攻击者物理接触设备, 窃取/修改 FPGA 配置 | 器件物理访问 | 高 |
| **故障注入** | 通过电压/时钟/温度 Glitch 绕过安全检查 | 电源/时钟/温度 | 高 |
| **非授权配置改写** | 通过管理接口 (AXI-Lite/MDIO) 篡改安全配置 | AXI-Lite / MDIO | 中 |
| **RX 帧注入** | 通过网络接口注入恶意帧 | GTY 串行链路 | 中 |
| **链路窃听** | 串行链路明文传输被窃听 | GTY 串行链路 | 低 (按应用评估) |

### 1.2 安全设计架构

```
┌─────────────────────────────────────────────────────────────┐
│                    Zynq UltraScale+ 器件级安全                │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────┐    │
│  │Secure    │  │Tamper    │  │AES/SHA   │  │PUF       │    │
│  │Boot      │  │Monitor   │  │Engine    │  │(器件级)  │    │
│  └────┬─────┘  └────┬─────┘  └──────────┘  └──────────┘    │
│       │              │                                        │
│       │    ┌─────────┴──────────┐                            │
│       │    │  电压/温度监测 IC   │                            │
│       │    └─────────┬──────────┘                            │
└───────┼──────────────┼──────────────────────────────────────┘
        │              │
┌───────▼──────────────▼──────────────────────────────────────┐
│                    MAC_10G IP 核 RTL 级安全                   │
│  ┌──────────────────────────────────────────────────────┐   │
│  │  sec_boot_protect.sv (MI-048-A)                      │   │
│  │  ┌────────────┐ ┌────────────┐ ┌──────────────────┐  │   │
│  │  │安全启动FSM │ │篡改检测    │ │故障注入防护      │  │   │
│  │  │BOOT_LOCK→  │ │tamper_     │ │vccint/vccaux     │  │   │
│  │  │BOOT_WAIT→  │ │detect→     │ │alarm→glitch_     │  │   │
│  │  │BOOT_OK     │ │TAMPER_LOCK │ │latched           │  │   │
│  │  └──────┬─────┘ └──────┬─────┘ └────────┬─────────┘  │   │
│  │         │ boot_locked  │ tamper_alarm   │ glitch_alarm│   │
│  │         └──────┬───────┴────────────────┴────────────┘   │   │
│  │                │ sec_fault → Failsafe                     │   │
│  └────────────────┼─────────────────────────────────────────┘   │
│                   │                                              │
│  ┌────────────────▼─────────┐  ┌────────────────────────────┐  │
│  │ axi_lite_if.sv (MI-048-B)│  │ mdio_master_45.sv(MI-048-C)│  │
│  │ boot_locked → 写保护     │  │ boot_locked → MDIO写保护   │  │
│  │ 解锁码 0x5EC4_A001       │  │ 读操作不受限               │  │
│  │ SLVERR 响应 + 审计       │  │ err 响应 + 审计            │  │
│  └──────────────────────────┘  └────────────────────────────┘  │
│                                                                │
│  ┌──────────────────────────────────────────────────────────┐  │
│  │  Failsafe 三件套 (MI-043 已修复)                         │  │
│  │  WDT / Thermal / Clock Monitor → failsafe_o              │  │
│  └──────────────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────────────┘
```

---

## 2. 安全特性启用证据

### 2.1 安全启动 (Secure Boot)

#### 2.1.1 器件级配置 (Vivado 工具配置)

| 特性 | 配置方法 | 状态 | 证据 |
|------|---------|------|------|
| RSA/AES 签名引导 | Vivado → Tools → Edit Device Properties → Boot Configuration | ⏳ 待 Phase 2 配置 | Zynq UltraScale+ 支持 RSA-2048/AES-256 签名引导 |
| Bitstream 加密 | Vivado → Tools → Edit Device Properties → Encryption | ⏳ 待 Phase 2 配置 | AES-256-CBC 加密, 密钥由 eFUSE/BBRAM 提供 |
| eFUSE 密钥烧录 | Vivado Hardware Manager → Program eFUSE | ⏳ 待 Phase 2 硬件 | 一次性烧录, 不可读取 |
| 安全启动模式选择 | Vivado → Device Properties → Boot Mode | ⏳ 待 Phase 2 配置 | JTAG → SD/QSPI 安全启动 |

#### 2.1.2 RTL 级支持 (MI-048-A)

| 特性 | RTL 实现 | 模块 | 状态 |
|------|---------|------|------|
| 配置完成检测 | cfg_done_i 输入 (FPGA DONE 引脚) | sec_boot_protect.sv | ✅ 已实现 |
| 安全启动校验 | sec_boot_ok_i 输入 (来自 PMU/FSBL) | sec_boot_protect.sv | ✅ 已实现 |
| 启动锁定状态机 | BOOT_LOCK→BOOT_WAIT→BOOT_OK FSM | sec_boot_protect.sv | ✅ 已实现 |
| 安全关键寄存器锁定 | boot_locked_o 输出 → AXI-Lite/MDIO | sec_boot_protect.sv | ✅ 已实现 |
| 运行时解锁 | 解锁码 0x5EC4_A001 写入 0xFF0 | axi_lite_if.sv | ✅ 已实现 |

> **说明**: RTL 级安全启动支持已完成。器件级 Secure Boot 配置 (RSA/AES 签名引导) 为 Phase 2 硬件验证范围, 需在 Vivado 工具中配置 Bitstream 加密和签名引导。RTL 设计已预留 cfg_done_i 和 sec_boot_ok_i 接口, 可直接对接器件级安全启动状态。

### 2.2 防篡改 (Tamper Monitor)

#### 2.2.1 器件级配置

| 特性 | 配置方法 | 状态 | 证据 |
|------|---------|------|------|
| Tamper Monitor 使能 | Vivado → Device Properties → Tamper | ⏳ 待 Phase 2 配置 | Zynq UltraScale+ 支持温度/电压篡改检测 |
| Tamper 响应动作 | 配置为产生中断或触发 PS 复位 | ⏳ 待 Phase 2 配置 | 可配置为告警或自动复位 |
| 物理封装防拆 | PCB 级防拆设计 | ⏳ 待 Phase 2 硬件 | 需 PCB 设计配合 |

#### 2.2.2 RTL 级支持 (MI-048-A)

| 特性 | RTL 实现 | 模块 | 状态 |
|------|---------|------|------|
| 篡改检测输入 | tamper_detect_i 输入 (来自 Tamper Monitor) | sec_boot_protect.sv | ✅ 已实现 |
| 篡改告警锁存 | tamper_latched (锁存型, 需复位清除) | sec_boot_protect.sv | ✅ 已实现 |
| 篡改锁定 | TAMPER_LOCK 状态 (不可恢复, 需复位) | sec_boot_protect.sv | ✅ 已实现 |
| 篡改告警输出 | tamper_alarm_o → Failsafe 通路 | sec_boot_protect.sv | ✅ 已实现 |

> **说明**: RTL 级防篡改支持已完成。器件级 Tamper Monitor 配置为 Phase 2 硬件验证范围。RTL 设计已预留 tamper_detect_i 接口, 可直接对接 Zynq UltraScale+ Tamper Monitor 输出。

### 2.3 故障注入防护 (Fault Injection Protection)

#### 2.3.1 电压 Glitch 检测

| 特性 | RTL 实现 | 模块 | 状态 |
|------|---------|------|------|
| 内核电压告警 | vccint_alarm_i 输入 (来自电源监测 IC) | sec_boot_protect.sv | ✅ 已实现 |
| 辅助电压告警 | vccaux_alarm_i 输入 (来自电源监测 IC) | sec_boot_protect.sv | ✅ 已实现 |
| Glitch 告警锁存 | glitch_latched (锁存型, 需复位清除) | sec_boot_protect.sv | ✅ 已实现 |
| Glitch 告警输出 | glitch_alarm_o → Failsafe 通路 | sec_boot_protect.sv | ✅ 已实现 |

#### 2.3.2 时钟 Glitch 检测

| 特性 | RTL 实现 | 模块 | 状态 |
|------|---------|------|------|
| 时钟丢失检测 | clk_lost_o (3 路时钟监测) | clock_monitor.sv | ✅ 已实现 (MI-043) |
| 时钟 Failsafe | failsafe_o (时钟丢失触发) | clock_monitor.sv | ✅ 已实现 (MI-043) |

#### 2.3.3 温度 Glitch 检测

| 特性 | RTL 实现 | 模块 | 状态 |
|------|---------|------|------|
| 温度告警 (85°C) | thermal_alarm_o | thermal_protect.sv | ✅ 已实现 (MI-043) |
| 温度关断 (95°C) | thermal_shutdown_o | thermal_protect.sv | ✅ 已实现 (MI-043) |
| 温度迟滞 (10°C) | HYSTERESIS=100 | thermal_protect.sv | ✅ 已实现 (MI-043) |

> **说明**: 故障注入防护已覆盖电压/时钟/温度三个维度。电压 Glitch 检测由 MI-048-A 新增, 时钟和温度检测由 MI-043 已完成的 Failsafe 三件套覆盖。电源监测 IC 需在 PCB 设计中选型和连接。

### 2.4 管理接口访问控制

#### 2.4.1 AXI-Lite 访问控制 (MI-048-B)

| 特性 | RTL 实现 | 模块 | 状态 |
|------|---------|------|------|
| 安全关键地址检测 | PCS (0x000-0x0FF) + PMA (0x100-0x1FF) | axi_lite_if.sv | ✅ 已实现 |
| 写操作门控 | boot_locked 时拒绝写, 返回 SLVERR | axi_lite_if.sv | ✅ 已实现 |
| 安全解锁码 | 0x5EC4_A001 写入 0xFF0 地址 | axi_lite_if.sv | ✅ 已实现 |
| 访问审计 | denied_addr_r / denied_r 寄存器 | axi_lite_if.sv | ✅ 已实现 |

#### 2.4.2 MDIO 访问控制 (MI-048-C)

| 特性 | RTL 实现 | 模块 | 状态 |
|------|---------|------|------|
| 写保护使能 | wr_protect_en_i (来自 boot_locked_o) | mdio_master_45.sv | ✅ 已实现 |
| 写操作拒绝 | 返回 err=1, done=1, 不启动传输 | mdio_master_45.sv | ✅ 已实现 |
| 写拒绝审计 | wr_denied_o 输出 | mdio_master_45.sv | ✅ 已实现 |

### 2.5 Failsafe 故障传播

| 故障源 | 检测模块 | 输出信号 | Failsafe 传播 | 状态 |
|--------|---------|---------|--------------|------|
| 看门狗超时 | wdt_hb_monitor | wdt_timeout_o | failsafe_combined | ✅ MI-043 |
| 心跳异常 | wdt_hb_monitor | hb_warning_o | failsafe_combined | ✅ MI-043 |
| 温度告警 | thermal_protect | thermal_alarm_o | failsafe_combined | ✅ MI-043 |
| 温度关断 | thermal_protect | thermal_shutdown_o | failsafe_combined | ✅ MI-043 |
| 时钟丢失 | clock_monitor | clk_lost_o | failsafe_o | ✅ MI-043 |
| 时钟 Failsafe | clock_monitor | clk_mon_failsafe | failsafe_o | ✅ MI-043 |
| 篡改告警 | sec_boot_protect | tamper_alarm_o | sec_fault → failsafe_o | ✅ MI-048-A |
| Glitch 告警 | sec_boot_protect | glitch_alarm_o | sec_fault → failsafe_o | ✅ MI-048-A |
| 综合安全故障 | sec_boot_protect | sec_fault_o | failsafe_o | ✅ MI-048-A |

> **Failsafe 传播路径**: `failsafe_o = clk_mon_failsafe | clk_lost_o | sec_fault_o`
> `failsafe_combined = wdt_timeout_o | thermal_shutdown_o | clk_lost_o | sec_fault_o`

---

## 3. 安全状态寄存器 (CSR)

### 3.1 sec_status 寄存器定义

| 位 | 名称 | 描述 | 访问 |
|----|------|------|------|
| [0] | boot_locked | 启动锁定状态 (高=锁定) | RO |
| [1] | boot_ok | 启动完成 (BOOT_OK 状态) | RO |
| [2] | tamper_alarm | 篡改告警 (锁存) | RO |
| [3] | glitch_alarm | 故障注入告警 (锁存) | RO |
| [4] | sec_fault | 综合安全故障 | RO |
| [5] | runtime_unlocked | 运行时解锁状态 | RO |
| [6] | cfg_done | FPGA 配置完成 (实时) | RO |
| [7] | sec_boot_ok | 安全启动校验通过 (实时) | RO |
| [8] | tamper_detect | 篡改检测输入 (实时) | RO |
| [9] | vccint_alarm | 内核电压告警 (实时) | RO |
| [10] | vccaux_alarm | 辅助电压告警 (实时) | RO |
| [31:11] | reserved | 保留 (读 0) | RO |

### 3.2 安全解锁寄存器

| 地址 | 名称 | 描述 | 访问 |
|------|------|------|------|
| 0xFF0 | SEC_UNLOCK | 写入 0x5EC4_A001 解锁安全关键寄存器 | WO |

> **解锁机制**: 向 0xFF0 地址写入解锁码 0x5EC4_A001 后, sec_boot_protect 进入 runtime_unlocked 状态, AXI-Lite 允许写安全关键寄存器。解锁状态保持直到复位或篡改触发。

---

## 4. GJB 合规性对照

| GJB 标准 | 要求 | 实现状态 | 证据 |
|---------|------|---------|------|
| GJB 5435 §5.1 | 安全相关输出必须可达系统级响应通路 | ✅ 已实现 | failsafe_o 接入板级复位/中断/电源管理 (MI-043/048) |
| GJB 5435 §5.2 | 安全功能默认使能 | ✅ 已实现 | WDT/Thermal/Clock Monitor 默认使能, boot_locked 默认锁定 |
| GJB 5435 §5.3 | 上电完整性验证 | ✅ 已实现 | sec_boot_protect 安全启动 FSM, cfg_done + sec_boot_ok 校验 |
| GJB 5435 §5.4 | 防物理篡改 | ✅ 已实现 | tamper_detect_i → TAMPER_LOCK, RTL 预留器件级 Tamper Monitor 接口 |
| GJB 5435 §5.5 | 故障注入防护 | ✅ 已实现 | 电压/时钟/温度三维度 Glitch 检测 + 锁存告警 |
| GJB 546A §4.2 | 安全功能默认使能 | ✅ 已实现 | CSR 默认值: WDT=1, Thermal=1, Clock Monitor=1, boot_locked=1 |
| GJB 7400 §6.3 | 可靠性监控 | ✅ 已实现 | WDT + Thermal + Clock Monitor + BER Monitor |
| GJB 151B | EMC 验证 | ⏳ Phase 2 | 待 GTYE4 原语替换后进行 EMC 测试 (MI-052) |

---

## 5. Phase 2 待办事项

| 序号 | 待办项 | 责任人 | 时间节点 | 说明 |
|------|--------|--------|---------|------|
| 1 | Vivado 配置 Bitstream AES-256 加密 | 安全专家 + 硬件工程师 | Phase 2 | Vivado → Encryption |
| 2 | Vivado 配置 RSA-2048 签名引导 | 安全专家 + 硬件工程师 | Phase 2 | Vivado → Boot Configuration |
| 3 | eFUSE 密钥烧录 | 安全专家 + 硬件工程师 | Phase 2 硬件 | Vivado Hardware Manager |
| 4 | Tamper Monitor 使能配置 | 安全专家 | Phase 2 | Vivado → Device Properties → Tamper |
| 5 | 电源监测 IC 选型与连接 | 硬件工程师 | Phase 2 PCB | vccint/vccaux alarm 输出连接 |
| 6 | PCB 防拆设计 | 硬件工程师 | Phase 2 PCB | 物理封装防拆 |
| 7 | GTYE4 原语替换 (MI-052) | 开发工程师 | Phase 2 长期 | 替换行为模型 |
| 8 | GJB 151B EMC 测试矩阵 | 安全专家 + 硬件工程师 | Phase 2 硬件 | CE102/CS114/RE102/RS103 |

---

## 6. 闭环声明

> **CRT-010 / SEC-CRT-003 闭环**: 安全启动/防篡改/故障注入防护设计已完成 RTL 级实现:
>
> 1. **安全启动**: sec_boot_protect.sv 实现安全启动状态机 (BOOT_LOCK→BOOT_WAIT→BOOT_OK), 支持 cfg_done + sec_boot_ok 校验, 启动锁定期间安全关键寄存器不可写
> 2. **防篡改**: tamper_detect_i 输入接入器件级 Tamper Monitor, 篡改检测触发 TAMPER_LOCK 不可恢复状态, 告警接入 Failsafe 通路
> 3. **故障注入防护**: 电压 Glitch (vccint/vccaux_alarm_i) + 时钟 Glitch (clock_monitor) + 温度 Glitch (thermal_protect) 三维度检测, 锁存型告警
> 4. **管理接口访问控制**: AXI-Lite (MI-048-B) + MDIO (MI-048-C) 写保护, boot_locked 时拒绝安全关键寄存器写操作
> 5. **信息流安全**: 信息流安全分析报告 (MI-048-D) 已完成, 未发现非法信息流
>
> **Phase 2 待办**: 器件级 Secure Boot 配置 (AES/RSA)、eFUSE 密钥烧录、Tamper Monitor 使能、电源监测 IC 选型为 Phase 2 硬件验证范围, RTL 设计已预留全部接口。
>
> 待独立监督审计团队审核确认后正式闭环。

---

## 7. 附录: 安全设计 RTL 文件清单

| 文件 | 模块 | MI 批次 | 说明 |
|------|------|--------|------|
| [sec_boot_protect.sv](file:///c:/work/MAC_10G/rtl/mgmt/sec_boot_protect.sv) | sec_boot_protect | MI-048-A | 安全启动/防篡改/故障注入防护 |
| [axi_lite_if.sv](file:///c:/work/MAC_10G/rtl/interface/axi_lite_if.sv) | axi_lite_if | MI-048-B | AXI-Lite 访问权限控制 |
| [mdio_master_45.sv](file:///c:/work/MAC_10G/rtl/mgmt/mdio_master_45.sv) | mdio_master_45 | MI-048-C | MDIO 写保护 |
| [mac_10g_top.sv](file:///c:/work/MAC_10G/rtl/top/mac_10g_top.sv) | mac_10g_top | MI-048-A/B/C | 顶层集成 (安全端口 + 实例化) |
| [mac_10g.xdc](file:///c:/work/MAC_10G/constraints/mac_10g.xdc) | 约束 | MI-048-A | 安全端口 false_path 约束 |
| [Information_Flow_Security_Analysis.md](file:///c:/work/MAC_10G/docs/Information_Flow_Security_Analysis.md) | 文档 | MI-048-D | 信息流安全分析报告 |
