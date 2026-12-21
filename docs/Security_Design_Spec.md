# 10G MAC IP — 安全设计规格说明

> **文档编号**: 待配置管理员确认
> **文档版本**: v1.1（2026-12-21 安全整改文档同步；上一版 v1.0 / 2026-08-12）
> **日期**: 2026-12-21
> **WBS**: MI-048-E（本次修订对应 MI-068-SEC，TR-2026-009 P1-06 / P1-07 / P1-08 文档同步）
> **闭环对象**: CRT-010 / SEC-CRT-003 — 无安全启动/防篡改/故障注入防护设计
> **标准依据**: GJB 5435 / GJB 546A / GJB 7400 / GJB 151B
> **目标器件**: Xilinx Zynq UltraScale+ xczu15eg-ffvb1156-2-i
> **代码基线**: `64b02cc` + 整改树 `c934c7741e186cc4b212ae6990efab61146f4fe4`（本地分支 `fix/security-doc-options`；未推送、未打 tag、未改动 `master`）
> **签署状态**: **未签署**；编制 / 审核 / 批准与日期一律待人工填写，本文件与其修订过程不代签
> **验证状态**: 仅静态审查；XSim 仿真、综合、实现、时序、DRC、上板全部 **NOT RUN**（审查沙箱无 Vivado 2020.2）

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
│  │ boot_locked→保护 0x000-6FF│  │ boot_locked → MDIO写保护   │  │
│  │ 0xFF0 解锁 / 0xFF4 重锁  │  │ 读操作不受限               │  │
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
| 运行时解锁 | 向 0xFF0 写入解锁码 → `runtime_unlocked`；0xFF4 显式重锁 | axi_lite_if.sv | ✅ 已实现 |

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
| 篡改告警锁存 | tamper_forensic (无复位端, 上电 INIT=0; 系统复位**不清除**) | sec_boot_protect.sv | ✅ 已实现 (MI-065-SEC, 本版勘误) |
| 篡改锁定 | TAMPER_LOCK 状态 (粘滞; 仅"正确解锁码且未被限次锁定"可退出并重走启动校验) | sec_boot_protect.sv | ✅ 已实现 (本版勘误) |
| 篡改告警输出 | tamper_alarm_o → Failsafe 通路 | sec_boot_protect.sv | ✅ 已实现 |

> **说明**: RTL 级防篡改支持已完成。器件级 Tamper Monitor 配置为 Phase 2 硬件验证范围。RTL 设计已预留 tamper_detect_i 接口, 可直接对接 Zynq UltraScale+ Tamper Monitor 输出。

### 2.3 故障注入防护 (Fault Injection Protection)

#### 2.3.1 电压 Glitch 检测

| 特性 | RTL 实现 | 模块 | 状态 |
|------|---------|------|------|
| 内核电压告警 | vccint_alarm_i 输入 (来自电源监测 IC) | sec_boot_protect.sv | ✅ 已实现 |
| 辅助电压告警 | vccaux_alarm_i 输入 (来自电源监测 IC) | sec_boot_protect.sv | ✅ 已实现 |
| Glitch 告警锁存 | glitch_forensic (无复位端; 系统复位不清除) | sec_boot_protect.sv | ✅ 已实现 (本版勘误) |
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
| 安全关键地址检测 | PCS/PMA 0x000-0x1FF + INTR 0x300-0x3FF + STATS 0x400-0x5FF + MAC/VLAN/STATS_CTRL 0x600-0x6FF | axi_lite_if.sv | ✅ 已实现 (P1-06 扩展, 本版) |
| 写操作门控 | boot_locked 时拒绝写, 返回 BRESP=SLVERR (在 WRITE→RESP 锁存, RESP 期间稳定) | axi_lite_if.sv | ✅ 已实现 |
| 安全解锁码 | 向 0xFF0 写入解锁码 → runtime_unlocked; 码值错误同样返回 BRESP=SLVERR | axi_lite_if.sv + sec_boot_protect.sv | ✅ 已实现 (P1-07 上报补强) |
| 访问审计 | denied_addr_r / denied_r 寄存器, 粘滞位经 0x614[0] 读出 | axi_lite_if.sv | ✅ 已实现 |

> **锁定态仍可写的地址**: 0xFF0（解锁）与 0xFF4（重锁）不在 `is_sec_critical` 内, 任何锁定态均可写, 否则解锁流程会被自身写保护破坏（SVA `sec_ctrl_never_denied` 固化）。0xFF0/0xFF4 只写不读, 读访问按未映射返回 SLVERR。
>
> **MDIO 不在本层拦截**: 0x200-0x2FF 保持 MI-048-C 在 `mdio_master_45` 内的独立写保护（`wr_protect_en_i = boot_locked_o`, 拒绝写并置 `mdio_wr_denied_o`）, 以免改变既有审计语义。

#### 2.4.2 MDIO 访问控制 (MI-048-C)

| 特性 | RTL 实现 | 模块 | 状态 |
|------|---------|------|------|
| 写保护使能 | wr_protect_en_i (来自 boot_locked_o) | mdio_master_45.sv | ✅ 已实现 |
| 写操作拒绝 | 返回 err=1, done=1, 不启动传输 | mdio_master_45.sv | ✅ 已实现 |
| 写拒绝审计 | wr_denied_o 输出 | mdio_master_45.sv | ✅ 已实现 |

#### 2.4.3 运行时解锁窗口与 re-lock（P1-06，已实现）

| 特性 | RTL 实现 | 代码位置 | 状态 |
|------|---------|---------|------|
| 写保护范围 | 0x000-0x1FF（PCS/PMA）、0x300-0x3FF（INTR）、0x400-0x5FF（STATS）、0x600-0x6FF（MAC/VLAN/STATS_CTRL） | `rtl/interface/axi_lite_if.sv:133-137` | ✅ 已实现 |
| re-lock 通道 1：显式重锁 | 向 0xFF4 写 bit0=1 → `sec_relock_o` → 下一拍 `runtime_unlocked=0` | `axi_lite_if.sv:272`、`sec_boot_protect.sv:340-343` | ✅ 已实现 |
| re-lock 通道 2：窗口超时 | 解锁后连续 `UNLOCK_HOLD_CYCLES`（默认 10,000,000 拍 ≈ 100 ms @100 MHz）无受保护管理区写 → 自动重锁 | `sec_boot_protect.sv:240-250`、`159-160` | ✅ 已实现 |
| re-lock 通道 3：复位 / 离开 BOOT_OK | `boot_state != BOOT_OK` 或复位即强制 `runtime_unlocked=0` | `sec_boot_protect.sv:330-345` | ✅ 已实现 |
| 窗口续期 | 任何被接受的受保护管理区写（`sec_mgmt_wr_i`）或正确解锁码写入清零窗口计数 | `axi_lite_if.sv:275`、`sec_boot_protect.sv:245-246` | ✅ 已实现 |
| 拒绝响应 | 锁定态写受保护区：跳过写、`wr_err_latched=1`、BRESP=SLVERR | `axi_lite_if.sv:230-251`、`279` | ✅ 已实现 |
| 断言 | `locked_write_blocked` / `sec_ctrl_never_denied` / `unlocked_write_allowed` / `relock_takes_effect` | `axi_lite_if.sv:360-375`、`sec_boot_protect.sv:467-471` | ✅ 已实现（仅 XSim 求值） |

> **软件集成约束**: 启动软件在访问 INTR（含 CLEAR）、STATS_CTRL、MAC/VLAN 之前必须先写 0xFF0 解锁；锁定期间中断状态不可清除、中断使能不可修改。该时序要求属集成指南职责，本规格只声明硬件行为。
>
> **残留风险（中）**: 0xFF4 只能收紧权限，任何具备 AXI 总线主控能力的实体都可反复 re-lock/unlock；窗口续期也可被合法总线主控长期维持。超时与限次降低暴力尝试速率，不替代身份认证（见 §5）。

#### 2.4.4 解锁码错误限次与锁定（P1-07，RTL 侧已实现）

| 特性 | RTL 实现 | 代码位置 | 状态 |
|------|---------|---------|------|
| 错误计数 | 连续错误码写入递增 `unlock_fail_cnt`（8-bit 饱和），正确码或锁定到期清零 | `sec_boot_protect.sv:210-235` | ✅ 已实现 |
| 错误上限 | `UNLOCK_FAIL_MAX`（默认 **8**），达到即置 `unlock_lockout` | `sec_boot_protect.sv:52`、`230-233` | ✅ 已实现 |
| 锁定超时 | `UNLOCK_LOCKOUT_CYCLES`（默认 10,000,000 拍 ≈ **100 ms** @100 MHz），到期清零计数并解除锁定 | `sec_boot_protect.sv:54`、`215-223` | ✅ 已实现 |
| 锁定期间拒绝 | `unlock_accept` 恒 0（**正确码也不接受**），仅 `unlock_reject` 不计数 | `sec_boot_protect.sv:156-157`、`224-233` | ✅ 已实现 |
| 错误上报 | BRESP=SLVERR（AXI 层）+ `sec_status[19]`/`[18:15]`（状态层）双通道 | `axi_lite_if.sv:143`、`sec_boot_protect.sv:399` | ✅ 已实现 |
| 断言 | `lockout_blocks_unlock` | `sec_boot_protect.sv:461-465` | ✅ 已实现（仅 XSim 求值） |

> **已知残留（高，BLOCKED）**: 解锁凭据仍是**固定 32-bit 常量**（`mac_10g_pkg::SEC_UNLOCK_CODE = KEY ^ MASK`），综合后等价于固定比较值，可从 bitstream/网表静态提取；无每器件唯一密钥、无 OTP/eFUSE 存储、无挑战-应答（nonce）、复位可清计数与锁定。限次与锁定只做速率限制，**不构成身份认证**。真正闭环需要密钥管理与生产 provisioning 流程，见 §5 与 [Security_Options_2026-12-21.md](Security_Options_2026-12-21.md)。

#### 2.4.5 启动后信任根持续校验（P1-08，RTL 侧已实现）

| 特性 | RTL 实现 | 代码位置 | 状态 |
|------|---------|---------|------|
| 持续校验 | 进入 BOOT_OK 后仍每拍检查 `cfg_done_i && sec_boot_ok_i`；连续失效 `TRUST_LOSS_N`（默认 8）拍 → `trust_lost_now` | `sec_boot_protect.sv:256-265`、`161-162` | ✅ 已实现 |
| 取证锁存 | `trust_lost_forensic` 无复位端（`KEEP/DONT_TOUCH`，仅 `initial` 初值 0） | `sec_boot_protect.sv:124`、`125-129` | ✅ 已实现 |
| 状态迁移 | BOOT_OK → TAMPER_LOCK（粘滞），只能由"正确解锁码 + 显式清除"退出并重走 BOOT_WAIT→BOOT_OK | `sec_boot_protect.sv:290-300`、`305-323` | ✅ 已实现 |
| 立即锁定 | 取证位直接并入 `boot_locked_o`，不等状态机下一拍 | `sec_boot_protect.sv:352-353` | ✅ 已实现 |
| 失效保护 | `trust_lost_forensic` → `pcs_lock_o`（PCS/PMA 保持复位，经 `cdc_sync_2ff` 过域）→ `sec_fault_o` → `failsafe_o`/`failsafe_combined` | `sec_boot_protect.sv:360-371`；`mac_10g_top.sv:313-320`、`1440`、`1553` | ✅ 已实现 |
| 状态上报 | `sec_status[20] = trust_root_lost` | `sec_boot_protect.sv:397` | ✅ 已实现 |
| 断言 | `forensic_no_clear_without_key` / `trust_loss_fail_closed` | `sec_boot_protect.sv:441-446`、`474-477` | ✅ 已实现（仅 XSim 求值） |

> **接口语义变更（需板级确认）**: `sec_boot_ok_i` 与 `cfg_done_i` 现在被要求为 **BOOT_OK 期间持续有效电平**。若板级 PMU/FSBL 给出单拍脉冲，将触发粘滞锁定（有意的 fail-closed 语义）。该语义须在板级规范与集成指南固化，上板联调确认（当前 NOT RUN）。
>
> **取证位保持边界**: 取证位仅依赖寄存器 INIT，**bitstream 重载即清零**，不具备跨重配置/掉电保持能力；OTP/BBRAM/外部安全 MCU 取证存储 **BLOCKED**。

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
| 信任根丢失 (P1-08) | sec_boot_protect | trust_lost_forensic | pcs_lock_o + sec_fault → failsafe_o | ✅ 本版 (静态) |
| 启动失败 | sec_boot_protect | boot_fail_o | sec_fault → failsafe_o + `failsafe_o` 直连 | ✅ MI-065-SEC |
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
| [11] | boot_fail | 启动失败 (BOOT_FAIL, fail-closed) | RO |
| [12] | pcs_lock | PCS/PMA 锁定 (保持复位) | RO |
| [13] | boot_ready | `cfg_done + sec_boot_ok` 连续稳定达标 | RO |
| [14] | reserved | 保留 (读 0) | RO |
| [18:15] | unlock_fail_cnt | 连续解锁码错误次数 (**饱和到 15**, P1-07) | RO |
| [19] | unlock_lockout | 解锁码错误超限锁定中 (P1-07) | RO |
| [20] | trust_root_lost | 信任根丢失取证位 (P1-08, 无复位保持) | RO |
| [31:21] | reserved | 保留 (读 0) | RO |

> 寄存器地址: `sec_status` = **0x610**（只读）；`{mdio_wr_denied, sec_access_denied}` = **0x614**（`[0]` 为 AXI 写被拒粘滞位）。读取 0x610/0x614 不受 boot_locked 限制（安全状态需可观测）。

### 3.2 安全解锁与重锁寄存器

| 地址 | 名称 | 描述 | 访问 |
|------|------|------|------|
| 0xFF0 | SEC_UNLOCK | 写入解锁码（`mac_10g_pkg::SEC_UNLOCK_CODE`, KEY^MASK）临时解锁安全关键寄存器；错误码返回 BRESP=SLVERR | WO |
| 0xFF4 | SEC_LOCK | 写 bit0=1 立即 re-lock（下一拍 `runtime_unlocked=0`）；写 0 无副作用 | WO |

> **解锁机制（本版修订）**: 向 0xFF0 写入正确解锁码后进入 `runtime_unlocked`。解锁状态在以下任一条件结束时**立即**清除:（1）写 0xFF4 bit0=1；（2）连续 `UNLOCK_HOLD_CYCLES` 无受保护管理区写活动（默认 ≈100 ms）；（3）复位或离开 BOOT_OK；（4）解锁码错误累计达 `UNLOCK_FAIL_MAX`（默认 8）进入锁定超时。旧版"保持到复位或篡改触发"的描述作废。
>
> **凭据强度声明**: 该解锁码为固定常量，属**混淆而非密钥**，不满足 GJB 5435 对身份鉴别的要求；密钥 provisioning / OTP / 每器件唯一密钥 / 挑战-响应 **BLOCKED**（见 §5）。

---

## 4. GJB 合规性对照

| GJB 标准 | 要求 | 实现状态 | 证据 |
|---------|------|---------|------|
| GJB 5435 §5.1 | 安全相关输出必须可达系统级响应通路 | ✅ 已实现 | failsafe_o 接入板级复位/中断/电源管理 (MI-043/048) |
| GJB 5435 §5.2 | 安全功能默认使能 | ✅ 已实现 | WDT/Thermal/Clock Monitor 默认使能, boot_locked 默认锁定 |
| GJB 5435 §5.3 | 上电完整性验证 | ⚠️ 部分实现（仅接口级）；镜像完整性 **BLOCKED** | sec_boot_protect 安全启动 FSM 消费 `cfg_done` + `sec_boot_ok` 两个布尔输入（连续稳定 8 拍、超时 fail-closed、BOOT_OK 后持续校验）；**镜像哈希/签名校验、身份认证、measured boot 未实现**（见 §5） |
| GJB 5435 §5.4 | 防物理篡改 | ⚠️ 部分实现 | RTL 侧 `tamper_detect_i` → 无复位取证位 → TAMPER_LOCK + failsafe；器件级 Tamper Monitor 配置与 PCB 防拆仍为 Phase 2 |
| GJB 5435 §5.5 | 故障注入防护 | ✅ 已实现 | 电压/时钟/温度三维度 Glitch 检测 + 无复位取证锁存 |
| GJB 546A §4.2 | 安全功能默认使能 | ✅ 已实现 | CSR 默认值: WDT=1, Thermal=1, Clock Monitor=1, boot_locked=1 |
| GJB 7400 §6.3 | 可靠性监控 | ✅ 已实现 | WDT + Thermal + Clock Monitor + BER Monitor |
| GJB 151B | EMC 验证 | ⏳ Phase 2 | 待 GTYE4 原语替换后进行 EMC 测试 (MI-052) |

---

## 5. 能力边界与 BLOCKED 项（P1-06 / P1-07 / P1-08）

本章明确区分"已在 RTL 中静态实现"与"必须由片外信任根、密钥管理与生产流程闭环"的能力。**BLOCKED 项不得在任何评审/交付材料中表述为已实现或已验证**；选项与决策见 [Security_Options_2026-12-21.md](Security_Options_2026-12-21.md)。

### 5.1 已实现（静态，待 Vivado 2020.2 验证）

| 能力 | 实现要点 | 验证状态 |
|------|---------|---------|
| 写保护范围扩展 | INTR / STATS / MAC / VLAN / STATS_CTRL 纳入锁定写保护（含 MDIO 既有保护） | 静态审查 PASS；XSim **NOT RUN** |
| re-lock 三通道 | 0xFF4 显式重锁、解锁窗口超时（≈100 ms）、复位/离开 BOOT_OK | 静态审查 PASS；XSim **NOT RUN** |
| BRESP=SLVERR | 锁定态写受保护区、未映射地址、解锁码错误三条路径均返回 SLVERR 且审计位置位 | 静态审查 PASS；XSim **NOT RUN** |
| 连续 8 次错误锁定 | `UNLOCK_FAIL_MAX=8` → `unlock_lockout` ≈100 ms，期间正确码亦拒绝 | 静态审查 PASS；XSim **NOT RUN** |
| 状态可观测 | `sec_status[19:15]`（锁定 + 饱和计数）、`[20]` 信任根丢失 | 静态审查 PASS |
| 信任根丢失失效保护 | `trust_lost_forensic` → TAMPER_LOCK + `pcs_lock_o` + `sec_fault_o` | 静态审查 PASS；上板 **NOT RUN** |

### 5.2 BLOCKED（无外部输入无法闭环）

| 编号 | 项 | 状态 | 缺失的外部输入 |
|------|----|------|---------------|
| B-01 | 镜像完整性与签名校验（bitstream / FSBL / 应用镜像） | **BLOCKED** | 签名算法与参数、根公钥/证书、boot header 格式、验签执行体（CSU/PMU/FSBL）归属 |
| B-02 | 设备身份认证（启动前身份、解锁请求身份） | **BLOCKED** | 身份凭据形态（每器件唯一密钥 / 证书 / 挑战-应答）与信任锚 |
| B-03 | 密钥 provisioning 与存储（eFUSE / BBRAM / OTP 分区） | **BLOCKED** | 器件安全特性使用策略、产线注入流程、密钥托管与报废策略 |
| B-04 | 取证位掉电/跨重配置保持（OTP / BBRAM / 外部安全 MCU） | **BLOCKED** | 存储介质选型与板级电路；当前取证位重载 bitstream 即清零 |
| B-05 | 防回滚（版本计数器 / 单调计数） | **BLOCKED** | 版本策略、计数器存储位置与烧写权限 |
| B-06 | 解锁凭据强度（固定 32-bit 常量 → 真实密钥） | **BLOCKED** | 密钥注入与使用方式；RTL 侧仅完成限次/锁定/上报 |
| B-07 | `cfg_done` / `sec_boot_ok` 接口规范 | **BLOCKED** | 产生方（PMU/FSBL/CSU 哪一级）、极性、电平/脉冲语义、时序窗口 |

> **不得声称**: 本规格不构成"安全启动已通过""镜像完整性已验证""根信任已建立"的任何结论。上述能力在获得外部输入并完成上板验证前，评审结论只能是"RTL 侧缓解已就位，根信任仍开放"。

---

## 6. Phase 2 待办事项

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

## 7. 闭环声明

> **CRT-010 / SEC-CRT-003 闭环**: 安全启动/防篡改/故障注入防护设计已完成 RTL 级实现:
>
> 1. **安全启动**: sec_boot_protect.sv 实现安全启动状态机 (BOOT_LOCK→BOOT_WAIT→BOOT_OK), 支持 cfg_done + sec_boot_ok 校验, 启动锁定期间安全关键寄存器不可写
> 2. **防篡改**: tamper_detect_i 输入接入器件级 Tamper Monitor, 篡改检测触发 TAMPER_LOCK 粘滞状态, 告警接入 Failsafe 通路
> 3. **故障注入防护**: 电压 Glitch (vccint/vccaux_alarm_i) + 时钟 Glitch (clock_monitor) + 温度 Glitch (thermal_protect) 三维度检测, 无复位取证锁存
> 4. **管理接口访问控制**: AXI-Lite (MI-048-B) + MDIO (MI-048-C) 写保护覆盖 PCS/PMA/INTR/STATS/MAC/VLAN/STATS_CTRL, 具备 re-lock 三通道、错误限次与 SLVERR 上报
> 5. **信息流安全**: 信息流安全分析报告 (MI-048-D) 已完成, 未发现非法信息流
>
> **闭环范围限定（本版新增）**: 上述闭环仅指"RTL 侧缓解措施已实现并完成静态审查"。§5.2 的 B-01～B-07（镜像签名、身份认证、密钥 provisioning/OTP、取证保持、防回滚、凭据强度、启动输入接口规范）仍为 **BLOCKED**，不得随本条闭环一并关闭。
>
> **Phase 2 待办**: 器件级 Secure Boot 配置 (AES/RSA)、eFUSE 密钥烧录、Tamper Monitor 使能、电源监测 IC 选型为 Phase 2 硬件验证范围, RTL 设计已预留全部接口。
>
> 待独立监督审计团队审核确认后正式闭环。

---

## 8. 附录: 安全设计 RTL 文件清单

| 文件 | 模块 | MI 批次 | 说明 |
|------|------|--------|------|
| [sec_boot_protect.sv](file:///c:/work/MAC_10G/rtl/mgmt/sec_boot_protect.sv) | sec_boot_protect | MI-048-A | 安全启动/防篡改/故障注入防护 |
| [axi_lite_if.sv](file:///c:/work/MAC_10G/rtl/interface/axi_lite_if.sv) | axi_lite_if | MI-048-B | AXI-Lite 访问权限控制 |
| [mdio_master_45.sv](file:///c:/work/MAC_10G/rtl/mgmt/mdio_master_45.sv) | mdio_master_45 | MI-048-C | MDIO 写保护 |
| [mac_10g_top.sv](file:///c:/work/MAC_10G/rtl/top/mac_10g_top.sv) | mac_10g_top | MI-048-A/B/C | 顶层集成 (安全端口 + 实例化) |
| [mac_10g.xdc](file:///c:/work/MAC_10G/constraints/mac_10g.xdc) | 约束 | MI-048-A | 安全端口 false_path 约束 |
| [Information_Flow_Security_Analysis.md](file:///c:/work/MAC_10G/docs/Information_Flow_Security_Analysis.md) | 文档 | MI-048-D | 信息流安全分析报告 |
| [Security_Options_2026-12-21.md](Security_Options_2026-12-21.md) | 文档 | MI-068-SEC | P1-07 密钥/OTP 与 P1-08 镜像完整性选项（AWAITING_USER） |

> 附录中带 `file:///` 前缀的既有链接为历史遗留（Windows 路径），本版未修改，避免与配置管理基线产生无关差异。

---

## 9. 文档签署

| 角色 | 姓名 / 代号 | 日期 | 签字 | 状态 |
|------|------------|------|------|------|
| 编制 | 待填 | 待填 | 待签 | **未签** |
| 审核 | 待填 | 待填 | 待签 | **未签** |
| 批准 | 待填 | 待填 | 待签 | **未签** |

> 本文件为修订草案（v1.1）；姓名、日期与签字一律由对应角色人工填写，文件本身、脚本与代理均不代填、不代签。签署完成前，§5.1 的"已实现"仅表示静态代码事实，不代表评审通过或验证通过。
