# 10G MAC IP 用户手册

> **文档编号**: MAC10G-SUM-001（沿用 `MAC10G-<TYPE>-001` 页头体系；编号待配置管理员确认）  
> **文档版本**: v1.0  
> **日期**: 2026-08-12  
> **WBS**: 5-E.1  
> **IP 版本**: v0.1.1 (0x0000_0A01)  
> **目标器件**: Xilinx Zynq UltraScale+ xczu15eg-ffvb1156-2  
> **参考标准**: IEEE 802.3-2022 Clause 4, Clause 46, Clause 49

---

## 1. IP 概述

### 1.1 功能介绍

10G MAC IP 是一个完整的 10 Gigabit Ethernet Media Access Controller，实现 IEEE 802.3 标准的 MAC 层 + PCS/PMA (10GBASE-R) 子层功能。

**核心能力**：
- 10 Gbps 线速数据包处理（64-bit XGMII @ 156.25 MHz）
- 64B/66B PCS 编解码 + 自同步加扰/解扰
- IEEE 802.3 Clause 49 块同步（7 态 FSM）
- 弹性缓冲补偿 ±500ppm 频偏
- TX CRC32 自动生成 + RX CRC32 校验
- 地址过滤（单播/组播/广播 + 32 条目 CAM + 64-bit Hash）
- VLAN Tag 插入/剥离/透传
- IEEE 802.3x PAUSE 流控 + PFC Class 0-7
- 统计计数器（TX/RX 各 12 路 64-bit）
- AXI4-Lite 管理接口（100 MHz）
- 中断聚合（11 源 + 掩码控制）
- 看门狗定时器 + 过温保护
- JTAG/调试环回支持

### 1.2 系统架构

```
                        10G MAC IP
    ┌──────────────────────────────────────────────────┐
    │                                                    │
    │  ╔══════════════ 用户侧 ═══════════════╗          │
    │  ║  AXI-Stream TX  ◄── AXI-Stream RX   ║          │
    │  ╚══════════════════════════════════════╝          │
    │              │                    ▲                 │
    │              ▼                    │                 │
    │  ┌──────────────────────┐  ┌──────────────────┐   │
    │  │   MAC 数据通路         │  │   管理子系统       │   │
    │  │   tx_engine_10g       │  │   csr_reg_map     │   │
    │  │   rx_engine_10g       │  │   mdio_master_45  │   │
    │  │   addr_filter_10g     │  │   intr_ctrl       │   │
    │  │   vlan_tag_10g        │  │   stats_block_10g │   │
    │  │   flow_ctrl_10g       │  │   wdt_hb_monitor  │   │
    │  │   crc32_gen/chk       │  │   thermal_protect │   │
    │  └──────────┬───────────┘  └────────┬─────────┘   │
    │             │                       │ (AXI4-Lite)  │
    │             ▼                       ▼              │
    │  ┌──────────────────────┐  ┌──────────────────┐   │
    │  │   PCS/PMA 子系统      │  │  时钟与复位管理    │   │
    │  │   pcs_64b66b_enc/dec │  │   clk_gen         │   │
    │  │   pcs_scrambler/desc │  │   reset_sync      │   │
    │  │   pcs_gearbox        │  │   cdc_* (CDC桥)   │   │
    │  │   pcs_block_sync     │  └──────────────────┘   │
    │  │   pcs_ber_monitor    │                          │
    │  │   pcs_elastic_buffer │                          │
    │  │   pma_reset_ctrl     │                          │
    │  │   pma_gtys_wrapper   │                          │
    │  └──────────┬───────────┘                          │
    │             │                                      │
    │  ╔══════════ 物理侧 (SerDes) ═════════╗           │
    │  ║     GTY TX/RX (10.3125 Gbps)      ║           │
    │  ╚════════════════════════════════════╝           │
    └──────────────────────────────────────────────────┘
```

### 1.3 关键指标

| 参数 | 值 |
|------|-----|
| 线速率 | 10 Gbps (10.3125 Gbps 含 64B/66B 开销) |
| 用户接口 | AXI4-Stream 64-bit @ 156.25 MHz |
| PCS 编码 | IEEE 802.3 Clause 49 64B/66B |
| 最小帧长 | 64 字节 |
| 最大帧长 | 16,384 字节 (Jumbo Frame 可配) |
| IFG 最小值 | 12 字节 (可配) |
| CRC | IEEE 802.3 CRC32 (0x04C11DB7) |
| 资源消耗 | 889 LUT / 756 FF / 128 BRAM (xczu15eg) |
| 时序性能 | WNS = +1.233 ns, 无违规 |

---

## 2. 时钟与复位

### 2.1 时钟域

| 时钟名 | 频率 | 周期 | 用途 |
|--------|------|------|------|
| `xgmii_clk` | 156.25 MHz | 6.4 ns | MAC 数据通路 (TX/RX Engine, Filter, VLAN, Flow Ctrl, Stats) |
| `pcs_clk` | 390.625 MHz | 2.56 ns | PCS 子模块 (编解码/加扰/Gearbox/Block Sync/BER) |
| `serdes_clk` | 322.265625 MHz | 3.10 ns | GTY SerDes 参考时钟 |
| `s_axi_aclk` | 100 MHz | 10.0 ns | AXI4-Lite 管理接口 (CSR/MDIO/IRQ/Stats Read) |
| `mdc` | 2.5 MHz | 400 ns | MDIO 管理数据时钟 (内部由 s_axi_aclk 分频) |

### 2.2 复位方案

IP 使用**异步复位、同步释放**策略：

```
glbl_rstn ──► reset_sync ──► xgmii_rst_n  (MAC 数据通路)
             ├─ reset_sync ──► pcs_rst_n    (PCS 子模块)
             ├─ reset_sync ──► axi_rst_n    (管理模块)
             └─ reset_sync ──► gty_rst_n    (GTY SerDes)
```

**关键约束**：
- `glbl_rstn` 低有效脉冲宽度 ≥ 100 ns
- 同步释放延迟：~3 个目标时钟周期
- 复位释放后等待 ≥ 10 μs 再访问寄存器

### 2.3 软复位

| 复位信号 | 触发方式 | 影响范围 |
|---------|---------|---------|
| `MAC_CONTROL[31]` | 写 1 复位，写 0 释放 | MAC 数据通路 |
| `PCS_CONTROL[31]` | 写 1 复位，写 0 释放 | PCS 子模块 |
| `STATS_CONTROL[1]` | 写 1 清零 | 统计计数器 |

---

## 3. 接口说明

### 3.1 顶层端口

#### 3.1.1 时钟与复位

| 信号 | 方向 | 位宽 | 描述 |
|------|------|------|------|
| `xgmii_clk` | I | 1 | MAC 数据通路主时钟 156.25 MHz |
| `pcs_clk` | I | 1 | PCS 逻辑时钟 390.625 MHz |
| `s_axi_aclk` | I | 1 | AXI4-Lite 管理时钟 100 MHz |
| `serdes_ref_clk` | I | 1 | GTY SerDes 差分参考时钟 322.265625 MHz |
| `glbl_rstn` | I | 1 | 全局硬件复位（低有效） |

#### 3.1.2 AXI4-Stream 用户数据接口

| 信号 | 方向 | 位宽 | 描述 |
|------|------|------|------|
| **TX 方向（用户 → IP）** ||||
| `s_axis_tdata` | I | 64 | TX 数据 |
| `s_axis_tkeep` | I | 8 | TX 字节有效 (bit[i]=1 表示 tdata[(i+1)*8-1:i*8] 有效) |
| `s_axis_tvalid` | I | 1 | TX 数据有效 |
| `s_axis_tready` | O | 1 | TX 准备好（反压） |
| `s_axis_tlast` | I | 1 | TX 帧结束标记 |
| `s_axis_tuser` | I | 1 | TX 用户侧带信号 |
| **RX 方向（IP → 用户）** ||||
| `m_axis_tdata` | O | 64 | RX 数据 |
| `m_axis_tkeep` | O | 8 | RX 字节有效 |
| `m_axis_tvalid` | O | 1 | RX 数据有效 |
| `m_axis_tlast` | O | 1 | RX 帧结束标记 |
| `m_axis_tuser` | O | 1 | RX 用户侧带信号（bit0=错误标记） |
| `m_axis_tready` | I | 1 | 用户准备好接收 |

#### 3.1.3 GTY SerDes 接口（物理侧）

| 信号 | 方向 | 位宽 | 描述 |
|------|------|------|------|
| `gty_txp/n` | O | 4 | GTY 发送差分对 (4 lanes × 10.3125Gbps) |
| `gty_rxp/n` | I | 4 | GTY 接收差分对 |
| `gty_ref_clk_p/n` | I | 1 | GTY 参考时钟差分输入 |

#### 3.1.4 AXI4-Lite 管理接口

| 信号 | 方向 | 位宽 | 描述 |
|------|------|------|------|
| `s_axi_awaddr` | I | 12 | 写地址 |
| `s_axi_awvalid` | I | 1 | 写地址有效 |
| `s_axi_awready` | O | 1 | 写地址就绪 |
| `s_axi_wdata` | I | 32 | 写数据 |
| `s_axi_wstrb` | I | 4 | 写字节使能 |
| `s_axi_wvalid` | I | 1 | 写数据有效 |
| `s_axi_wready` | O | 1 | 写数据就绪 |
| `s_axi_bresp` | O | 2 | 写响应 |
| `s_axi_bvalid` | O | 1 | 写响应有效 |
| `s_axi_bready` | I | 1 | 写响应就绪 |
| `s_axi_araddr` | I | 12 | 读地址 |
| `s_axi_arvalid` | I | 1 | 读地址有效 |
| `s_axi_arready` | O | 1 | 读地址就绪 |
| `s_axi_rdata` | O | 32 | 读数据 |
| `s_axi_rresp` | O | 2 | 读响应 |
| `s_axi_rvalid` | O | 1 | 读数据有效 |
| `s_axi_rready` | I | 1 | 读数据就绪 |

#### 3.1.5 中断与杂项

| 信号 | 方向 | 位宽 | 描述 |
|------|------|------|------|
| `mac_irq` | O | 1 | 中断输出（OR 所有未屏蔽中断） |
| `mdio` | IO | 1 | MDIO 双向数据 |
| `mdc` | O | 1 | MDIO 时钟 2.5 MHz |

---

## 4. 寄存器映射

> 地址空间总览：`0x000-0x0FF` 版本/标识, `0x400-0x5FF` MAC 控制/地址/MDIO/CAM, `0x640-0x9FF` 10G 扩展, `0xA00-0xFFF` 中断/WDT/过温/调试

### 4.1 版本与标识 (0x000–0x0FF)

| 偏移 | 寄存器 | 访问 | 默认值 | 描述 |
|------|--------|------|--------|------|
| 0x000 | `IP_VERSION` | RO | `0x0000_0A01` | [31:16]=Major(0A), [15:8]=Minor(01), [7:0]=Patch(01) |
| 0x004 | `IP_ID` | RO | `0x4D31_3047` | "M10G" ASCII |
| 0x008 | `SCRATCH` | R/W | `0x0000_0000` | 暂存寄存器 |

### 4.2 MAC 控制与地址 (0x400–0x41F)

| 偏移 | 寄存器 | 访问 | 默认值 | 描述 |
|------|--------|------|--------|------|
| 0x400 | `MAC_CONTROL` | R/W | `0x0000_0003` | bit0=tx_en, bit1=rx_en, bit2=promisc_en, bit3=jumbo_en, bit4=loopback_en, bit31=mac_soft_rst |
| 0x404 | `RX_CONFIG` | R/W | `0x4000_0000` | bit30=jumbo_en |
| 0x408 | `TX_CONFIG` | R/W | `0x4000_0000` | bit30=tx_en |
| 0x40C | `TX_IFG_DELAY` | R/W | `0x0000_000C` | IFG 字节数 [7:0]，默认 12 |
| 0x410 | `MAC_ADDR0` | R/W | `0x0000_0000` | MAC 地址 [31:0] |
| 0x414 | `MAC_ADDR1` | R/W | `0x0000_0000` | MAC 地址 [47:32]，[15:0] 有效 |
| 0x418 | `RX_MAX_FRAME_LEN` | R/W | `0x0000_4000` | RX 最大帧长 (默认 16384) |
| 0x41C | `TX_MAX_FRAME_LEN` | R/W | `0x0000_4000` | TX 最大帧长 (默认 16384) |

### 4.3 CAM 地址表 (0x420–0x51F)

| 偏移 | 寄存器 | 访问 | 描述 |
|------|--------|------|------|
| 0x420 + n×0xC | `CAM_ENTRY[n][0]` | R/W | 条目 n 地址低 32 位 |
| 0x424 + n×0xC | `CAM_ENTRY[n][1]` | R/W | 条目 n 地址高 16 位 [15:0] + 掩码高 16 位 [31:16] |
| 0x428 + n×0xC | `CAM_ENTRY[n][2]` | R/W | bit0=uc_en, bit1=mc_en, bit2=bc_en |

共 32 条目 (n=0..31)。

### 4.4 MDIO 接口 (0x520–0x55F)

| 偏移 | 寄存器 | 访问 | 默认值 | 描述 |
|------|--------|------|--------|------|
| 0x520 | `MDIO_CTRL` | R/W | `0x0000_0013` | bit[4:0]=clk_div, bit[8]=clause45_en |
| 0x524 | `MDIO_CMD` | R/W | `0x0000_0000` | bit[4:0]=op(10=Read/01=Write), bit[12:8]=phyad, bit[20:16]=regad |
| 0x528 | `MDIO_WDATA` | R/W | `0x0000_0000` | MDIO 写数据 [15:0] |
| 0x52C | `MDIO_RDATA` | RO | `0x0000_0000` | MDIO 读数据 [15:0] |
| 0x530 | `MDIO_STATUS` | RO | `0x0000_0006` | bit0=busy, bit1=done, bit2=err |
| 0x534 | `MDIO_INITIATE` | W | — | 写 1 发起，自动清除 |

### 4.5 VLAN 控制 (0x640–0x65F)

| 偏移 | 寄存器 | 访问 | 默认值 | 描述 |
|------|--------|------|--------|------|
| 0x640 | `VLAN_CONTROL` | R/W | `0x0000_0000` | bit0=tx_insert, bit1=rx_strip, bit2=passthru |
| 0x644 | `VLAN_TCI` | R/W | `0x0000_0000` | [15:0]=PCP+DEI+VID |
| 0x648 | `VLAN_INS_CNT` | RO | `0x0000_0000` | TX 插入标签帧数（饱和计数） |
| 0x64C | `VLAN_STRIP_CNT` | RO | `0x0000_0000` | RX 剥离标签帧数（饱和计数） |
| 0x650 | `VLAN_SHORT_CNT` | RO | `0x0000_0000` | 帧过短未插入次数（饱和计数） |

> 三个 VLAN 计数器为只读快照值，与 MAC 统计计数器同时刷新（周期快照或
> STATS_CTRL(0x660) bit0 软件快照），由 STATS_CTRL bit1 `CLEAR_ALL` 清零。
> 统计周期快照约 419 µs；软件刚读出非零值前建议先触发一次快照。

### 4.6 流控 (0x660–0x69F)

| 偏移 | 寄存器 | 访问 | 默认值 | 描述 |
|------|--------|------|--------|------|
| 0x660 | `FLOW_CTRL` | R/W | `0x0000_0001` | bit0=fc_en, bit1=pfc_en |
| 0x664 | `PAUSE_QUANTA` | R/W | `0x0000_FFFF` | [15:0] 默认 65535 (~215ms) |
| 0x668 | `PFC_ENABLE_VEC` | R/W | `0x0000_0000` | [7:0] 逐 class 使能 |

### 4.7 PCS 状态 (0x6A0–0x6DF)

| 偏移 | 寄存器 | 访问 | 默认值 | 描述 |
|------|--------|------|--------|------|
| 0x6A0 | `PCS_STATUS` | RO | `0x0000_0000` | bit0=block_lock, bit1=hi_ber, bit2=local_fault, bit3=remote_fault |
| 0x6A4 | `PCS_BER_CNT` | RO | `0x0000_0000` | BER 错误计数 [15:0] |
| 0x6A8 | `PCS_CONTROL` | R/W | `0x0000_0001` | bit0=enable, bit1=loopback, bit2=test_pattern |

### 4.8 统计 (0x6E0–0x7FF)

| 偏移 | 寄存器 | 访问 | 默认值 | 描述 |
|------|--------|------|--------|------|
| 0x6E0 | `STATS_CONTROL` | R/W | `0x0000_0000` | bit0=snapshot_req, bit1=clear |
| 0x6E4 | `STATS_STATUS` | RO | `0x0000_0000` | bit0=snapshot_rdy, bit1=overflow |
| 0x6E8 | `STATS_ADDR` | R/W | `0x0000_0000` | 统计索引 [4:0] (0-11) |
| 0x6EC | `STATS_DATA_LO` | RO | `0x0000_0000` | 选中统计值 [31:0] |
| 0x6F0 | `STATS_DATA_HI` | RO | `0x0000_0000` | 选中统计值 [63:32] |

**统计计数器索引**：

| 索引 | TX 计数器 | RX 计数器 |
|------|----------|----------|
| 0 | tx_frame_cnt | rx_frame_cnt |
| 1 | tx_byte_cnt | rx_byte_cnt |
| 2 | tx_pause_cnt | rx_pause_cnt |
| 3 | tx_pfc_cnt | rx_pfc_cnt |
| 4 | tx_vlan_cnt | rx_vlan_cnt |
| 5 | tx_bcast_cnt | rx_bcast_cnt |
| 6 | tx_mcast_cnt | rx_mcast_cnt |
| 7 | tx_ucast_cnt | rx_ucast_cnt |
| 8 | tx_underrun_cnt | rx_fcs_err_cnt |
| 9 | tx_64B_cnt | rx_64B_cnt |
| 10 | tx_65_127B_cnt | rx_65_127B_cnt |
| 11 | tx_128_255B_cnt | rx_128_255B_cnt |

### 4.9 中断 (0xA00–0xA3F)

| 偏移 | 寄存器 | 访问 | 默认值 | 描述 |
|------|--------|------|--------|------|
| 0xA00 | `IRQ_ENABLE` | R/W | `0x0000_0000` | 中断使能 [10:0] |
| 0xA04 | `IRQ_CLEAR` | W | — | 写 1 清除对应位 |
| 0xA08 | `IRQ_STATUS` | RO | `0x0000_0000` | 中断状态 [10:0] |
| 0xA0C | `IRQ_PENDING` | RO | `0x0000_0000` | 中断挂起 [10:0] |
| 0xA10 | `IRQ_MASK` | R/W | `0x0000_07FF` | 中断掩码 [10:0] |

**中断源映射**：

| 位 | 中断源 | 描述 | 触发 |
|----|--------|------|------|
| 0 | link_change | 链路状态改变 | 边沿 |
| 1 | pcs_block_lock_loss | PCS 块锁定丢失 | 电平 |
| 2 | pcs_hi_ber | PCS 高 BER 告警 | 电平 |
| 3 | stats_overflow | 统计溢出 | 电平 |
| 4 | fcs_error_rise | FCS 错误上升沿 | 边沿 |
| 5 | flow_ctrl_pause | PAUSE 帧接收 | 边沿 |
| 6 | pfc_pause_rxd | PFC 帧接收 | 边沿 |
| 7 | tx_underrun | TX underrun | 边沿 |
| 8 | rx_frame_err | RX 帧错误 | 边沿 |
| 9 | wdt_timeout | WDT 超时 | 电平 |
| 10 | thermal_alarm | 过温告警 | 电平 |

### 4.10 WDT / 过温保护 (0xA40–0xA7F)

| 偏移 | 寄存器 | 访问 | 默认值 | 描述 |
|------|--------|------|--------|------|
| 0xA40 | `WDT_TIMEOUT_CYCLES` | R/W | `0x0773_5940` | 超时周期 @156.25M ≈ 1s |
| 0xA44 | `WDT_CTRL` | R/W | `0x0000_0001` | bit0=reset_en, bit1=irq_en |
| 0xA48 | `WDT_HB_THRESH` | R/W | `0x0000_0064` | 心跳重传阈值 (默认 100) |
| 0xA4C | `WDT_MONITOR_CTRL` | R/W | `0x0000_0001` | 心跳监测使能 |
| 0xA50 | `TEMP_THRESH_HIGH` | R/W | `0x0000_0352` | 告警高阈值 850 (85.0°C) |
| 0xA54 | `TEMP_THRESH_LOW` | R/W | `0x0000_02EE` | 恢复低阈值 750 (75.0°C) |
| 0xA58 | `TEMP_THRESH_CRIT` | R/W | `0x0000_03B6` | 关断阈值 950 (95.0°C) |
| 0xA5C | `TEMP_PROTECT_CTRL` | R/W | `0x0000_0001` | 过温保护使能 |

### 4.11 调试 (0xE00–0xFFF)

| 偏移 | 寄存器 | 访问 | 默认值 | 描述 |
|------|--------|------|--------|------|
| 0xE00 | `DEBUG_CONTROL` | R/W | `0x0000_0000` | 调试控制 |
| 0xE04 | `LOOPBACK_MODE` | R/W | `0x0000_0000` | bit0=internal, bit1=external |
| 0xE08 | `GPIO_IN` | RO | `0x0000_0000` | GPIO 输入 |
| 0xE0C | `GPIO_OUT` | R/W | `0x0000_0000` | GPIO 输出 |

---

## 5. 配置流程

### 5.1 上电初始化

```
步骤 1. 释放 glbl_rstn（硬件复位）
步骤 2. 等待 100 μs（PLL 锁定 + 复位同步释放）
步骤 3. 读取 IP_VERSION (0x000) 确认 IP 响应
步骤 4. 配置 MAC 地址:
        MAC_ADDR0 (0x410) = MAC[31:0]
        MAC_ADDR1 (0x414) = {16'h0, MAC[47:32]}
步骤 5. 可选：配置 CAM 地址过滤表 (0x420-0x51F)
步骤 6. 可选：配置 VLAN (0x640-0x644)
步骤 7. 可选：配置流控 (0x660-0x668)
步骤 8. 使能中断:
        IRQ_MASK (0xA10) = 0x7FF (使能所有中断)
        IRQ_ENABLE (0xA00) = 0x7FF
步骤 9. 使能 PCS (启动块同步):
        PCS_CONTROL (0x6A8) bit0 = 1
步骤 10. 等待 PCS_STATUS (0x6A0) bit0=1 (block_lock)
步骤 11. 使能 MAC:
         MAC_CONTROL (0x400) = 0x3 (tx_en + rx_en)
```

### 5.2 正常操作

```
循环:
  1. 读取 IRQ_STATUS (0xA08) 检查中断
  2. 如有中断 → 服务中断, 写 IRQ_CLEAR (0xA04)
  3. 定期读取统计:
     STATS_CONTROL (0x6E0) bit0=1 (触发快照)
     等待 STATS_STATUS (0x6E4) bit0=1
     for i in 0..11:
       STATS_ADDR (0x6E8) = i
       读取 STATS_DATA_LO/HI (0x6EC/0x6F0)
  4. 监控 PCS_STATUS (0x6A0) 链路健康
```

### 5.3 软件复位序列

```
1. MAC 软复位:
   MAC_CONTROL (0x400) bit31 = 1
   等待 10 μs
   MAC_CONTROL (0x400) bit31 = 0

2. PCS 软复位:
   PCS_CONTROL (0x6A8) bit31 = 1
   等待 10 μs
   PCS_CONTROL (0x6A8) bit31 = 0

3. 统计清零:
   STATS_CONTROL (0x6E0) bit1 = 1
```

### 5.4 环回测试

```
内部环回:
  LOOPBACK_MODE (0xE04) bit0 = 1
  PCS_CONTROL (0x6A8) bit1 = 1

外部环回 (需外部 SerDes 环回):
  LOOPBACK_MODE (0xE04) bit1 = 1
```

---

## 6. 典型应用

### 6.1 基本以太网通信

```
PS (ARM) ── AXI-DMA ── AXI-Stream ──► [10G MAC IP] ── GTY ──► SFP+ 光模块
                                    ▲
                                    │ AXI4-Lite
                                    │
                                 PS (寄存器配置)
```

### 6.2 带 VLAN + 流控的数据中心场景

```
配置:
  VLAN_CONTROL = 0x1 (tx_insert)
  VLAN_TCI = 0x0222 (VID=34, PCP=1)
  FLOW_CTRL = 0x3 (fc_en + pfc_en)
  PFC_ENABLE_VEC = 0xFF (全类别)

MAC_ADDR = 0x001122334455
CAM_ENTRY[0] = {addr=0x001122334455, uc_en=1}
```

### 6.3 调试环回

```
LOOPBACK_MODE = 0x1 (内部环回)
MAC_CONTROL bit4 = 1

发送测试帧 → TX Engine → 内部环回 → RX Engine → 接收验证
```

---

## 7. 设计特点与注意事项

### 7.1 设计特点

1. **全流水线架构**: TX/RX 路径完全流水化，无反馈环路，满足 10G 线速
2. **IEEE 802.3 合规**: PCS 64B/66B 编解码、块同步、CRC32 均按标准实现
3. **CDC 安全**: 所有跨时钟域均使用 2-FF 同步器 + 握手/异步 FIFO
4. **软硬件协同**: AXI4-Lite 寄存器 + 中断 + MDIO 统一管理接口
5. **防护机制**: WDT 看门狗 + 过温关断 + BER 监测三级保护

### 7.2 注意事项

1. **GTY 参考时钟**: 必须提供 322.265625 MHz 差分时钟（±100ppm）
2. **复位顺序**: 硬件复位释放后需等待 100 μs 再操作寄存器
3. **CAM 更新**: 运行时更新 CAM 需先禁能对应条目
4. **统计读取**: 每次读取前需触发快照，避免数据不一致
5. **VLAN 双 Tag**: INSERT 模式下遇已有 VLAN Tag 不插入双 Tag
6. **最大帧长**: Jumbo Frame 需同时设置 RX_MAX_FRAME_LEN 和 MAC_CONTROL[3]

---

## 8. 变更记录

| 日期 | 版本 | 变更描述 |
|------|------|---------|
| 2026-08-12 | v1.0 | Phase 5 初始用户手册 |


---

## 文档签署（受控签署栏）

| 角色 | 姓名/代号 | 日期 | 结论 |
|------|-----------|------|------|
| 编制 | 待签 | 待签 | 待签 |
| 审核 | 待签 | 待签 | 待签 |
| 批准 | 待签 | 待签 | 待签 |

> **占位说明**：本栏姓名/日期/结论均未填写，由签署责任人本人手工填写；签署责任人（角色代号）由项目经理指派，本栏不预填。
> 本栏 2026-12-21 由文档工程师补建，**未代签**；在签署完成前本文档不构成受控发布。
