---
AIGC:
    Label: "1"
    ContentProducer: 001191440300708461136T1XGW3
    ProduceID: 6a1e3309750f109eb8339dada8fda70b_3562ec3591fe11f1bcfc525400e6dd8f
    ReservedCode1: zpKx5IsF2A7LZrmiUfa9Z+Z0t8kMzgaTAEemD7q0ZkRgquAUaqdU0eMQlfeVgviNT6D/3mY8y+eDcFnSnl4gvvrF/IrPX8awbCr6HBbZLT6wzXL2nrfKYK9nkD0pD3/gV2Ocl+EsCcEUcZIPoPoOHmAqk08CHYriOtkFbdgWPsa9kWdU++4O1tq33GI=
    ContentPropagator: 001191440300708461136T1XGW3
    PropagateID: 6a1e3309750f109eb8339dada8fda70b_3562ec3591fe11f1bcfc525400e6dd8f
    ReservedCode2: zpKx5IsF2A7LZrmiUfa9Z+Z0t8kMzgaTAEemD7q0ZkRgquAUaqdU0eMQlfeVgviNT6D/3mY8y+eDcFnSnl4gvvrF/IrPX8awbCr6HBbZLT6wzXL2nrfKYK9nkD0pD3/gV2Ocl+EsCcEUcZIPoPoOHmAqk08CHYriOtkFbdgWPsa9kWdU++4O1tq33GI=
---

# PCS 子系统验证计划文档

> **文档版本**: V1.0  
> **编制**: 验证工程师  
> **审核**: —  
> **批准**: —  
> **最后更新**: 2026-08-07  
> **状态**: 待评审  
> **关联评审项**: CRT-003 (TR-10G-MAC-2026-001)

---

## 1. 文档概述

### 1.1 目的

本文档定义 MAC_10G 项目中 PCS/PMA 子系统（全自研 RTL）的独立验证策略与实施方案。PCS 子系统包含 64B/66B 编解码器、加扰/解扰器、Gearbox 位宽转换器、块同步 FSM、BER 监测器、弹性缓冲、PCS 复位控制器及 PMA 封装层共 10 个子模块，全部采用自主 RTL 设计实现，不依赖 Xilinx 10G Ethernet PCS/PMA IP 核。

本计划旨在：
- 建立 PCS 子系统级独立 Testbench 架构，确保在无 GTY 硬核参与情况下可完成功能验证
- 建立 IEEE 802.3 Annex 49A 合规测试向量与 TDD 测试用例的双向追溯矩阵
- 定义覆盖率目标与收集方法
- 明确 GTY 仿真模型联合仿真方案

### 1.2 范围

| 维度 | 范围 |
|------|------|
| **被测对象 (DUT)** | pcs_pma_wrapper（含 pcs_64b66b_enc, pcs_64b66b_dec, pcs_scrambler, pcs_descrambler, pcs_gearbox, pcs_block_sync, pcs_ber_monitor, pcs_rx_elastic_buffer, pcs_reset_controller） |
| **验证层次** | L1 单元测试（各子模块独立 TB）+ L2 子系统集成测试（PCS 全链路） |
| **验证环境** | Verilator (Red-Green TDD) + Vivado XSim (时序仿真 + 覆盖率) + cocotb + pytest |
| **不在范围** | GTY 硬核本身功能验证（仅验证 GTY 模型接口协议）；MAC 核心层验证（由 MAC TB 独立覆盖）；上板硬件测试 |

### 1.3 参考文档

| 编号 | 标准/规范 | 全称 | 适用章节 |
|------|----------|------|---------|
| IEEE 802.3-2018 | Clause 49 | Physical Coding Sublayer (PCS) for 10GBASE-R | 全文 |
| IEEE 802.3-2018 | Annex 49A | PCS/PMA Compliance Test Vectors | §4 |
| IEEE 802.3-2018 | Clause 46 | Reconciliation Sublayer and XGMII | §2 |
| GJB 7400 | — | 军用网络设备可靠性通用要求 | §3.7 |
| GJB 546A | — | 军用电子设备 failsafe 设计要求 | §3.7 |
| MAC_10G-PRD-V1.0 | PRD_10G_MAC_IP.md | 10G MAC IP 产品需求定义 | §1.2 |
| MAC_10G-DD-V0.1 | Detailed_Design.md §7.4 | PCS/PMA 详细设计 | 全文 |

---

## 2. Testbench 架构

### 2.1 分层验证架构总览

```
┌───────────────────────────────────────────────────────────────────────────┐
│                         PCS 子系统验证平台 (Top-Level TB)                     │
│                                                                             │
│  ┌───────────────────┐                              ┌───────────────────┐   │
│  │   Test Sequencer   │                              │   Coverage        │   │
│  │   (cocotb/Python)  │                              │   Collector       │   │
│  │                    │                              │   (SV covergroup) │   │
│  └────────┬──────────┘                              └────────┬──────────┘   │
│           │                                                   │              │
│           │ test scenarios                                    │ sample       │
│           ▼                                                   │              │
│  ┌────────────────────────────────────────────────────────────┴──────────┐  │
│  │                         Signal-Level Interface                         │  │
│  │  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐                  │  │
│  │  │  XGMII BFM   │  │  SerDes BFM  │  │  CSR BFM     │                  │  │
│  │  │  (TX Driver   │  │  (RX Driver   │  │  (AXI-Lite   │                  │  │
│  │  │   64-bit SDR) │  │   32-bit DDR) │  │   Register)  │                  │  │
│  │  └──────┬───────┘  └──────┬───────┘  └──────┬───────┘                  │  │
│  │         │                 │                 │                           │  │
│  │         ▼                 ▼                 ▼                           │  │
│  │  ┌─────────────────────────────────────────────────┐                   │  │
│  │  │              PCS DUT (pcs_pma_wrapper)          │                   │  │
│  │  │  ┌───────────┐  ┌───────────┐  ┌────────────┐  │                   │  │
│  │  │  │64B/66B Enc│  │64B/66B Dec│  │ Scrambler  │  │                   │  │
│  │  │  │           │  │           │  │/Descrambler│  │                   │  │
│  │  │  └───────────┘  └───────────┘  └────────────┘  │                   │  │
│  │  │  ┌───────────┐  ┌───────────┐  ┌────────────┐  │                   │  │
│  │  │  │  Gearbox  │  │Block Sync │  │BER Monitor │  │                   │  │
│  │  │  │  66↔32    │  │   FSM     │  │            │  │                   │  │
│  │  │  └───────────┘  └───────────┘  └────────────┘  │                   │  │
│  │  │  ┌───────────┐  ┌───────────┐                  │                   │  │
│  │  │  │ Elastic   │  │  Reset    │                  │                   │  │
│  │  │  │  Buffer   │  │Controller │                  │                   │  │
│  │  │  └───────────┘  └───────────┘                  │                   │  │
│  │  └─────────────────────────────────────────────────┘                   │  │
│  │                                                                         │  │
│  │  ┌──────────────────────────────────────────────────────────────────┐  │  │
│  │  │                       Scoreboard                                 │  │  │
│  │  │  ┌──────────────┐  ┌──────────────┐  ┌──────────────────────┐   │  │  │
│  │  │  │ TX Predictor │  │ RX Checker   │  │ Protocol Assertions  │   │  │  │
│  │  │  │ (参考模型)    │  │ (数据比对)    │  │ (SVA + Python断言)    │   │  │  │
│  │  │  └──────────────┘  └──────────────┘  └──────────────────────┘   │  │  │
│  │  └──────────────────────────────────────────────────────────────────┘  │  │
│  └────────────────────────────────────────────────────────────────────────┘  │
│                                                                             │
│  ┌──────────────────────────────────────────────────────────────────────┐  │
│  │                       Monitor & Probes                                │  │
│  │  ┌──────────────┐ ┌──────────────┐ ┌──────────────┐ ┌────────────┐  │  │
│  │  │ XGMII Monitor│ │ PCS Internal │ │ SerDes Mon   │ │ CSR Monitor│  │  │
│  │  │ (txd/txc采样) │ │ (编码/加扰/   │ │ (32-bit采样)  │ │ (寄存器读写)│  │  │
│  │  │              │ │  同步头采样)  │ │              │ │            │  │  │
│  │  └──────────────┘ └──────────────┘ └──────────────┘ └────────────┘  │  │
│  └──────────────────────────────────────────────────────────────────────┘  │
└───────────────────────────────────────────────────────────────────────────┘
```

### 2.2 BFM 设计说明

#### 2.2.1 XGMII BFM (Bus Functional Model)

| 特性 | 说明 |
|------|------|
| 接口模式 | 64-bit SDR @ 156.25 MHz（TX 方向驱动，RX 方向接收） |
| 生成能力 | 完整 IEEE 802.3 帧（Preamble+SFD+DA+SA+Length/Type+Payload+FCS+IFG） |
| 错误注入 | XGMII Error 码插入、IFG 违规、帧截断、控制字符序列错误 |
| 参数化 | 帧长（64-16384B）、IFG（12-128 Bytes）、数据模式（随机/递增/固定） |

#### 2.2.2 SerDes BFM

| 特性 | 说明 |
|------|------|
| 接口模式 | 32-bit DDR @ 322.265625 MHz（经 Gearbox 后的 PMA 侧接口） |
| 通道模型 | 模拟 ±100ppm 频率偏移、确定性抖动（Dj = 0.15 UI）、随机抖动（Rj = 0.05 UI RMS） |
| 错误注入 | 单 bit 翻转、突发错误（1-16 bit）、同步头错误注入（SH → 00/11） |
| 环回支持 | PMA 近端环回（TX→RX 直连），不使用 GTY 模型时的主验证通道 |

#### 2.2.3 CSR BFM

| 特性 | 说明 |
|------|------|
| 接口类型 | AXI4-Lite Slave @ 100 MHz |
| 功能 | 读写 PCS CSR 寄存器（使能/阈值/状态/计数），支持随机寄存器访问测试 |

### 2.3 Scoreboard 设计

```
┌─────────────────────────────────────────────────────────────┐
│                      Scoreboard                              │
│                                                              │
│  TX Path (参考模型):                                          │
│  XGMII TX Frame ──► Ref Encoder ──► Ref Scrambler ──► Ref   │
│                     (64B/66B)       (LFSR G(x)=     Gearbox  │
│                                     x^58+x^39+1)   (66→32)   │
│                                                              │
│  RX Path (数据比对):                                          │
│  DUT Output ◄── Data Compare ◄── Ref Output                  │
│  (aligned    (byte-by-byte)     (predicted)                  │
│   frame)                                                     │
│                                                              │
│  Protocol Assertions (实时):                                  │
│  ├── SH 有效性 (∈ {01,10})                                   │
│  ├── Block Type 合法性                                       │
│  ├── 控制字符位置与 Block Type 一致性                          │
│  ├── Gearbox 输出 32-bit 位宽恒定                             │
│  ├── 弹性缓冲 IDLE 列插入/删除 ≤ 1 个/周期                    │
│  └── FSM 状态转移合法性                                       │
└─────────────────────────────────────────────────────────────┘
```

### 2.4 Coverage Collector

| 覆盖组 | 覆盖点 | 实现方式 |
|--------|--------|---------|
| `cg_encoder_block_type` | 所有 Block Type Field 值（0x1E/0x2D/0x33/0x66/0x55/0x78/0x87/0x99/0xAA/0xB4/0xCC/0xD2/0xE1/0xFF） | SV covergroup |
| `cg_decoder_ctrl_char` | 所有 XGMII 控制字符反向映射（/S//T//E//I//O/） | SV covergroup |
| `cg_block_sync_fsm` | 六态完整遍历 + 所有状态转移弧 | SV covergroup + SVA |
| `cg_scrambler_seed` | LFSR 全部 2^58-1 种子空间（采样 10^6 个随机种子） | SV covergroup |
| `cg_gearbox_slip` | 全部 66 个对齐偏移 + slip cycle 计数 | SV covergroup |
| `cg_ber_threshold` | 阈值区间跨越（10^-12 / 10^-8 / 10^-6 / 10^-4 / 10^-3） | SV covergroup |
| `cg_elastic_buf_occupancy` | 半满/近满/近空/溢出/欠载 | SV covergroup |

---

## 3. 测试点矩阵

### 3.1 64B/66B 编码器 (pcs_64b66b_enc)

| 测试编号 | 测试项 | Block Type | 输入场景 | 预期输出 | 优先级 |
|---------|--------|-----------|---------|---------|--------|
| T-ENC-001 | 纯数据块 D0.0 | 0x1E | 8 字节纯数据（无控制字符） | SH=01, Block Type=0x1E, 64-bit 数据原样输出 | P0 |
| T-ENC-002 | 帧起始 S0.0 | 0x78 | /S/ 在第 0 字节（8 字节对齐） | SH=10, Block Type=0x78, /S/→0xFB, 7 字节前导码 | P0 |
| T-ENC-003 | 帧起始 S0.0（非对齐） | 0x78 | /S/ 在第 4 字节 | SH=10, Block Type=0x78, 正确映射到 block 内偏移 | P0 |
| T-ENC-004 | 帧终止 T0.0 | 0x87 | /T/ 在第 7 字节（末尾） | SH=10, Block Type=0x87, /T/→0xFD, 7 字节数据 | P1 |
| T-ENC-005 | 帧终止 T0.0（中段） | 0x87 | /T/ 在第 3 字节 | SH=10, Block Type=0x87, 后续字节填充 /I/ | P1 |
| T-ENC-006 | 空闲列 I0.0 | 0xFF | 8 字节全部 /I/ | SH=10, Block Type=0xFF, 8×0x00 | P0 |
| T-ENC-007 | 有序集 O0.0 | 0x4B | /O/ 序列（Sequence Ordered Set） | SH=10, Block Type=0x4B, /O/→0x9C, 7 字节序列数据 | P1 |
| T-ENC-008 | 错误传播 E0.0 | 0x1E | XGMII Error 码（0xFE） | SH=10, Block Type=0x1E, 全 /E/ 块（8×0xFE） | P1 |
| T-ENC-009 | 混合控制块（S+D） | 0x78 | /S/ + 数据混合 | SH=10, 控制字符位置与 Block Type 定义一致 | P1 |
| T-ENC-010 | 混合控制块（D+T+I） | 0x87 | 数据 + /T/ + /I/ 混合 | SH=10, /T/ 后填充 /I/ | P1 |
| T-ENC-011 | 非法控制字符检测 | — | 输入非法 XGMII 控制码 | 替换为 /E/ 或产生错误标志 | P2 |
| T-ENC-012 | 所有 Block Type 遍历 | 全部14种 | 所有 IEEE 802.3 Table 49-1 定义的 Block Type | 全部正确编码 | P0 |

### 3.2 64B/66B 解码器 (pcs_64b66b_dec)

| 测试编号 | 测试项 | 注入方式 | 输入场景 | 预期输出 | 优先级 |
|---------|--------|---------|---------|---------|--------|
| T-DEC-001 | D0.0 数据块解码 | — | SH=01, Block Type=0x1E, 64b 数据 | 8 字节 XGMII 数据（全 0x00 ctrl） | P0 |
| T-DEC-002 | S0.0 帧起始解码 | — | SH=10, Block Type=0x78 | /S/(0xFB)→XGMII Start, 7 字节前导码 | P0 |
| T-DEC-003 | T0.0 帧终止解码 | — | SH=10, Block Type=0x87 | /T/(0xFD)→XGMII Terminate | P1 |
| T-DEC-004 | I0.0 空闲解码 | — | SH=10, Block Type=0xFF | 8×/I/(0x07) | P0 |
| T-DEC-005 | O0.0 有序集解码 | — | SH=10, Block Type=0x4B | /O/(0x9C)→XGMII Sequence | P1 |
| T-DEC-006 | 同步头错误（SH=00） | BFM 注入 | SH=00, 合法 Block Type | 块标记为错误，触发 sh_invalid | P0 |
| T-DEC-007 | 同步头错误（SH=11） | BFM 注入 | SH=11, 合法 Block Type | 块标记为错误，触发 sh_invalid | P0 |
| T-DEC-008 | 非法 Block Type | BFM 注入 | SH=10, Block Type=0x00（未定义） | 解码为 /E/，触发 ctrl_err | P1 |
| T-DEC-009 | 控制字符位置不匹配 | BFM 注入 | Block Type 指示某位置为控制字符但数据与 XGMII 编码不匹配 | 触发 block_format_err | P1 |
| T-DEC-010 | 控制字符反向映射覆盖 | — | 遍历所有 IEEE 802.3 Table 49-1 反向映射 | 全部正确还原为 XGMII 控制字符 | P0 |

### 3.3 加扰/解扰器 (pcs_scrambler / pcs_descrambler)

| 测试编号 | 测试项 | 测试条件 | 预期结果 | 优先级 |
|---------|--------|---------|---------|--------|
| T-SCR-001 | 同步锁定时间 | 从随机种子开始，注入已知块序列 | LFSR 在 ≤ 58 个块周期内与发送端同步 | P0 |
| T-SCR-002 | 同步锁定时间（最坏情况） | 发送端与接收端 LFSR 初始值最大汉明距离 | 锁定时间 ≤ 64 个块周期（含余量） | P1 |
| T-SCR-003 | 加扰→解扰往返 | 随机数据块序列经加扰+解扰 | 输出与原始输入逐 bit 一致 | P0 |
| T-SCR-004 | 旁路模式 | bypass_en=1，输入已知数据 | 输出 = 输入（不加密） | P0 |
| T-SCR-005 | 旁路切回同步 | bypass 切换回正常模式后 | LFSR 重新同步，≤ 58 个块周期 | P1 |
| T-SCR-006 | 错误传播特性 | 单 bit 错误注入某块 | 错误影响 58 个后续块（LFSR 长度），之后自动恢复 | P0 |
| T-SCR-007 | 双 bit 错误传播 | 2 bit 错误注入（间隔 < 58 块） | 错误窗口叠加，最大传播 116 个块 | P2 |
| T-SCR-008 | LFSR 全零锁定防护 | 连续注入全零数据块 | LFSR 不锁定在全零状态（自同步特性） | P1 |
| T-SCR-009 | 多项式正确性 | G(x)=x^58+x^39+1 验证 | LFSR 反馈路径与标准多项式一致 | P0 |

### 3.4 Gearbox (pcs_gearbox)

| 测试编号 | 测试项 | 测试条件 | 预期结果 | 优先级 |
|---------|--------|---------|---------|--------|
| T-GBX-001 | TX 66→32 基本转换 | 连续 66-bit 块输入 | 每 33 个 66-bit = 68 个 32-bit（33×66 = 2178b, 68×32=2176b，余 2b slip） | P0 |
| T-GBX-002 | RX 32→66 基本转换 | 连续 32-bit 输入 | 每 68 个 32-bit = 33 个 66-bit | P0 |
| T-GBX-003 | TX→RX 往返 | 随机数据经 TX Gearbox + RX Gearbox | 输出 66-bit 块与输入完全一致 | P0 |
| T-GBX-004 | Slip cycle 33 周期滑动窗口 | 遍历 0-32 slip 值 | 见 §5 专门测试方案 | P0 |
| T-GBX-005 | 读指针边界 | 读指针在 FIFO 空/满边界 | 无数据丢失/重复 | P1 |
| T-GBX-006 | 写指针边界 | 写指针 wrap-around | 数据连续无断层 | P1 |
| T-GBX-007 | 长时间稳定性 | 连续 10^7 个块周期 | 无累积 slip 错误 | P1 |
| T-GBX-008 | 复位后初始 slip 状态 | rst_n 释放后首个块 | slip 计数器从 0 开始 | P0 |
| T-GBX-009 | Slip 溢出回卷 | slip=32 后再加 1 | slip 正确回卷到 0 | P2 |

### 3.5 块同步 FSM (pcs_block_sync)

| 测试编号 | 测试项 | 测试条件 | 预期结果 | 优先级 |
|---------|--------|---------|---------|--------|
| T-BS-001 | 六态完整遍历 | 从 LOCK_0 到 64_BAD 全部状态 | 每个状态按 §6.5 状态转移规则跳转 | P0 |
| T-BS-002 | LOCK_3→64_GOOD（64 连续正确） | 连续注入 64 个 SH_valid 在同 offset | state=64_GOOD, block_lock=1 | P0 |
| T-BS-003 | LOCK_3 中第 63 个正确第 64 个错误 | 63 个 SH_valid + 1 个 SH_invalid | 返回 LOCK_0, good_cnt=0 | P1 |
| T-BS-004 | 64_GOOD→64_BAD（65 连续错误） | 锁定后连续注入 65 个 SH_invalid | state=64_BAD, block_lock=0 | P0 |
| T-BS-005 | 64_GOOD 中交替 SH_valid/SH_invalid | 锁定后每 1 个错误后恢复正确 | bad_cnt 在每次正确时清零，永不超过 65 | P1 |
| T-BS-006 | LOCK_1 误检测恢复 | LOCK_1 中注入 SH_invalid | 返回 LOCK_0 | P1 |
| T-BS-007 | LOCK_2 误检测恢复 | LOCK_2 中注入 SH_invalid | 返回 LOCK_0 | P1 |
| T-BS-008 | LOCK_3 误检测恢复 | LOCK_3 中注入 SH_invalid | 返回 LOCK_0, good_cnt=0 | P1 |
| T-BS-009 | 随机 SH 错误注入（概率分布） | 按 10^-4 / 10^-6 / 10^-8 / 10^-12 BER 注入 | 块锁定保持，不触发失锁 | P0 |
| T-BS-010 | 同步头不在默认偏移（offset≠0） | 模拟数据流从非 0 偏移开始 | 正确搜索到实际偏移并锁定 | P0 |
| T-BS-011 | 锁定偏移漂移 | 锁定后偏移突然跳变 | 检测到 SH_invalid，bad_cnt 累加，65 次后失锁重新搜索 | P2 |
| T-BS-012 | 复位后冷启动时间 | rst_n 释放到 block_lock=1 | ≤ 66 × (1+3+64) = 4488 个块周期 ≈ 13.6 μs | P1 |
| T-BS-013 | 失锁恢复时间（总） | 从 64_GOOD→64_BAD→LOCK_0→重新 64_GOOD | ≤ 3 μs（见 DD §6.8.3） | P1 |

### 3.6 BER 监测器 (pcs_ber_monitor)

| 测试编号 | 测试项 | 测试条件 | 预期结果 | 优先级 |
|---------|--------|---------|---------|--------|
| T-BER-001 | 无错误场景 | BER=0, 监测窗口满 | hi_ber_o=0, window_err_cnt=0 | P0 |
| T-BER-002 | 阈值 10^-4 边界（低于） | BER=9×10^-5 (< 10^-4) | hi_ber_o=0 | P0 |
| T-BER-003 | 阈值 10^-4 边界（高于） | BER=1.1×10^-4 (> 10^-4) | hi_ber_o=1 | P0 |
| T-BER-004 | 阈值 10^-4 精确边界 | BER=1.0×10^-4 | hi_ber_o=1（按设计约定） | P0 |
| T-BER-005 | 滑动窗口翻转 | 窗口满后继续注入，旧数据移出 | window_sum 正确递减旧计数 | P1 |
| T-BER-006 | 窗口未满时告警 | FIFO 条目 < WINDOW_DEPTH | hi_ber_o=0（不触发告警） | P1 |
| T-BER-007 | 启动延迟 | block_lock 建立后 1ms 内 | BER 监测暂停，hi_ber_o 保持 0 | P2 |
| T-BER-008 | 阈值动态修改 | 运行时通过 CSR 修改阈值 | 下一窗口生效 | P2 |
| T-BER-009 | 多误码源混合 | 同时注入 SH 错误 + ctrl_err + format_err | 窗口计数正确累积所有误码类型 | P1 |

### 3.7 弹性缓冲 (pcs_rx_elastic_buffer)

| 测试编号 | 测试项 | 测试条件 | 预期结果 | 优先级 |
|---------|--------|---------|---------|--------|
| T-EB-001 | ±100ppm 频率偏移（写快于读） | 写时钟 +100ppm, 读时钟标称 | IDLE 列插入补偿，数据无丢失 | P0 |
| T-EB-002 | ±100ppm 频率偏移（读快于写） | 读时钟 +100ppm, 写时钟标称 | IDLE 列删除补偿，数据无丢失 | P0 |
| T-EB-003 | 上溢 (Overflow) | 持续写快于读，缓冲填满 | overflow_o=1（脉冲），后续 IDLE 插入补偿 | P0 |
| T-EB-004 | 下溢 (Underflow) | 持续读快于写，缓冲读空 | underflow_o=1（脉冲），后续 IDLE 删除等待 | P0 |
| T-EB-005 | IDLE 插入正确性 | 半满指示触发插入 | 插入的 IDLE 列为 8×0x07，数据序列保持连续 | P1 |
| T-EB-006 | IDLE 删除正确性 | 近空指示触发删除 | 删除一个 IDLE 列后数据连续，无字节丢失 | P1 |
| T-EB-007 | 零频偏稳态 | 写时钟 = 读时钟 | 无插入/删除，数据直通 | P0 |
| T-EB-008 | 长时间频率漂移 | 模拟 10 秒真实时钟漂移 | 累积插入/删除 ≤ (10s × 100ppm × 10Gbps / 8B) ≈ 1.25×10^6 次 | P2 |
| T-EB-009 | 复位后初始状态 | rst_n 释放后 | 缓冲水位在半满附近，block_lock 未建立时不操作 | P1 |

---

## 4. IEEE 802.3 Annex 49A 测试向量映射表

| Annex 49A 测试组 | IEEE 802.3 参考 | 测试向量描述 | PCS TDD 测试用例 | 验证状态 |
|------------------|----------------|-------------|-----------------|---------|
| **Clause 49.2.4** | Table 49-1 | 64B/66B Block Type Field 编码表遍历 | T-ENC-001 ~ T-ENC-012 | 待验证 |
| **Clause 49.2.4** | Table 49-1 (反向) | 64B/66B 解码控制字符反向映射 | T-DEC-001 ~ T-DEC-010 | 待验证 |
| **Clause 49.2.6** | 加扰多项式 G(x)=1+x^39+x^58 | 加扰/解扰器往返验证 | T-SCR-001 ~ T-SCR-009 | 待验证 |
| **Clause 49.2.7** | Figure 49-8 | Gearbox 66B→32B 位宽转换 | T-GBX-001 ~ T-GBX-009 | 待验证 |
| **Clause 49.2.11** | Figure 49-12 | 块同步 FSM 六态转移 | T-BS-001 ~ T-BS-013 | 待验证 |
| **Clause 49.2.11** | Figure 49-13 | SH_INVALID 计数器与失锁触发 | T-BS-004, T-BS-005 | 待验证 |
| **Clause 49.2.12** | BER 监测阈值 | BER 监测器滑动窗口 | T-BER-001 ~ T-BER-009 | 待验证 |
| **Clause 49.2.13** | Elastic Buffer ±100ppm | 弹性缓冲时钟补偿 | T-EB-001 ~ T-EB-009 | 待验证 |
| **Annex 49A** | Test Pattern 1 (Random) | PRBS31 随机数据模式 | T-INT-001 (PCS 全链路) | 待验证 |
| **Annex 49A** | Test Pattern 2 (LF) | 低频模式（全 0/全 1 交替） | T-INT-002 (PCS 全链路) | 待验证 |
| **Annex 49A** | Test Pattern 3 (CJPAT) | 连续抖动模式 | T-INT-003 (PCS 全链路) | 待验证 |
| **Annex 49A** | Test Pattern 4 (CRPAT) | 连续随机模式 | T-INT-004 (PCS 全链路) | 待验证 |

---

## 5. Gearbox Slip Cycle 专门测试方案

### 5.1 背景

Gearbox 的 slip cycle 机制源于 66-bit 块格式与 32-bit PMA 接口之间的位宽不匹配：

- 33 个 66-bit 块 = 33 × 66 = 2178 bits
- 68 个 32-bit PMA word = 68 × 32 = 2176 bits
- 差值 = 2 bits/slip，周期性累积直到 1 个完整的 66-bit 块

**Slip cycle 周期**：每 33 个 66-bit 块插入 1 个 slip（额外 2-bit 进位），33 个 slip 后回卷（33 × 2 = 66 bits = 1 个完整块）。

### 5.2 测试方案：33 周期滑动窗口全覆盖

```
┌───────────────────────────────────────────────────────────────────┐
│              Gearbox Slip Cycle — 33 周期滑动窗口测试              │
│                                                                    │
│  Slip值:   0   1   2   3  ...  15  ...  30  31  32               │
│            │   │   │   │        │        │   │   │               │
│            ▼   ▼   ▼   ▼        ▼        ▼   ▼   ▼               │
│  Block:   B0  B1  B2  B3      B15      B30 B31 B32               │
│            │   │   │   │        │        │   │   │               │
│  ┌─────────┴───┴───┴───┴────────┴────────┴───┴───┴───┐           │
│  │           66 个对齐偏移（offset 0~65）              │           │
│  │                                                    │           │
│  │  offset_0:  slip=0  时 66-bit 块边界位于 bit[1:0]  │           │
│  │  offset_1:  slip=1  时 块边界偏移 2 bits            │           │
│  │  offset_2:  slip=2  时 块边界偏移 4 bits            │           │
│  │  ...                                               │           │
│  │  offset_32: slip=32 时 块边界偏移 64 bits           │           │
│  │  offset_33: slip=0  时回卷（块边界回到 bit[1:0]）   │           │
│  │  ...                                               │           │
│  │  offset_65: slip=32 时第 2 轮（覆盖全部 66 偏移）   │           │
│  └────────────────────────────────────────────────────┘           │
│                                                                    │
│  测试策略：对每个 offset (0~65)，连续发送 100 个 66-bit 块，       │
│  验证 Gearbox 输出 32-bit 序列与参考模型一致。                      │
└───────────────────────────────────────────────────────────────────┘
```

### 5.3 测试步骤

| 步骤 | 操作 | 验证点 |
|------|------|--------|
| 1 | 设置 slip=0，发送 100 个已知数据的 66-bit 块 | TX: 32-bit 输出与参考 Gearbox 模型一致；RX: 66-bit 恢复与原始输入一致 |
| 2 | slip = 0→1 过渡，发送第 101 个块 | 过渡块数据连续，无 bit 丢失/重复 |
| 3 | 遍历 slip=1~32，每个 slip 值发送 100 个块 | 所有 33 个 slip 值输出正确 |
| 4 | slip=32→0 回卷 | slip 回卷无缝，无累积错误 |
| 5 | 随机 slip 序列（1000 次随机 slip 跳变） | 长时间稳定性验证 |
| 6 | 恢复数据流验证：RX Gearbox 输出经 64B/66B 解码后帧完整 | FCS 校验通过，帧内容与 TX 端一致 |

### 5.4 参考模型（Python）

```python
class GearboxRefModel:
    """Gearbox 66↔32 参考模型，用于 Scoreboard 比对"""
    
    def __init__(self):
        self.tx_buffer = 0   # TX 累积缓冲区
        self.tx_bits = 0     # TX 缓冲区有效 bit 数
        self.rx_buffer = 0   # RX 累积缓冲区
        self.rx_bits = 0     # RX 缓冲区有效 bit 数
        self.slip = 0        # 当前 slip 计数 (0-32)
    
    def tx_66to32(self, block_66b: int) -> list:
        """TX: 66-bit → 32-bit 输出列表"""
        self.tx_buffer = (self.tx_buffer << 66) | (block_66b & 0x3FFFFFFFFFFFFFFFF)
        self.tx_bits += 66
        outputs = []
        while self.tx_bits >= 32:
            self.tx_bits -= 32
            outputs.append((self.tx_buffer >> self.tx_bits) & 0xFFFFFFFF)
        # Slip cycle: 每 33 个块插入额外 2-bit
        self.slip = (self.slip + 1) % 33
        return outputs
    
    def rx_32to66(self, word_32b: int) -> list:
        """RX: 32-bit → 66-bit 输出列表"""
        self.rx_buffer = (self.rx_buffer << 32) | (word_32b & 0xFFFFFFFF)
        self.rx_bits += 32
        outputs = []
        while self.rx_bits >= 66:
            self.rx_bits -= 66
            outputs.append((self.rx_buffer >> self.rx_bits) & 0x3FFFFFFFFFFFFFFFF)
        return outputs
```

---

## 6. GTY 仿真模型方案

### 6.1 模型选型

| 项目 | 说明 |
|------|------|
| **模型类型** | Xilinx SecureIP GTY SmartModel |
| **要求版本** | Vivado 2024.1 或更高版本 |
| **支持器件** | XCZU15EG-ffvb1156-2-i（或同系列 Zynq UltraScale+ MPSoC） |
| **功能范围** | GTY 收发器行为级仿真模型，含 CDR、PMA 环回、TX/RX Buffer、Near-End/Far-End Loopback |

### 6.2 License 需求

| 需求项 | 说明 |
|--------|------|
| **SecureIP License** | Xilinx SecureIP 加密仿真模型受 License 管控，需要有效的 Vivado 许可证（含 SecureIP 授权） |
| **获取途径** | 1) 标准 Vivado ML Enterprise Edition License 已包含 SecureIP 支持；2) 评估 License（30 天）可用于短期验证 |
| **注意事项** | GTY SmartModel 为加密 Verilog/VHDL，仅可在 Vivado XSim 中运行，不支持 Verilator。因此联合仿真阶段必须切换到 XSim |
| **替代方案** | 若 License 不可用：使用 SerDes BFM（§2.2.2）替代 GTY SmartModel 完成 PCS 功能验证；仅在上板测试阶段使用真实 GTY 硬核 |

### 6.3 联合仿真架构

```
┌───────────────────────────────────────────────────────────┐
│           PCS + GTY 联合仿真环境（XSim 模式）               │
│                                                            │
│  ┌─────────────────┐         ┌─────────────────────────┐  │
│  │   PCS DUT       │         │  GTY SmartModel         │  │
│  │ (pcs_pma_wrapper)│◄───────►│  (SecureIP encrypted)   │  │
│  │                  │ 32-bit  │                          │  │
│  │  TX: 66→32      │  DDR    │  TX→RX Near-End Loopback │  │
│  │  RX: 32→66      │         │                          │  │
│  └─────────────────┘         └─────────────────────────┘  │
│           │                             │                  │
│           │ 64-bit SDR                 │ CDR 恢复时钟      │
│           ▼                             ▼                  │
│  ┌─────────────────┐         ┌─────────────────────────┐  │
│  │   XGMII BFM     │         │  GTY Reference Clock    │  │
│  │   (cocotb)      │         │  322.265625 MHz         │  │
│  └─────────────────┘         └─────────────────────────┘  │
│                                                            │
│  验证场景：                                                  │
│  1. GTY Near-End PCS Loopback (最常用)                      │
│  2. GTY Far-End PMA Loopback                               │
│  3. 变速率模式切换（10G → 1G 自动协商）                     │
└───────────────────────────────────────────────────────────┘
```

### 6.4 仿真限制与应对

| 限制 | 影响 | 应对措施 |
|------|------|---------|
| GTY SmartModel 仅支持 XSim | Verilator Red-Green 阶段无法使用 | 日常 TDD 使用 SerDes BFM；里程碑节点切换到 XSim + GTY 模型 |
| 加密模型无法修改内部延迟 | CDR 锁定时间不可调 | 接受默认 CDR 建模，补充 BFM 注入异常延迟场景 |
| License 过期风险 | 联合仿真中断 | 提前确认 License 有效期；备选 SerDes BFM 方案 |

---

## 7. 覆盖率目标

### 7.1 整体目标

| 覆盖率类型 | 目标 | 测量工具 | 阶段 |
|-----------|------|---------|------|
| 代码覆盖率 (Code Coverage) | **≥ 95%** | Vivado XSim 覆盖率报告 | L1 单元测试 |
| 功能覆盖率 (Functional Coverage) | **100%** | SV covergroup + cocotb 功能点 | L1 + L2 |
| FSM 状态覆盖率 (FSM State Coverage) | **100%** | SVA cover property / Vivado FSM Coverage | L1 单元测试 |
| 分支覆盖率 (Branch Coverage) | **≥ 90%** | Vivado XSim | L1 单元测试 |
| 翻转覆盖率 (Toggle Coverage) | **≥ 95%** | Vivado XSim | L2 集成测试 |

### 7.2 子模块覆盖目标细化

| 子模块 | 代码覆盖率 | 功能覆盖率 | FSM 状态覆盖率 | 关键覆盖难点 |
|--------|-----------|-----------|---------------|-------------|
| pcs_64b66b_enc | ≥ 95% | 100% (14 种 Block Type) | — | 所有控制字符位置组合 |
| pcs_64b66b_dec | ≥ 95% | 100% (所有反向映射) | — | SH 错误 + 非法 Block Type 组合 |
| pcs_scrambler | ≥ 95% | 100% (旁路/正常) | — | LFSR 全零防护路径 |
| pcs_descrambler | ≥ 95% | 100% (同步时间) | — | 错误传播窗口 |
| pcs_gearbox | ≥ 95% | 100% (33 slip cycle) | — | slip=32→0 回卷 |
| pcs_block_sync | ≥ 95% | 100% (六态全部转移弧) | 100% (6 状态) | 随机 SH 错误 + offset≠0 |
| pcs_ber_monitor | ≥ 90% | 100% (5 阈值区间) | — | 滑动窗口翻转边界 |
| pcs_rx_elastic_buffer | ≥ 90% | 100% (溢出/欠载/插入/删除) | — | ±100ppm 长时间漂移 |
| pcs_reset_controller | ≥ 95% | 100% (复位序列) | — | 异步复位同步释放时序 |

---

## 8. TDD 集成方案

### 8.1 工具链

```
┌──────────────────────────────────────────────────────────────┐
│                    PCS TDD 工具链                              │
│                                                               │
│  ┌──────────┐    ┌──────────┐    ┌──────────┐    ┌─────────┐ │
│  │ Verilator│    │  cocotb  │    │  pytest  │    │ Vivado  │ │
│  │ (Red-    │◄──►│ (Python  │◄──►│ (测试执行 │◄──►│  XSim   │ │
│  │  Green)  │    │  测试框架)│    │  与报告) │    │ (时序+  │ │
│  │          │    │          │    │          │    │  覆盖率) │ │
│  └──────────┘    └──────────┘    └──────────┘    └─────────┘ │
│                                                               │
│  文件结构:                                                     │
│  C:\work\MAC_10G\                                                │
│  ├── rtl\pcs\               # RTL 源码                         │
│  ├── tb\pcs\                # Testbench                        │
│  │   ├── test_enc.py        # 编码器测试用例                    │
│  │   ├── test_dec.py        # 解码器测试用例                    │
│  │   ├── test_scrambler.py  # 加扰/解扰测试用例                 │
│  │   ├── test_gearbox.py    # Gearbox 测试用例                 │
│  │   ├── test_block_sync.py # 块同步测试用例                    │
│  │   ├── test_ber.py        # BER 监测测试用例                  │
│  │   ├── test_elastic_buf.py# 弹性缓冲测试用例                  │
│  │   ├── test_pcs_full.py   # PCS 全链路集成测试               │
│  │   ├── bfm/               # BFM 模型                         │
│  │   └── conftest.py        # pytest 配置 + fixtures          │
│  └── Makefile               # Verilator 编译 + 测试执行        │
└──────────────────────────────────────────────────────────────┘
```

### 8.2 Red-Green-Refactor 循环描述（每个测试用例）

以 `pcs_64b66b_enc` 的 T-ENC-001（D0.0 数据块编码）为例：

```
┌────────────────────────────────────────────────────────────────┐
│                    TDD Cycle: T-ENC-001                         │
│                                                                 │
│  ┌─ RED Phase ──────────────────────────────────────────────┐  │
│  │                                                           │  │
│  │  1. 编写 test_enc.py:                                     │  │
│  │     def test_d00_data_block(dut):                         │  │
│  │         """T-ENC-001: 纯数据块 D0.0 编码"""               │  │
│  │         # 输入: 8 字节纯数据 (XGMII ctrl=0x00)             │  │
│  │         xgmii_data = 0x0102030405060708                   │  │
│  │         xgmii_ctrl = 0x00                                 │  │
│  │         # 发送到 DUT                                       │  │
│  │         yield send_xgmii_frame(dut, xgmii_data, xgmii_ctrl)│  │
│  │         # 期望输出: SH=01, Block Type=0x1E                  │  │
│  │         result = yield read_66b_block(dut)                │  │
│  │         assert (result >> 64) & 0x3 == 0x1  # SH=01      │  │
│  │         assert (result >> 56) & 0xFF == 0x1E # Type=0x1E │  │
│  │                                                           │  │
│  │  2. 运行测试 → **FAIL** (RTL 尚未实现)                     │  │
│  │                                                           │  │
│  └───────────────────────────────────────────────────────────┘  │
│                           │                                      │
│                           ▼                                      │
│  ┌─ GREEN Phase ────────────────────────────────────────────┐  │
│  │                                                           │  │
│  │  3. 编写 pcs_64b66b_enc.sv 最小实现:                       │  │
│  │     always_comb begin                                     │  │
│  │       if (xgmii_txc_i == 8'h00) begin                     │  │
│  │         block_type = 6'h1E;  // D0.0                      │  │
│  │         tx_block[65:64] = 2'b01; // SH=01                 │  │
│  │         tx_block[63:56] = 6'h1E;                          │  │
│  │         tx_block[55:0] = xgmii_txd_i[55:0];               │  │
│  │       end                                                 │  │
│  │     end                                                   │  │
│  │                                                           │  │
│  │  4. 运行测试 → **PASS**                                    │  │
│  │                                                           │  │
│  └───────────────────────────────────────────────────────────┘  │
│                           │                                      │
│                           ▼                                      │
│  ┌─ REFACTOR Phase ─────────────────────────────────────────┐  │
│  │                                                           │  │
│  │  5. 重构: 添加流水线寄存器、优化关键路径                    │  │
│  │  6. 添加 SVA 断言:                                        │  │
│  │     assert property (@(posedge clk)                      │  │
│  │       (xgmii_txc_i == 0) |-> (tx_block[65:64] == 2'b01));│  │
│  │  7. 回归全部测试 → **ALL PASS**                            │  │
│  │                                                           │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                 │
│  时间预算: RED (15 min) + GREEN (45 min) + REFACTOR (30 min)    │
│           = 1.5 hours / test case                                │
└────────────────────────────────────────────────────────────────┘
```

### 8.3 pytest 测试执行示例

```python
# conftest.py — 共享 fixtures
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles

@cocotb.test()
async def test_d00_data_block(dut):
    """T-ENC-001: D0.0 纯数据块编码"""
    # RED: 设置时钟
    cocotb.start_soon(Clock(dut.clk, 6.4, units="ns").start())
    await RisingEdge(dut.clk)
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 5)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)
    
    # 驱动 XGMII 输入 (纯数据，ctrl=0x00)
    dut.xgmii_txd_i.value = 0x0102030405060708
    dut.xgmii_txc_i.value = 0x00
    dut.tx_valid_i.value = 1
    
    await RisingEdge(dut.clk)
    
    # GREEN: 验证输出
    result = dut.tx_block_o.value
    assert (result >> 64) & 0x3 == 0x1, f"SH expected 01, got {(result >> 64) & 0x3:02b}"
    assert (result >> 56) & 0xFF == 0x1E, f"Block Type expected 0x1E, got {(result >> 56) & 0xFF:02X}"
```

### 8.4 测试执行策略

| 阶段 | 执行方式 | 触发条件 | 目标 |
|------|---------|---------|------|
| **本地开发** | `pytest test_enc.py -k test_d00` | 开发者手动 | 单用例 Red-Green |
| **模块回归** | `pytest test_enc.py -v` | Git commit 前 | 编码器全用例通过 |
| **CI 门禁** | `pytest tb/pcs/ -v --cov` | Git push 后 | PCS 全部测试 + 覆盖率报告 |
| **夜间回归** | `pytest tb/ -v --cov --long` | 每日午夜 | 全项目长时间稳定性测试 |

---

## 9. 附录

### 9.1 术语与缩略语

| 缩略语 | 全称 |
|--------|------|
| BFM | Bus Functional Model |
| BER | Bit Error Rate |
| CDR | Clock and Data Recovery |
| DUT | Device Under Test |
| FSM | Finite State Machine |
| IFG | Inter-Frame Gap |
| LFSR | Linear Feedback Shift Register |
| PCS | Physical Coding Sublayer |
| PMA | Physical Medium Attachment |
| SH | Sync Header |
| SVA | SystemVerilog Assertions |
| TDD | Test-Driven Development |
| XGMII | 10 Gigabit Media Independent Interface |

### 9.2 文档修订记录

| 版本 | 日期 | 修改章节 | 修改说明 | 修改人 |
|------|------|---------|---------|--------|
| V1.0 | 2026-08-07 | 全部 | 初版创建，响应 CRT-003 评审问题 | 验证工程师 |

---

> **文档版本**: V1.0  
> **编制**: 验证工程师  
> **关联评审项**: CRT-003 (TR-10G-MAC-2026-001)  
> **下次评审**: Phase 1 启动前（2026-08-18）
*（内容由AI生成，仅供参考）*
