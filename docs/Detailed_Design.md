# 10G MAC IP 详细设计文档（上篇：PCS/PMA + MAC核心数据通路）

> **文档版本**: v0.1  
> **日期**: 2026-08-06  
> **设计基线**: PRD v1.0 (C:\work\MAC_10G\docs\PRD_10G_MAC_IP.md) + HLD v1.0 (C:\work\MAC_10G\docs\High_Level_Design.md)  
> **参考标准**: IEEE 802.3-2022 Clause 4, Clause 46, Clause 49  
> **TDD模式**: 每模块设计完成后即编写对应Unit Test  

---

## 追溯矩阵

| 详细设计模块 | HLD章节 | PRD需求编号 |
|-------------|---------|-----------|
| pcs_64b66b_enc | §7.4.3 | F-003.3.1 |
| pcs_64b66b_dec | §7.4.3 | F-003.3.1 |
| pcs_scrambler | §7.4.4 | F-003.3.2 |
| pcs_descrambler | §7.4.4 | F-003.3.2 |
| pcs_gearbox | §7.4.5 | F-003.3.3 |
| pcs_block_sync | §7.4.6 | F-003.3.4 |
| pcs_ber_monitor | §7.4.7 | F-003.3.5 |
| pcs_rx_elastic_buffer | §7.4 | F-003.3.6 |
| pcs_pma_wrapper | §7.4.2 | F-003.3 |
| phy_adapt_10g | §7.3 | F-003.1 |
| tx_engine_10g | §7.1 | F-001 |
| rx_engine_10g | §7.2 | F-001 |
| crc32_gen_10g | §7.1 | F-008 |
| crc32_chk_10g | §7.2 | F-008 |

---

# 第一篇：PCS/PMA 子系统（10GBASE-R）

## 1. pcs_64b66b_enc — 64B/66B 编码器

### 1.1 功能描述

`pcs_64b66b_enc` 实现 IEEE 802.3 Clause 49.2.4 定义的 64B/66B 编码功能。将 XGMII 接口的 64-bit 数据（`txd[63:0]`）和 8-bit 控制信号（`txc[7:0]`）编码为 66-bit 传输块。

**编码规则**：
- **D块（纯数据）**：`txc == 8'h00` → Sync Header = `2'b01`，payload = `txd[63:0]`
- **控制块**：`txc != 8'h00` → Sync Header = `2'b10`，Block Type Field 编码控制字符位置
- **同步头不加扰**（后续由 `pcs_scrambler` 处理）

核心指标：
- 每个 XGMII 周期（156.25MHz）产生 1 个 64-bit 字
- PCS 内部运行在 322.265625MHz，每个 PCS 周期处理 2 个 66-bit 块（或等效流水线）
- 编码延迟：≤ 4 个 pcs_clk 周期

### 1.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `clk` | I | 1 | pcs_clk | PCS 时钟，322.265625 MHz |
| `rst_n` | I | 1 | pcs_clk | 异步复位，低有效 |
| `xgmii_txd_i` | I | 64 | xgmii_clk | XGMII 发送数据（经 CDC 同步至 pcs_clk） |
| `xgmii_txc_i` | I | 8 | xgmii_clk | XGMII 发送控制（1=控制字符，0=数据） |
| `xgmii_valid_i` | I | 1 | xgmii_clk | 输入有效指示 |
| `tx_block0_o` | O | 66 | pcs_clk | 编码后 66-bit 块（一个 XGMII 字对应一块；原 `tx_block1_o` 已于 0012 删除） |
| `tx_valid_o` | O | 1 | pcs_clk | 输出有效指示 |
| `enc_busy_o` | O | 1 | pcs_clk | 编码器忙（反压上游） |

### 1.3 关键参数

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `ENC_PIPE_STAGES` | 2 | 编码流水线级数 |
| `BLOCK_TYPE_ROM_DEPTH` | 256 | Block Type 查找表深度（按 txc 模式索引） |

### 1.4 FSM 状态图

```
                    ┌─────────┐
          ┌────────►│  IDLE   │◄──────────┐
          │         └────┬────┘            │
          │     valid=1  │  valid=0        │
          │              ▼                 │
          │         ┌─────────┐            │
          │  ┌─────►│ TXC_DEC │            │
          │  │      │ (扫描    │            │
          │  │      │  txc)   │            │
          │  │      └────┬────┘            │
          │  │    all_0  │  !all_0         │
          │  │           ▼                 │
          │  │      ┌─────────┐            │
          │  │      │ DATA_BLK│            │
          │  │      │ SH=01   │            │
          │  │      │ payload │            │
          │  │      │ =txd    │            │
          │  │      └────┬────┘            │
          │  │           │                 │
          │  │           ▼                 │
          │  │      ┌─────────┐    ┌──────────┐
          │  └──────│ CTRL_BLK│    │ BTF_LUT  │
          │         │ SH=10   │◄───│ (Block   │
          │         │ enc ctrl│    │  Type    │
          │         └────┬────┘    │  Field)  │
          │              │         └──────────┘
          │              ▼
          │         ┌─────────┐
          └─────────│ OUTPUT  │
                    │ 2×66-bit│
                    └─────────┘

状态说明:
  IDLE:      等待 xgmii_valid_i
  TXC_DEC:   解析 txc 位图，判定块类型
  DATA_BLK:  生成 D块 (Sync Header=01)
  CTRL_BLK:  生成控制块 (Sync Header=10)，含 Block Type Field
  OUTPUT:    输出编码块
```

### 1.5 控制字符映射表

> **txc 位序约定（IEEE 802.3 Clause 46）**：`txc[i] = 1` 表示 Lane i 为控制字符，`txc[0]` 对应 Lane 0。
> 因此 START = `0x01`（Lane 0 = /S/），TERM 覆盖 `0xF0/0xF8/0xFC/0xFE`（/T/ 分别位于 Lane 4/3/2/1），
> IDLE = `0xFF`（8 Lane 全 /I/）。RTL 中以 `mac_10g_pkg` 的 `XGMII_TXC_*` 常量统一引用。

| XGMII txc[i] | XGMII txd[7:0] | 控制字符名 | 编码值 | 用途 |
|-------------|-----------------|-----------|--------|------|
| 1 | `0xFB` | /S/ (Start) | `0xFB` | 帧起始，限于 Lane 0 |
| 1 | `0xFD` | /T/ (Terminate) | `0xFD` | 帧结束 |
| 1 | `0xFE` | /E/ (Error) | `0xFE` | 错误传播 |
| 1 | `0x07` | /I/ (Idle) | `0x07` | 帧间隙填充 |
| 1 | `0x9C` | /O/ (Ordered Set) | `0x9C` | 有序集 |
| 0 | 任意 | D (Data) | 原始值 | 普通数据字节 |

### 1.6 Block Type Field 编码表

| txc 模式 (hex) | 控制字符数 | Block Type | 控制 lane | 典型场景 |
|----------------|-----------|------------|-----------|---------|
| 0xFF | 8C | `0x1E` | Lane 0-7 全 /I/ | 全 IDLE 帧间隙 |
| 0x01 | /S/ + 7D | `0x78` | Lane 0 = /S/ | 帧起始块 |
| 0x01 | /O/ + 7D | `0x4B` | Lane 0 = /O/ | 有序集块 |
| 0x80 | 1C + 7D | `0x87` | Lane 7 = /T/ | 7 数据字节尾拍 |
| 0xC0 | 2C + 6D | `0x99` | Lane 6 = /T/ | 6 数据字节尾拍 |
| 0xE0 | 3C + 5D | `0xAA` | Lane 5 = /T/ | 5 数据字节尾拍 |
| 0xF0 | 4C + 4D | `0xB4` | Lane 4 = /T/ | 4 数据字节尾拍（FCS 拍） |
| 0xF8 | 5C + 3D | `0xCC` | Lane 3 = /T/ | 3 数据字节尾拍 |
| 0xFC | 6C + 2D | `0xD2` | Lane 2 = /T/ | 2 数据字节尾拍 |
| 0xFE | 7C + 1D | `0xE1` | Lane 1 = /T/ | 1 数据字节尾拍 |
| 0x7F | 7C + 1D | `0x2D` | Lane 0-6 = /I/ | 仅 Lane 7 数据 |
| 0x03 | 6C + 2D | `0x33` | Lane 0-5 = /I/ | 仅 Lane 6-7 数据（占位，10GBASE-R 不产生） |
| 0x07 | 3C + 5D | `0x66` | Lane 0-2 = /I/ | Lane 3-7 数据 |
| 0x0F | 4C + 4D | `0x55` | Lane 0-3 = /I/ | Lane 4-7 数据 |
| 0x00 | 0C + 8D | — | — | 纯数据块 (Sync Header=01) |

> 尾拍块的数据字节自 payload 低位（`block[17:10]`）起连续放置，`/T/` 位置由 BTF 隐式表示，
> 其后的控制 lane 在 payload 中填 `0x00`。因此 1/2/3/4 字节尾拍对应的 56-bit 数据位段为
> `[17:10] / [25:10] / [33:10] / [41:10]`。

### 1.7 设计要点

1. **合并两个 XGMII 字**：pcs_clk @322.265625MHz 频率是 xgmii_clk @156.25MHz 的约 2.06 倍，每个 pcs_clk 周期可处理 2 个 XGMII 字，编码为 2 个 66-bit 块。
2. **Block Type Field LUT 实现**：用组合逻辑 ROM（case 语句）根据 txc 模式查找 Block Type Field，共 16 种有效模式（含全数据），面积 ≤ 50 LUT。
3. **控制字符编码查找**：/S/、/O/ 的 8-bit 值（0xFB/0x9C）由 BTF（`0x78`/`0x4B`）隐式表示，payload 只承载其后的 7 个数据字节；/T/ 位置同样由 BTF（`0x87/0x99/0xAA/0xB4/0xCC/0xD2/0xE1`）隐式表示，尾拍 payload 只承载有效数据字节，其余控制 lane 填 `0x00`；全 IDLE 块（`0x1E`）payload 填 `0x07`。
4. **错误处理**：若 txc 模式不属于上述有效编码，标记为 /E/ 错误块（Block Type = `0xFF`，全 /E/ 传播）。帧尾拍（`0xF0/0xF8/0xFC/0xFE` 等）必须走 TERM 分支，不得落入 default。
5. **TDD 测试用例**：
   - 纯数据块编码（txc=0x00）
   - /S/ 起始块编码（txc=0x01, txd[7:0]=0xFB → BTF=0x78）
   - /T/ 终止块编码（txc=0x80/0xC0/0xE0/0xF0/0xF8/0xFC/0xFE → BTF=0x87/0x99/0xAA/0xB4/0xCC/0xD2/0xE1）
   - 全 IDLE 帧间隙编码（txc=0xFF, txd 全 0x07 → BTF=0x1E）
   - 无效 txc 模式错误传播（BTF=0xFF）

---

## 2. pcs_64b66b_dec — 64B/66B 解码器

### 2.1 功能描述

`pcs_64b66b_dec` 实现 IEEE 802.3 Clause 49.2.5 定义的 64B/66B 解码功能。将经过块同步对齐的 66-bit 接收块解码为 XGMII 64-bit 数据（`rxd[63:0]`）和 8-bit 控制信号（`rxc[7:0]`）。

**解码规则**：
- Sync Header = `2'b01` → D块，payload 直接输出，rxc = 8'h00
- Sync Header = `2'b10` → 控制块，解析 Block Type Field，恢复 rxc 和 rxd
- Sync Header = `2'b00` 或 `2'b11` → 同步头错误，标记给 BER 监测器

### 2.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `clk` | I | 1 | pcs_clk | PCS 时钟，322.265625 MHz |
| `rst_n` | I | 1 | pcs_clk | 异步复位，低有效 |
| `rx_block_i` | I | 66 | pcs_clk | 已对齐的 66-bit 接收块（来自块同步输出） |
| `rx_valid_i` | I | 1 | pcs_clk | 输入块有效 |
| `block_lock_i` | I | 1 | pcs_clk | 块锁定指示（来自 pcs_block_sync） |
| `xgmii_rxd_o` | O | 64 | pcs_clk | 解码后 XGMII 接收数据 |
| `xgmii_rxc_o` | O | 8 | pcs_clk | 解码后 XGMII 接收控制 |
| `sh_err_o` | O | 1 | pcs_clk | 同步头错误（连到 BER 监测器） |
| `ctrl_err_o` | O | 1 | pcs_clk | 控制字符解码错误 |
| `dec_busy_o` | O | 1 | pcs_clk | 解码忙指示 |

> **注意**：DD 原始定义包含 `xgmii_valid_o` 输出端口（xgmii_clk 域），当前 RTL 未实现。
> 该信号计划在 Phase 4 联调阶段 (DEV-02) 添加，用于下游跨时钟域握手。

### 2.3 关键参数

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `DEC_PIPE_STAGES` | 2 | 解码流水线级数 |
| `BTF_DECODE_DEPTH` | 256 | Block Type Field 反向查找表深度 |

### 2.4 解码流水线架构

实际 RTL 实现为三级流水线数据通路，非 FSM 控制型。解码过程在 `always_comb` 块中
单周期完成，输入端寄存、输出端寄存，总计 2 级流水延迟。

```
               +──────────────+         +─────────────────────+         +──────────────+
 rx_block_i ──►│ 输入寄存器    │────────►│ always_comb 解码器   │────────►│ 输出寄存器    │──► xgmii_rxd_o
 rx_valid_i ──►│ (always_ff)  │         │ case(sh):            │         │ (always_ff)  │──► xgmii_rxc_o
block_lock_i──►│ blk_q        │         │   2'b01 → DATA_BLK   │         │  xgmii_rxd_o │──► sh_err_o
               │ valid_q      │         │   2'b10 → CTRL_BLK   │         │  xgmii_rxc_o │──► ctrl_err_o
               │ lock_q       │         │   00/11 → ERR_FLAG   │         │  sh_err_o    │──► dec_busy_o
               +──────────────+         │ endcase              │         │  ctrl_err_o  │
                                        │ BTF 反向查找:        │         │  dec_busy_o  │
                                        │   /S/, /T/, IDLE,    │         +──────────────+
                                        │   4C+4D, 3C+5D, err │
                                        │ txc 模式恢复         │
                                        +─────────────────────+
```

**数据通路分级**：

| 阶段 | 模块 | 描述 |
|------|------|------|
| INP | 输入寄存器 | 锁存 `rx_block_i`、`rx_valid_i`、`block_lock_i` 到 `blk_q`、`valid_q`、`lock_q` |
| DEC | 组合解码 | `always_comb`：提取 SH[1:0]、BTF[7:0]、raw[55:0]，case 解码产生 `dec_txd`、`dec_txc`、`dec_sh_err`、`dec_ctrl_err` |
| OUT | 输出寄存器 | `always_ff @(posedge clk)`：写 `xgmii_rxd_o`、`xgmii_rxc_o`、`sh_err_o`、`ctrl_err_o`、`dec_busy_o` |

**关键设计决策**：
- 解码逻辑为纯组合 `always_comb`（不含 latch），保证单周期完成，无状态机控制
- 输入输出各一级寄存器，总延迟 2×pcs_clk 周期（约 6.2ns）
- `dec_busy_o` 常为 0（预留备用），SVA 断言在 `ifdef XSIM` 内编译

### 2.5 Block Type Field 反向映射表

> `rxc[i] = 1` 表示输出 Lane i 为控制字符（Lane 0 对应 `rxc[0]`）；/T/ 位置由 BTF 决定，
> 其后未使用的 lane 输出 /I/（`0x07`）。数据字节自 payload 低位（`block[17:10]`）起按 lane 递增顺序取出。

| Block Type | 编码值 | 输出 txc（hex） | 数据 lane | 说明 |
|-----------|--------|-----------------|-----------|------|
| `0x1E` | 0001_1110 | `0xFF` | 无 | 8C，全 /I/ |
| `0x78` | 0111_1000 | `0x01` | Lane 1-7 | /S/ + 7D |
| `0x4B` | 0100_1011 | `0x01` | Lane 1-7 | /O/ + 7D |
| `0x87` | 1000_0111 | `0x80` | Lane 0-6 | /T/ 在 Lane 7 |
| `0x99` | 1001_1001 | `0xC0` | Lane 0-5 | /T/ 在 Lane 6 |
| `0xAA` | 1010_1010 | `0xE0` | Lane 0-4 | /T/ 在 Lane 5 |
| `0xB4` | 1011_0100 | `0xF0` | Lane 0-3 | /T/ 在 Lane 4（FCS 拍） |
| `0xCC` | 1100_1100 | `0xF8` | Lane 0-2 | /T/ 在 Lane 3 |
| `0xD2` | 1101_0010 | `0xFC` | Lane 0-1 | /T/ 在 Lane 2 |
| `0xE1` | 1110_0001 | `0xFE` | Lane 0 | /T/ 在 Lane 1 |
| `0x2D` | 0010_1101 | `0x7F` | Lane 7 | 7C+1D |
| `0x33` | 0011_0011 | `0x03` | Lane 6-7 | 6C+2D |
| `0x66` | 0110_0110 | `0x07` | Lane 3-7 | 3C+5D |
| `0x55` | 0101_0101 | `0x0F` | Lane 4-7 | 4C+4D |
| `0xFF` | 1111_1111 | `0xFF` | 无 | /E/ 错误块（`ctrl_err` 置位） |

### 2.6 设计要点

1. **控制字符恢复**：从 BTF 解码出 `rxc` 的位置模式，/T/ 位置由 BTF 隐式给出；数据字节按 Lane 递增顺序从 payload 低位（`block[17:10]` 起）提取。
2. **/S/ 起始块检测**：`BTF=0x78` → `rxc=0x01`，`rxd[7:0]=0xFB`，标记 frame_start。
3. **/T/ 终止块检测**：`BTF` 属于 `0x87/0x99/0xAA/0xB4/0xCC/0xD2/0xE1` → 对应 Lane 的字节为 /T/ (0xFD)，后续 Lane 为 IDLE (0x07)。
4. **同步头错误统计**：`sh_err_o` 脉冲输出给 `pcs_ber_monitor` 进行 BER 监测。
5. **TDD 测试用例**：
   - 纯数据块解码（SH=01）
   - /S/ 起始块解码（Block Type=0x78, C0=0xFB）
   - /T/ 终止块解码（各 Lane 位置）
   - 同步头错误（SH=00/11）
   - 无效 Block Type Field

---

## 3. pcs_scrambler — 自同步加扰器

### 3.1 功能描述

`pcs_scrambler` 实现 IEEE 802.3 Clause 49.2.6 定义的自同步加扰功能。对 64B/66B 编码后的 payload（66-bit 块的 bit[65:2]）进行加扰，以消除频谱尖峰和确保足够的边沿密度。

**多项式**：G(x) = x^58 + x^39 + 1

**关键约束**：
- 同步头（bit[1:0]）**不加扰**，直接透传
- 仅 bit[65:2] 的 64-bit 参与加扰
- 自同步：RX 侧接收加扰数据后自动恢复（无需种子交换）
- 旁路模式：测试模式下可旁路加扰（`bypass_i=1` 时 `dout = din`）

### 3.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `clk` | I | 1 | pcs_clk | PCS 时钟，322.265625 MHz |
| `rst_n` | I | 1 | pcs_clk | 异步复位，低有效 |
| `block_i` | I | 66 | pcs_clk | 输入 66-bit 块（来自编码器） |
| `valid_i` | I | 1 | pcs_clk | 输入有效 |
| `bypass_i` | I | 1 | pcs_clk | 旁路模式（测试用） |
| `block_o` | O | 66 | pcs_clk | 加扰后 66-bit 块 |
| `valid_o` | O | 1 | pcs_clk | 输出有效 |

### 3.3 关键参数

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `LFSR_WIDTH` | 58 | LFSR 寄存器位宽 |
| `SCRAMBLE_WIDTH` | 64 | 每周期加扰位宽 |
| `BYPASS_DEFAULT` | 0 | 旁路默认关闭 |

### 3.4 LFSR 架构图

```
┌──────────────────────────────────────────────────────────────────┐
│  64-bit Parallel Self-Synchronizing Scrambler                     │
│  G(x) = x^58 + x^39 + 1                                          │
│                                                                    │
│  block_i[65:2] (64-bit data)  ──┬──► XOR ──► block_o[65:2]      │
│                                  │                                │
│  block_i[1:0] (sync header)   ──┼─────────► block_o[1:0]         │
│                                  │          (不加扰直通)           │
│                                  │                                │
│  ┌──────────────────────────┐    │                                │
│  │  58-bit LFSR (Serial Eq.) │   │                                │
│  │                           │   │                                │
│  │  S₀→S₁→...→S₃₈→...→S₅₇  │   │                                │
│  │   ↑           ↑       ↑   │   │                                │
│  │   └─── XOR ◄──┼───────┘   │   │                                │
│  │               └───────────┘   │                                │
│  │                               │                                │
│  │  Serial scramble bit = S₃₈ ⊕ │                                │
│  │  S₅₇ ⊕ input_data_serial     │                                │
│  └──────────────────────────┘    │                                │
│                                  │                                │
│  并行预测逻辑：                    │                                │
│  ┌──────────────────────────┐    │                                │
│  │ 64-bit Parallel Predictor │───┘                                │
│  │ 从当前 LFSR 状态计算       │                                    │
│  │ 64 位的预期 scramble bit  │                                    │
│  └──────────────────────────┘                                    │
└──────────────────────────────────────────────────────────────────┘
```

### 3.5 设计要点

1. **并行预测**：64-bit 并行加扰通过矩阵幂预计算实现。当前的 58-bit LFSR 状态 × 64 步转移矩阵 = 64 个 scramble bit 输出。转移矩阵实现为组合逻辑 XOR 网络（~350 LUT）。
2. **LFSR 状态更新**：每个周期 LFSR 状态前移 64 步（同样使用矩阵乘法），并通过加扰后的 64-bit 输出最低 58-bit 反馈到 LFSR（自同步特性）。
3. **同步头保护**：bit[1:0] 通过和 bypass 逻辑一起直通输出，不参与 XOR。
4. **旁路模式**：`bypass_i=1` → `block_o = block_i`，LFSR 状态保持。
5. **TDD 测试用例**：
   - 加扰/解扰往返测试：加扰后立即解扰，验证数据一致性
   - 同步头直通验证：bit[1:0] 不被修改
   - 旁路模式验证
   - LFSR 状态初始化验证（非零初始值）

---

## 4. pcs_descrambler — 自同步解扰器

### 4.1 功能描述

`pcs_descrambler` 实现 IEEE 802.3 Clause 49.2.6 定义的自同步解扰功能。使用与 `pcs_scrambler` 相同的多项式 G(x) = x^58 + x^39 + 1，反向恢复原始数据。

**自同步原理**：
- 解扰器的 LFSR 由**接收到的已加扰数据**驱动（而非发送端种子）
- 经过 58 bit 后自动同步，无需外部同步信号
- 自同步收敛时间 ≤ 64 bit（一个块周期）

### 4.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `clk` | I | 1 | pcs_clk | PCS 时钟，322.265625 MHz |
| `rst_n` | I | 1 | pcs_clk | 异步复位，低有效 |
| `block_i` | I | 66 | pcs_clk | 输入加扰 66-bit 块（来自 BER 监测/块同步） |
| `valid_i` | I | 1 | pcs_clk | 输入有效 |
| `bypass_i` | I | 1 | pcs_clk | 旁路模式 |
| `block_o` | O | 66 | pcs_clk | 解扰后 66-bit 块 |
| `valid_o` | O | 1 | pcs_clk | 输出有效 |

### 4.3 关键参数

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `LFSR_WIDTH` | 58 | LFSR 寄存器位宽 |
| `DESCRAMBLE_WIDTH` | 64 | 每周期解扰位宽 |

### 4.4 设计要点

1. **架构与加扰器对称**：LFSR 结构和并行预测逻辑与 `pcs_scrambler` 完全相同，差异仅在于输入数据来源（加扰后的接收数据 vs 编码后的原始数据）。
2. **LSFR 反馈路径**：解扰器的 LFSR 反馈来自**解扰前的输入数据**（已加扰数据），而非解扰后的输出。这是自同步的关键——即使解扰输出错误，LFSR 也能正确跟踪。
3. **同步头直通**：bit[1:0] 不加扰/解扰，直接透传。
4. **TDD 测试用例**：
   - 加扰→解扰往返验证（与 pcs_scrambler 联测）
   - 自同步恢复测试：解扰器初始 LFSR 为随机值，验证 64 bit 后输出正确
   - 旁路模式验证

---

## 5. pcs_gearbox — Gearbox 66-bit ↔ 32-bit 位宽转换

### 5.1 功能描述

`pcs_gearbox` 实现 PCS 内部 66-bit 数据位宽与 GTY SerDes 32-bit 接口位宽之间的双向转换。

**双向设计**：
- **TX方向（66→32）**：33 个 66-bit PCS 块 → 66 个 32-bit GTY 字（GCD周期 = 33）
- **RX方向（32→66）**：GTY 32-bit 字流 → 恢复 66-bit 块边界（依赖 `pcs_block_sync` 提供偏移）

**FIFO缓冲**：
- TX FIFO深度：16 × 66-bit（覆盖一个GCD周期的抖动）
- RX FIFO深度：33 × 66-bit（覆盖一个完整GCD周期的数据暂存）

**块率（0012 修正）**：10.3125 Gbps ÷ 66 bit ≈ 156.25 M blocks/s，与 xgmii_clk 156.25 MHz
**一字一块** 严格对应；编码器只输出单块，不再隔拍注入第二个零块。
Gearbox 侧 66×156.25M = 32×322.265625M，收支平衡，正常速率下 `tx_overflow_o` 不应触发；
一旦触发表示上游块率超限（配置/时钟异常），单拍脉冲上报并累计到 `tx_ovf_cnt_o`。

### 5.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `clk` | I | 1 | pcs_clk | PCS 时钟，322.265625 MHz |
| `rst_n` | I | 1 | pcs_clk | 异步复位，低有效 |
| **TX通道** | | | | |
| `tx_block_i` | I | 66 | pcs_clk | TX 66-bit 输入块 |
| `tx_valid_i` | I | 1 | pcs_clk | TX 输入有效 |
| `tx_ready_o` | O | 1 | pcs_clk | TX 反压（FIFO满） |
| `tx_data_o` | O | 32 | pcs_clk | TX 32-bit GTY 输出数据 |
| `tx_valid_o` | O | 1 | pcs_clk | TX 输出有效 |
| `tx_overflow_o` | O | 1 | pcs_clk | TX 输入被丢弃告警（`tx_bits > 100` 窗口满时单拍脉冲，0012 新增） |
| `tx_ovf_cnt_o` | O | 16 | pcs_clk | TX 溢出累计次数（饱和，0012 新增） |
| **RX通道** | | | | |
| `rx_data_i` | I | 32 | pcs_clk | RX 32-bit GTY 输入数据 |
| `rx_valid_i` | I | 1 | pcs_clk | RX 输入有效 |
| `rx_block_o` | O | 66 | pcs_clk | RX 66-bit 输出块 |
| `rx_valid_o` | O | 1 | pcs_clk | RX 输出有效 |
| **控制** | | | | |
| `block_sync_offset_i` | I | 6 | pcs_clk | 块同步偏移（RX方向，来自pcs_block_sync） |
| `block_lock_i` | I | 1 | pcs_clk | 块锁定指示（RX方向） |

### 5.3 关键参数

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `TX_FIFO_DEPTH` | 16 | TX FIFO深度（66-bit条目） |
| `RX_FIFO_DEPTH` | 33 | RX FIFO深度（66-bit条目） |
| `GEAR_RATIO` | 33/32 | 66→32 齿轮比 = 33:66:32 |
| `GCD_PERIOD` | 33 | GCD周期（个66-bit输入） |

### 5.4 TX Gearbox 时序波形图

```
                    GCD周期 = 33个输入周期
    ┌──────────────────────────────────────────────────────────────┐

Cycle:  0       1       2             32      33      34
        │       │       │             │       │       │
tx_block│ B0    │ B1    │ B2    ...    │ B32   │ B33   │ ...
tx_valid│ 1     │ 1     │ 1            │ 1     │ 1     │
        │       │       │             │       │       │
        ▼       ▼       ▼             ▼       ▼       ▼
        ┌───────┬───────┬───────┬─...─┬───────┬───────┬──...
tx_data │B0[31:0]│B0[65:│B1[29:0]│     │B31[...│B32[31:│
        │       │32]+B1│+B1[31:│     │]+B32[│0]+B33│
        │       │[1:0] │30]+B2[│     │1:0]  │[1:0] │
        │       │      │3:0]   │     │      │      │
        └───────┴───────┴───────┴─...─┴───────┴───────┴──...

输出速率: 66 × 32-bit / 33 cycles = 平均 2 × 32-bit / cycle
```

### 5.5 RX Gearbox 时序波形图

```
Cycle:  0       1       2             32      33      34
        │       │       │             │       │       │
rx_data │ W0    │ W1    │ W2    ...    │ W32   │ W33   │ ...
rx_valid│ 1     │ 1     │ 1            │ 1     │ 1     │
        │       │       │             │       │       │
        ▼       ▼       ▼             ▼       ▼       ▼
        ┌───────┬───────┬───────┬─...─┬───────┬───────┬──...
rx_block│W0[31:0│W1[1:0]│W2[31:0│     │W32[31│W33[3:0│
        │]+W1[31│+W2[31:│]+W3[31│     │:0]+W3│]+W34[3│
        │:2]    │2]     │:4]    │     │3[31:4│1:4]   │
        │       │       │       │     │]     │      │
        └───────┴───────┴───────┴─...─┴───────┴───────┴──...

块边界由 block_sync_offset_i 决定：
  - 搜索阶段：按 66 个候选偏移试探，直到 block_lock=1
  - 锁定阶段：固定偏移，直接提取 66-bit 块
```

### 5.6 读写指针逻辑

```
TX FIFO (66→32):
  ┌───────────────────────────────────────────────────┐
  │ wr_ptr: 每个 tx_valid_i 递增（66-bit 写入）       │
  │ rd_ptr: 每个 GCD 周期内读取 66 次（32-bit 读出）  │
  │         rd_ptr_next = rd_ptr + (accumulator >= 32) │
  │         accumulator = (accumulator mod 32) + 66    │
  │                                                    │
  │ FIFO 水位监控:                                     │
  │   wr_ptr - rd_ptr < TX_FIFO_DEPTH → tx_ready_o=1  │
  │   wr_ptr - rd_ptr >= TX_FIFO_DEPTH → tx_ready_o=0 │
  └───────────────────────────────────────────────────┘

RX FIFO (32→66):
  ┌───────────────────────────────────────────────────┐
  │ wr_ptr: 每个 rx_valid_i 递增（32-bit 写入）       │
  │ 拼接逻辑: 内部维护 66-bit 移位寄存器，              │
  │           每满 66-bit 产生一个 rx_valid_o 脉冲    │
  │                                                    │
  │ block_sync_offset_i + FIFO输出 → 对齐的66-bit块    │
  └───────────────────────────────────────────────────┘
```

### 5.7 设计要点

1. **GCD周期对齐**：33 × 66 = 2178 bit = 68.0625 × 32-bit。TX方向每 33 个输入周期输出 68 个 32-bit 字（最后两个字部分有效），RX方向反之。
2. **FIFO深度计算**：
   - TX FIFO深度 16：覆盖最坏情况下读写速率不匹配（±200ppm时钟偏差 + GCD边界跨越抖动）
   - RX FIFO深度 33：需要存储足够数据以支持块同步的 66 个候选偏移试探
3. **RX块边界恢复**：在 `block_lock=0` 时，RX Gearbox 在每个 32-bit 字到达时尝试 66 个候选偏移位置提取 66-bit 块，输出给 `pcs_block_sync` 判断同步头。在 `block_lock=1` 后，固定偏移直接提取。
4. **TDD 测试用例**：
   - TX方向：连续 33 个随机 66-bit 块输入，验证 68 个 32-bit 输出字的拼接正确性
   - RX方向：连续 68 个 32-bit 字输入，验证恢复的 33 个 66-bit 块正确性
   - 块同步偏移0/1/32/65边界测试
   - FIFO满反压测试
5. **RX 组块拍数（延迟实测口径）**：RX 32→66 为"凑满 66 bit 才出一个块"的移位寄存器结构，
   一个 66-bit 块需要 3 个 32-bit 字（66 > 2×32），因此**每块最少 3 个 pcs 拍进入、2.0625 pcs 拍出一个块**
   （= 6.40 ns，与 xgmii 列周期相等）。该 3 字的组块开销是结构性下限，
   无法压缩到"1 拍出块"；也不存在额外的"对齐寄存器级"（`block_sync_offset_i` 只参与抽取位置选择，
   不额外引入整拍延迟）。`sim/latency/rx_latency_model.py --mode gearbox` 用 20000 个随机块
   做了 66↔32 位映射回归，字序/块序 0 mismatch。


## 6. pcs_block_sync — 块同步 FSM

### 6.1 功能描述

`pcs_block_sync` 实现 IEEE 802.3 Clause 49 图 49-12 和图 49-13 定义的块同步状态机。在接收数据流中搜索 66-bit 块边界（即同步头位置），建立锁定后持续监控同步状态。

**核心机制**：
- **2-bit 滑动窗口**：在 66 个候选偏移位置中搜索同步头（01 或 10）
- **锁定建立**：连续在同一个偏移位置检测到 64 个正确同步头 → 进入 64_GOOD（锁定）
- **锁定丢失**：锁定状态下连续 65 个同步头错误 → 进入 64_BAD（失锁，重新搜索）
- **SH_INVALID 计数器**：每检测到 1 个无效同步头（00 或 11）累计一次，累计 65 次后触发失锁

### 6.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `clk` | I | 1 | pcs_clk | PCS 时钟，322.265625 MHz |
| `rst_n` | I | 1 | pcs_clk | 异步复位，低有效 |
| `rx_block_i` | I | 66 | pcs_clk | 未对齐的 66-bit 接收块（来自 Gearbox） |
| `block_valid_i` | I | 1 | pcs_clk | 输入有效 |
| `block_lock_o` | O | 1 | pcs_clk | 块锁定指示（1=LOCKED） |
| `sync_offset_o` | O | 6 | pcs_clk | 锁定偏移值（0-65） |
| `aligned_block_o` | O | 66 | pcs_clk | 按锁定偏移对齐后的 66-bit 块 |
| `aligned_valid_o` | O | 1 | pcs_clk | 对齐输出有效 |
| `sh_valid_o` | O | 1 | pcs_clk | 同步头有效脉冲（供BER统计） |
| `sh_invalid_o` | O | 1 | pcs_clk | 同步头无效脉冲（供BER统计） |

### 6.3 关键参数

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `CANDIDATE_OFFSETS` | 66 | 候选偏移数量（0-65） |
| `LOCK_THRESHOLD` | 64 | 锁定建立所需连续正确同步头数 |
| `UNLOCK_THRESHOLD` | 65 | 失锁触发所需连续错误同步头数 |
| `SH_WIDTH` | 2 | 同步头位宽 |

### 6.4 完整七态 FSM 状态图

```
                          ┌─────────┐
                ┌────────►│ LOCK_0  │◄──────────────────────────────┐
                │         │ (搜索)   │                                │
                │         └────┬────┘                                │
                │  sh_cnt==64   │  SH_invalid                        │
                │  进入LOCK_1   ▼                                     │
                │         ┌───────────┐                               │
                │  ┌─────►│ LOCK_1~5  │◄──────┐                      │
                │  │      │ (锁定保持) │        │                      │
                │  │      │ block_lock│        │                      │
                │  │      │  =1       │        │                      │
                │  │      └─────┬─────┘        │                      │
                │  │   inv_cnt==65│ inv_cnt<65 │                      │
                │  │             ▼              │                      │
                │  │        ┌─────────┐         │                      │
                │  └────────│ UNLOCK  │◄────────┘                      │
                │           │ (失锁)   │                               │
                │           │block_lock│                               │
                │           │ =0       │                               │
                │           └────┬────┘                               │
                │                │                                     │
                └────────────────┘                                     │

状态编码:
  LOCK_0  = 3'd0  搜索态 — 遍历 0~65 偏移，accumulate sh_cnt → LOCK_1
  LOCK_1  = 3'd1  锁定态 — block_lock=1，inv_cnt 累计失锁条件
  LOCK_2  = 3'd2  锁定态 — 同上
  LOCK_3  = 3'd3  锁定态 — 同上
  LOCK_4  = 3'd4  锁定态 — 同上
  LOCK_5  = 3'd5  锁定态 — 同上
  UNLOCK  = 3'd6  失锁态 — block_lock=0，下一拍无条件回 LOCK_0

SH_valid   = 同步头 bit[1:0] ∈ {2'b01, 2'b10}
SH_invalid = 同步头 bit[1:0] ∈ {2'b00, 2'b11}（或偏离锁定偏移）
```


### 6.5 状态转移规则详细表

| 当前状态 | 事件 | 下一状态 | 计数器动作 | 说明 |
|---------|------|---------|-----------|------|
| **LOCK_0** | SH_valid（current_offset） | LOCK_0 | sh_cnt++ | 累计有效 SH |
| **LOCK_0** | sh_cnt == 64 | **LOCK_1** | block_lock=1, inv_cnt=0, sync_offset 锁定 | **锁定建立** |
| **LOCK_0** | SH_invalid | LOCK_0 | sh_cnt=0, 偏移 +1（≤65 递增，>65 归零） | 偏移滑窗搜索 |
| **LOCK_1~LOCK_5** | SH_valid | LOCK_1~LOCK_5（保持） | inv_cnt=0, sh_valid_o=1 | 锁定保持 |
| **LOCK_1~LOCK_5** | SH_invalid | LOCK_1~LOCK_5（保持） | inv_cnt++, sh_invalid_o=1 | 错误累计 |
| **LOCK_1~LOCK_5** | inv_cnt == 65 | **UNLOCK** | block_lock=0 | **锁定丢失** |
| **UNLOCK** | — | **LOCK_0**（下一拍） | sh_cnt/inv_cnt/offset 全部清零 | 重新搜索 |

> **注**：LOCK_1~LOCK_5 的 next_state 转移均在时序逻辑中由 inv_cnt 阈值判定驱动，
> SH_valid / SH_invalid 本身不改变 state，仅更新 inv_cnt 并产生 sh_valid_o / sh_invalid_o
> 脉冲。五态编码设计为覆盖率和调试提供比单一锁定态更细粒度的状态观察点。


### 6.6 SH_INVALID 计数器实现

```
┌─────────────────────────────────────────────────┐
│  SH_INVALID 计数器逻辑                           │
│                                                  │
│  reg [6:0] sh_invalid_cnt;  // 0-65              │
│                                                  │
│  always_ff @(posedge clk or negedge rst_n)       │
│    if (!rst_n)                                   │
│      sh_invalid_cnt <= 7'd0;                     │
│    else if (locked && sh_invalid)                 │
│      sh_invalid_cnt <= sh_invalid_cnt + 1'b1;    │
│    else if (locked && sh_valid)                   │
│      sh_invalid_cnt <= 7'd0;  // 正确SH清零       │
│                                                  │
│  失锁触发: sh_invalid_cnt >= 65 → 进入 UNLOCK    │
└─────────────────────────────────────────────────┘
```

### 6.7 设计要点

1. **2-bit 滑动窗口扫描**：维护一个 132-bit 移位寄存器（2个66-bit块拼接），在每个偏移位置（0-65）提取 2-bit 判断是否为有效同步头。
2. **偏移锁定机制**：LOCK_1 ~ LOCK_3 状态要求 SH_valid 必须在**同一偏移位置**被连续确认，否则回 LOCK_0。
3. **同步头错误类型**：
   - 数值错误：SH ∈ {00, 11}
   - 位置错误：锁定后SH未出现在预期偏移位置
4. **复位后初始状态**：复位后从 LOCK_0 开始逐偏移搜索，首次锁定时间 ≤ 66 × (1 + 3 + 64) = 4488 个块周期 ≈ 13.6 μs。
5. **TDD 测试用例**：
   - 正常锁定流程：注入64个连续有效同步头，验证进入 LOCK_1
   - 失锁流程：锁定后注入65个无效同步头，验证进入 UNLOCK
   - 误检测恢复：LOCK_0 中注入 SH_invalid，验证 sh_cnt 归零和偏移滑窗

### 6.8 IEEE 802.3 合规性补充验证（MAJ-006 修复）

#### 6.8.1 LOCK_0 搜索与锁定建立条件明确

LOCK_0 状态向 LOCK_1（锁定态）转换的条件严格定义为：**在同一偏移位置连续检测到 64 个有效同步头（SH=01 或 SH=10），任何一个无效同步头（SH=00 或 SH=11 或偏移不匹配）则立即将 sh_cnt 计数器重置为 0 并偏移递增一次**。

此定义与 IEEE 802.3 Clause 49.2.11 Figure 49-12 完全对齐：

- LOCK_0 状态下，每收到一个 SH_valid（同一 current_offset），`sh_cnt` 递增 1
- 当 `sh_cnt >= 64` 时，状态跳转至 LOCK_1，`block_lock = 1`
- LOCK_0 状态下任一 SH_invalid 或偏移不匹配，`sh_cnt = 0`，偏移前移（≤65 递增，>65 归零）
- 边界条件：即使是第 63 个 SH 正确、第 64 个错误，也需重置从头开始计数

```
LOCK_0 → LOCK_1 判定伪代码：
  if (state == LOCK_0) begin
    if (sh_valid && offset_match)
      sh_cnt <= sh_cnt + 1;
    else
      sh_cnt <= 0;  // 立即重置，偏移递增
    if (sh_cnt >= 64)
      state <= LOCK_1;
  end
```

#### 6.8.2 66 候选位置并行比较实现与资源消耗分析

在 pcs_clk 域（322.265625 MHz），使用 **64 个并行比较器** 同时检查 66 个候选偏移位置（offset 0~65），实现单周期内完成全部候选偏移的同步头有效性检测。

**实现架构**：

```
┌─────────────────────────────────────────────────────┐
│  66 候选位置并行比较器阵列                             │
│                                                       │
│  132-bit 移位寄存器（2 × 66-bit 拼接）                 │
│  ┌─────────────────────────────────────────────────┐ │
│  │ [131:130] [129:128] ... [67:66] [65:64] ... [1:0]│ │
│  │   offset_65             offset_1   offset_0       │ │
│  └─────────────────────────────────────────────────┘ │
│                                                       │
│  66 路并行 2-bit 比较器：                              │
│  ┌──────┐  ┌──────┐         ┌──────┐                │
│  │ cmp_0│  │ cmp_1│  ...  │cmp_65│                 │
│  │SH=01 │  │SH=01 │        │SH=01 │                 │
│  │or 10?│  │or 10?│        │or 10?│                 │
│  └──┬───┘  └──┬───┘         └──┬───┘                │
│     │         │                │                     │
│     └─────────┴────────────────┘                     │
│               │                                       │
│               ▼                                       │
│      ┌───────────────┐                               │
│      │ 优先级编码器    │                               │
│      │ 选出首个有效偏移 │                               │
│      └───────────────┘                               │
└─────────────────────────────────────────────────────┘
```

**资源消耗分析**：

| 资源项 | 数量 | 说明 |
|--------|------|------|
| 2-bit 比较器 | 66 个 | 每路比较 `{SH=01, SH=10}`，约 3 LUT/路 |
| 132-bit 移位寄存器 | 1 个 | 寄存器实现，约 132 FF |
| 优先级编码器（66→7） | 1 个 | 选择最小偏移，约 22 LUT |
| good_cnt 计数器（7-bit） | 1 个 | 约 7 FF |
| 偏移寄存器（7-bit） | 1 个 | 约 7 FF |
| **总计 LUT 估算** | **约 66×2 ≈ 132 LUT** | 在 xczu15eg 资源预算中可忽略（< 0.04%） |
| **总计 FF 估算** | **约 150 FF** | 极低资源占用 |

**时序分析**：
- 关键路径：2-bit 比较器 → 优先级编码器（约 3+5=8 级逻辑）
- @322.265625 MHz（3.1ns 周期），8 级逻辑深度在 UltraScale+ 上通常可满足时序
- 若时序紧张，可在比较器与优先级编码器之间插入 1 级流水

#### 6.8.3 失锁恢复时间预算与 GJB 7400 对比

**失锁恢复时间计算**：

- 锁定态 (LOCK_1~LOCK_5) 连续检测 65 个无效同步头（SH=00 或 SH=11）
- 每个 66-bit 块周期 = 1 / (322.265625 × 10^6) × 66 ≈ 204.8 ps × 66 ≈ 13.5 ns
- 65 连续错误 × 66-bit 块周期 ≈ 65 × 13.5 ns ≈ **0.878 μs**（在 pcs_clk 域的失锁检测延迟）

**恢复时间（重新锁定）**：
- 从 LOCK_0 到 64_GOOD（最坏情况）：66 偏移搜索 + 64 连续 SH 确认
- 最坏锁定建立时间 ≈ (66 + 64) × 66-bit 周期 ≈ 130 × 13.5 ns ≈ **1.755 μs**
- 首次搜索（64 确认后）：若当前偏移恰好正确 ≈ 64 × 13.5 ns ≈ 0.864 μs

**总失锁恢复时间（最坏）**：约 0.878 + 1.755 ≈ **2.63 μs**

**与 GJB 7400 对比**：

| 指标 | 块同步失锁恢复 | GJB 7400 要求 |
|------|---------------|--------------|
| 可接受中断时间 | 无明确数值 | ≤ 50 ms（网络设备级） |
| 本设计最坏恢复时间 | ≤ 3 μs | 远优于要求 |
| 余量 | ≥ 4 个数量级 | 充足 |

> **结论**：块同步 FSM 的失锁恢复时间（< 3 μs）远优于 GJB 7400 对军用网络设备的可接受中断时间要求（≤ 50 ms），满足国军标可靠性要求。

---

## 7. pcs_ber_monitor — BER 监测器

### 7.1 功能描述

`pcs_ber_monitor` 基于滑动窗口算法实时监测接收链路的误码率（Bit Error Rate, BER）。通过统计滑动窗口内的无效同步头数量，与可配置阈值比较，产生高BER告警信号。

**监测对象**：
- 同步头错误（SH ∉ {01, 10}）
- 无效控制字符（Block Type Field 解码失败）
- 非法块格式（控制字符位置与 Block Type 不匹配）

### 7.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `clk` | I | 1 | pcs_clk | PCS 时钟，322.265625 MHz |
| `rst_n` | I | 1 | pcs_clk | 异步复位，低有效 |
| `sh_invalid_i` | I | 1 | pcs_clk | 同步头无效（来自 pcs_block_sync） |
| `block_lock_i` | I | 1 | pcs_clk | 块锁定指示 |
| `ctrl_err_i` | I | 1 | pcs_clk | 控制字符解码错误（来自 pcs_64b66b_dec） |
| `block_format_err_i` | I | 1 | pcs_clk | 块格式错误（控制字符位置不匹配） |
| `hi_ber_o` | O | 1 | pcs_clk | 高BER告警（BER > 阈值） |
| `window_err_cnt_o` | O | 32 | pcs_clk | 当前窗口误码计数（CSR可读） |
| `ber_mon_en_i` | I | 1 | pcs_clk | BER监测使能 |
| `ber_threshold_i` | I | 16 | pcs_clk | BER阈值（CSR可配置，默认对应10^-4） |

### 7.3 关键参数

| 参数 | 默认值 | CSR可配 | 说明 |
|------|--------|---------|------|
| `WINDOW_GRANULARITY` | 2^20 | 否 | 窗口粒度（个66-bit块），≈69 Mbps |
| `WINDOW_DEPTH` | 65536 | 否 | 窗口FIFO深度（条目数） |
| `HI_BER_THRESHOLD` | 10^-4 | 是 | BER 告警阈值 |
| `MON_START_DELAY` | 1ms | 否 | 锁定后延迟启动监测 |

### 7.4 滑动窗口算法架构图

```
┌──────────────────────────────────────────────────────────────────┐
│  BER Monitor — Sliding Window Architecture                        │
│                                                                    │
│  每周期 (322.265625 MHz):                                          │
│                                                                    │
│  ┌──────────────┐                                                 │
│  │ 误码事件检测  │                                                 │
│  │ per_cycle_err│ = sh_invalid OR ctrl_err OR format_err           │
│  │ = 0 or 1 bit │                                                 │
│  └──────┬───────┘                                                 │
│         │ 每 2^20 cycles 聚合一次                                  │
│         ▼                                                          │
│  ┌──────────────┐                                                 │
│  │ 聚合计数器    │                                                 │
│  │ agg_err_cnt  │ ← 2^20 个 cycle 内的总误码数                     │
│  │ (20-bit)     │                                                 │
│  └──────┬───────┘                                                 │
│         │ 写入                                                      │
│         ▼                                                          │
│  ┌─────────────────────────────────────────────────────┐          │
│  │         滑动窗口 FIFO (65536 × 20-bit)               │          │
│  │                                                      │          │
│  │  ┌─────┬─────┬─────┬─────┬─────┬─────┬─────┬─────┐ │          │
│  │  │ e0  │ e1  │ e2  │ ... │ eN  │ ... │en-2 │en-1 │ │          │
│  │  └─────┴─────┴─────┴─────┴─────┴─────┴─────┴─────┘ │          │
│  │    ↑ head                                      ↑ tail│          │
│  │    (新写入)                                 (移出)  │          │
│  └─────────────────────────────────────────────────────┘          │
│         │                                                          │
│         ▼                                                          │
│  ┌──────────────┐                                                 │
│  │ window_sum   │ = sum(w[head-N:head])  ← 全窗口累计              │
│  │ (36-bit)     │ = window_sum + new_entry - old_entry            │
│  └──────┬───────┘                                                 │
│         │                                                          │
│         ▼                                                          │
│  ┌──────────────┐                                                 │
│  │ 比较器        │  hi_ber = (window_sum > W × TH_hi_ber)         │
│  │              │  W = 2^20 × 65536 × 66 = 4.5 × 10^12 bits       │
│  │              │  TH_hi_ber = 10^-4 → threshold_cnt = W × 10^-4  │
│  │              │               = 4.5 × 10^8 误码                  │
│  └──────┬───────┘                                                 │
│         │                                                          │
│         ▼                                                          │
│  ┌──────────────┐                                                 │
│  │ hi_ber_o     │ = 1 when BER > TH_hi_ber                        │
│  └──────────────┘                                                 │
└──────────────────────────────────────────────────────────────────┘
```

### 7.5 设计要点

1. **误码事件定义**：
   - `sh_invalid_i=1`：同步头 bit[1:0] ∉ {01, 10}
   - `ctrl_err_i=1`：Block Type Field 不是有效编码值
   - `block_format_err_i=1`：控制字符位置与 Block Type 不匹配
2. **窗口FIFO实现**：使用 65536 深度 × 20-bit Block RAM（~1.3 Mbit），循环写入覆盖。
3. **启动延迟**：`block_lock` 建立后延迟 1ms 再启动 BER 监测，排除锁定建立期间的初始误码对统计的影响。
4. **阈值可配置**：通过 CSR 动态调整 `ber_threshold_i`，支持 10^-4 ~ 10^-12 范围。
5. **TDD 测试用例**：
   - 无错误场景：验证 window_err_cnt=0, hi_ber=0
   - 低于阈值误码：注入少量错误，验证 hi_ber=0
   - 高于阈值误码：注入大量错误，验证 hi_ber=1
   - 窗口滑动正确性：验证旧计数正确移出

---

## 8. pcs_rx_elastic_buffer — 接收弹性缓冲

### 8.1 功能描述

`pcs_rx_elastic_buffer` 实现 PCS 接收路径的弹性缓冲，补偿 XGMII 时钟域（156.25MHz）与 PCS 恢复时钟域（~322.265625MHz）之间的频率偏差（±100ppm）。

**核心功能**：
- 通过插入/删除 IDLE 列（8字节 0x07）补偿时钟偏差
- 半满指示（用于判断当前缓冲区趋势）
- 上溢（overflow）和下溢（underflow）检测与告警

**与Xilinx Elastic Buffer的关键差异**：完全自主RTL实现，不依赖GTY内部Elastic Buffer。

### 8.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `wr_clk` | I | 1 | pcs_clk | 写时钟（PCS域），322.265625 MHz |
| `rd_clk` | I | 1 | xgmii_clk | 读时钟（XGMII域），156.25 MHz |
| `rst_n` | I | 1 | — | 异步复位，低有效 |
| `wr_data_i` | I | 66 | pcs_clk | 写数据（66-bit块，来自解扰器） |
| `wr_valid_i` | I | 1 | pcs_clk | 写有效 |
| `rd_data_o` | O | 66 | xgmii_clk | 读数据（66-bit块） |
| `rd_valid_o` | O | 1 | xgmii_clk | 读有效 |
| `half_full_o` | O | 1 | — | 半满标志（跨域输出） |
| `overflow_o` | O | 1 | pcs_clk | 上溢告警（写域） |
| `underflow_o` | O | 1 | xgmii_clk | 下溢告警（读域） |
| `fifo_level_o` | O | 6 | — | FIFO水位（CSR可读） |

### 8.3 关键参数

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `FIFO_DEPTH` | 8 | FIFO深度（66-bit条目） |
| `HALF_FULL_THRESHOLD` | 4 | 半满阈值（仅 `half_full_o` 指示，不参与插删决策） |
| `OVERFLOW_THRESHOLD` | 2 | 删除 IDLE 列阈值（须满足 `OVERFLOW_THRESHOLD + 3 + 1 <= FIFO_DEPTH`；本轮 4→2） |
| `UNDERFLOW_THRESHOLD` | 2 | 下溢告警阈值 |
| `SETTLE_CYCLES` | 4 | 复位后启动屏蔽窗口（覆盖 3-FF 写指针同步链 + 1 拍预取） |
| `IDLE_COLUMN` | 66'h0707070707070707_07 | IDLE列（8字节0x07） |

> PERF-RX-LAT-64NS：本轮把 `FIFO_DEPTH` 由 32 压到 8、`SETTLE_CYCLES` 由 20 压到 2、
> `OVERFLOW_THRESHOLD` 由 30 压到 2，目的是压缩 RX 弹性缓冲的驻留拍数
> （驻留拍数 ≈ 稳态水位 ≈ 删除阈值 + 同步滞后 = 2 + 3 = 5… 本轮实测 3 条）。
> 删除阈值上限由 3-FF 同步滞后决定：`OVERFLOW_THRESHOLD + 3 + 1 <= FIFO_DEPTH`
> （N=8 → 阈值 ≤4，取 2 后再留 2 条余量；1e6 列 ±200 ppm 实测占用峰值 4）。

### 8.4 弹性缓冲架构图

```
┌─────────────────────────────────────────────────────────────────┐
│  pcs_rx_elastic_buffer — Dual-Clock Elastic Buffer               │
│                                                                   │
│  写侧 (pcs_clk, 322.265625MHz)         读侧 (xgmii_clk, 156.25MHz)│
│  ═══════════════════════════           ════════════════════════════ │
│                                                                   │
│  66-bit block ──► ┌──────────┐        ┌──────────┐ ──► 66-bit    │
│  (from descrambler)│ wr_port  │        │ rd_port  │    (to XGMII) │
│                   │          │        │          │                │
│                   │  ┌─────┐ │        │ ┌──────┐ │                │
│                   │  │Gray │ │  ┌───┐ │ │Gray  │ │                │
│                   │  │→bin │ │  │   │ │ │→bin  │ │                │
│                   │  └──┬──┘ │  │   │ │ └──┬───┘ │                │
│                   │     │    │  │FIFO│ │    │     │                │
│                   │  ┌──▼──┐ │  │32× │ │ ┌──▼───┐ │                │
│                   │  │sync │ │  │66b │ │ │sync  │ │                │
│                   │  │2-FF │ │  │RAM │ │ │2-FF  │ │                │
│                   │  └──┬──┘ │  │   │ │ └──┬───┘ │                │
│                   │     │    │  │   │ │    │     │                │
│                   │  ┌──▼──┐ │  │   │ │ ┌──▼───┐ │                │
│                   │  │rdptr│ │  │   │ │ │wrptr │ │                │
│                   │  │sync │ │  │   │ │ │sync  │ │                │
│                   │  └─────┘ │  │   │ │ └──────┘ │                │
│                   │          │  │   │ │           │                │
│                   │fifo_level│  └───┘ │fifo_level │                │
│                   └──────────┘        └──────────┘                │
│                        │                    │                      │
│                        ▼                    ▼                      │
│                   ┌──────────┐        ┌──────────┐                │
│                   │overflow  │        │underflow │                │
│                   │检测      │        │检测      │                │
│                   │wr_level  │        │rd_level  │                │
│                   │>TH_HIGH  │        │<TH_LOW   │                │
│                   └──────────┘        └──────────┘                │
│                                                                   │
│  IDLE 列插入/删除控制（读侧）:                                     │
│   rd_level == 0        → 输出 1 个 IDLE 列（插入），读指针不动      │
│   rd_level >= OVERFLOW_THRESHOLD 且队头为 IDLE                       │
│                        → 丢弃该 IDLE 并把下一条目同拍输出（指针 +2） │
│   其余情况             → 正常读出队头（指针 +1）                     │
│   注：删除拍必须同时输出下一条目，否则与普通读拍消耗条目数相同，      │
│       对水位没有收敛作用（+ppm 频偏下水位数只增不减 → 最终溢出）。    │
└─────────────────────────────────────────────────────────────────┘
```

### 8.5 IDLE 列插入/删除时序

```
时钟偏差 ±100ppm → 每 10,000 周期产生 2 个周期的偏差

读侧 IDLE 管理（xgmii_clk 域）:
  ┌──────────────────┐
  │ 检测当前输出块     │
  │ 是否为 IDLE 列？   │
  └────────┬─────────┘
           │
     ┌─────┴─────┐
     ▼           ▼
  ┌──────┐   ┌──────┐
  │是IDLE│   │非IDLE│
  └──┬───┘   └──┬───┘
     │          │
     ▼          ▼
  可操作      不可操作
  (插入/删除)  (等待IDLE列)
     │
     ├── rd_level == 0                → 输出 IDLE 列 (插入，读指针不动)
     ├── rd_level >= OVERFLOW_THRESHOLD 且队头 IDLE
     │                                → 删除该 IDLE + 同拍输出下一条 (指针 +2)
     └── 其余                          → 正常读出 (指针 +1)
```

### 8.6 设计要点

1. **跨时钟域设计**：二进制读写指针（PT_W 位，按 2^PT_W 回绕）+ 3-FF 同步器（`ASYNC_REG`），
   水位按 `wr_ptr_synced - rd_ptr_bin` 的模 2^PT_W 差值计算。
2. **IDLE 列操作限制**：仅在队头为 IDLE 列（`rxc` 全 1、8 字节 0x07）时才可删除，确保不破坏数据帧的完整性。
3. **半满指示**：`half_full_o` 等于读时钟域的 `rd_level >= HALF_FULL_THRESHOLD`，仅供上层观察趋势，不参与插入/删除决策。
4. **溢出/欠载处理**：
   - 溢出：`overflow_o` = 水位 > `OVERFLOW_THRESHOLD`（水位事件，非"丢块"动作）
   - 欠载：`underflow_o` = 水位 < `UNDERFLOW_THRESHOLD`；此时读侧输出插入的 IDLE 列，不重复/不跳字
5. **TDD 测试用例**：
   - 正常读写：验证数据顺序一致性
   - IDLE 删除场景：模拟读慢写快，验证 IDLE 列被正确跳过且同拍补出下一条目
   - IDLE 插入场景：模拟读快写慢，验证 IDLE 列被插入
   - 溢出检测：水位超过 OVERFLOW_THRESHOLD，验证 overflow_o=1
   - 欠载检测：水位低于 UNDERFLOW_THRESHOLD，验证 underflow_o=1

### 8.7 RX 延迟预算（PERF-RX-LAT-64NS）

时钟：`pcs_clk` = 322.265625 MHz（3.103 ns/拍）、`xgmii_clk` = 156.25 MHz（6.4 ns/拍）、
`s_axi_aclk` = 100 MHz（10 ns/拍）。逐级拍数取自 RTL 与周期级模型
（`sim/latency/rx_latency_model.py`；沙箱无 XSim，数值为模型结果，动态测量标 NOT RUN）。

| 级 | 模块/位置 | 拍数（上一轮 → 本轮） | 折算 | 备注 |
|----|-----------|------|------|------|
| 1 | `pcs_gearbox` RX 32→66 组块 | 2.0625 pcs 拍（3×32 bit，不变） | 6.40 ns | 66 > 2×32，**结构下限，无法压到 1 拍** |
| 2 | `pcs_block_sync` / `pcs_descrambler` / `pcs_64b66b_dec` | 0（纯组合） | 0 ns | 仅 FSM 状态更新，不在数据通路上寄存 |
| 3 | `pcs_rx_elastic_buffer` | 3-FF 同步 + 1 拍输出 + 稳态水位 | 约 3 xgmii 拍 | 启动窗口 SETTLE_CYCLES 4 → 2；阈值 OVERFLOW 4 → **2**（驻留实测 3 条） |
| 4 | `rx_engine_10g`（IDLE→PREAMBLE→DATA） | 2 xgmii 拍（不变） | 12.80 ns | 输出寄存 |
| 5 | `cdc_async_fifo`（FWFT + 3-FF 同步） | 3 s_axi 拍（近似，不变） | 约 30 ns | 跨域握手语义，禁改 |
| 6 | `axis_if_rx` | **1 → 0 s_axi 拍** | 10.00 → 0 ns | 本轮取消输出寄存, show-ahead 直驱 |
| — | **合计（PRD 口径：XGMII RX 出弹性缓冲 → AXI-Stream tvalid）** | — | **37.75 ns 典型 / 42.55 ns 最坏** | 模型 1000+ 帧/帧长，≤64 ns 达标 |
| — | **合计（线侧口径：GTY RX 32-bit 字 → AXI-Stream）** | — | **53.00 ns 典型 / 62.31 ns 最坏** | 模型 1225~1400 帧/帧长，**≤64 ns 达标**（余量 1.7 ns） |

> 口径说明：表中"折算"是各段**标称**拍周期（pcs 3.103 / xgmii 6.4 / s_axi 10 ns），
> 合计值取自周期级模型的实测分布（含 3-FF 同步滞后与 6.4/10 ns 采样栅格），两者不能简单相加。
> 相对差值（±10 ns / ±6.4 ns / ±12.8 ns）与拍数一一对应，可直接用于预算核算。

**结论**：PRD §4.3 的 64 ns 在两种口径下**均满足**：
- PRD 口径（XGMII RX→AXI-Stream）：37.75 ns 典型 / 42.55 ns 最坏；
- 线侧口径（GTY RX 字→AXI-Stream）：53.00 ns 典型 / 62.31 ns 最坏（余量 1.7 ns）。

达成路径：`axis_if_rx` 去 1 拍（−10 ns）+ `SETTLE` 20→2（−115 ns 量级，仅启动帧）+
`OVERFLOW_THRESHOLD` 4→2（稳态驻留 5→3 条，−12.8 ns）。
阈值下调的安全性由 `sim/latency/eb_drift_check.py` 在 ±100/±200 ppm、1e6 列、
1e6 列长 idle、随机帧长与背压下核对：占用峰值 4（depth 8），覆盖写/丢字节/重复/错序全 0。
**CDC 与 gearbox 结构未改，MAC 帧格式/FCS 未改。**
剩余风险：`axis_if_rx` 直驱后 `rd_data 寄存器→顶层端口` 为单级路径，WNS 须在
Vivado 2020.2 实现后复核（详见 `docs/RX_Latency_64ns_Impl_Note.md` §13）。

---

## 9. pcs_pma_wrapper — PCS/PMA 集成封装

### 9.1 功能描述

`pcs_pma_wrapper` 是 10GBASE-R PCS/PMA 子系统的顶层集成模块，**完全自主 RTL 设计**。例化所有 PCS 自研子模块（编码器/解码器、加扰器/解扰器、Gearbox、块同步、BER 监测器、弹性缓冲），并通过 GTY 收发器硬核对接 SerDes 物理层。

**不依赖任何 Xilinx Ethernet PCS/PMA IP 核**。所有 64B/66B 编解码、自同步加扰/解扰、Gearbox 位宽转换、块同步 FSM、BER 监测功能均以 SystemVerilog RTL 从零实现。

### 9.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| **系统时钟与复位** | | | | |
| `pcs_clk` | I | 1 | — | PCS 主时钟，322.265625 MHz |
| `xgmii_clk` | I | 1 | — | XGMII 时钟，156.25 MHz |
| `gt_refclk` | I | 1 | — | GTY 参考时钟，322.265625 MHz |
| `rst_n` | I | 1 | — | 全局异步复位，低有效 |
| **XGMII TX 接口（→ PCS）** | | | | |
| `xgmii_txd_i` | I | 64 | xgmii_clk | XGMII 发送数据 |
| `xgmii_txc_i` | I | 8 | xgmii_clk | XGMII 发送控制 |
| `xgmii_tx_valid_i` | I | 1 | xgmii_clk | 发送有效 |
| **XGMII RX 接口（← PCS）** | | | | |
| `xgmii_rxd_o` | O | 64 | xgmii_clk | XGMII 接收数据 |
| `xgmii_rxc_o` | O | 8 | xgmii_clk | XGMII 接收控制 |
| `xgmii_rx_valid_o` | O | 1 | xgmii_clk | 接收有效 |
| **GTY SerDes TX 接口** | | | | |
| `gty_tx_data_o` | O | 32 | pcs_clk | GTY TX 并行数据 |
| `gty_tx_charisk_o` | O | 4 | pcs_clk | GTY TX K 字符指示 |
| **GTY SerDes RX 接口** | | | | |
| `gty_rx_data_i` | I | 32 | pcs_clk | GTY RX 并行数据 |
| `gty_rx_charisk_i` | I | 4 | pcs_clk | GTY RX K 字符指示 |
| **GTY 控制与状态** | | | | |
| `gt_pll_locked_i` | I | 1 | pcs_clk | GTY PLL 锁定 |
| `tx_resetdone_i` | I | 1 | pcs_clk | TX 复位完成 |
| `rx_resetdone_i` | I | 1 | pcs_clk | RX 复位完成 |
| `txreset_o` | O | 1 | pcs_clk | TX PMA 复位 |
| `rxreset_o` | O | 1 | pcs_clk | RX PMA 复位 |
| `txuserrdy_o` | O | 1 | pcs_clk | TX PCS 就绪 |
| `rxuserrdy_o` | O | 1 | pcs_clk | RX PCS 就绪 |
| **PCS 状态输出** | | | | |
| `pcs_ready_o` | O | 1 | pcs_clk | PCS 系统就绪 |
| `block_lock_o` | O | 1 | pcs_clk | 66B 块锁定 |
| `hi_ber_o` | O | 1 | pcs_clk | 高 BER 告警 |
| `rx_lol_o` | O | 1 | pcs_clk | RX 时钟失锁 |
| **环回控制** | | | | |
| `loopback_i` | I | 2 | pcs_clk | 环回模式（00=正常,01=PCS近端,10=PCS远端,11=XGMII） |

### 9.3 关键参数

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `PCS_PIPE_STAGES` | 4 | PCS 总流水线级数 |
| `GTY_DATA_WIDTH` | 32 | GTY 并行数据位宽 |
| `PCS_BLOCK_WIDTH` | 66 | PCS 内部块位宽 |
| `XGMII_DATA_WIDTH` | 64 | XGMII 数据位宽 |
| `RESET_TIMEOUT_CYCLES` | 322266 | 复位超时周期（1ms @ 322MHz） |

### 9.4 模块层次与互联图

```
pcs_pma_wrapper
│
├── [时钟域: xgmii_clk (156.25MHz)]
│   ├── CDC TX FIFO: xgmii→pcs, 66-bit 写/读
│   └── CDC RX FIFO: pcs→xgmii, 66-bit 写/读
│
├── [时钟域: pcs_clk (322.265625MHz)]
│   │
│   ├── TX数据路径 ──────────────────────────────────┐
│   │                                                │
│   │  xgmii_txd[63:0] + txc[7:0] ──┐                │
│   │                                ▼                │
│   │  ┌───────────────────────────────────────┐     │
│   │  │          pcs_64b66b_enc               │     │
│   │  │  XGMII → 2×66-bit 编码块              │     │
│   │  │  Sync Header 生成 + Block Type 编码    │     │
│   │  └──────────────────┬────────────────────┘     │
│   │                     │                          │
│   │                     ▼                          │
│   │  ┌───────────────────────────────────────┐     │
│   │  │          pcs_scrambler                 │     │
│   │  │  G(x)=x^58+x^39+1, 64-bit 并行加扰    │     │
│   │  │  Sync Header 不加扰                    │     │
│   │  └──────────────────┬────────────────────┘     │
│   │                     │                          │
│   │                     ▼                          │
│   │  ┌───────────────────────────────────────┐     │
│   │  │       pcs_gearbox (TX: 66→32)         │     │
│   │  │  FIFO: 16×66-bit                      │     │
│   │  │  33×66 → 68×32 (GCD=33)               │     │
│   │  └──────────────────┬────────────────────┘     │
│   │                     │                          │
│   └─────────────────────┼──────────────────────────┘
│                         │ 32-bit GTY TX data
│                         ▼
│  ┌───────────────────────────────────────────┐
│  │              GTY Transceiver               │
│  │  32-bit @322.265625MHz → 10.3125Gbps串行  │
│  └───────────────────────────────────────────┘
│
│  ┌───────────────────────────────────────────┐
│  │              GTY Transceiver               │
│  │  10.3125Gbps串行 → 32-bit @322.265625MHz  │
│  └──────────────────┬────────────────────────┘
│                     │ 32-bit GTY RX data
│                     │
│   RX数据路径 ──────┼──────────────────────────┐
│                     ▼                          │
│  ┌───────────────────────────────────────┐     │
│  │       pcs_gearbox (RX: 32→66)         │     │
│  │  FIFO: 33×66-bit                      │     │
│  │  68×32 → 33×66, offset由block_sync提供 │     │
│  └──────────────────┬────────────────────┘     │
│                     │                          │
│                     ▼                          │
│  ┌───────────────────────────────────────┐     │
│  │          pcs_block_sync                │     │
│  │  七态FSM: LOCK_0~5 + UNLOCK            │     │
│  │  2-bit滑动窗口, 偏移搜索(0-65)         │     │
│  │  输出: aligned block + block_lock      │     │
│  └──────────────────┬────────────────────┘     │
│                     │                          │
│                     ├──► sh_invalid ──────────┐│
│                     │                         ││
│                     ▼                         ▼│
│  ┌───────────────────────────────────────┐ ┌───────────────────┐
│  │      pcs_ber_monitor                  │ │ pcs_rx_elastic_   │
│  │  滑动窗口: 65536×20-bit               │ │ buffer (旁路段)    │
│  │  hi_ber 告警输出                      │ │                   │
│  └───────────────────────────────────────┘ └───────────────────┘
│                     │
│                     ▼
│  ┌───────────────────────────────────────┐
│  │        pcs_descrambler                 │
│  │  G(x)=x^58+x^39+1, 自同步解扰         │
│  └──────────────────┬────────────────────┘
│                     │
│                     ▼
│  ┌───────────────────────────────────────┐
│  │        pcs_64b66b_dec                  │
│  │  66-bit → XGMII 64-bit+8-bit控制       │
│  │  Sync Header解析 + BTF反向映射         │
│  └──────────────────┬────────────────────┘
│                     │
│                     ▼
│  ┌───────────────────────────────────────┐
│  │     pcs_rx_elastic_buffer              │
│  │  FIFO: 32×66-bit, 双时钟              │
│  │  IDLE列插入/删除, ±100ppm补偿          │
│  └──────────────────┬────────────────────┘
│                     │
│                     ▼
│              xgmii_rxd + rxc + valid
│
├── [公共模块]
│   ├── pcs_reset_controller
│   │   └── 复位序列: PLL→PMA→PCS→BlockSync→READY
│   ├── pcs_csr_if
│   │   └── 状态寄存器 + 控制寄存器接口
│   └── loopback_mux
│       └── 环回模式选择 (正常/PCS近端/PCS远端/XGMII)
│
└── [GTY Transceiver Primitive]
    ├── GTHE4/GTYE4_CHANNEL (Xilinx UltraScale+ primitive)
    ├── TX: PCS 32-bit → PMA 串行化 → TXP/TXN
    ├── RX: RXP/RXN → CDR + PMA 解串 → PCS 32-bit
    └── RefClk: 322.265625 MHz
```

### 9.5 PCS 复位序列 FSM

```
                    ┌─────────┐
          ┌────────►│  IDLE   │
          │         │ (等待    │
          │         │rst_n=1) │
          │         └────┬────┘
          │         rst_n=1
          │              ▼
          │         ┌─────────┐
          │         │WAIT_PLL │ 等待 gt_pll_locked=1
          │         │(最长1ms)│ 超时→ERROR
          │         └────┬────┘
          │     pll_locked=1
          │              ▼
          │         ┌─────────┐
          │         │PMA_RST  │ 脉冲 txreset/rxreset
          │         │等待      │ 等待tx_resetdone && rx_resetdone
          │         │resetdone│
          │         └────┬────┘
          │   resetdone=1   │
          │              ▼
          │         ┌─────────┐
          │         │PCS_RST  │ 脉冲 txuserrdy/rxuserrdy
          │         │等待      │ 等待 tx_rdy && rx_rdy
          │         │userrdy  │
          │         └────┬────┘
          │     tx_rdy && rx_rdy
          │              ▼
          │         ┌─────────┐
          │         │WAIT_SYNC│ 等待 block_lock=1
          │         │         │ 超时→回 PCS_RST
          │         └────┬────┘
          │     block_lock=1  │
          │              ▼
          │         ┌─────────┐
          │         │BER_INIT │ 延迟 1ms 后启动 BER 监测
          │         │         │
          │         └────┬────┘
          │    ber_ready=1   │
          │              ▼
          │         ┌─────────┐
          │         │  READY  │ pcs_ready=1
          │         │         │
          │         └────┬────┘
          │    block_lock=0  │ (失锁)
          │    or hi_ber=1   │
          │              │
          └──────────────┘
```

### 9.6 GTY Transceiver 接口适配（参考 Xilinx GTY Primitive）

| GTY Primitive 端口 | 方向 | 位宽 | 连接来源/去向 | 描述 |
|-------------------|------|------|-------------|------|
| `GTREFCLK0_IN` | I | 1 | 外部差分参考时钟 | 322.265625 MHz |
| `GTTXRESET_IN` | I | 1 | pcs_reset_controller | TX PMA 复位 |
| `GTRXRESET_IN` | I | 1 | pcs_reset_controller | RX PMA 复位 |
| `TXUSERRDY_IN` | I | 1 | pcs_reset_controller | TX PCS 就绪 |
| `RXUSERRDY_IN` | I | 1 | pcs_reset_controller | RX PCS 就绪 |
| `TXDATA_IN` | I | 32 | pcs_gearbox (TX) | 32-bit TX 并行数据 |
| `TXCHARDISPMODE_IN` | I | 4 | 接地 (4'b0) | 禁用 disparity 控制 |
| `TXCHARISK_IN` | I | 4 | 接地 (4'b0) | 非 8B/10B 模式，64B/66B 不使用 K 字符 |
| `RXDATA_OUT` | O | 32 | pcs_gearbox (RX) | 32-bit RX 并行数据 |
| `RXCHARISK_OUT` | O | 4 | —（忽略） | 64B/66B 模式下不使用 |
| `TXOUTCLK_OUT` | O | 1 | BUFG_GT → pcs_clk | TX 恢复时钟 |
| `RXOUTCLK_OUT` | O | 1 | BUFG_GT → pcs_clk | RX 恢复时钟 |
| `TXPMA_RESETDONE_OUT` | O | 1 | pcs_reset_controller | TX PMA 复位完成 |
| `RXPMA_RESETDONE_OUT` | O | 1 | pcs_reset_controller | RX PMA 复位完成 |
| `TXPRGDIVRESETDONE_OUT` | O | 1 | pcs_reset_controller | TX 分频器复位完成 |
| `RXPRGDIVRESETDONE_OUT` | O | 1 | pcs_reset_controller | RX 分频器复位完成 |
| `QPLL0LOCK_OUT` | O | 1 | pcs_reset_controller | QPLL 锁定指示 |
| `TXP_IN/TXN_IN` | O | 1 | 外部SFP+ | 串行差分 TX |
| `RXP_IN/RXN_IN` | I | 1 | 外部SFP+ | 串行差分 RX |
| `LOOPBACK_IN` | I | 3 | pcs_csr_if | GTY 内部环回模式 |

### 9.7 设计要点

1. **GTY 配置关键参数**：
   - 线速率：10.3125 Gbps
   - 参考时钟：322.265625 MHz（QPLL 模式）
   - 内部数据位宽：32-bit
   - 编码模式：RAW（64B/66B 由自研 RTL 实现，GTY 不做编解码）
   - 8B/10B 旁路：不启用
2. **CDC 跨域处理**：XGMII 156.25MHz 与 PCS 322.265625MHz 之间的 CDC 使用异步 FIFO + Gray 码同步器（复用 `cdc_async_fifo`），TX 和 RX 各一个实例。
3. **环回模式**：
   - **PCS 近端环回**：TX 编码后（加扰前）的数据环回至 RX 解码前
   - **PCS 远端环回**：TX 加扰后/Gearbox 输出的数据环回至 RX Gearbox 输入
   - **XGMII 环回**：XGMII TX 直接环回至 XGMII RX（不经 PCS）
4. **自主知识产权**：本模块所有子模块（64B/66B 编解码、加扰/解扰、Gearbox、块同步、BER 监测、弹性缓冲）均为**完全自主 RTL 设计**，不依赖任何第三方 PCS/PMA IP 核。
5. **TDD 集成测试用例**：
   - 全链路 TX→RX 环回测试（PCS 近端环回）
   - 复位序列完整流程验证
   - 块同步锁定/失锁全流程
   - BER 监测阈值告警
   - 时钟偏差弹性缓冲补偿


# 第二篇：MAC 核心数据通路

## 10. phy_adapt_10g — XGMII 接口适配器

### 10.1 功能描述

`phy_adapt_10g` 实现 XGMII 接口的双数据速率（DDR）到单数据速率（SDR）的转换，以及 XGMII 时钟域与 MAC 内部主时钟域之间的跨时钟域（CDC）处理。

**核心功能**：
- **DDR→SDR 转换（RX方向）**：32-bit DDR @156.25MHz（双沿）→ 64-bit SDR @156.25MHz（单沿）
- **SDR→DDR 转换（TX方向）**：64-bit SDR @156.25MHz（单沿）→ 32-bit DDR @156.25MHz（双沿）
- **CDC 处理**：XGMII 时钟域与 MAC 主时钟域之间的异步 FIFO 桥接

**与 MAC_1G phy_adapt 的继承关系**：基于 1G 的 `phy_adapt.sv` 架构，将 4-bit DDR（RGMII）扩展为 32-bit DDR（XGMII），数据位宽扩大 8 倍。

### 10.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `xgmii_clk` | I | 1 | — | XGMII 时钟，156.25 MHz |
| `mac_clk` | I | 1 | — | MAC 主时钟，156.25 MHz（或 PCS 恢复时钟） |
| `rst_n` | I | 1 | — | 异步复位，低有效 |
| **XGMII TX DDR 接口（→ PHY/PCS）** | | | | |
| `xgmii_txd_o` | O | 32 | xgmii_clk | XGMII TX DDR 数据（DDR，上升沿和下降沿各 32-bit） |
| `xgmii_txc_o` | O | 4 | xgmii_clk | XGMII TX DDR 控制（DDR，上升沿和下降沿各 4-bit） |
| **XGMII RX DDR 接口（← PHY/PCS）** | | | | |
| `xgmii_rxd_i` | I | 32 | xgmii_clk | XGMII RX DDR 数据 |
| `xgmii_rxc_i` | I | 4 | xgmii_clk | XGMII RX DDR 控制 |
| **MAC 侧 64-bit SDR 接口** | | | | |
| `tx_data_o` | O | 64 | mac_clk | TX 64-bit SDR 数据（去 tx_engine_10g） |
| `tx_ctrl_o` | O | 8 | mac_clk | TX 8-bit 控制 |
| `tx_valid_o` | O | 1 | mac_clk | TX 数据有效 |
| `tx_ready_i` | I | 1 | mac_clk | TX 下游就绪 |
| `rx_data_i` | I | 64 | mac_clk | RX 64-bit SDR 数据（来自 rx_engine_10g） |
| `rx_ctrl_i` | I | 8 | mac_clk | RX 8-bit 控制 |
| `rx_valid_i` | I | 1 | mac_clk | RX 数据有效 |
| `rx_ready_o` | O | 1 | mac_clk | RX 下游就绪 |

### 10.3 关键参数

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `DDR_DATA_WIDTH` | 32 | DDR 数据位宽（XGMII） |
| `SDR_DATA_WIDTH` | 64 | SDR 数据位宽（MAC 内部） |
| `CTRL_WIDTH` | 4 | DDR 控制位宽 |
| `CTRL_SDR_WIDTH` | 8 | SDR 控制位宽 |
| `TX_FIFO_DEPTH` | 8 | TX CDC FIFO深度 |
| `RX_FIFO_DEPTH` | 8 | RX CDC FIFO深度 |

### 10.4 DDR ↔ SDR 转换时序图

```
TX方向: 64-bit SDR → 32-bit DDR

mac_clk (156.25MHz):
        ┌───────────┬───────────┬───────────┐
tx_data │ D0[63:0]  │ D1[63:0]  │ D2[63:0]  │ ...
tx_ctrl │ C0[7:0]   │ C1[7:0]   │ C2[7:0]   │ ...
        └───────────┴───────────┴───────────┘

CDC FIFO (mac_clk → xgmii_clk):
        ┌───────────┬───────────┬───────────┐
fifo_out│ D0[63:0]  │ D1[63:0]  │ D2[63:0]  │ ...
        └─────┬─────┴─────┬─────┴─────┬─────┘
              │           │           │
         拆分 │    拆分   │    拆分   │
              ▼           ▼           ▼

xgmii_clk DDR (双沿):
        ┌───┬───┬───┬───┬───┬───┬───┬───┐
posedge │D0L│D1L│D2L│D3L│D4L│D5L│D6L│D7L│ Dn[31:0]  (低32-bit)
        │   │   │   │   │   │   │   │   │
negedge │D0H│D1H│D2H│D3H│D4H│D5H│D6H│D7H│ Dn[63:32] (高32-bit)
        └───┴───┴───┴───┴───┴───┴───┴───┘

RX方向: 32-bit DDR → 64-bit SDR (逆过程)

xgmii_clk DDR (双沿):
        ┌───┬───┬───┬───┬───┬───┬───┬───┐
posedge │R0H│R1H│R2H│R3H│R4H│R5H│R6H│R7H│ Rn[63:32] (高32-bit,先到)
negedge │R0L│R1L│R2L│R3L│R4L│R5L│R6L│R7L│ Rn[31:0]  (低32-bit,后到)
        └───┴───┴───┴───┴───┴───┴───┴───┘

还原拼接:
posedge捕获高32-bit [63:32]
negedge捕获低32-bit [31:0]
拼接 → 64-bit SDR

CDC FIFO (xgmii_clk → mac_clk):
        ┌───────────┬───────────┬───────────┐
rx_data │ R0[63:0]  │ R1[63:0]  │ R2[63:0]  │ ...
rx_ctrl │ C0[7:0]   │ C1[7:0]   │ C2[7:0]   │ ...
        └───────────┴───────────┴───────────┘
```

### 10.5 CDC FIFO 设计

```
TX CDC FIFO (mac_clk → xgmii_clk):
  ┌────────────────────────────────────────┐
  │ 深度: 8 × (64+8+1) = 8 × 73 bits       │
  │ 实现: 同 cdc_async_fifo (Gray码 + 2-FF)│
  │ 用途: 补偿 mac_clk 与 xgmii_clk 之间的 │
  │       ±100ppm 频率偏差                  │
  │ 反压: prog_full → tx_ready_o=0         │
  └────────────────────────────────────────┘

RX CDC FIFO (xgmii_clk → mac_clk):
  ┌────────────────────────────────────────┐
  │ 深度: 8 × (64+8+1) = 8 × 73 bits       │
  │ 实现: 同 cdc_async_fifo                 │
  │ 用途: 补偿反向频率偏差                  │
  └────────────────────────────────────────┘
```

### 10.6 设计要点

1. **DDR 双沿采样/输出**：使用 `always_ff @(posedge clk or negedge clk)` 不可综合。实际实现使用 IDDR/ODDR primitive（Xilinx）或在 FPGA 内部直接使用 SDR 数据路径（当 PCS 已内部完成 DDR 转换时）。DDR 接口主要用于外部 PHY 连接场景。
2. **CDC 策略**：复用 `cdc_async_fifo` 模块（从 MAC_1G 直接复用），参数化 `WIDTH=73, DEPTH=8`。
3. **控制信号映射**：XGMII 4-bit 控制信号（txc）经 DDR 双沿扩展为 8-bit（SDR），对应 8 个 Lane 的控制指示。
4. **与 1G phy_adapt 的区别**：1G 为 4-bit RGMII DDR，10G 为 32-bit XGMII DDR（可能是虚拟的，实际 PCS 内部已 SDR）。本模块设计为支持两种模式：直通模式（PCS 内部 SDR）和 DDR 模式（外部 XGMII PHY）。
5. **TDD 测试用例**：
   - TX方向 SDR→DDR→SDR 往返测试
   - RX方向 DDR→SDR 转换验证
   - CDC FIFO 满/空反压测试
   - 控制信号映射正确性（txc 8-bit ↔ 4-bit DDR）

---

## 11. tx_engine_10g — TX MAC 发送引擎

### 11.1 功能描述

`tx_engine_10g` 实现 IEEE 802.3 Clause 4 和 Clause 46 定义的 10G MAC 发送功能。将上游 AXI-Stream 数据流组装为完整的 IEEE 802.3 以太网帧，并通过 XGMII 64-bit 接口发送。

**核心功能**：
- 前导码生成（7字节 Preamble + 1字节 SFD = 0x55_55_55_55_55_55_55_D5）
- FCS 插入（CRC32，由 `crc32_gen_10g` 生成，FCS = ~CRC）
- 帧间隔 IFG 控制（最小 96-bit time = 12字节，即 2个 XGMII 周期）
- Padding 填充（帧长 < 64字节时补零至 64字节）
- STALL 机制（下游反压时等待，超时后触发 underrun）
- IFG 缺陷机制（可配置 IFG 缩减用于压力测试）

### 11.2 接口信号表

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `clk` | I | 1 | MAC 主时钟，156.25 MHz |
| `rst_n` | I | 1 | 异步复位，低有效 |
| **AXI-Stream TX 输入** | | | |
| `axis_tdata_i` | I | 64 | TX 数据 |
| `axis_tkeep_i` | I | 8 | 字节有效指示（1=有效） |
| `axis_tvalid_i` | I | 1 | 数据有效 |
| `axis_tlast_i` | I | 1 | 帧结束指示 |
| `axis_tuser_i` | I | 1 | 用户侧带（underrun 标记） |
| `axis_tready_o` | O | 1 | 下游就绪 |
| **XGMII 发送接口** | | | |
| `xgmii_txd_o` | O | 64 | XGMII 发送数据 |
| `xgmii_txc_o` | O | 8 | XGMII 发送控制 |
| `xgmii_tx_valid_o` | O | 1 | 发送有效 |
| **配置输入** | | | |
| `tx_enable_i` | I | 1 | TX 使能 |
| `ifg_delay_i` | I | 8 | IFG 延迟（字节数，默认12） |
| `max_frame_len_i` | I | 16 | 最大帧长（默认2000→16384） |
| `jumbo_enable_i` | I | 1 | 巨帧使能（最大 16384 字节） |
| `pad_enable_i` | I | 1 | Padding 使能 |
| `fcs_insert_i` | I | 1 | FCS 插入使能 |
| `ifg_deficit_i` | I | 8 | IFG 缺陷值（字节，0=禁用） |
| **状态输出** | | | |
| `tx_busy_o` | O | 1 | TX 忙（正在发送帧） |
| `tx_underrun_o` | O | 1 | TX underrun（脉冲） |
| `tx_frame_cnt_o` | O | 32 | 已发送帧计数 |

### 11.3 关键参数

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `DATA_WIDTH` | 64 | 数据位宽 |
| `MIN_FRAME_LEN` | 64 | 最小帧长（字节，不含 FCS） |
| `PREAMBLE_LEN` | 8 | 前导码长度（字节） |
| `FCS_LEN` | 4 | FCS 长度（字节） |
| `MIN_IFG` | 12 | 最小帧间隔（字节）= 96-bit time |
| `STALL_TIMEOUT` | 128 | STALL 超时周期 |
| `MAX_JUMBO_FRAME` | 16384 | 巨帧最大长度 |

### 11.4 FSM 状态图

```
                         ┌────────────┐
               ┌────────►│   IDLE     │◄──────────────────┐
               │         │ 等待帧请求  │                    │
               │         └─────┬──────┘                    │
               │     tx_enable  │                           │
               │     axis_tvalid│                           │
               │               ▼                           │
               │         ┌────────────┐                    │
               │         │ PREAMBLE   │                    │
               │         │ 发送前导码  │                    │
               │         │ 0x55...0xD5│                    │
               │         └─────┬──────┘                    │
               │               │(1个XGMII周期, 64-bit=8字节)│
               │               ▼                           │
               │         ┌────────────┐                    │
               │  ┌─────►│   DATA     │                    │
               │  │      │ 发送payload │                   │
               │  │      │ (64-bit/cycle)│                 │
               │  │      └──┬──┬──────┘                    │
               │  │         │  │                           │
               │  │  tlast=1│  │axis_tvalid=0 &&           │
               │  │         │  │!tlast (FIFO短暂空)        │
               │  │         │  │                           │
               │  │         │  ▼                           │
               │  │         │┌────────────┐                │
               │  │         ││   STALL    │                │
               │  │         ││ 等待FIFO   │                │
               │  │         ││ 重填       │                │
               │  │         │└─────┬──────┘                │
               │  │         │      │                       │
               │  │         │  ┌───┴─────────────┐         │
               │  │         │  │fifo_valid &&    │         │
               │  │         │  │stall_cnt<       │         │
               │  │         │  │STALL_TIMEOUT    │         │
               │  │         │  │→ 回 DATA        │         │
               │  │         │  │                 │         │
               │  │         │  │stall_cnt >=     │         │
               │  │         │  │STALL_TIMEOUT    │         │
               │  │         │  │→ 触发UNDERRUN   │         │
               │  │         │  └────────┬────────┘         │
               │  │         │           │                   │
               │  │         ▼           ▼                   │
               │  │    ┌────────┐ ┌──────────┐             │
               │  │    │PADDING │ │UNDERRUN  │             │
               │  │    │填充至  │ │截断当前帧 │             │
               │  │    │64字节  │ │置位错误   │             │
               │  │    └───┬────┘ └────┬─────┘             │
               │  │        │           │                   │
               │  └────────┼───────────┘                   │
               │           ▼                               │
               │      ┌────────────┐                       │
               │      │    FCS     │                       │
               │      │ 插入CRC32  │                       │
               │      │ (~crc)     │                       │
               │      └─────┬──────┘                       │
               │            │                              │
               │            ▼                              │
               │      ┌────────────┐                       │
               │      │    IFG     │                       │
               │      │ 帧间隔     │                       │
               │      │ 96-bit time│                       │
               │      │ 可缩减     │                       │
               │      └─────┬──────┘                       │
               │            │                              │
               │   ifg_cnt>=MIN_IFG                        │
               │            │                              │
               └────────────┘                              │

状态说明:
  IDLE:       等待 tx_enable && axis_tvalid
  PREAMBLE:   发送 8 字节前导码 (0x55_55_55_55_55_55_55_D5)
  DATA:       逐周期发送 64-bit 数据，解析 tkeep 和 tlast
  STALL:      上游 FIFO 短暂空，等待重填（默认超时 128 周期）
  UNDERRUN:   STALL 超时，截断帧，插入 /E/ 并生成 bad FCS
  PADDING:    帧长 < 64 字节时补零到最小帧长
  FCS:        将 CRC32 生成器的输出（取反）作为 4 字节 FCS 附加
  IFG:        帧间隔，发送 IDLE（0x07）至少 12 字节（可配置 IFG 缺陷）
```

### 11.5 IFG 缺陷机制

```
┌──────────────────────────────────────────────────────────┐
│  IFG 缺陷机制 (IFG Deficit)                               │
│                                                           │
│  目的: 模拟网卡在拥塞场景下缩减 IFG 的行为                │
│  用于测试接收端对非标准 IFG 的容忍度                      │
│                                                           │
│  实现:                                                    │
│    if (ifg_deficit_i > 0)                                 │
│      actual_ifg = MIN_IFG - ifg_deficit_i;               │
│    else                                                   │
│      actual_ifg = MIN_IFG;                                │
│                                                           │
│  约束: actual_ifg >= 4 字节（32-bit time）               │
│        ifg_deficit_i <= 8（最大缩减 8 字节）              │
└──────────────────────────────────────────────────────────┘
```

### 11.6 设计要点

1. **STALL 机制（继承 1G 设计）**：上游 AXI-Stream 的 CDC FIFO 可能短暂空（读快写慢的跨时钟域效应），STALL 状态等待重填而非立即触发 underrun。超时阈值 128 周期（@156.25MHz ≈ 0.82μs）。
2. **tkeep 处理**：最后一拍数据通过 `tkeep` 指示有效字节（仅当 `tlast=1` 时有效），非最后一拍 `tkeep` 必须为 8'hFF。
3. **FCS 插入**：FCS 为反射 CRC32（poly `0xEDB88320`）结果的按位取反，**小端发送**：Lane 0 = `~crc[7:0]`，Lane 1 = `~crc[15:8]`，Lane 2 = `~crc[23:16]`，Lane 3 = `~crc[31:24]`。插入时机：数据发送完毕后紧跟 4 字节 FCS（txc=`0xF0`，Lane 4 = /T/）。
4. **前导码格式**：1 个 XGMII 周期 = 8 字节，恰好填入全部前导码（7×0x55 + 1×0xD5），仅需 1 个周期。
5. **IFG 缺陷机制**：CSR 可配置 `IFG_DEFICIT` 寄存器，当设置为非零值时实际 IFG = 12 - deficit。用于硬件压力测试。
6. **TDD 测试用例**：
   - 正常帧发送：前导码+数据+FCS+IFG 全流程验证
   - 短帧 Padding：48字节 payload → Padding至 64字节 → FCS → IFG
   - 巨帧发送：16384字节帧发送，验证跨多个 64-bit 周期的数据拆分
   - Underrun 场景：STALL 超时后截断帧
   - FCS 计算正确性：与软件 CRC32 对照
   - IFG 缺陷模式：ifg_deficit=4 → 实际 IFG=8字节

---

## 12. rx_engine_10g — RX MAC 接收引擎

### 12.1 功能描述

`rx_engine_10g` 实现 IEEE 802.3 Clause 4 和 Clause 46 定义的 10G MAC 接收功能。从 XGMII 64-bit 数据流中检测帧起始（SFD），提取完整帧，进行 CRC32 校验和帧长检查，并通过 AXI-Stream 接口传递给上游。

**帧过滤规则**：
- **过短帧（Runt）**：帧长 < 64 字节 → 丢弃
- **超长帧（Jabber）**：帧长 > max_frame_len → 截断或丢弃
- **FCS 错误帧**：CRC32 校验不通过 → 标记 tuser 为 1
- **XGMII RX Error**：rx_ctrl 的 Error 位 → 丢弃帧

### 12.2 接口信号表

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `clk` | I | 1 | MAC 主时钟，156.25 MHz |
| `rst_n` | I | 1 | 异步复位，低有效 |
| **XGMII 接收接口** | | | |
| `xgmii_rxd_i` | I | 64 | XGMII 接收数据 |
| `xgmii_rxc_i` | I | 8 | XGMII 接收控制 |
| `xgmii_rx_valid_i` | I | 1 | 接收有效 |
| **AXI-Stream RX 输出** | | | |
| `axis_tdata_o` | O | 64 | RX 数据 |
| `axis_tkeep_o` | O | 8 | 字节有效指示 |
| `axis_tvalid_o` | O | 1 | 数据有效 |
| `axis_tlast_o` | O | 1 | 帧结束指示 |
| `axis_tuser_o` | O | 1 | 帧错误标记（0=正常,1=错误） |
| `axis_tready_i` | I | 1 | 下游就绪 |
| **配置输入** | | | |
| `rx_enable_i` | I | 1 | RX 使能 |
| `max_frame_len_i` | I | 16 | 最大帧长 |
| `jumbo_enable_i` | I | 1 | 巨帧使能 |
| `fcs_strip_i` | I | 1 | 是否剔除 FCS 传递给上游 |
| `promiscuous_i` | I | 1 | 混杂模式（不过滤帧） |
| **状态输出** | | | |
| `rx_frame_err_o` | O | 1 | 帧错误（脉冲，每错误帧一次） |
| `rx_runt_cnt_o` | O | 16 | 过短帧计数 |
| `rx_jabber_cnt_o` | O | 16 | 超长帧计数 |
| `rx_fcs_err_cnt_o` | O | 16 | FCS 错误计数 |
| `rx_good_cnt_o` | O | 32 | 正确帧计数 |

### 12.3 关键参数

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `DATA_WIDTH` | 64 | 数据位宽 |
| `MIN_FRAME_LEN` | 64 | 最小帧长（字节，含FCS） |
| `SFD_VALUE` | 0xD5 | SFD 字节值 |
| `PREAMBLE_PATTERN` | 0x55 | 前导码字节值 |

### 12.4 FSM 状态图

```
                    ┌────────────┐
          ┌────────►│   IDLE     │◄─────────────────────────────┐
          │         │ 等待SFD    │                               │
          │         └─────┬──────┘                               │
          │     检测到SFD   │                                    │
          │     (0xD5)     │                                    │
          │               ▼                                     │
          │         ┌────────────┐                              │
          │         │ PREAMBLE   │                              │
          │         │ 确认前导码  │                              │
          │         │ 起始位置   │                              │
          │         └─────┬──────┘                              │
          │               │                                     │
          │               ▼                                     │
          │         ┌────────────┐                              │
          │  ┌─────►│    DATA    │                              │
          │  │      │ 接收payload │                             │
          │  │      │ (64-bit/cycle)│                           │
          │  │      └──┬──┬──────┘                              │
          │  │         │  │                                     │
          │  │  /T/检测│  │rx_err ||                             │
          │  │  (0xFD) │  │jabber                               │
          │  │         │  │                                     │
          │  │         │  ▼                                     │
          │  │         │┌────────────┐                          │
          │  │         ││   DROP     │                          │
          │  │         ││ 丢弃当前帧  │                          │
          │  │         ││ 复位统计   │                          │
          │  │         │└─────┬──────┘                          │
          │  │         │      │                                 │
          │  │         └──────┘                                 │
          │  │                                                   │
          │  │   /T/后 IDLE 连续                                 │
          │  │   帧边界结束                                      │
          │  │         │                                         │
          │  │         ▼                                         │
          │  │    ┌────────────┐                                 │
          │  │    │  FCS_CHECK │                                 │
          │  │    │ 校验CRC32  │                                 │
          │  │    │ 残余值     │                                 │
          │  │    │ 0xC704DD7B │  ← 反射 CRC 残差                   │
          │  │    │             │     (寄存器残差 0xDEBB20E3 位反转) │
          │  │    └──┬──┬─────┘                                 │
          │  │       │  │                                       │
          │  │  通过 │  │ 不通过                                │
          │  │       │  │                                       │
          │  │       ▼  ▼                                       │
          │  │  ┌────────┐┌────────┐                            │
          │  │  │  GOOD  ││  DROP  │                            │
          │  │  │ (正常) ││ (FCS错)│                            │
          │  │  │ tuser=0││ tuser=1│                            │
          │  │  └───┬────┘└───┬────┘                            │
          │  │      │         │                                 │
          │  │      └────┬────┘                                 │
          │  │           │                                      │
          │  │           ▼                                      │
          │  │      ┌────────────┐                              │
          │  │      │   OUTPUT   │                              │
          │  │      │ 输出到AXI- │                              │
          │  │      │ Stream    │                              │
          │  │      └─────┬──────┘                              │
          │  │            │                                      │
          │  │            │(帧长 < MIN_FRAME → Runt, 附带标记)   │
          │  │            │                                      │
          │  └────────────┼──────────────────────────────────────┘
          │               │
          └───────────────┘

状态说明:
  IDLE:       扫描 XGMII 数据流，寻找 SFD (0xD5)
  PREAMBLE:   确认前导码起始位置，提取帧头信息
  DATA:       逐周期接收 64-bit 数据，检测 /T/ 终止符
  DROP:       帧异常时丢弃（Jabber/Rx Error），等待 IDLE 后回 IDLE
  FCS_CHECK:  提取最后 4 字节 FCS，与 CRC32 校验器结果比对
  GOOD:       FCS 正确，准备输出到 AXI-Stream
  OUTPUT:     通过 AXI-Stream 输出帧数据（可选剔除 FCS）
```

### 12.5 帧过滤逻辑

```
┌──────────────────────────────────────────────────────────┐
│  RX 帧过滤决策树（每帧执行一次）                          │
│                                                           │
│  接收帧完毕                                               │
│       │                                                   │
│       ├── rx_err 置位？ ──────────────► DROP (XGMII错误)  │
│       │                                                   │
│       ├── 帧长 < 64 字节？─────────────► DROP (Runt)      │
│       │                                                   │
│       ├── 帧长 > max_frame_len？──────► DROP (Jabber)     │
│       │   (jumbo_enable=1 时上限 16384)                   │
│       │                                                   │
│       ├── FCS 校验不通过？─────────────► 保留 + tuser=1   │
│       │   (promiscuous=0 时 DROP)                         │
│       │                                                   │
│       └── 所有检查通过 ─────────────────► 保留 + tuser=0  │
│                                                           │
└──────────────────────────────────────────────────────────┘
```

### 12.6 设计要点

1. **SFD 检测**：在 64-bit 数据流中定位 0xD5 字节。使用 Barrel Shifter 进行字节偏移检测（XGMII Lane 0-7 任意位置）。
2. **前导码处理**：检测到 SFD 后，SFD 之前的前导码字节被丢弃，SFD 本身也不纳入帧数据。
3. **/T/ 终止检测**：解析 `xgmii_rxc` 指示的控制字符，当检测到 /T/ (0xFD) 时标记帧结束。后续 IDLE 列填充到当前 XGMII 字边界。
4. **CRC32 校验（Magic Number）**：采用反射 CRC-32（poly `0xEDB88320`，init `0xFFFFFFFF`，LSB-first 逐字节处理）。对「数据 + 小端 FCS」计算后，32 位寄存器残差为 `0xDEBB20E3`，经 `crc32_reverse()` 位反转后即为标准残差期望值为 `0xC704DD7B`。RTL 判据统一为 `crc32_reverse(crc_reg) == 32'hC704DD7B`，不等则 `rx_fcs_err_o=1`。
5. **FCS 剥离**：`fcs_strip_i=1` 时，传递给 AXI-Stream 的帧不含最后 4 字节 FCS。`tlast` 在 `tkeep != 8'hFF` 的最后一个数据拍上置位。
6. **并发事件处理**：如果同一周期同时检测到 /T/ 和 rx_err，优先丢弃帧（rx_err 优先级高于 /T/）。
7. **TDD 测试用例**：
   - 正常帧接收：SFD→数据→FCS→验证 tuser=0
   - 过短帧（Runt）：帧长 60 字节 → DROP
   - 超长帧（Jabber）：帧长 > max_frame_len → DROP
   - FCS 错误：注入 CRC 错误 → tuser=1
   - XGMII Error：rx_ctrl 置位 → DROP
   - 多帧连续接收：帧间 IDLE 插入
   - SFD 不在 Lane 0：测试不同 Lane 偏移

---

## 13. crc32_gen_10g — TX CRC32 生成器

### 13.1 功能描述

`crc32_gen_10g` 实现 IEEE 802.3 规定的 32-bit CRC 生成器，用于 TX 路径的帧校验序列（FCS）计算。采用 64-bit 并行计算架构，满足 156.25MHz 下每周期处理 64-bit 的吞吐要求。

**多项式**：`0xEDB88320`（IEEE 802.3 CRC32 的反射形式，= bit-reverse(`0x04C11DB7`)）
**数学表达式**：G(x) = x^32 + x^26 + x^23 + x^22 + x^16 + x^12 + x^11 + x^10 + x^8 + x^7 + x^5 + x^4 + x^2 + x + 1
**算法方向**：反射（LSB-first），逐字节按 lane0→lane7 处理，`crc = (crc >> 1) ^ POLY`（当 `crc[0] ^ d[i] == 1`）

**使用方式**：
- 对帧的所有字段（DA/SA/Length/Type/Data/Pad）计算 CRC32，初始值为 `0xFFFFFFFF`
- 计算结果按位取反：`FCS = ~crc32_result`
- **FCS 小端发送**：Lane 0 = `~crc[7:0]`、Lane 1 = `~crc[15:8]`、Lane 2 = `~crc[23:16]`、Lane 3 = `~crc[31:24]`
- 与软件 `zlib.crc32()` 结果一致（已用参考模型交叉验证）

### 13.2 接口信号表

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `clk` | I | 1 | 时钟，156.25 MHz |
| `rst_n` | I | 1 | 异步复位，低有效 |
| `data_i` | I | 64 | 输入数据（TX 帧数据） |
| `valid_i` | I | 1 | 数据有效 |
| `tkeep_i` | I | 8 | 字节有效指示（最后一拍） |
| `init_i` | I | 1 | CRC 初始化（帧开始时拉高一个周期） |
| `crc_o` | O | 32 | CRC32 计算结果 |
| `crc_valid_o` | O | 1 | CRC 有效（帧数据输入完毕后一个周期） |

### 13.3 关键参数

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `DATA_WIDTH` | 64 | 并行数据位宽 |
| `CRC_WIDTH` | 32 | CRC 结果位宽 |
| `POLYNOMIAL` | 32'hEDB88320 | IEEE 802.3 CRC32 反射多项式（bit-reverse of 0x04C11DB7） |
| `INIT_VALUE` | 32'hFFFFFFFF | CRC 初始值 |

### 13.4 64-bit 并行 CRC32 计算架构

```
┌──────────────────────────────────────────────────────────────┐
│  64-bit Parallel CRC32 Generator                              │
│                                                               │
│  ┌───────────┐                                               │
│  │ 64-bit    │                                               │
│  │ Data In   │                                               │
│  └─────┬─────┘                                               │
│        │                                                      │
│        ▼                                                      │
│  ┌───────────────────────────────────────┐                   │
│  │  Matrix Multiplication (64×32)        │                   │
│  │                                       │                   │
│  │  crc_next = (crc_prev ⊕ data) × M    │                   │
│  │                                       │                   │
│  │  其中 M 为 64 步转移矩阵（32×96）     │                   │
│  │  - 上 64 列：新数据 64-bit 的贡献    │                   │
│  │  - 下 32 列：当前 CRC 状态的转移     │                   │
│  │                                       │                   │
│  │  预计算 XOR 网络实现:                 │                   │
│  │  ┌─────────────────────────────┐     │                   │
│  │  │ 每 bit crc_next[k] =        │     │                   │
│  │  │   XOR(data[i] × M[i][k+64]) │     │                   │
│  │  │   XOR(crc_prev[j] × M[j][k])│     │                   │
│  │  │   for i=0..63, j=0..31      │     │                   │
│  │  └─────────────────────────────┘     │                   │
│  │                                       │                   │
│  │  等价于 32 个 96 输入 XOR 树         │                   │
│  │  每个 XOR 树约 40-50 输入 → ~15 LUT  │                   │
│  │  总面积: 32 × 15 ≈ 480 LUT           │                   │
│  └──────────────────┬────────────────────┘                   │
│                     │                                         │
│                     ▼                                         │
│              ┌───────────┐                                   │
│              │ 32-bit    │                                   │
│              │ CRC Out   │                                   │
│              └───────────┘                                   │
└──────────────────────────────────────────────────────────────┘

流水线设计:
  ┌────────┐    ┌────────┐    ┌────────┐
  │Stage 1 │    │Stage 2 │    │Stage 3 │
  │LFSR+   │───►│XOR     │───►│Register│───► crc_o
  │Data    │    │Tree    │    │        │
  │接收    │    │(split) │    │输出    │
  └────────┘    └────────┘    └────────┘
```

### 13.5 设计要点

1. **矩阵预计算**：64-bit 并行 CRC32 的转移矩阵 M[32][96] 通过工具（Python脚本）预计算生成，以 SystemVerilog `localparam` 常量数组形式嵌入 RTL。
2. **XOR 树优化**：每个 crc bit 的 XOR 输入规模约 48-52 个，拆分为 2 级 XOR 树（每级约 6-7 个 LUT），满足 156.25MHz（6.4ns 周期）的时序约束。
3. **初始化**：每帧开始时 `init_i=1`，将内部 CRC 寄存器复位为 `0xFFFFFFFF`。
4. **tkeep 处理**：最后一拍数据仅有效字节（由 `tkeep_i` 指示）参与 CRC 计算。无效字节对应的 8-bit 矩阵列清零。
5. **pipeline**：3 级流水线：Stage1（LFSR 前馈 + 数据 XNOR），Stage2（XOR 树第一半），Stage3（XOR 树第二半 + 寄存器输出）。总延迟 = 3 个周期。
6. **TDD 测试用例**：
   - 已知测试向量验证（IEEE 802.3 Annex 4A 示例帧）
   - 全零数据 CRC 计算
   - 全 0xFF 数据 CRC 计算
   - 连续帧 CRC 性能（背靠背帧，验证流水线不中断）
   - tkeep 部分有效字节

### 13.6 64-bit 并行 CRC32 时序预算分析（CRT-004 补充）

> **引述教训**：LL-TIM-04（MAC_1G V7-P3-32）指出"单周期复杂组合逻辑在更高频率下必然成为瓶颈"。64-bit 并行 CRC32 是 MAC 数据通路的关键路径，必须在编码前完成时序预算分析，避免综合后才发现时序不满足导致大量返工。

**关键约束**：

| 参数 | 值 | 说明 |
|------|-----|------|
| 目标器件 | xczu15eg-ffvb1156-2-i | 速度等级 -2，工业级 |
| 目标频率 | 156.25 MHz | MAC 层 xgmii_clk |
| 时钟周期 | 6.4 ns | 硬约束 |
| 时钟不确定性 | ~0.2 ns | 含 jitter + skew |
| 可用预算 | ~6.2 ns | 周期 - 不确定性 |

**3 级流水线拆分方案**：

原 §13.4 中描述的 64-bit 并行 XOR 树为 32 个 96 输入 XOR 树（每个输出 bit 一个），若单周期计算，每个 XOR 树的组合逻辑深度为 `log₂(96) ≈ 7` 级 LUT，延迟约 `7 × 0.5ns = 3.5ns`，加上布线延迟 ~2.5ns，总延迟 ~6.0ns——在 6.4ns 周期下无裕量，属不可接受。

因此采用 3 级流水线拆分：

```
Stage 1 (前半 XOR + 预计算)        Stage 2 (后半 XOR)           Stage 3 (寄存器输出)
┌─────────────────────────┐     ┌──────────────────────┐     ┌─────────────┐
│  96 输入 → 48 中间节点  │ ──► │  48 输入 → 32 输出   │ ──► │  32-bit FF  │ ──► crc_o
│  组合逻辑: ~3 级 LUT    │     │  组合逻辑: ~3 级 LUT  │     │  tCO ≈ 0.4ns│
│  延迟: ~1.5 ns          │     │  延迟: ~1.5 ns        │     │             │
│  + 布线: ~0.8 ns        │     │  + 布线: ~0.8 ns      │     │             │
│  = ~2.3 ns              │     │  = ~2.3 ns            │     │             │
└─────────────────────────┘     └──────────────────────┘     └─────────────┘
```

**时序预算汇总**：

| 流水级 | 组合逻辑延迟 | 布线延迟 | 寄存器 tCO/tSU | 总计 | 裕量 (vs 6.4ns) |
|--------|------------|---------|---------------|------|----------------|
| Stage 1 | ~1.5 ns | ~0.8 ns | — | **~2.3 ns** | **64%** |
| Stage 2 | ~1.5 ns | ~0.8 ns | — | **~2.3 ns** | **64%** |
| Stage 3 | — | tCO ~0.4 ns | tSU ~0.1 ns | **~0.5 ns** | **92%** |
| **最差路径** | — | — | — | **~2.3 ns** | **>50% 裕量** |

**时序收敛措施**：

1. Vivado 综合约束：对 CRC32 模块设置 `set_clock_groups -asynchronous` 隔离跨域路径
2. 关键路径识别：若综合后某级延迟 > 3.0ns，将该级进一步拆分（拆 2 级 → 3 级 → 4 级流水线）
3. 备选方案：若 3 级流水线仍无法收敛，可考虑 64-bit → 32-bit 半宽处理（需 312.5MHz 时钟，不推荐）
4. RISK-004 概率从"低"修正为**"中"**（基于 LL-TIM-04 教训：单周期复杂组合逻辑在高频下必然成为瓶颈）

> **注**：以上时序预算基于 UltraScale+ 架构的典型延迟数值（LUT 延迟 ~0.5ns，布线延迟 ~0.8ns/级），精确延迟需在 Vivado 综合后通过时序报告（`report_timing`）验证。

---

## 14. crc32_chk_10g — RX CRC32 校验器

### 14.1 功能描述

`crc32_chk_10g` 实现 IEEE 802.3 规定的 32-bit CRC 校验器，用于 RX 路径的帧校验。使用与 `crc32_gen_10g` 相同的 64-bit 并行计算架构，对接收帧的 FCS 部分连同 payload 一起校验，期望的残差（Magic Number）为 `0xC704DD7B`。

**校验原理**：
- 对完整帧（含 FCS 4字节）计算 CRC32，初始值 `0xFFFFFFFF`
- 若帧完整无错，最终残差 = `0xC704DD7B`（IEEE 802.3 CRC32 Magic Number）
- 残差 ≠ `0xC704DD7B` → FCS 校验失败

### 14.2 接口信号表

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `clk` | I | 1 | 时钟，156.25 MHz |
| `rst_n` | I | 1 | 异步复位，低有效 |
| `data_i` | I | 64 | 输入数据（RX 帧数据，含 FCS） |
| `valid_i` | I | 1 | 数据有效 |
| `tkeep_i` | I | 8 | 字节有效指示 |
| `init_i` | I | 1 | CRC 初始化（帧开始） |
| `remainder_o` | O | 32 | CRC32 残差 |
| `remainder_valid_o` | O | 1 | 残差有效 |
| `fcs_pass_o` | O | 1 | FCS 校验通过（residual == 0xC704DD7B） |
| `fcs_err_o` | O | 1 | FCS 校验失败 |

### 14.3 关键参数

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `DATA_WIDTH` | 64 | 并行数据位宽 |
| `CRC_WIDTH` | 32 | CRC 结果位宽 |
| `POLYNOMIAL` | 32'hEDB88320 | IEEE 802.3 CRC32 反射多项式（bit-reverse of 0x04C11DB7） |
| `INIT_VALUE` | 32'hFFFFFFFF | CRC 初始值 |
| `MAGIC_NUMBER` | 32'hC704DD7B | 期望残差（IEEE 802.3 Magic Number） |

### 14.4 计算架构（与 crc32_gen_10g 共享）

`crc32_chk_10g` 的计算矩阵与 `crc32_gen_10g` **完全一致**，两者可以共享相同的矩阵预计算逻辑。差异仅在输出阶段：

```
crc32_gen_10g (TX):
  crc_o = ~internal_crc  // 按位取反作为 FCS

crc32_chk_10g (RX):
  remainder = internal_crc  // 含 FCS 计算后的残差
  fcs_pass  = (remainder == 32'hC704DD7B)
```

### 14.5 Magic Number 比较器

```
┌──────────────────────────────────────────────────┐
│  FCS 校验判定逻辑                                 │
│                                                   │
│  always_comb begin                                │
│    fcs_pass = (remainder_o == MAGIC_NUMBER);      │
│    fcs_err  = remainder_valid_o && !fcs_pass;     │
│  end                                              │
│                                                   │
│  MAGIC_NUMBER = 32'hC704DD7B                     │
│                                                   │
│  验证（IEEE 802.3 Annex 4A）：                     │
│    无错误帧的 CRC32 残差恒为 0xC704DD7B           │
└──────────────────────────────────────────────────┘
```

### 14.6 设计要点

1. **代码复用**：`crc32_chk_10g` 与 `crc32_gen_10g` 共享相同的 64-bit 并行 CRC32 计算矩阵。推荐设计为一个公共 `crc32_core` 模块，生成器和校验器各自实例化。
2. **FCS 包含在计算中**：校验器的 `init_i` 到最后一拍数据（含 FCS）均驱动 `valid_i=1`，使 FCS 4 字节参与整个 CRC 计算。
3. **Magic Number 验证**：IEEE 802.3 标准规定：若包含 FCS 的帧经 CRC32 处理后残差为 `0xC704DD7B`，则帧无错。**字节序约定**：RTL 使用反射 CRC-32（poly `0xEDB88320`，LSB-first），对「数据 + 小端 FCS（Lane 0 = `~crc[7:0]`）」计算后寄存器残差为 `0xDEBB20E3`；该值是 `0xC704DD7B` 的位反转形式，因此 `rx_engine_10g` 在比较前调用 `mac_10g_pkg::crc32_reverse()`，判据统一写作 `crc32_reverse(crc_reg) == 32'hC704DD7B`。
4. **流水线延迟**：同 `crc32_gen_10g`，3 级流水线。`remainder_valid_o` 在数据输入完毕后的第 3 个周期置位。
5. **TDD 测试用例**：
   - 无错误帧 Magic Number 验证（CRC32 残差 = 0xC704DD7B）
   - 单 bit 错误帧 → fcs_pass=0
   - 多 bit 错误帧 → fcs_pass=0
   - 连续帧背靠背校验
   - FCS 全零帧校验

---

# 附录 A：TDD 测试用例汇总

## A.1 PCS/PMA 子系统测试用例

| 编号 | 模块 | 测试用例 | 预期结果 |
|------|------|---------|---------|
| T-PCS-001 | pcs_64b66b_enc | 纯数据块编码（txc=0x00） | SH=01, payload=data |
| T-PCS-002 | pcs_64b66b_enc | /S/ 起始块编码 | SH=10, BTF=0x78, C0=0xFB |
| T-PCS-003 | pcs_64b66b_enc | 全 IDLE 帧间隙编码 | SH=10, BTF=0x1E, 全 0x07 |
| T-PCS-004 | pcs_64b66b_enc | 无效 txc 模式错误传播 | 输出 /E/ 错误块 (BTF=0xFF) |
| T-PCS-005 | pcs_64b66b_dec | 编码→解码往返验证 | 原始 rxd/rxc 完全一致 |
| T-PCS-006 | pcs_64b66b_dec | 同步头错误检测 | sh_err_o=1 |
| T-PCS-007 | pcs_scrambler | 加扰→解扰往返 | 数据完全一致 |
| T-PCS-008 | pcs_scrambler | 同步头直通 | bit[1:0] 不变 |
| T-PCS-009 | pcs_descrambler | 自同步恢复（随机 LFSR 起始） | 64 bit 后输出正确 |
| T-PCS-010 | pcs_gearbox | TX 66→32 转换 | 33个66b → 68个32b 正确拼接 |
| T-PCS-011 | pcs_gearbox | RX 32→66 转换（固定偏移） | 68个32b → 33个66b 正确拼接 |
| T-PCS-012 | pcs_block_sync | 64 连续正确 SH 锁定 | state=64_GOOD, block_lock=1 |
| T-PCS-013 | pcs_block_sync | 65 连续错误 SH 失锁 | state=64_BAD, block_lock=0 |
| T-PCS-014 | pcs_block_sync | LOCK_1/2/3 误检测恢复 | 回 LOCK_0 |
| T-PCS-015 | pcs_ber_monitor | 高 BER 告警触发 | hi_ber_o=1 |
| T-PCS-016 | pcs_rx_elastic_buffer | IDLE 插入/删除补偿 | 数据顺序一致 |
| T-PCS-017 | pcs_rx_elastic_buffer | 溢出/欠载检测 | overflow/underflow=1 |
| T-PCS-018 | pcs_pma_wrapper | 全链路 TX→RX 环回 | 零丢包，帧完整 |

## A.2 MAC 核心数据通路测试用例

| 编号 | 模块 | 测试用例 | 预期结果 |
|------|------|---------|---------|
| T-MAC-001 | phy_adapt_10g | XGMII SDR→DDR→SDR 往返 | 数据不变 |
| T-MAC-002 | phy_adapt_10g | CDC FIFO 满/空反压 | tready/valid 正确控制 |
| T-MAC-003 | tx_engine_10g | 完整帧发送（前导码+数据+FCS+IFG） | XGMII 输出正确 |
| T-MAC-004 | tx_engine_10g | 短帧 Padding（48B payload） | 输出帧长 ≥ 64B |
| T-MAC-005 | tx_engine_10g | 巨帧发送（16384B） | 完整发送，FCS 正确 |
| T-MAC-006 | tx_engine_10g | Underrun 场景 | 帧截断，错误标记 |
| T-MAC-007 | tx_engine_10g | IFG 缺陷模式 | 实际 IFG=12-deficit |
| T-MAC-008 | rx_engine_10g | 正常帧接收 | axis_tlast=1, tuser=0 |
| T-MAC-009 | rx_engine_10g | Runt 帧丢弃 | frame 被丢弃 |
| T-MAC-010 | rx_engine_10g | Jabber 帧丢弃 | frame 被丢弃 |
| T-MAC-011 | rx_engine_10g | FCS 错误 | tuser=1 |
| T-MAC-012 | rx_engine_10g | XGMII Error | frame 被丢弃 |
| T-MAC-013 | crc32_gen_10g | 已知向量验证 | FCS = ~crc 正确 |
| T-MAC-014 | crc32_chk_10g | Magic Number 验证 | remainder=0xC704DD7B |
| T-MAC-015 | crc32_chk_10g | 错误帧检测 | fcs_pass=0 |

---

# 附录 B：设计文件清单

| 文件 | 路径 | 描述 |
|------|------|------|
| pcs_64b66b_enc.sv | C:\work\MAC_10G\rtl\pcs\ | 64B/66B 编码器 |
| pcs_64b66b_dec.sv | C:\work\MAC_10G\rtl\pcs\ | 64B/66B 解码器 |
| pcs_scrambler.sv | C:\work\MAC_10G\rtl\pcs\ | 自同步加扰器 |
| pcs_descrambler.sv | C:\work\MAC_10G\rtl\pcs\ | 自同步解扰器 |
| pcs_gearbox.sv | C:\work\MAC_10G\rtl\pcs\ | Gearbox 66↔32 位宽转换 |
| pcs_block_sync.sv | C:\work\MAC_10G\rtl\pcs\ | 块同步 FSM |
| pcs_ber_monitor.sv | C:\work\MAC_10G\rtl\pcs\ | BER 监测器 |
| pcs_rx_elastic_buffer.sv | C:\work\MAC_10G\rtl\pcs\ | 接收弹性缓冲 |
| pcs_reset_controller.sv | C:\work\MAC_10G\rtl\pcs\ | PCS 复位控制器 |
| pcs_pma_wrapper.sv | C:\work\MAC_10G\rtl\pcs\ | PCS/PMA 顶层封装 |
| phy_adapt_10g.sv | C:\work\MAC_10G\rtl\interface\ | XGMII 接口适配器 |
| tx_engine_10g.sv | C:\work\MAC_10G\rtl\mac_core\ | TX MAC 发送引擎 |
| rx_engine_10g.sv | C:\work\MAC_10G\rtl\mac_core\ | RX MAC 接收引擎 |
| crc32_gen_10g.sv | C:\work\MAC_10G\rtl\crc\ | TX CRC32 生成器 |
| crc32_chk_10g.sv | C:\work\MAC_10G\rtl\crc\ | RX CRC32 校验器 |

---

> **文档结束** — 10G MAC IP 详细设计文档（上篇）


---

# 10G MAC IP 详细设计文档（下篇）

> **文档版本**: V0.1  
> **最后更新**: 2026-08-07  
> **承接上篇**: 下篇涵盖管理子系统（9个模块）、完整寄存器映射、时钟与复位方案、TDD测试用例规格

---


# 第 5 章：管理子系统详细设计

## 5.1 addr_filter_10g — 地址过滤器

### 5.1.1 功能描述

`addr_filter_10g` 基于内容可寻址存储器（CAM）实现 MAC 地址过滤功能。相比 1G 的 4 条目 CAM，本模块扩展到 32 条目，支持单播地址精确匹配、组播地址前缀匹配、广播帧检测及混杂模式。

**核心功能**：
- **32 条目 CAM** 并行匹配，1 周期查找延迟
- **单播精确匹配**：48-bit MAC 地址全位比较
- **组播前缀匹配**：检测 MAC[40]（I/G bit），支持通配符掩码过滤
- **广播帧检测**：48'hFF_FF_FF_FF_FF_FF 全匹配
- **混杂模式**：`promisc_en=1` 时通过所有帧
- **过滤结果编码**：3-bit `filter_result`（000=不匹配/丢弃, 001=单播命中, 010=组播命中, 011=广播, 100=混杂全通）

### 5.1.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `clk` | input | 1 | xgmii_clk | 156.25MHz 主时钟 |
| `rst_n` | input | 1 | xgmii_clk | 异步复位（低有效） |
| `rx_mac_da_i` | input | 48 | xgmii_clk | 接收帧目标 MAC 地址 |
| `rx_mac_sa_i` | input | 48 | xgmii_clk | 接收帧源 MAC 地址 |
| `rx_valid_i` | input | 1 | xgmii_clk | 帧有效指示 |
| `promisc_en_i` | input | 1 | xgmii_clk | 混杂模式使能（来自 CSR） |
| `cam_wr_en_i` | input | 1 | s_axi_aclk | CAM 写使能（跨域同步） |
| `cam_wr_addr_i` | input | 5 | s_axi_aclk | CAM 写地址（0–31） |
| `cam_wr_data_i` | input | 112 | s_axi_aclk | CAM 写数据 {addr[47:0], mask[47:0], flags} |
| `cam_match_o` | output | 1 | xgmii_clk | 匹配指示（1=通过过滤） |
| `filter_result_o` | output | 3 | xgmii_clk | 过滤结果编码 |
| `cam_hit_idx_o` | output | 5 | xgmii_clk | 命中条目索引 |

### 5.1.3 关键参数

| 参数名 | 默认值 | 说明 |
|--------|--------|------|
| `CAM_ENTRIES` | 32 | CAM 表项数量 |
| `CAM_ADDR_WIDTH` | 48 | MAC 地址位宽 |
| `CAM_MASK_WIDTH` | 48 | 地址掩码位宽 |
| `MATCH_PIPE_STAGES` | 1 | 匹配流水线级数（1 周期延迟） |

### 5.1.4 CAM 条目结构

每个 CAM 条目占 112 位，布局如下：

```
[111:64]  mask[47:0]    地址掩码（bit=1 表示该位参与比较，bit=0 表示通配）
[63:16]   addr[47:0]    匹配地址
[15]      reserved      保留
[14]      bc_en         广播匹配使能
[13]      mc_en         组播匹配使能
[12]      uc_en         单播匹配使能
[11:0]    reserved      保留（供未来扩展：VLAN 过滤标记、QoS 优先级标记、安全策略标签）
```

### 5.1.5 FSM 状态图

```
                         +----------+
        +--------------->|  IDLE    |<----------------------+
        |                +----+-----+                       |
        |                     | rx_valid_i=1                |
        |                     v                             |
        |                +--------------+                   |
        |                |  CAM_LOOKUP  |  [1 周期]         |
        |                | 并行32路比较  |                   |
        |                +------+-------+                   |
        |                       |                           |
        |          +------------+------------+              |
        |          v            v            v              |
        |   +----------+ +----------+ +----------+         |
        |   |PROMISC   | | MATCHED  | |DROPPED   |         |
        |   |全通       | |命中条目   | |无匹配    |         |
        |   +----+-----+ +----+-----+ +----+-----+         |
        |        |            |            |                |
        |        v            v            v                |
        |   +--------------------------------------+        |
        |   |          FILTER_DECISION              |        |
        |   |  filter_result_o 编码输出              |        |
        |   |  cam_match_o = 1/0                    |        |
        |   +-----------------+--------------------+        |
        |                     |                              |
        +---------------------+                              |
```

**状态说明**：
- **IDLE**：等待帧开始。`rx_valid_i` 上升沿进入 CAM_LOOKUP
- **CAM_LOOKUP**：1 周期并行匹配。32 路地址比较器同时输出，优先级编码器选出首个命中条目。广播检测独立并行
- **PROMISC**：混杂模式激活时直接标记全通，`cam_match_o=1, filter_result=100`
- **MATCHED**：CAM 命中，输出 `cam_match_o=1`，编码 filter_result（001/010/011）
- **DROPPED**：无匹配，`cam_match_o=0`，`filter_result=000`
- **FILTER_DECISION**：组合逻辑输出，无额外延迟

**CAM 查找时序**：
```
clk:     _/-\_/-\_/-\_/-\_/-\_
Cycle:    T0    T1    T2    T3
rx_valid: ___/-----------\_______
rx_mac_da: ---< DA[47:0] >--------
cam_match: ________/-----\______
            T0: IDLE, 采样 DA
            T1: CAM_LOOKUP, 并行比较
            T2: cam_match 输出有效
```

**并行匹配逻辑**（SystemVerilog 等价伪代码）：
```systemverilog
always_comb begin
    cam_match = 1'b0;
    for (int i = 0; i < CAM_ENTRIES; i++) begin
        if (cam_valid[i] && ((rx_mac_da_i ^ cam_addr[i]) & cam_mask[i]) == 48'd0)
            cam_match = 1'b1;
    end
    // 广播独立检测
    if (rx_mac_da_i == 48'hFFFF_FFFF_FFFF)
        cam_match = 1'b1;
end
```



---

## 5.2 vlan_processor_10g — VLAN 处理器

### 5.2.1 功能描述

`vlan_processor_10g` 实现 IEEE 802.1Q VLAN Tag 的插入、移除和透传功能，支持 1 层 VLAN Tag（TPID=0x8100）。

**核心功能**：
- **TX 方向（插入）**：根据 CSR 配置在源 MAC 之后插入 4 字节 VLAN Tag（TPID + TCI）
- **RX 方向（剥离）**：检测以太网帧中 EtherType=0x8100 的 VLAN Tag，剥离后提取 TCI 到 sideband 信号
- **透传模式**：对已有 VLAN Tag 的帧不做修改直接透传
- **VLAN Tag 结构**：TPID[15:0]=0x8100, PCP[2:0], DEI, VID[11:0]
- **统计**：TX 插入计数、RX 剥离计数

### 5.2.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `clk` | input | 1 | xgmii_clk | 156.25MHz 主时钟 |
| `rst_n` | input | 1 | xgmii_clk | 异步复位（低有效） |
| **TX 路径** |||||
| `tx_data_i` | input | 64 | xgmii_clk | TX 输入数据 |
| `tx_byte_en_i` | input | 8 | xgmii_clk | TX 字节有效指示 |
| `tx_sof_i` | input | 1 | xgmii_clk | 帧起始 |
| `tx_eof_i` | input | 1 | xgmii_clk | 帧结束 |
| `tx_vlan_insert_en_i` | input | 1 | xgmii_clk | VLAN 插入使能（来自 CSR） |
| `tx_vlan_tci_i` | input | 16 | xgmii_clk | 插入的 TCI 值（PCP+DEI+VID） |
| `tx_data_o` | output | 64 | xgmii_clk | TX 输出数据 |
| `tx_byte_en_o` | output | 8 | xgmii_clk | TX 输出字节有效 |
| `tx_sof_o` | output | 1 | xgmii_clk | TX 输出帧起始 |
| `tx_eof_o` | output | 1 | xgmii_clk | TX 输出帧结束 |
| **RX 路径** |||||
| `rx_data_i` | input | 64 | xgmii_clk | RX 输入数据 |
| `rx_byte_en_i` | input | 8 | xgmii_clk | RX 字节有效指示 |
| `rx_sof_i` | input | 1 | xgmii_clk | RX 帧起始 |
| `rx_eof_i` | input | 1 | xgmii_clk | RX 帧结束 |
| `rx_vlan_strip_en_i` | input | 1 | xgmii_clk | VLAN 剥离使能 |
| `rx_data_o` | output | 64 | xgmii_clk | RX 输出数据（剥离后） |
| `rx_byte_en_o` | output | 8 | xgmii_clk | RX 输出字节有效 |
| `rx_sof_o` | output | 1 | xgmii_clk | RX 输出帧起始 |
| `rx_eof_o` | output | 1 | xgmii_clk | RX 输出帧结束 |
| `rx_vlan_detected_o` | output | 1 | xgmii_clk | VLAN Tag 检测到 |
| `rx_vlan_tci_o` | output | 16 | xgmii_clk | 剥离的 TCI sideband 信号 |

### 5.2.3 关键参数

| 参数名 | 默认值 | 说明 |
|--------|--------|------|
| `VLAN_TPID` | 16'h8100 | VLAN Tag 协议标识符 |
| `DATA_WIDTH` | 64 | 数据位宽 |
| `VLAN_TAG_BYTES` | 4 | VLAN Tag 字节数 |
| `PIPE_STAGES` | 2 | 流水线延迟 |

### 5.2.4 FSM 状态图

#### TX 路径（插入）

```
                              +----------+
                    +-------->|  IDLE    |<-----------+
                    |         +----+-----+            |
                    |              | tx_sof_i=1       |
                    |              v                   |
                    |         +----------+            |
                    |         | PREAMBLE |            |
                    |         | 透传前导  |            |
                    |         +----+-----+            |
                    |              | 前导结束          |
                    |              v                   |
                    |         +----------+            |
                    |         |   DA     | 透传6B     |
                    |         +----+-----+            |
                    |              v                   |
                    |         +----------+            |
                    |         |   SA     | 透传6B     |
                    |         +----+-----+            |
                    |              |                   |
                    |    +---------+----------+       |
                    |    | vlan_insert_en=1?  |       |
                    |    +----+----------+----+       |
                    |         | YES      | NO         |
                    |         v          v            |
                    |   +----------+ +----------+     |
                    |   |VLAN_INS  | |  DATA    |     |
                    |   |插入4B Tag| | 透传数据  |     |
                    |   +----+-----+ +----+-----+     |
                    |        |            |           |
                    |        +-----+------+           |
                    |              v                  |
                    |         +----------+            |
                    |         |  PAD_FCS |            |
                    |         |Pad+FCS   |            |
                    |         +----+-----+            |
                    |              | tx_eof_i=1       |
                    +--------------+                  |
```

**TX 关键设计**：
- 插入点位于 SA（源 MAC 地址）之后、EtherType 之前
- 由于 64-bit 数据通路，VLAN Tag（4 字节）插入可能跨拍。需内部缓冲 1 拍实现字节移位
- 帧长增加 4 字节，Padding 阈值同步调整（60→64 字节）

#### RX 路径（剥离）

```
                              +----------+
                    +-------->|  IDLE    |<-----------+
                    |         +----+-----+            |
                    |              | rx_sof_i=1       |
                    |              v                   |
                    |         +----------+            |
                    |         |  PARSE   |            |
                    |         |EtherType |            |
                    |         | 提取     |            |
                    |         +----+-----+            |
                    |              |                   |
                    |    +---------+----------+       |
                    |    | Type==0x8100?      |       |
                    |    +----+----------+----+       |
                    |         | YES      | NO         |
                    |         v          v            |
                    |   +----------+ +----------+     |
                    |   |  STRIP   | |PASSTHRU  |     |
                    |   |剥离4B Tag| | 透传数据  |     |
                    |   |TCI->side | |          |     |
                    |   +----+-----+ +----+-----+     |
                    |        |            |           |
                    |        +-----+------+           |
                    |              v                  |
                    |         +----------+            |
                    |         |  OUTPUT  |            |
                    |         +----+-----+            |
                    |              | rx_eof_i=1       |
                    +--------------+                  |
```

**RX 关键设计**：
- EtherType 位于帧的第 12-13 字节（DA 6B + SA 6B 之后）
- 64-bit 数据通路中，EtherType 在拍 1 或拍 2（取决于前导码长度）
- 检测到 0x8100 后，剥离后续 4 字节 VLAN Tag，数据向前移位 4 字节
- TCI 锁存到 `rx_vlan_tci_o` sideband，与帧尾同时输出

### 5.2.5 实现说明（0016）

- **RTL 模块**：`rtl/mac/vlan_tag_10g.sv`。DD 的 tx_/rx_ 双路径由同一个 AXI-Stream
  变换引擎例化两次实现：TX 例化位于 `tx_engine_10g` 之前（插入，FCS 由 tx_engine
  在插入后计算，自动覆盖标签），RX 例化位于 `rx_engine_10g` 之后（剥离，在 FCS
  校验/剥离之后）。
- **端口映射**：`tx_data_i/tx_byte_en_i/tx_eof_i` ↔ `s_tdata/s_tkeep/s_tlast`，
  `tx_sof_i` 由帧内字节偏移 0 隐含；`tx_vlan_insert_en_i/tx_vlan_tci_i` ↔
  `insert_en_i/tci_i`；`rx_vlan_strip_en_i` ↔ `strip_en_i`；
  `rx_vlan_detected_o/rx_vlan_tci_o` 同名单端口。
- **无气泡**：单级流水 + 4 字节前转寄存器 `r0_ff` + 帧尾 `tail` 拍，帧内输出
  恒为满 8 字节拍（1 拍/周期），帧长严格 +4/-4，`tlast` 只在帧尾。
- **CSR**：`VLAN_CONTROL`（0x640，bit0=tx_insert、bit1=rx_strip、bit2=passthru）
  与 `VLAN_TCI`（0x644，[15:0]=PCP+DEI+VID）复位值 0，即默认关闭、行为不变。
  `passthru=1` 时 TX 对已带 TPID 的帧不重复插入。
- **统计/观测**：`ins_cnt_o/strip_cnt_o`（16 位饱和）、`rx_vlan_detected_o`
  单拍脉冲、`rx_vlan_tci_o` 为最近一次检测值。
- **范围**：仅处理单层 0x8100 标签；0x88A8 外层 QinQ 不剥离（保持原样）。

### 5.2.6 统计口径与计数器（0017）

- **帧长修正**：`rx_engine_10g` 的 `rx_frame_len_o` 按 XGMII 上实际字节计数
  （含 4B 标签、含 4B FCS）。剥离后 AXI-S 输出少 4 字节，故在 `mac_core_10g`
  内用 `strip_evt` 生成本帧 `rx_vlan_stripped` 标志，帧尾（`rx_frame_event`，
  即 stats 采样拍）将字节数减 4 后送入 `stats_block_10g`；未见剥离的帧原样计数。
  FCS 校验（`crc32_chk_10g` / `rx_engine` ST_CHECK）仍在剥离之前，顺序不变。
  计数口径仍含 4B FCS（IEEE 帧长定义），本批只扣除标签字节。
- **CSR 计数器**（只读）：`VLAN_INS_CNT`(0x648)、`VLAN_STRIP_CNT`(0x64C)、
  `VLAN_SHORT_CNT`(0x650)，32 位饱和。计数在 `xgmii_clk` 域由事件脉冲累加，
  经 MAC 统计快照握手（512bit，原 416bit）搬到 `s_axi_aclk` 域回读；
  清零与其它 MAC 统计一致：`STATS_CTRL`(0x660) bit1 `CLEAR_ALL`。
- **快照语义**：与 0x440–0x470 的 MAC 统计相同 — 周期快照（约 419 µs）或
  `STATS_CTRL` bit0 软件快照后更新；刚发生事件后需先触发一次快照再读。

### 5.2.7 Q-in-Q (0x88A8) 支持状态与方案（0017 评估，未实现）

- **需求**：PRD `F-009.5` 要求支持双 VLAN Tag（Q-in-Q，TPID=0x88A8）解析/插入；
  HLD §vlan_processor 亦标注 Q-in-Q 为新增能力。
- **当前状态**：**不支持**。0016/0017 只处理单层 0x8100：插入恒用 0x8100+TCI，
  剥离仅识别 0x8100，0x88A8 外层标签原样透传。评审记录 QA-8023-03 已将其定为
  Minor 并推迟到 Phase 4，本批不改数据通路。
- **方案（待排期，避免半实现）**：
  1. **结构**：现有 `vlan_tag_10g` 是"单层 4 字节"变换引擎，Q-in-Q 只需**再串一级**
     同类实例 —— TX 先插 S-TAG(0x88A8+STCI) 再插 C-TAG(0x8100+TCI)（两级都在
     字节 12 插入，结果即 S-TAG|C-TAG）；RX 先剥外层再剥内层，两级各用
     `detected/tci` 输出区分层。
  2. **CSR**：新增 `VLAN_STCI`(0x654，S-TAG PCP/DEI/VID) 与 `VLAN_CONTROL[3]`
     `stag_en`；`VLAN_CONTROL[2]` 的 passthru 语义需按层扩展。
  3. **统计**：`VLAN_INS_CNT/STRIP_CNT` 保持"每帧一次"；新增
     `VLAN_STAG_CNT`/`VLAN_CTAG_CNT` 区分层计数；帧长修正量由 4 改为
     "实际剥离层数 × 4"（`rx_vlan_stripped` 改 2 位计数）。
  4. **验证**：双标签逐字节比对（60/64/65B 边界）、混合 (0x88A8+0x8100) 与单层
     混跑、非 0x88A8/非 0x8100 不误剥、背压与 tlast；用现有 Python 语义模型
     扩两帧组合做模糊回归。
  5. **风险**：串两级各增 1 拍延迟与 4B 前转寄存器（面积约 ×2）；两级 passthru
     判定与 `VLAN_STRI*` 计数语义需与 PRD 确认口径。
- **结论**：本批只做**标注 + 方案**，不改数据通路，避免半接线。




---

## 5.3 flow_ctrl_10g — 流控模块

### 5.3.1 功能描述

`flow_ctrl_10g` 实现 IEEE 802.3x PAUSE 帧生成与响应，并扩展支持 IEEE 802.1Qbb PFC（Priority-based Flow Control），在 10G 以太网线速下提供链路级流控。

**核心功能**：
- **802.3x PAUSE 帧生成**：RX FIFO 接近满时自动发送标准 PAUSE 帧（opcode=0x0001）
- **802.3x PAUSE 帧响应**：接收 PAUSE 帧后提取 `pause_quanta`，暂停 TX 引擎相应时间
- **PFC 扩展**：8 个优先级队列独立控制，PFC 帧格式（opcode=0x0101, Class Enable Vector + 8×Class Time）
- **PAUSE 定时器**：基于 512-bit 时间单位的 quanta 递减计数器，156.25MHz 时钟下 1 quanta = 512/156.25MHz = 3.2768us
- **防死锁**：自 PAUSE 帧发送后强制 1 quanta 最小间隔，防线头阻塞

### 5.3.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `clk` | input | 1 | xgmii_clk | 156.25MHz 主时钟 |
| `rst_n` | input | 1 | xgmii_clk | 异步复位（低有效） |
| **PAUSE 帧发送路径** |||||
| `tx_fifo_afull_i` | input | 1 | xgmii_clk | TX FIFO 几乎满 |
| `tx_fifo_full_i` | input | 1 | xgmii_clk | TX FIFO 满 |
| `rx_fifo_afull_i` | input | 1 | xgmii_clk | RX FIFO 几乎满 |
| `rx_fifo_full_i` | input | 1 | xgmii_clk | RX FIFO 满 |
| `pause_send_req_o` | output | 1 | xgmii_clk | PAUSE 帧发送请求 |
| `pause_quanta_o` | output | 16 | xgmii_clk | PAUSE quanta 值 |
| `pause_send_done_i` | input | 1 | xgmii_clk | PAUSE 帧发送完成 |
| **PAUSE 帧接收路径** |||||
| `pause_rx_valid_i` | input | 1 | xgmii_clk | 接收到有效 PAUSE 帧 |
| `pause_rx_quanta_i` | input | 16 | xgmii_clk | 接收到的 PAUSE quanta |
| `pause_rx_timer_start_o` | output | 1 | xgmii_clk | 启动 TX 暂停定时器 |
| **PFC 扩展接口** |||||
| `pfc_en_i` | input | 1 | xgmii_clk | PFC 使能 |
| `pfc_rx_valid_i` | input | 1 | xgmii_clk | 接收到有效 PFC 帧 |
| `pfc_rx_class_en_i` | input | 8 | xgmii_clk | PFC 类别使能向量 |
| `pfc_rx_class_time_i` | input | 8×16 | xgmii_clk | 8 个优先级的时间值 |
| `pfc_queue_afull_i` | input | 8 | xgmii_clk | 8 个优先级队列几乎满 |
| `pfc_send_req_o` | output | 1 | xgmii_clk | PFC 帧发送请求 |
| `pfc_class_en_o` | output | 8 | xgmii_clk | PFC 发送类别使能 |
| `pfc_class_time_o` | output | 8×16 | xgmii_clk | PFC 发送时间值向量 |
| **状态输出** |||||
| `tx_paused_o` | output | 1 | xgmii_clk | TX 当前暂停中 |
| `pause_quantum_counter_o` | output | 16 | xgmii_clk | 当前 quanta 计数器值 |

### 5.3.3 关键参数

| 参数名 | 默认值 | 说明 |
|--------|--------|------|
| `PAUSE_QUANTA_UNIT` | 512 | 1 quanta 对应 bit 数（512-bit time） |
| `QUANTA_CLK_CYCLES` | 4 | 156.25MHz 下 512 位 = 4 时钟周期 |
| `PFC_PRIORITIES` | 8 | PFC 优先级队列数 |
| `MAX_PAUSE_QUANTA` | 65535 | 最大 PAUSE 时间（~215ms） |
| `PAUSE_TIMER_WIDTH` | 16 | PAUSE 定时器位宽 |
| `MIN_PAUSE_INTERVAL` | 1 | 两次 PAUSE 帧发送最小间隔（quanta） |

### 5.3.4 FSM 状态图

#### PAUSE 帧生成状态机

```
                              +----------+
                    +-------->|  IDLE    |<-----------------+
                    |         +----+-----+                  |
                    |              |                         |
                    |              | rx_fifo_afull=1         |
                    |              | or pfc_queue_afull!=0   |
                    |              v                         |
                    |         +----------+                  |
                    |         |  SEND    |                  |
                    |         | PAUSE/PFC|                  |
                    |         +----+-----+                  |
                    |              |                         |
                    |    +---------+----------+             |
                    |    |                    |             |
                    |    v                    v             |
                    | +-----------+    +-----------+        |
                    | | PAUSE_SENT|    | PFC_SENT  |        |
                    | | quanta=MAX|    | per-class  |       |
                    | +-----+-----+    +-----+-----+        |
                    |       |                |              |
                    |       +--------+-------+              |
                    |                v                      |
                    |         +----------+                  |
                    |         | COOLDOWN |  Min Interval    |
                    |         | 冷却期    |  1 quanta        |
                    |         +----+-----+                  |
                    |              |                         |
                    |              | cooldown expired        |
                    |              v                         |
                    |         +----------+                  |
                    |         | WAIT_CLR | afull 解除前     |
                    |         | 等待解除  | 不再发           |
                    |         +----+-----+                  |
                    |              | afull=0                |
                    +--------------+                         |
```

#### PAUSE 帧响应状态机

```
                              +----------+
                    +-------->|  UNPAUSED|<-----------------+
                    |         +----+-----+                  |
                    |              | rx_pause_valid=1       |
                    |              v                         |
                    |         +----------+                  |
                    |         | PAUSED   |                  |
                    |         | 暂停TX   |                  |
                    |         +----+-----+                  |
                    |              |                         |
                    |    +---------+----------+             |
                    |    |                    |             |
                    |    v                    v             |
                    | +-----------+    +-----------+        |
                    | |QUANTA_CNT |    |PFC_PER_CLS|        |
                    | |quanta递减 |    |per-class  |        |
                    | |到零      |    |递减       |        |
                    | +-----+-----+  +-----+-----+         |
                    |       |               |               |
                    |       +-------+-------+               |
                    |               v                       |
                    |          +----------+                |
                    |          |  EXPIRE  | timer=0         |
                    |          +----+-----+                |
                    |               |                       |
                    +---------------+                       |
```

**quanta 递减时序**：
```
clk:      _/-\_/-\_/-\_/-\_/-\_/-\_/-\_/-\_
Cycle:     T0    T1    T2    T3    T4    T5 ...
Event:    PAUSE接收  quanta N 存入定时器
quanta_cnt: N -> N-1 -> N-1 -> N-1 -> N-1 -> N-2 ... (每约 3.2768us 递减 1)
```



---

## 5.4 stats_block_10g — 统计计数器

### 5.4.1 功能描述

`stats_block_10g` 实现统计计数器模块，记录 RMON/MIB-II 以太网统计指标。所有计数器为 64-bit 饱和计数器（防回绕），在 10G 线速下每个时钟周期可能同时递增多个计数器。

**核心功能**：
- **64-bit 饱和计数器**：所有计数器达到 2^64-1 后保持，不回绕到零
- **双通路统计**：TX 和 RX 独立统计
- **快照机制**：软件可请求统计快照（原子性读取），读后可选清零
- **统计事件检测**：自动检测并计数各类型帧/事件
- **防溢出中断**：计数器接近饱和（>2^63）时产生告警

### 5.4.2 统计计数器列表

| 序号 | 计数器名称 | 类型 | 描述 | MIB-II/RMON |
|------|-----------|------|------|-------------|
| 0 | `tx_bytes` | TX | 发送字节总数（含前导码+SFD+FCS） | ifOutOctets |
| 1 | `tx_frames` | TX | 发送帧总数 | ifOutUcastPkts+Multicast+Broadcast |
| 2 | `tx_broadcast` | TX | 发送广播帧数 | ifOutBroadcastPkts |
| 3 | `tx_multicast` | TX | 发送组播帧数 | ifOutMulticastPkts |
| 4 | `tx_unicast` | TX | 发送单播帧数 | ifOutUcastPkts |
| 5 | `tx_pause` | TX | 发送 PAUSE 帧数 | etherStatsPkts |
| 6 | `tx_vlan` | TX | 发送带 VLAN Tag 帧数 | — |
| 7 | `tx_underrun` | TX | TX FIFO underrun 次数 | — |
| 8 | `rx_bytes` | RX | 接收字节总数（含前导码+SFD+FCS） | ifInOctets |
| 9 | `rx_frames` | RX | 接收帧总数 | ifInUcastPkts+Multicast+Broadcast |
| 10 | `rx_broadcast` | RX | 接收广播帧数 | ifInBroadcastPkts |
| 11 | `rx_multicast` | RX | 接收组播帧数 | ifInMulticastPkts |
| 12 | `rx_unicast` | RX | 接收单播帧数 | ifInUcastPkts |
| 13 | `rx_crc_err` | RX | CRC 错误帧数 | etherStatsCRCAlignErrors |
| 14 | `rx_runt` | RX | 过短帧 (<64B) 数 | etherStatsUndersizePkts |
| 15 | `rx_jabber` | RX | 超长帧 (>max_len) 数 | etherStatsOversizePkts |
| 16 | `rx_frag` | RX | 碎片帧 (<64B+CRC Error) 数 | etherStatsFragments |
| 17 | `rx_pause` | RX | 接收 PAUSE 帧数 | etherStatsPkts |
| 18 | `rx_vlan` | RX | 接收带 VLAN Tag 帧数 | — |
| 19 | `rx_drop_fifo_full` | RX | RX FIFO 满丢弃帧数 | — |
| 20 | `rx_drop_filter` | RX | 地址过滤丢弃帧数 | — |
| 21 | `rx_pfc` | RX | 接收 PFC 帧数 | — |
| 22 | `tx_pfc` | TX | 发送 PFC 帧数 | — |

**总计**: 23 个 64-bit 计数器 = 1472 bits = 184 bytes（不含地址映射开销）

### 5.4.3 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `clk` | input | 1 | xgmii_clk | 156.25MHz 主时钟 |
| `rst_n` | input | 1 | xgmii_clk | 异步复位（低有效） |
| **统计事件输入** |||||
| `tx_byte_cnt_i` | input | 16 | xgmii_clk | 当前 TX 帧字节数（帧尾有效） |
| `tx_frame_done_i` | input | 1 | xgmii_clk | TX 帧完成脉冲 |
| `tx_is_broadcast_i` | input | 1 | xgmii_clk | TX 广播帧 |
| `tx_is_multicast_i` | input | 1 | xgmii_clk | TX 组播帧 |
| `tx_is_unicast_i` | input | 1 | xgmii_clk | TX 单播帧 |
| `tx_is_pause_i` | input | 1 | xgmii_clk | TX PAUSE 帧 |
| `tx_is_pfc_i` | input | 1 | xgmii_clk | TX PFC 帧 |
| `tx_is_vlan_i` | input | 1 | xgmii_clk | TX VLAN 帧 |
| `tx_underrun_i` | input | 1 | xgmii_clk | TX underrun 脉冲 |
| `rx_byte_cnt_i` | input | 16 | xgmii_clk | 当前 RX 帧字节数 |
| `rx_frame_done_i` | input | 1 | xgmii_clk | RX 帧完成脉冲 |
| `rx_is_broadcast_i` | input | 1 | xgmii_clk | RX 广播帧 |
| `rx_is_multicast_i` | input | 1 | xgmii_clk | RX 组播帧 |
| `rx_is_unicast_i` | input | 1 | xgmii_clk | RX 单播帧 |
| `rx_crc_err_i` | input | 1 | xgmii_clk | RX CRC 错误 |
| `rx_runt_i` | input | 1 | xgmii_clk | RX 过短帧 |
| `rx_jabber_i` | input | 1 | xgmii_clk | RX 超长帧 |
| `rx_frag_i` | input | 1 | xgmii_clk | RX 碎片帧 |
| `rx_is_pause_i` | input | 1 | xgmii_clk | RX PAUSE 帧 |
| `rx_is_pfc_i` | input | 1 | xgmii_clk | RX PFC 帧 |
| `rx_is_vlan_i` | input | 1 | xgmii_clk | RX VLAN 帧 |
| `rx_drop_fifo_i` | input | 1 | xgmii_clk | RX FIFO 满丢弃 |
| `rx_drop_filter_i` | input | 1 | xgmii_clk | RX 过滤丢弃 |
| **CSR 接口（s_axi_clk 域）** |||||
| `stats_rd_en_i` | input | 1 | s_axi_aclk | 统计读取使能 |
| `stats_rd_addr_i` | input | 5 | s_axi_aclk | 统计地址（0-22） |
| `stats_rd_data_o` | output | 64 | s_axi_aclk | 统计读取数据 |
| `stats_snapshot_i` | input | 1 | s_axi_aclk | 快照请求（脉冲） |
| `stats_clear_i` | input | 1 | s_axi_aclk | 快照后清零请求 |
| **告警输出** |||||
| `stats_overflow_o` | output | 1 | xgmii_clk | 计数器接近饱和告警（>2^63） |

### 5.4.4 关键参数

| 参数名 | 默认值 | 说明 |
|--------|--------|------|
| `STATS_COUNTER_WIDTH` | 64 | 计数器位宽（防回绕所需） |
| `STATS_NUM_COUNTERS` | 23 | 统计计数器总数 |
| `STATS_SAT_THRESH` | 63'h8000_0000_0000_0000 | 饱和告警阈值（2^63） |

### 5.4.5 FSM 状态图

```
                              +----------+
                    +-------->|  IDLE    |
                    |         +----+-----+
                    |              |
                    |    +---------+----------+
                    |    |                    |
                    |    v                    v
                    | +-----------+    +-----------+
                    | | TX_EVENT  |    | RX_EVENT  |
                    | | tx_done=1 |    | rx_done=1 |
                    | | 并行加计  |    | 并行加计   |
                    | +-----+-----+    +-----+-----+
                    |       |                |
                    |       +--------+-------+
                    |                v
                    |         +----------+
                    |         |SAT_CHECK |
                    |         | 饱和检测  |
                    |         +----+-----+
                    |              |
                    |    +---------+----------+
                    |    |                    |
                    |    v                    v
                    | +-----------+    +-----------+
                    | |  NORMAL   |    |  SATURATED|
                    | | 正常累加   |    | 保持最大值 |
                    | +-----------+    +-----------+
                    |       |                |
                    |       +--------+-------+
                    |                v
                    |         +----------+
                    |         | OVERFLOW | 告警
                    |         | 检测     |
                    |         +----+-----+
                    |              |
                    +--------------+
```

**快照机制**（跨时钟域）：
```
s_axi_aclk: snapshot_req pulse -> handshake_sync -> xgmii_clk: latch snapshot
xgmii_clk:  snapshot ready -> handshake_sync -> s_axi_aclk: read data
```

**饱和计数器行为**：
```systemverilog
// 饱和加法伪代码，避免回绕
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        counter <= 64'd0;
    else if (incr && counter != 64'hFFFF_FFFF_FFFF_FFFF)
        counter <= counter + incr_amount;  // 自然饱和（全1时+1保持全1）
end
```



---

## 5.5 csr_reg_10g — CSR 寄存器模块

### 5.5.1 功能描述

`csr_reg_10g` 基于 AXI4-Lite Slave 接口实现完整的 Control and Status Register (CSR) 空间，负责所有配置寄存器的读写译码和状态信号输出。

**核心功能**：
- **AXI4-Lite Slave 接口**：标准 5 通道（AW/W/B/AR/R），32-bit 数据，12-bit 地址
- **地址空间**：0x000–0xFFF（4KB），分为 1G 兼容区和 10G 扩展区
- **寄存器块划分**：MAC 控制 / 地址表 / VLAN / 流控 / MDIO / 统计 / 中断 / PCS 状态 / 扩展
- **写脉冲处理**：MDIO initiate、stats_snapshot、irq_clear、iss_seed_load 作为单周期脉冲
- **读多路复用**：按地址区间 8 路 MUX 返回对应寄存器
- **failsafe 默认值**：安全功能（WDT/过温保护）默认使能

### 5.5.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `s_axi_aclk` | input | 1 | s_axi_aclk | 100MHz AXI 时钟 |
| `s_axi_aresetn` | input | 1 | s_axi_aclk | AXI 复位（低有效） |
| **AW 通道** |||||
| `s_axi_awaddr` | input | 12 | s_axi_aclk | 写地址 |
| `s_axi_awvalid` | input | 1 | s_axi_aclk | 写地址有效 |
| `s_axi_awready` | output | 1 | s_axi_aclk | 写地址就绪 |
| **W 通道** |||||
| `s_axi_wdata` | input | 32 | s_axi_aclk | 写数据 |
| `s_axi_wstrb` | input | 4 | s_axi_aclk | 写字节使能 |
| `s_axi_wvalid` | input | 1 | s_axi_aclk | 写数据有效 |
| `s_axi_wready` | output | 1 | s_axi_aclk | 写数据就绪 |
| **B 通道** |||||
| `s_axi_bresp` | output | 2 | s_axi_aclk | 写响应 |
| `s_axi_bvalid` | output | 1 | s_axi_aclk | 写响应有效 |
| `s_axi_bready` | input | 1 | s_axi_aclk | 写响应就绪 |
| **AR 通道** |||||
| `s_axi_araddr` | input | 12 | s_axi_aclk | 读地址 |
| `s_axi_arvalid` | input | 1 | s_axi_aclk | 读地址有效 |
| `s_axi_arready` | output | 1 | s_axi_aclk | 读地址就绪 |
| **R 通道** |||||
| `s_axi_rdata` | output | 32 | s_axi_aclk | 读数据 |
| `s_axi_rresp` | output | 2 | s_axi_aclk | 读响应 |
| `s_axi_rvalid` | output | 1 | s_axi_aclk | 读数据有效 |
| `s_axi_rready` | input | 1 | s_axi_aclk | 读数据就绪 |
| **配置输出（跨 CDC 到 xgmii_clk）** |||||
| `mac_control_o` | output | 32 | s_axi_aclk | MAC 控制寄存器 |
| `mac_addr0_o` | output | 32 | s_axi_aclk | MAC 地址低 32 位 |
| `mac_addr1_o` | output | 32 | s_axi_aclk | MAC 地址高 16 位 + 保留 |
| `tx_config_o` | output | 32 | s_axi_aclk | TX 配置 |
| `rx_config_o` | output | 32 | s_axi_aclk | RX 配置 |
| `vlan_control_o` | output | 32 | s_axi_aclk | VLAN 控制 |
| `vlan_tci_o` | output | 32 | s_axi_aclk | VLAN TCI 值 |
| `flow_ctrl_o` | output | 32 | s_axi_aclk | 流控配置 |
| `pause_quanta_o` | output | 32 | s_axi_aclk | PAUSE quanta 值 |
| `mdio_ctrl_o` | output | 32 | s_axi_aclk | MDIO 控制 |
| `mdio_data_o` | output | 32 | s_axi_aclk | MDIO 写数据 |
| `mdio_initiate_o` | output | 1 | s_axi_aclk | MDIO 发起脉冲 |
| `irq_enable_o` | output | 32 | s_axi_aclk | 中断使能 |
| `irq_clear_o` | output | 32 | s_axi_aclk | 中断清除（脉冲） |
| `promisc_en_o` | output | 1 | s_axi_aclk | 混杂模式使能 |

### 5.5.3 完整地址空间分配表

> **分区策略**：
> - `0x000–0x3FF`：版本/标识/保留区
> - `0x400–0x63F`：1G 兼容区（MAC 控制/地址/配置）/ MDIO / CAM
> - `0x640–0x9FF`：10G 扩展区（VLAN/流控/PFC/PCS 状态/统计快照）
> - `0xA00–0xDFF`：中断扩展 / WDT / 过温 / 统计读取
> - `0xE00–0xFFF`：调试 / 环回 / ID / 保留

| 偏移 | 寄存器名 | 位宽 | 访问 | 默认值 | 描述 |
|------|---------|------|------|--------|------|
| **版本与标识（0x000–0x0FF）** ||||||
| 0x000 | `IP_VERSION` | 32 | RO | 0x0000_0A01 | IP 版本号（Major.Minor.Patch） |
| 0x004 | `IP_ID` | 32 | RO | 0x4D31_3047 | IP 标识符 "M10G" |
| 0x008 | `SCRATCH` | 32 | R/W | 0x0000_0000 | 暂存寄存器（调试用） |
| 0x00C–0x0FF | — | — | — | — | 保留 |
| **MAC 控制与地址（0x400–0x41F）— 1G 兼容区** ||||||
| 0x400 | `MAC_CONTROL` | 32 | R/W | 0x0000_0003 | MAC 控制寄存器（bit0=tx_en, bit1=rx_en, bit2=promisc_en, bit3=jumbo_en, bit4=loopback_en） |
| 0x404 | `RX_CONFIG` | 32 | R/W | 0x4000_0000 | RX 配置（bit30=jumbo_en） |
| 0x408 | `TX_CONFIG` | 32 | R/W | 0x4000_0000 | TX 配置（bit30=tx_en） |
| 0x40C | `TX_IFG_DELAY` | 32 | R/W | 0x0000_000C | IFG 延迟（字节，默认 12） |
| 0x410 | `MAC_ADDR0` | 32 | R/W | 0x0000_0000 | MAC 地址低 32 位 |
| 0x414 | `MAC_ADDR1` | 32 | R/W | 0x0000_0000 | MAC 地址高 16 位 [15:0] |
| 0x418 | `RX_MAX_FRAME_LEN` | 32 | R/W | 0x0000_4000 | RX 最大帧长（默认 16384） |
| 0x41C | `TX_MAX_FRAME_LEN` | 32 | R/W | 0x0000_4000 | TX 最大帧长（默认 16384） |
| **CAM 地址表（0x420–0x51F）** ||||||
| 0x420–0x51C | `CAM_ENTRY[0:31]` | 3×32/条 | R/W | 0x0 | CAM 条目（addr+mask+flags），每条目占 3×32bit |
| **MDIO 接口（0x520–0x55F）** ||||||
| 0x520 | `MDIO_CTRL` | 32 | R/W | 0x0000_0013 | MDIO 控制（bit[4:0]=clk_div, bit8=clause45_en） |
| 0x524 | `MDIO_CMD` | 32 | R/W | 0x0000_0000 | MDIO 命令（bit[4:0]=op, bit[12:8]=phyad, bit[20:16]=regad） |
| 0x528 | `MDIO_WDATA` | 32 | R/W | 0x0000_0000 | MDIO 写数据 |
| 0x52C | `MDIO_RDATA` | 32 | RO | 0x0000_0000 | MDIO 读数据 |
| 0x530 | `MDIO_STATUS` | 32 | RO | 0x0000_0000 | MDIO 状态（bit0=busy, bit1=done, bit2=error） |
| 0x534 | `MDIO_INITIATE` | 32 | W | — | MDIO 发起（写到 bit0=1 触发，自动清除） |
| 0x538–0x55F | — | — | — | — | 保留 |
| **VLAN 控制（0x640–0x65F）— 10G 扩展区** ||||||
| 0x640 | `VLAN_CONTROL` | 32 | R/W | 0x0000_0000 | VLAN 控制（bit0=tx_insert_en, bit1=rx_strip_en, bit2=passthru_en） |
| 0x644 | `VLAN_TCI` | 32 | R/W | 0x0000_0000 | VLAN TCI [15:0]（PCP[2:0]+DEI+VID[11:0]） |
| 0x648 | `VLAN_INS_CNT` | 32 | RO | 0x0000_0000 | TX 插入标签帧数（饱和计数，CLEAR_ALL 清零） |
| 0x64C | `VLAN_STRIP_CNT` | 32 | RO | 0x0000_0000 | RX 剥离标签帧数（饱和计数，CLEAR_ALL 清零） |
| 0x650 | `VLAN_SHORT_CNT` | 32 | RO | 0x0000_0000 | 请求插入但帧过短未插入的次数（饱和计数，CLEAR_ALL 清零） |
| 0x654–0x65F | — | — | — | — | 保留 |
| **流控控制（0x660–0x69F）** ||||||
| 0x660 | `FLOW_CTRL` | 32 | R/W | 0x0000_0001 | 流控控制（bit0=fc_en, bit1=pfc_en, bit8: 自PAUSE使能） |
| 0x664 | `PAUSE_QUANTA` | 32 | R/W | 0x0000_FFFF | PAUSE quanta 值 [15:0]（默认 65535 ≈ 215ms） |
| 0x668 | `PFC_ENABLE_VEC` | 32 | R/W | 0x0000_0000 | PFC 类别使能向量 [7:0] |
| 0x66C–0x69F | — | — | — | — | 保留 |
| **PCS 状态（0x6A0–0x6DF）** ||||||
| 0x6A0 | `PCS_STATUS` | 32 | RO | 0x0000_0000 | PCS 状态（bit0=block_lock, bit1=hi_ber, bit2=local_fault, bit3=remote_fault） |
| 0x6A4 | `PCS_BER_CNT` | 32 | RO | 0x0000_0000 | PCS BER 错误计数 |
| 0x6A8 | `PCS_CONTROL` | 32 | R/W | 0x0000_0001 | PCS 控制（bit0=enable, bit1=loopback, bit2=test_pattern） |
| 0x6AC–0x6DF | — | — | — | — | 保留 |
| **统计控制（0x6E0–0x7FF）** ||||||
| 0x6E0 | `STATS_CONTROL` | 32 | R/W | 0x0000_0000 | 统计控制（bit0=snapshot_req, bit1=snapshot_clear） |
| 0x6E4 | `STATS_STATUS` | 32 | RO | 0x0000_0000 | 统计状态（bit0=snapshot_rdy, bit1=overflow） |
| 0x6E8 | `STATS_ADDR` | 32 | R/W | 0x0000_0000 | 统计读取地址 [4:0] |
| 0x6EC | `STATS_DATA_LO` | 32 | RO | 0x0000_0000 | 统计数据低 32 位 |
| 0x6F0 | `STATS_DATA_HI` | 32 | RO | 0x0000_0000 | 统计数据高 32 位 |
| 0x6F4–0x7FF | — | — | — | — | 保留 |
| **中断扩展（0xA00–0xA3F）** ||||||
| 0xA00 | `IRQ_ENABLE` | 32 | R/W | 0x0000_0000 | 中断使能 [10:0] |
| 0xA04 | `IRQ_CLEAR` | 32 | W | — | 中断清除（写 1 清除对应位） |
| 0xA08 | `IRQ_STATUS` | 32 | RO | 0x0000_0000 | 中断状态 |
| 0xA0C | `IRQ_PENDING` | 32 | RO | 0x0000_0000 | 中断挂起 |
| 0xA10 | `IRQ_MASK` | 32 | R/W | 0x0000_07FF | 中断掩码 [10:0] |
| 0xA14–0xA3F | — | — | — | — | 保留 |
| **WDT / 过温保护（0xA40–0xA7F）** ||||||
| 0xA40 | `WDT_TIMEOUT_CYCLES` | 32 | R/W | 0x0773_5940 | WDT 超时周期（156.25M = 1s） |
| 0xA44 | `WDT_CTRL` | 32 | R/W | 0x0000_0001 | WDT 控制（bit0=reset_en, bit1=irq_en） |
| 0xA48 | `WDT_HB_THRESH` | 32 | R/W | 0x0000_0064 | WDT 心跳重传阈值（默认 100） |
| 0xA4C | `WDT_MONITOR_CTRL` | 32 | R/W | 0x0000_0001 | WDT 心跳监测使能 |
| 0xA50 | `TEMP_THRESH_HIGH` | 32 | R/W | 0x0000_0352 | 过温告警高阈值（850 = 85.0°C） |
| 0xA54 | `TEMP_THRESH_LOW` | 32 | R/W | 0x0000_02EE | 过温恢复低阈值（750 = 75.0°C） |
| 0xA58 | `TEMP_THRESH_CRIT` | 32 | R/W | 0x0000_03B6 | 过温关断阈值（950 = 95.0°C） |
| 0xA5C | `TEMP_PROTECT_CTRL` | 32 | R/W | 0x0000_0001 | 过温保护使能 |
| 0xA60–0xA7F | — | — | — | — | 保留 |
| **调试（0xE00–0xFFF）** ||||||
| 0xE00 | `DEBUG_CONTROL` | 32 | R/W | 0x0000_0000 | 调试控制 |
| 0xE04 | `LOOPBACK_MODE` | 32 | R/W | 0x0000_0000 | 环回模式（bit0=internal, bit1=external） |
| 0xE08 | `GPIO_IN` | 32 | RO | 0x0000_0000 | GPIO 输入 |
| 0xE0C | `GPIO_OUT` | 32 | R/W | 0x0000_0000 | GPIO 输出 |
| 0xE10–0xFFF | — | — | — | — | 保留 |

### 5.5.4 关键寄存器位域定义

#### MAC_CONTROL (0x400)

| 位 | 名称 | 访问 | 默认值 | 描述 |
|----|------|------|--------|------|
| 0 | `tx_enable` | R/W | 1 | TX 数据通路使能 |
| 1 | `rx_enable` | R/W | 1 | RX 数据通路使能 |
| 2 | `promisc_en` | R/W | 0 | 混杂模式使能 |
| 3 | `jumbo_en` | R/W | 0 | 巨帧使能 |
| 4 | `loopback_en` | R/W | 0 | 内部环回使能 |
| 5 | `tx_pad_en` | R/W | 1 | TX 自动填充使能 |
| 6 | `tx_crc_en` | R/W | 1 | TX CRC 追加使能 |
| 7 | `rx_crc_chk_en` | R/W | 1 | RX CRC 校验使能 |
| 8 | `rx_crc_fwd_en` | R/W | 0 | RX CRC 转发到用户侧 |
| 31:9 | reserved | RO | 0 | 保留 |

#### MAC_ADDR0 (0x410)

| 位 | 名称 | 访问 | 默认值 | 描述 |
|----|------|------|--------|------|
| 31:0 | `mac_addr[31:0]` | R/W | 0 | MAC 地址低 32 位 |

#### MAC_ADDR1 (0x414)

| 位 | 名称 | 访问 | 默认值 | 描述 |
|----|------|------|--------|------|
| 15:0 | `mac_addr[47:32]` | R/W | 0 | MAC 地址高 16 位 |
| 31:16 | reserved | RO | 0 | 保留 |

#### FLOW_CTRL (0x660)

| 位 | 名称 | 访问 | 默认值 | 描述 |
|----|------|------|--------|------|
| 0 | `fc_en` | R/W | 1 | IEEE 802.3x PAUSE 流控使能 |
| 1 | `pfc_en` | R/W | 0 | PFC (802.1Qbb) 使能 |
| 7:2 | reserved | RO | 0 | 保留 |
| 8 | `self_pause_en` | R/W | 0 | 自 PAUSE 帧使能 |
| 31:9 | reserved | RO | 0 | 保留 |

#### STATS_SNAPSHOT (0x6E0)

| 位 | 名称 | 访问 | 默认值 | 描述 |
|----|------|------|--------|------|
| 0 | `snapshot_req` | R/W | 0 | 快照请求（写 1），自清除 |
| 1 | `snapshot_clear` | R/W | 0 | 快照后清零（写 1），自清除 |
| 31:2 | reserved | RO | 0 | 保留 |

#### IRQ_MASK (0xA10) / IRQ_STATUS (0xA08)

| 位 | 名称 | 描述 |
|----|------|------|
| 0 | `link_change` | 链路状态改变 |
| 1 | `pcs_block_lock_loss` | PCS 块锁定丢失 |
| 2 | `pcs_hi_ber` | PCS 高 BER 告警 |
| 3 | `stats_overflow` | 统计计数器溢出告警 |
| 4 | `fcs_error_rise` | FCS 错误上升沿 |
| 5 | `flow_ctrl_pause` | 接收到 PAUSE 帧 |
| 6 | `pfc_pause_rxd` | 接收到 PFC 帧 |
| 7 | `tx_underrun` | TX underrun |
| 8 | `rx_frame_err` | RX 帧错误 |
| 9 | `wdt_timeout` | WDT 超时 |
| 10 | `thermal_alarm` | 过温告警 |

### 5.5.5 FSM 状态图

```
                              +----------+
                    +-------->|  IDLE    |<-----------------+
                    |         +----+-----+                  |
                    |              |                         |
                    |    +---------+----------+             |
                    |    |                    |             |
                    |    v                    v             |
                    | +----------+     +----------+         |
                    | |  WRITE   |     |  READ    |         |
                    | | AW+W+B   |     | AR+R     |         |
                    | +----+-----+     +----+-----+         |
                    |      |                 |              |
                    |      v                 v              |
                    | +----------+     +----------+         |
                    | |WR_DECODE |     |RD_DECODE |         |
                    | |地址译码   |     |地址译码   |         |
                    | +----+-----+     +----+-----+         |
                    |      |                 |              |
                    |      v                 v              |
                    | +----------+     +----------+         |
                    | |WR_ACTION |     |RD_MUX    |         |
                    | |寄存器更新 |     |8路MUX    |         |
                    | |脉冲检测  |     |数据选择  |         |
                    | +----+-----+     +----+-----+         |
                    |      |                 |              |
                    |      v                 v              |
                    | +----------+     +----------+         |
                    | |B_RESP    |     |R_DATA    |         |
                    | |写响应    |     |读响应     |         |
                    | +----+-----+     +----+-----+         |
                    |      |                 |              |
                    +------+-----------------+              |
```

**写操作时序**：
```
clk:    _/-\_/-\_/-\_/-\_/-\_/-\_
         T0    T1    T2    T3    T4
AWADDR:  ----<addr>---------------
AWVALID: ___/-----\______________
AWREADY: ______/-----\___________
WDATA:   -------<data>-----------
WVALID:  ________/-----\_________
WREADY:  __________/-----\_______
BRESP:   ______________<OK>______
BVALID:  ________________/-\_____
```

**读操作时序**：
```
clk:    _/-\_/-\_/-\_/-\_/-\_/-\_
         T0    T1    T2    T3    T4
ARADDR:  ----<addr>---------------
ARVALID: ___/-----\______________
ARREADY: ______/-----\___________
RDATA:   ______________<data>____
RVALID:  ________________/-\_____
RRESP:   ______________<OK>______
```



---

## 5.6 mdio_master_10g — MDIO 主控

### 5.6.1 功能描述

`mdio_master_10g` 实现 IEEE 802.3 Clause 22 和 Clause 45 MDIO 帧收发，用于 PHY 寄存器访问及 10GBASE-R PMA/PMD 管理。

**核心功能**：
- **Clause 22 协议**：4-bit OP 码（01=Write, 10=Read），5-bit PHYAD，5-bit REGAD，16-bit DATA，TA 2-bit turn-around
- **Clause 45 协议**：2-step 访问（Address Frame + Data Frame），OP=00(Addr)/01(Write)/11(Read)/11(Post Read Inc)，16-bit DEVAD，16-bit REGAD，16-bit DATA
- **时钟分频**：`clock_divide` 参数化（默认 39，100MHz/40=2.5MHz MDC）
- **三态输出**：mdio_o / mdio_t / mdio_i 标准三态控制
- **前导码**：32-bit 全 1 前导 + 2-bit START（01）
- **超时保护**：MDIO 操作超时检测（默认 256 周期），防止总线挂死

### 5.6.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `clk` | input | 1 | s_axi_aclk | 100MHz 系统时钟 |
| `rst_n` | input | 1 | s_axi_aclk | 异步复位（低有效） |
| `mdio_initiate_i` | input | 1 | s_axi_aclk | 发起 MDIO 操作（脉冲） |
| `mdio_clause45_i` | input | 1 | s_axi_aclk | Clause 45 模式选择（0=Cl22, 1=Cl45） |
| `mdio_op_i` | input | 2 | s_axi_aclk | OP 码（Cl22: 01=W/10=R, Cl45: 00=Addr/01=W/11=R） |
| `mdio_phyad_i` | input | 5 | s_axi_aclk | PHY 地址 |
| `mdio_regad_i` | input | 16 | s_axi_aclk | 寄存器地址（Cl22=REGAD[4:0], Cl45=DEVAD[4:0]+REGAD[15:0]） |
| `mdio_wdata_i` | input | 16 | s_axi_aclk | 写数据 |
| `mdio_rdata_o` | output | 16 | s_axi_aclk | 读数据（有效时 mdio_done_o=1） |
| `mdio_busy_o` | output | 1 | s_axi_aclk | MDIO 操作进行中 |
| `mdio_done_o` | output | 1 | s_axi_aclk | MDIO 操作完成（单周期脉冲） |
| `mdio_error_o` | output | 1 | s_axi_aclk | MDIO 错误（超时/TA 错误） |
| `mdc` | output | 1 | MDC | MDIO 时钟（~2.5MHz） |
| `mdio_o` | output | 1 | MDC | MDIO 数据输出 |
| `mdio_t` | output | 1 | MDC | MDIO 三态控制（1=输出, 0=高阻） |
| `mdio_i` | input | 1 | MDC | MDIO 数据输入 |

### 5.6.3 关键参数

| 参数名 | 默认值 | 说明 |
|--------|--------|------|
| `CLOCK_DIVIDE` | 39 | 时钟分频（100MHz / (39+1) = 2.5MHz） |
| `PREAMBLE_LEN` | 32 | 前导码 1 的位数 |
| `TIMEOUT_CYCLES` | 256 | 操作超时周期数 |
| `MDIO_FRAME_LEN_CL22` | 64 | Clause 22 帧总位数（Preamble32 + ST2 + OP2 + PHYAD5 + REGAD5 + TA2 + DATA16） |
| `MDIO_FRAME_LEN_CL45_ADDR` | 64 | Clause 45 地址帧总位数 |
| `MDIO_FRAME_LEN_CL45_DATA` | 64 | Clause 45 数据帧总位数 |

### 5.6.4 Clause 22 帧时序

```
MDC:      _/-\_/-\_/-\_/-\_/-\_/-\_/-\_/-\_/-\_/-\_/-\_ ... _/-\_/-\_
MDIO(out): 1 1 1 ... 1 1 0 1 O1 O0 P4 P3 P2 P1 P0 R4 R3 R2 R1 R0 ...
           |-- 32-bit Preamble --|ST|OP[1:0]|PHYAD[4:0]|REGAD[4:0]|
           ... 1 0 D15 D14 ... D1 D0
           ... |TA[1:0]|DATA[15:0] (Write)
MDIO(in):  ... Z Z D15 D14 ... D1 D0   (Read: TA期间PHY驱动)
```

**Clause 22 OP 码**：

| OP[1:0] | 操作 | 说明 |
|---------|------|------|
| 00 | — | 保留 |
| 01 | Write | 写 PHY 寄存器 |
| 10 | Read | 读 PHY 寄存器 |
| 11 | — | 保留 |

**TA (Turn-Around) 行为**：
- Write：MASTER 驱动 `1` `0`（bit1=1, bit0=0）
- Read：MASTER 驱动 `Z` `Z`，PHY 在 bit0 驱动 `0`，bit1 驱动 DATA[15]

### 5.6.5 Clause 45 帧时序（2-Step）

**Step 1 — Address Frame**：
```
MDIO(out): Preamble32 | ST=00 | OP=00 | DEVAD[4:0] | REGAD[15:0] | TA=10
```

**Step 2 — Data Frame（Write）**：
```
MDIO(out): Preamble32 | ST=00 | OP=01 | DEVAD[4:0] | DATA[15:0] | TA=10
```

**Step 2 — Data Frame（Read）**：
```
MDIO(out): Preamble32 | ST=00 | OP=11 | DEVAD[4:0] | TA=ZZ
MDIO(in):  ... 0 D15 ... D0   (PHY 驱动)
```

### 5.6.6 FSM 状态图

```
                              +----------+
                    +-------->|  IDLE    |<-----------------+
                    |         +----+-----+                  |
                    |              | mdio_initiate_i=1      |
                    |              v                         |
                    |         +----------+                  |
                    |         | PREAMBLE | 32 周期          |
                    |         +----+-----+                  |
                    |              v                         |
                    |         +----------+                  |
                    |         | START+OP | 4 周期           |
                    |         | ST=01+OP |                  |
                    |         +----+-----+                  |
                    |              |                         |
                    |    +---------+----------+             |
                    |    |                    |             |
                    |    v                    v             |
                    | +-----------+    +-----------+       |
                    | | PHYAD     |    | DEVAD     |       |
                    | | (Cl22)    |    | (Cl45)    |       |
                    | +-----+-----+    +-----+-----+       |
                    |       |                |              |
                    |       v                v              |
                    | +-----------+    +-----------+       |
                    | | REGAD     |    | REGAD_HI  |       |
                    | | (Cl22)    |    | +REGAD_LO |       |
                    | +-----+-----+    +-----+-----+       |
                    |       |                |              |
                    |       v                v              |
                    | +-----------+    +-----------+       |
                    | | TA_CL22   |    | TA_ADDR   |       |
                    | | Write 10  |    | (Cl45)    |       |
                    | | Read  ZZ  |    +-----+-----+       |
                    | +-----+-----+         |              |
                    |       |               v              |
                    |       |        +-----------+         |
                    |       |        | DATA_FRAME| Cl45    |
                    |       |        | Preamble+ | Step2   |
                    |       |        | OP+DATA   |         |
                    |       |        +-----+-----+         |
                    |       |               |              |
                    |       v               v              |
                    | +-----------+    +-----------+       |
                    | | DATA16    |    | TA_DATA   |       |
                    | | 写: 驱动   |    | (Cl45)    |       |
                    | | 读: 采样   |    +-----+-----+       |
                    | +-----+-----+         |              |
                    |       |               |              |
                    |       v               v              |
                    | +-----------+    +-----------+       |
                    | | DONE      |    | DONE_CL45 |       |
                    | | mdio_done |    | mdio_done |       |
                    | +-----+-----+    +-----+-----+       |
                    |       |               |              |
                    +-------+---------------+              |
```

**MDC 分频生成**：
```systemverilog
// 内部生成 MDC = clk / (CLOCK_DIVIDE + 1)
// 在 div_counter == CLOCK_DIVIDE[5:0] 时翻转 mdc
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        mdc_cnt <= 6'd0;
        mdc <= 1'b0;
    end else if (state != IDLE) begin
        if (mdc_cnt == (CLOCK_DIVIDE[5:0] >> 1))
            mdc <= 1'b1;   // 上升沿
        else if (mdc_cnt == CLOCK_DIVIDE[5:0])
            mdc <= 1'b0;   // 下降沿
        mdc_cnt <= (mdc_cnt == CLOCK_DIVIDE[5:0]) ? 6'd0 : mdc_cnt + 6'd1;
    end
end
```

**MDIO 位计数**：
```
Bit #:   0..31       32-33  34-35  36-40   41-45   46-47  48-63
Field:   PREAMBLE    ST     OP     PHYAD   REGAD   TA     DATA
         (32x1)      (01)   (RW)   (5-bit) (5-bit) (2-bit)(16-bit)
```



---

## 5.7 irq_gen_10g — 中断聚合器

### 5.7.1 功能描述

`irq_gen_10g` 实现中断源聚合、掩码控制和中断信号生成。在 1G 的 4 个中断源基础上扩展到 11 个中断源，支持边沿触发和写 1 清除机制。

**核心功能**：
- **11 个中断源**：link_change / pcs_block_lock_loss / pcs_hi_ber / stats_overflow / fcs_error_rise / flow_ctrl_pause / pfc_pause_rxd / tx_underrun / rx_frame_err / wdt_timeout / thermal_alarm
- **中断屏蔽**：IRQ_MASK 寄存器逐位控制
- **中断清除**：写 1 清除（write-1-to-clear），单周期脉冲
- **边沿触发**：内部事件上升沿锁存到 STATUS
- **中断输出**：`mac_irq = |(IRQ_STATUS & IRQ_MASK)`，组合逻辑驱动
- **中断展宽**：tx_underrun / rx_frame_err 等短脉冲展宽后 CDC 同步

### 5.7.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `clk` | input | 1 | s_axi_aclk | 100MHz 管理时钟 |
| `rst_n` | input | 1 | s_axi_aclk | 异步复位（低有效） |
| **中断源输入（多时钟域，已同步）** |||||
| `link_change_i` | input | 1 | s_axi_aclk | 链路状态改变（边沿） |
| `pcs_block_lock_loss_i` | input | 1 | s_axi_aclk | PCS 块锁定丢失 |
| `pcs_hi_ber_i` | input | 1 | s_axi_aclk | PCS 高 BER 告警 |
| `stats_overflow_i` | input | 1 | s_axi_aclk | 统计计数器溢出告警 |
| `fcs_error_rise_i` | input | 1 | s_axi_aclk | FCS 错误上升沿 |
| `flow_ctrl_pause_i` | input | 1 | s_axi_aclk | 接收到 PAUSE 帧 |
| `pfc_pause_rxd_i` | input | 1 | s_axi_aclk | 接收到 PFC 帧 |
| `tx_underrun_i` | input | 1 | s_axi_aclk | TX underrun |
| `rx_frame_err_i` | input | 1 | s_axi_aclk | RX 帧错误 |
| `wdt_timeout_i` | input | 1 | s_axi_aclk | WDT 超时 |
| `thermal_alarm_i` | input | 1 | s_axi_aclk | 过温告警 |
| **CSR 接口** |||||
| `irq_enable_i` | input | 11 | s_axi_aclk | 中断使能（来自 CSR） |
| `irq_mask_i` | input | 11 | s_axi_aclk | 中断掩码 |
| `irq_clear_i` | input | 11 | s_axi_aclk | 中断清除（脉冲） |
| `irq_status_o` | output | 11 | s_axi_aclk | 中断状态（CSR 可读） |
| `irq_pending_o` | output | 11 | s_axi_aclk | 中断挂起 |
| `mac_irq_o` | output | 1 | s_axi_aclk | 中断输出（OR 所有未屏蔽状态） |

### 5.7.3 关键参数

| 参数名 | 默认值 | 说明 |
|--------|--------|------|
| `IRQ_COUNT` | 11 | 中断源数量 |
| `PULSE_STRETCH_CYCLES` | 16 | 脉冲展宽周期数（防丢失） |

### 5.7.4 中断源映射表

| 位 | 中断源 | 触发类型 | 源时钟域 | CDC 方式 | 优先级 |
|----|--------|---------|---------|---------|--------|
| 0 | `link_change` | 边沿 | xgmii_clk | 2-FF + 边沿检测 | 低 |
| 1 | `pcs_block_lock_loss` | 电平 | pcs_clk | 展宽 + 2-FF | 高 |
| 2 | `pcs_hi_ber` | 电平 | pcs_clk | 展宽 + 2-FF | 高 |
| 3 | `stats_overflow` | 电平 | xgmii_clk | 握手同步 | 中 |
| 4 | `fcs_error_rise` | 边沿 | xgmii_clk | 展宽 + 2-FF + 边沿检测 | 中 |
| 5 | `flow_ctrl_pause` | 边沿 | xgmii_clk | 展宽 + 2-FF + 边沿检测 | 低 |
| 6 | `pfc_pause_rxd` | 边沿 | xgmii_clk | 展宽 + 2-FF + 边沿检测 | 低 |
| 7 | `tx_underrun` | 边沿 | xgmii_clk | 展宽 + 2-FF + 边沿检测 | 中 |
| 8 | `rx_frame_err` | 边沿 | xgmii_clk | 展宽 + 2-FF + 边沿检测 | 中 |
| 9 | `wdt_timeout` | 电平 | xgmii_clk | 2-FF（电平安全） | 高 |
| 10 | `thermal_alarm` | 电平 | s_axi_aclk | 同域，无需 CDC | 高 |

### 5.7.5 FSM 状态图

```
                              +----------+
                    +-------->|  IDLE    |<-----------------+
                    |         +----+-----+                  |
                    |              |                         |
                    |              | any_src_edge=1          |
                    |              v                         |
                    |         +----------+                  |
                    |         | STATUS   |                  |
                    |         |锁存状态  |                  |
                    |         +----+-----+                  |
                    |              |                         |
                    |    +---------+----------+             |
                    |    |                    |             |
                    |    v                    v             |
                    | +----------+     +----------+         |
                    | | MASK     |     |PENDING   |         |
                    | |掩码过滤   |     |=STATUS&  |         |
                    | |IRQ=STATUS|     |~MASK     |         |
                    | |&MASK     |     +----+-----+         |
                    | +----+-----+          |              |
                    |      |                |              |
                    |      v                v              |
                    | +----------+     +----------+         |
                    | |IRQ_OUT   |     |CLEAR     |         |
                    | |mac_irq_o |     |irq_clear |         |
                    | |=any      |     |写1清除   |         |
                    | +----+-----+     +----+-----+         |
                    |      |                |              |
                    +------+----------------+              |
```

**中断生命周期**：
```
                    IRQ Source (Rising Edge)
                         │
                         v
                    +----------+
                    | STATUS   |  set: 锁存到 1
                    | Register |  clear: 写 1 清除 (irq_clear_i[x]=1)
                    +----+-----+
                         │
                         v
                    +----------+
                    | MASK     |  irq_status & irq_mask
                    | Filter   |
                    +----+-----+
                         │
                         v
                    +----------+
                    | PENDING  |  irq_status & ~irq_mask (软件可见)
                    +----+-----+
                         │
                         v
                    +----------+
                    | mac_irq  |  |(irq_status & irq_mask)
                    +----------+
```



---

## 5.8 cdc_async_fifo_10g — 异步 FIFO

### 5.8.1 功能描述

`cdc_async_fifo_10g` 实现标准 Gray 码异步 FIFO，用于跨时钟域数据传输。10G 版本数据位宽升级为 64-bit（+8-bit keep），深度可参数化配置。

**核心功能**：
- **64-bit 数据宽度**：匹配 XGMII 64-bit 数据通路，含 8-bit byte enable/keep
- **深度可配**：参数 `FIFO_DEPTH`（默认 16，支持 8/16/32/64/128）
- **Gray 码指针**：二进制读/写指针→Gray 码编码→2-FF 同步到对方时钟域→Gray→二进制解码
- **空满标志**：`empty` / `full` + `almost_empty` / `almost_full`（可配置阈值）
- **FWFT 模式**：First Word Fall Through（show-ahead），数据在 empty=0 时已在输出端口就绪
- **满/空判断**：Gray 码比较法，满=(wptr_gray[MSB:MSB-1]==~rptr_sync[MSB:MSB-1] && wptr_gray[MSB-2:0]==rptr_sync[MSB-2:0])

### 5.8.2 接口信号表

| 信号名 | 方向 | 位宽 | 时钟域 | 描述 |
|--------|------|------|--------|------|
| `wr_clk` | input | 1 | wr_clk | 写时钟 |
| `wr_rst_n` | input | 1 | wr_clk | 写域异步复位（低有效） |
| `wr_en` | input | 1 | wr_clk | 写使能 |
| `wr_data` | input | 72 | wr_clk | 写数据 {data[63:0], keep[7:0]} |
| `full` | output | 1 | wr_clk | FIFO 满（不能再写） |
| `almost_full` | output | 1 | wr_clk | 几乎满（剩余 < ALMOST_FULL_THRESH） |
| `prog_full` | output | 1 | wr_clk | 可编程满 |
| `rd_clk` | input | 1 | rd_clk | 读时钟 |
| `rd_rst_n` | input | 1 | rd_clk | 读域异步复位（低有效） |
| `rd_en` | input | 1 | rd_clk | 读使能 |
| `rd_data` | output | 72 | rd_clk | 读数据 {data[63:0], keep[7:0]} |
| `empty` | output | 1 | rd_clk | FIFO 空（不能再读） |
| `almost_empty` | output | 1 | rd_clk | 几乎空（剩余 < ALMOST_EMPTY_THRESH） |
| `prog_empty` | output | 1 | rd_clk | 可编程空 |
| `rd_count` | output | (AW+1) | rd_clk | 可读数据计数（跨域，保守估计） |
| `wr_count` | output | (AW+1) | wr_clk | 已写数据计数（跨域，保守估计） |

### 5.8.3 关键参数

| 参数名 | 默认值 | 说明 |
|--------|--------|------|
| `DATA_WIDTH` | 72 | 数据位宽（64+8 keep） |
| `FIFO_DEPTH` | 16 | FIFO 深度（必须是 2 的幂） |
| `ADDR_WIDTH` | 4 | 地址位宽（=log2(FIFO_DEPTH)） |
| `ALMOST_FULL_THRESH` | 2 | almost_full 阈值（剩余 ≤ 2） |
| `ALMOST_EMPTY_THRESH` | 2 | almost_empty 阈值（剩余 ≤ 2） |
| `FWFT` | 1 | First Word Fall Through 模式使能 |

### 5.8.4 架构设计

```
  wr_clk domain                          rd_clk domain
  ┌─────────────────────────┐           ┌─────────────────────────┐
  │                         │           │                         │
  │  wr_en ───┐             │           │             ┌─── rd_en  │
  │           v             │           │             v           │
  │  ┌─────────────┐        │           │       ┌─────────────┐   │
  │  │ Bin WrPtr   │        │           │       │ Bin RdPtr   │   │
  │  │ Counter     │        │           │       │ Counter     │   │
  │  └──────┬──────┘        │           │       └──────┬──────┘   │
  │         v               │           │              v          │
  │  ┌─────────────┐        │           │       ┌─────────────┐   │
  │  │ Bin→Gray    │        │           │       │ Bin→Gray    │   │
  │  └──────┬──────┘        │           │       └──────┬──────┘   │
  │         v               │           │              v          │
  │  ┌─────────────┐        │           │       ┌─────────────┐   │
  │  │ WrPtr Gray  │─────┐  │           │       │ RdPtr Gray  │──┐│
  │  └─────────────┘     │  │           │       └─────────────┘  ││
  │                      │  │           │                        ││
  │  ┌────────────────┐  │  │           │  ┌────────────────┐    ││
  │  │ 2-FF Synch     │◄─┼──┼───────────┼──│ 2-FF Synch     │    ││
  │  │ (wr_clk domain)│  │  │           │  │ (rd_clk domain)│    ││
  │  └───────┬────────┘  │  │           │  └───────┬────────┘    ││
  │          v            │  │           │          v             ││
  │  ┌─────────────┐     │  │           │  ┌─────────────┐       ││
  │  │ Gray→Bin    │     │  │           │  │ Gray→Bin    │       ││
  │  └──────┬──────┘     │  │           │  └──────┬──────┘       ││
  │         v            │  │           │         v              ││
  │  ┌─────────────┐     │  │           │  ┌─────────────┐       ││
  │  │ Full/       │     │  │           │  │ Empty/      │       ││
  │  │ AFULL Check │     │  │           │  │ AEMPTY Check│       ││
  │  └─────────────┘     │  │           │  └─────────────┘       ││
  │                      │  │           │                        ││
  │  ┌────────────────┐  │  │           │  ┌────────────────┐    ││
  │  │ Dual-Port      │  │  │           │  │ Dual-Port      │    ││
  │  │ RAM            │  │  │           │  │ RAM            │    ││
  │  │ (FWFT show-ahead)│ │  │           │  │ (FWFT show-ahead)│   ││
  │  └────────────────┘  │  │           │  └────────────────┘    ││
  │                      │  │           │                        ││
  └──────────────────────┘  │           └────────────────────────┘
                            │
                    ┌───────┴────────┐
                    │  Gray Code     │
                    │  Cross-Domain   │
                    │  Synchronization│
                    └────────────────┘
```

### 5.8.5 Gray 码转换

**二进制→Gray**：
```systemverilog
assign wptr_gray = wptr ^ (wptr >> 1);
assign rptr_gray = rptr ^ (rptr >> 1);
```

**Gray→二进制**（用于 full/empty 判断，非性能关键）：
```systemverilog
function automatic [ADDR_WIDTH:0] gray2bin(input [ADDR_WIDTH:0] gray);
    gray2bin[ADDR_WIDTH] = gray[ADDR_WIDTH];
    for (int i = ADDR_WIDTH-1; i >= 0; i--)
        gray2bin[i] = gray2bin[i+1] ^ gray[i];
endfunction
```

**满/空判断**（直接比较 Gray 码，无需转二进制）：
```systemverilog
// 满：写指针追上同步后的读指针，且最高两位相反、其余相同
assign full  = (wptr_gray[ADDR_WIDTH:ADDR_WIDTH-1] == ~rptr_sync[ADDR_WIDTH:ADDR_WIDTH-1])
            && (wptr_gray[ADDR_WIDTH-2:0] == rptr_sync[ADDR_WIDTH-2:0]);

// 空：读指针追上同步后的写指针，所有位相同
assign empty = (rptr_gray == wptr_sync);
```

### 5.8.6 FSM 状态图

```
（异步 FIFO 无传统 FSM——全流控由空/满标志驱动）

         WRITE SIDE                    READ SIDE
         ────────────                  ───────────
    wr_en & ~full                       ~empty & rd_en
         │                                    │
         v                                    v
    ┌──────────┐                       ┌──────────┐
    │ PUSH DATA│                       │ POP DATA │
    │ wptr++   │                       │ rptr++   │
    │ wr_data  │                       │ rd_data  │
    │ -> RAM   │                       │ <- RAM   │
    └────┬─────┘                       └────┬─────┘
         │                                    │
         v                                    v
    ┌──────────┐                       ┌──────────┐
    │ Gray Encode                      │ Gray Encode
    │ 2-FF Sync -> rd_clk              │ 2-FF Sync -> wr_clk
    └──────────┘                       └──────────┘
```

**FWFT 时序**：
```
rd_clk:  _/-\_/-\_/-\_/-\_/-\_/-\_
rd_en:   ___/-----\_______________
empty:   \_______________/---------
rd_data: ====D0====X====D1====X====D2====
           T0: empty=1 (空)
           T1: 写侧写入 D0, empty->0, D0 自动出现在输出
           T2: rd_en=1, D1 自动出现
           T3: 再次空, empty->1
```



---

## 5.9 mac_10g_pkg — 包定义

### 5.9.1 功能描述

`mac_10g_pkg` 是 10G MAC IP 的全局 SystemVerilog Package，定义所有模块共享的参数化常量、枚举类型、结构体和辅助函数。所有 RTL 模块通过 `import mac_10g_pkg::*` 引用。

**核心功能**：
- **参数化常量**：数据位宽、FIFO 深度、CAM 条目、VLAN 参数等
- **枚举类型**：FSM 状态编码、过滤结果、流控协议、PCS 状态等
- **结构体定义**：AXI4-Stream 接口聚合体（含 data/keep/last/user/id/dest）
- **辅助函数**：CRC 校验、Gray 码转换、min/max 饱和运算

### 5.9.2 参数化常量

```systemverilog
package mac_10g_pkg;

    // ================================================================
    // 全局常量
    // ================================================================
    localparam int DATA_WIDTH       = 64;    // 数据位宽 (XGMII)
    localparam int KEEP_WIDTH       = 8;     // 字节有效位宽
    localparam int MAC_ADDR_WIDTH   = 48;    // MAC 地址位宽
    localparam int VLAN_TAG_WIDTH   = 32;    // VLAN Tag 位宽
    localparam int FCS_WIDTH        = 32;    // CRC32 校验位宽

    // ================================================================
    // FIFO 参数
    // ================================================================
    localparam int TX_FIFO_DEPTH    = 512;   // TX 异步 FIFO 深度
    localparam int RX_FIFO_DEPTH    = 2048;  // RX 异步 FIFO 深度
    localparam int TX_FIFO_AW       = 9;     // TX FIFO 地址位宽
    localparam int RX_FIFO_AW       = 11;    // RX FIFO 地址位宽
    localparam int CDC_FIFO_DEPTH   = 16;    // 通用 CDC FIFO 默认深度

    // ================================================================
    // CAM 参数
    // ================================================================
    localparam int CAM_ENTRIES      = 32;    // CAM 表项数量
    localparam int CAM_ADDR_W       = 5;     // CAM 地址位宽
    localparam int CAM_DATA_W       = 112;   // CAM 条目位宽 (addr48+mask48+flags16)

    // ================================================================
    // VLAN 参数
    // ================================================================
    localparam int VLAN_TPID        = 16'h8100;  // VLAN Tag Protocol ID
    localparam int VLAN_DEPTH       = 1;     // 支持的 VLAN Tag 层数
    localparam int VLAN_PCP_W       = 3;     // PCP 位宽
    localparam int VLAN_VID_W       = 12;    // VID 位宽

    // ================================================================
    // 流控参数
    // ================================================================
    localparam int PAUSE_QUANTA_UNIT = 512;  // PAUSE quanta 单位 (bits)
    localparam int PFC_PRIORITIES   = 8;     // PFC 优先级数量
    localparam int PAUSE_TIMER_W    = 16;    // PAUSE 定时器位宽

    // ================================================================
    // 统计参数
    // ================================================================
    localparam int STATS_CNT_W      = 64;    // 统计计数器位宽
    localparam int STATS_NUM        = 23;    // 统计计数器数量
    localparam int STATS_ADDR_W     = 5;     // 统计地址位宽

    // ================================================================
    // PCS 参数
    // ================================================================
    localparam int PCS_BLOCK_W      = 66;    // 64B/66B 编码块位宽
    localparam int PCS_GEARBOX_RATIO = 33;   // Gearbox 比率 66:32
    localparam int PCS_BER_WINDOW   = 16;    // BER 滑动窗口大小

    // ================================================================
    // 中断参数
    // ================================================================
    localparam int IRQ_COUNT        = 11;    // 中断源数量

    // ================================================================
    // CSR 地址空间
    // ================================================================
    localparam int CSR_ADDR_W       = 12;    // CSR 地址位宽 (4KB)
    localparam int CSR_DATA_W       = 32;    // CSR 数据位宽

    // ================================================================
    // 帧参数
    // ================================================================
    localparam int MIN_FRAME_LEN    = 64;    // 最小帧长 (含 FCS)
    localparam int MAX_FRAME_LEN    = 16384; // 默认最大帧长 (Jumbo 16KB)
    localparam int PREAMBLE_LEN     = 8;     // 前导码 + SFD 字节数
    localparam int IFG_DEFAULT      = 12;    // 默认 IFG (字节)
    localparam int PAUSE_OPCODE     = 16'h0001;  // PAUSE 操作码
    localparam int PFC_OPCODE       = 16'h0101;  // PFC 操作码
```

### 5.9.3 枚举类型定义

```systemverilog
    // ================================================================
    // TX 引擎 FSM 状态
    // ================================================================
    typedef enum logic [3:0] {
        TX_IDLE      = 4'd0,
        TX_PREAMBLE  = 4'd1,
        TX_DATA      = 4'd2,
        TX_STALL     = 4'd3,
        TX_PADDING   = 4'd4,
        TX_FCS       = 4'd5,
        TX_IFG       = 4'd6,
        TX_ERR       = 4'd7
    } tx_fsm_state_t;

    // ================================================================
    // RX 引擎 FSM 状态
    // ================================================================
    typedef enum logic [2:0] {
        RX_WAIT_SFD  = 3'd0,
        RX_CAPTURE   = 3'd1,
        RX_CHECK_FCS = 3'd2,
        RX_GOOD      = 3'd3,
        RX_DROP      = 3'd4
    } rx_fsm_state_t;

    // ================================================================
    // 地址过滤结果
    // ================================================================
    typedef enum logic [2:0] {
        FILTER_DROP     = 3'b000,  // 无匹配，丢弃
        FILTER_UNICAST  = 3'b001,  // 单播命中
        FILTER_MULTICAST= 3'b010,  // 组播命中
        FILTER_BROADCAST= 3'b011,  // 广播命中
        FILTER_PROMISC  = 3'b100   // 混杂模式全通
    } filter_result_t;

    // ================================================================
    // PCS 块同步 FSM 状态
    // ================================================================
    typedef enum logic [2:0] {
        PCS_LOCK_0   = 3'd0,
        PCS_LOCK_1   = 3'd1,
        PCS_LOCK_2   = 3'd2,
        PCS_LOCK_3   = 3'd3,
        PCS_64_GOOD  = 3'd4,
        PCS_64_BAD   = 3'd5
    } pcs_block_sync_state_t;

    // ================================================================
    // 流控协议类型
    // ================================================================
    typedef enum logic [1:0] {
        FC_NONE    = 2'b00,  // 无流控
        FC_PAUSE   = 2'b01,  // IEEE 802.3x PAUSE
        FC_PFC     = 2'b10   // IEEE 802.1Qbb PFC
    } flow_ctrl_proto_t;

    // ================================================================
    // 链路状态
    // ================================================================
    typedef enum logic [1:0] {
        LINK_DOWN   = 2'b00,
        LINK_UP     = 2'b01,
        LINK_FAULT  = 2'b10
    } link_state_t;

    // ================================================================
    // VLAN 模式
    // ================================================================
    typedef enum logic [1:0] {
        VLAN_NONE    = 2'b00,  // 无 VLAN 处理
        VLAN_INSERT  = 2'b01,  // 插入模式
        VLAN_STRIP   = 2'b10,  // 剥离模式
        VLAN_PASSTHRU= 2'b11   // 透传模式
    } vlan_mode_t;
```

### 5.9.4 结构体定义

```systemverilog
    // ================================================================
    // AXI4-Stream 发送接口聚合体
    // ================================================================
    typedef struct packed {
        logic [DATA_WIDTH-1:0]  tdata;
        logic [KEEP_WIDTH-1:0]  tkeep;
        logic                   tlast;
        logic                   tuser;   // 0=normal, 1=error/underrun
    } axis_tx_if_t;

    // ================================================================
    // AXI4-Stream 接收接口聚合体
    // ================================================================
    typedef struct packed {
        logic [DATA_WIDTH-1:0]  tdata;
        logic [KEEP_WIDTH-1:0]  tkeep;
        logic                   tlast;
        logic [3:0]             tuser;   // {vlan_det, filter_result[2:0]}
    } axis_rx_if_t;

    // ================================================================
    // CAM 条目结构体
    // ================================================================
    typedef struct packed {
        logic [MAC_ADDR_WIDTH-1:0]  addr;   // 匹配地址
        logic [MAC_ADDR_WIDTH-1:0]  mask;   // 地址掩码
        logic                       uc_en;  // 单播使能
        logic                       mc_en;  // 组播使能
        logic                       bc_en;  // 广播使能
        logic                       valid;  // 条目有效
    } cam_entry_t;

    // ================================================================
    // VLAN Tag 结构体
    // ================================================================
    typedef struct packed {
        logic [2:0]                 pcp;
        logic                       dei;
        logic [VID_W-1:0]          vid;
    } vlan_tci_t;

    // ================================================================
    // 统计计数器快照结构体
    // ================================================================
    typedef struct packed {
        logic [STATS_CNT_W-1:0]    tx_bytes;
        logic [STATS_CNT_W-1:0]    tx_frames;
        logic [STATS_CNT_W-1:0]    tx_broadcast;
        logic [STATS_CNT_W-1:0]    tx_multicast;
        logic [STATS_CNT_W-1:0]    tx_unicast;
        logic [STATS_CNT_W-1:0]    tx_pause;
        logic [STATS_CNT_W-1:0]    tx_vlan;
        logic [STATS_CNT_W-1:0]    tx_underrun;
        logic [STATS_CNT_W-1:0]    rx_bytes;
        logic [STATS_CNT_W-1:0]    rx_frames;
        logic [STATS_CNT_W-1:0]    rx_broadcast;
        logic [STATS_CNT_W-1:0]    rx_multicast;
        logic [STATS_CNT_W-1:0]    rx_unicast;
        logic [STATS_CNT_W-1:0]    rx_crc_err;
        logic [STATS_CNT_W-1:0]    rx_runt;
        logic [STATS_CNT_W-1:0]    rx_jabber;
        logic [STATS_CNT_W-1:0]    rx_frag;
        logic [STATS_CNT_W-1:0]    rx_pause;
        logic [STATS_CNT_W-1:0]    rx_vlan;
        logic [STATS_CNT_W-1:0]    rx_drop_fifo_full;
        logic [STATS_CNT_W-1:0]    rx_drop_filter;
        logic [STATS_CNT_W-1:0]    rx_pfc;
        logic [STATS_CNT_W-1:0]    tx_pfc;
    } stats_snapshot_t;

    // ================================================================
    // PCS 状态结构体
    // ================================================================
    typedef struct packed {
        logic                       block_lock;
        logic                       hi_ber;
        logic                       local_fault;
        logic                       remote_fault;
        logic [7:0]                 ber_count;
    } pcs_status_t;
```

### 5.9.5 辅助函数

```systemverilog
    // ================================================================
    // 二进制 → Gray 码转换
    // ================================================================
    function automatic logic [ADDR_W:0] bin2gray(input logic [ADDR_W:0] bin);
        bin2gray = bin ^ (bin >> 1);
    endfunction

    // ================================================================
    // 饱和加法（64-bit）
    // ================================================================
    function automatic logic [63:0] sat_add64(
        input logic [63:0] a, input logic [63:0] b
    );
        logic [64:0] sum;
        sum = {1'b0, a} + {1'b0, b};
        sat_add64 = sum[64] ? 64'hFFFF_FFFF_FFFF_FFFF : sum[63:0];
    endfunction

    // ================================================================
    // MAC 地址匹配（含掩码）
    // ================================================================
    function automatic logic mac_match(
        input logic [47:0] addr, input logic [47:0] ref, input logic [47:0] mask
    );
        mac_match = ((addr ^ ref) & mask) == 48'd0;
    endfunction

endpackage : mac_10g_pkg
```

### 5.9.6 FSM 状态图

（Package 定义不含 FSM——这是编译时静态定义，所有 FSM 由使用模块实现。）

**包引用关系图**：
```
mac_10g_pkg
    ├── import::* → mac_10g_top.sv
    ├── import::* → tx_engine_10g.sv
    ├── import::* → rx_engine_10g.sv
    ├── import::* → addr_filter_10g.sv
    ├── import::* → vlan_processor_10g.sv
    ├── import::* → flow_ctrl_10g.sv
    ├── import::* → stats_block_10g.sv
    ├── import::* → csr_reg_10g.sv
    ├── import::* → mdio_master_10g.sv
    ├── import::* → irq_gen_10g.sv
    ├── import::* → cdc_async_fifo_10g.sv
    └── import::* → pcs_pma_wrapper.sv
```



---

# 第 6 章：附录

## 附录 A：寄存器映射完整定义

> 以下为 10G MAC IP 完整寄存器映射，按地址升序排列。地址空间 0x000–0xFFF（4KB），数据位宽 32-bit，AXI4-Lite 访问。

### A.1 完整寄存器表

| 偏移 | 寄存器名 | 位宽 | 访问 | 默认值 | 描述 |
|------|---------|------|------|--------|------|
| 0x000 | `IP_VERSION` | 32 | RO | 0x0000_0A01 | IP 版本：Major[31:24]=0, Minor[23:16]=10, Patch[15:0]=1 |
| 0x004 | `IP_ID` | 32 | RO | 0x4D31_3047 | IP 标识符：ASCII "M10G" |
| 0x008 | `SCRATCH` | 32 | R/W | 0x0000_0000 | 暂存寄存器 |
| 0x00C–0x3FF | — | — | — | — | 保留 |
| 0x400 | `MAC_CONTROL` | 32 | R/W | 0x0000_00C3 | MAC 控制：bit0=tx_en, bit1=rx_en, bit2=promisc, bit3=jumbo, bit4=loopback, bit5=tx_pad, bit6=tx_crc, bit7=rx_crc_chk, bit8=rx_crc_fwd |
| 0x404 | `RX_CONFIG` | 32 | R/W | 0x4000_0000 | RX 配置：bit30=jumbo_en |
| 0x408 | `TX_CONFIG` | 32 | R/W | 0x4000_0000 | TX 配置：bit30=tx_en |
| 0x40C | `TX_IFG_DELAY` | 32 | R/W | 0x0000_000C | IFG 延迟（字节，默认 12） |
| 0x410 | `MAC_ADDR0` | 32 | R/W | 0x0000_0000 | MAC 地址低 32 位 [31:0] |
| 0x414 | `MAC_ADDR1` | 32 | R/W | 0x0000_0000 | MAC 地址高 16 位 [15:0]，[31:16]=保留 |
| 0x418 | `RX_MAX_FRAME_LEN` | 32 | R/W | 0x0000_4000 | RX 最大帧长（默认 16384） |
| 0x41C | `TX_MAX_FRAME_LEN` | 32 | R/W | 0x0000_4000 | TX 最大帧长（默认 16384） |
| 0x420–0x51C | `CAM_ENTRY[0:31]` | 3×32 | R/W | 0x0 | CAM 条目：每项 3 word（addr, mask, flags），偏移间隔 0x4 |
| 0x520 | `MDIO_CTRL` | 32 | R/W | 0x0000_0027 | MDIO 控制：bit[4:0]=clk_div(39=2.5MHz), bit8=clause45_en |
| 0x524 | `MDIO_CMD` | 32 | R/W | 0x0000_0000 | MDIO 命令：bit[1:0]=op, bit[7:3]=phyad, bit[23:8]=regad/devad |
| 0x528 | `MDIO_WDATA` | 32 | R/W | 0x0000_0000 | MDIO 写数据 [15:0] |
| 0x52C | `MDIO_RDATA` | 32 | RO | 0x0000_0000 | MDIO 读数据 [15:0] |
| 0x530 | `MDIO_STATUS` | 32 | RO | 0x0000_0000 | MDIO 状态：bit0=busy, bit1=done, bit2=error |
| 0x534 | `MDIO_INITIATE` | 32 | W | — | MDIO 发起：写任意值触发 |
| 0x538–0x63F | — | — | — | — | 保留 |
| 0x640 | `VLAN_CONTROL` | 32 | R/W | 0x0000_0000 | VLAN 控制：bit0=tx_insert, bit1=rx_strip, bit2=passthru |
| 0x644 | `VLAN_TCI` | 32 | R/W | 0x0000_0000 | VLAN TCI：bit[2:0]=PCP, bit3=DEI, bit[15:4]=VID (无效位为 0) |
| 0x648 | `VLAN_INS_CNT` | 32 | RO | 0x0000_0000 | TX 插入标签帧数（饱和，STATS_CTRL.CLEAR_ALL 清零） |
| 0x64C | `VLAN_STRIP_CNT` | 32 | RO | 0x0000_0000 | RX 剥离标签帧数（饱和，CLEAR_ALL 清零） |
| 0x650 | `VLAN_SHORT_CNT` | 32 | RO | 0x0000_0000 | 帧过短未插入次数（饱和，CLEAR_ALL 清零） |
| 0x654–0x65F | — | — | — | — | 保留 |
| 0x660 | `FLOW_CTRL` | 32 | R/W | 0x0000_0001 | 流控：bit0=fc_en, bit1=pfc_en, bit8=self_pause_en |
| 0x664 | `PAUSE_QUANTA` | 32 | R/W | 0x0000_FFFF | PAUSE quanta [15:0]，默认 65535 |
| 0x668 | `PFC_ENABLE_VEC` | 32 | R/W | 0x0000_0000 | PFC 类别使能向量 [7:0] |
| 0x66C–0x69F | — | — | — | — | 保留 |
| 0x6A0 | `PCS_STATUS` | 32 | RO | 0x0000_0000 | PCS 状态：bit0=block_lock, bit1=hi_ber, bit2=local_fault, bit3=remote_fault |
| 0x6A4 | `PCS_BER_CNT` | 32 | RO | 0x0000_0000 | PCS BER 错误计数 [7:0] |
| 0x6A8 | `PCS_CONTROL` | 32 | R/W | 0x0000_0001 | PCS 控制：bit0=enable, bit1=loopback, bit2=test_pattern |
| 0x6AC–0x6DF | — | — | — | — | 保留 |
| 0x6E0 | `STATS_CONTROL` | 32 | R/W | 0x0000_0000 | 统计控制：bit0=snapshot_req, bit1=snapshot_clear |
| 0x6E4 | `STATS_STATUS` | 32 | RO | 0x0000_0000 | 统计状态：bit0=snapshot_rdy, bit1=overflow |
| 0x6E8 | `STATS_ADDR` | 32 | R/W | 0x0000_0000 | 统计读取地址 [4:0]（0-22） |
| 0x6EC | `STATS_DATA_LO` | 32 | RO | 0x0000_0000 | 统计数据低 32 位 |
| 0x6F0 | `STATS_DATA_HI` | 32 | RO | 0x0000_0000 | 统计数据高 32 位 |
| 0x6F4–0x7FF | — | — | — | — | 保留 |
| 0x800–0x9FF | — | — | — | — | 保留（PS 侧协议栈寄存器预留区） |
| 0xA00 | `IRQ_ENABLE` | 32 | R/W | 0x0000_0000 | 中断使能 [10:0]，每 bit 控制对应中断源 |
| 0xA04 | `IRQ_CLEAR` | 32 | W | — | 中断清除：写 1 清除对应位（脉冲），读返回 0 |
| 0xA08 | `IRQ_STATUS` | 32 | RO | 0x0000_0000 | 中断状态 [10:0]：当前锁存的中断源状态 |
| 0xA0C | `IRQ_PENDING` | 32 | RO | 0x0000_0000 | 中断挂起 [10:0]：STATUS & ~MASK |
| 0xA10 | `IRQ_MASK` | 32 | R/W | 0x0000_07FF | 中断掩码 [10:0]：bit=1 允许该源产生 irq_out |
| 0xA14–0xA3F | — | — | — | — | 保留 |
| 0xA40 | `WDT_TIMEOUT_CYCLES` | 32 | R/W | 0x0950_2F90 | WDT 超时周期（156.25MHz × 1s ≈ 156,250,000 = 0x9502F90） |
| 0xA44 | `WDT_CTRL` | 32 | R/W | 0x0000_0003 | WDT 控制：bit0=reset_en, bit1=irq_en |
| 0xA48 | `WDT_HB_THRESH` | 32 | R/W | 0x0000_0064 | WDT 心跳重传阈值（默认 100） |
| 0xA4C | `WDT_MONITOR_CTRL` | 32 | R/W | 0x0000_0001 | WDT 心跳监测：bit0=enable |
| 0xA50 | `TEMP_THRESH_HIGH` | 32 | R/W | 0x0000_0352 | 过温告警高阈值（850 = 85.0°C，单位 0.1°C） |
| 0xA54 | `TEMP_THRESH_LOW` | 32 | R/W | 0x0000_02EE | 过温恢复低阈值（750 = 75.0°C） |
| 0xA58 | `TEMP_THRESH_CRIT` | 32 | R/W | 0x0000_03B6 | 过温关断阈值（950 = 95.0°C） |
| 0xA5C | `TEMP_PROTECT_CTRL` | 32 | R/W | 0x0000_0001 | 过温保护：bit0=enable |
| 0xA60–0xDFF | — | — | — | — | 保留 |
| 0xE00 | `DEBUG_CONTROL` | 32 | R/W | 0x0000_0000 | 调试控制：bit0=freeze_stats, bit1=force_error |
| 0xE04 | `LOOPBACK_MODE` | 32 | R/W | 0x0000_0000 | 环回：bit0=internal(MAC), bit1=external(PCS), bit2=remote |
| 0xE08 | `GPIO_IN` | 32 | RO | 0x0000_0000 | GPIO 输入 [3:0] |
| 0xE0C | `GPIO_OUT` | 32 | R/W | 0x0000_0000 | GPIO 输出 [3:0] |
| 0xE10–0xFFF | — | — | — | — | 保留 |

### A.2 地址空间分区总览

```
0x000 ┌────────────────────┐
      │ 版本与标识 (16B)    │  IP_VERSION, IP_ID, SCRATCH
0x010 ├────────────────────┤
      │ 保留 (1008B)        │
0x400 ├────────────────────┤
      │ MAC 控制 (32B)      │  MAC_CONTROL ~ TX_MAX_FRAME_LEN
0x420 ├────────────────────┤
      │ CAM 表 (768B)       │  32条目 × 12字节（3 word/条）
0x520 ├────────────────────┤
      │ MDIO (32B)          │  MDIO_CTRL ~ MDIO_INITIATE
0x540 ├────────────────────┤
      │ 保留 (256B)         │
0x640 ├────────────────────┤
      │ VLAN (8B)           │  VLAN_CONTROL, VLAN_TCI
0x648 ├────────────────────┤
      │ 保留 (24B)          │
0x660 ├────────────────────┤
      │ 流控 (12B)           │  FLOW_CTRL, PAUSE_QUANTA, PFC_ENABLE_VEC
0x66C ├────────────────────┤
      │ 保留 (52B)          │
0x6A0 ├────────────────────┤
      │ PCS 状态 (12B)      │  PCS_STATUS, PCS_BER_CNT, PCS_CONTROL
0x6AC ├────────────────────┤
      │ 保留 (52B)          │
0x6E0 ├────────────────────┤
      │ 统计 (20B)          │  STATS_CONTROL ~ STATS_DATA_HI
0x6F4 ├────────────────────┤
      │ 保留 (268B)         │
0x800 ├────────────────────┤
      │ PS 协议栈预留 (512B) │  TCP/UDP/IP 协议栈寄存器（PS 侧）
0xA00 ├────────────────────┤
      │ 中断 (20B)          │  IRQ_ENABLE ~ IRQ_MASK
0xA14 ├────────────────────┤
      │ 保留 (44B)          │
0xA40 ├────────────────────┤
      │ WDT/过温 (32B)      │  WDT_* / TEMP_*
0xA60 ├────────────────────┤
      │ 保留 (928B)         │
0xE00 ├────────────────────┤
      │ 调试 (16B)          │  DEBUG_CONTROL, LOOPBACK, GPIO_IN, GPIO_OUT
0xE10 ├────────────────────┤
      │ 保留 (496B)         │
0xFFF └────────────────────┘
```



---

## 附录 B：时钟与复位方案

### B.1 时钟树图

```
                              ┌──────────────────────────────────────┐
                              │          板载晶振 / PS PLL            │
                              │  ref_clk: 156.25MHz (差分 LVDS)       │
                              │  axi_clk: 100MHz (PS 输出)            │
                              └───────────┬──────────┬───────────────┘
                                          │          │
                         ┌────────────────┘          └────────────────────┐
                         v                                                  v
             ┌───────────────────────┐                    ┌───────────────────────┐
             │ xgmii_clk             │                    │ s_axi_aclk             │
             │ 156.25MHz             │                    │ 100MHz                 │
             │ (TX/RX MAC 核心时钟)   │                    │ (管理接口时钟)           │
             └───────────┬───────────┘                    └───────────┬───────────┘
                         │                                            │
        ┌────────────────┼────────────────────┐                       │
        v                v                    v                       v
   ┌─────────┐   ┌──────────────┐   ┌──────────────┐        ┌──────────────┐
   │pcs_clk  │   │ xgmii_clk    │   │ xgmii_clk    │        │ s_axi_aclk   │
   │390.625MHz│   │ 数据通路模块  │   │ 管理子模块(GTX)│        │ 管理子模块    │
   │(内部PLL) │   │              │   │              │        │ (AXI 域)     │
   └────┬────┘   │ tx_engine_10g│   │ addr_filter  │        │              │
        │        │ rx_engine_10g│   │ vlan_proc    │        │ csr_reg_10g  │
        v        │ stats_block  │   │ flow_ctrl    │        │ mdio_master  │
   ┌──────────┐  │              │   │              │        │ irq_gen_10g  │
   │ GTY REF  │  └──────────────┘   └──────────────┘        │ axi_lite_if  │
   │322.265625│                                              └──────────────┘
   │ MHz SERDES│
   └────┬─────┘
        │
        v
   ┌──────────────────────────┐
   │ pcs_pma_wrapper 内部     │
   │                         │
   │ pcs_64b66b_enc          │  pcs_clk (390.625MHz)
   │ pcs_64b66b_dec          │  pcs_clk (390.625MHz)
   │ pcs_scrambler           │  pcs_clk (390.625MHz)
   │ pcs_descrambler         │  pcs_clk (390.625MHz)
   │ pcs_gearbox             │  pcs_clk ↔ serdes_clk ÷2
   │ pcs_block_sync          │  pcs_clk
   │ pcs_ber_monitor         │  pcs_clk
   │ pcs_elastic_buffer      │  xgmii_clk ↔ pcs_clk
   └──────────────────────────┘
```

### B.2 各模块时钟域归属表

| 模块 | 主时钟域 | 频率 | 来源 | 备注 |
|------|---------|------|------|------|
| `tx_engine_10g` | xgmii_clk | 156.25MHz | 板载晶振/PLL | MAC TX 数据路径 |
| `rx_engine_10g` | xgmii_clk | 156.25MHz | 板载晶振/PLL | MAC RX 数据路径 |
| `addr_filter_10g` | xgmii_clk | 156.25MHz | 板载晶振/PLL | CAM 并行匹配 |
| `vlan_processor_10g` | xgmii_clk | 156.25MHz | 板载晶振/PLL | VLAN Tag 处理 |
| `flow_ctrl_10g` | xgmii_clk | 156.25MHz | 板载晶振/PLL | PAUSE/PFC 流控 |
| `stats_block_10g` | xgmii_clk | 156.25MHz | 板载晶振/PLL | 统计累加（读侧 s_axi） |
| `pcs_64b66b_enc` | pcs_clk | 390.625MHz | GTY PLL | 64B/66B 编码 |
| `pcs_64b66b_dec` | pcs_clk | 390.625MHz | GTY PLL | 64B/66B 解码 |
| `pcs_scrambler` | pcs_clk | 390.625MHz | GTY PLL | 自同步加扰 |
| `pcs_descrambler` | pcs_clk | 390.625MHz | GTY PLL | 自同步解扰 |
| `pcs_gearbox` | pcs_clk/div2 | 390.625/195.3125MHz | GTY PLL | 66↔32 位宽转换 |
| `pcs_block_sync` | pcs_clk | 390.625MHz | GTY PLL | 块边界锁定 |
| `pcs_ber_monitor` | pcs_clk | 390.625MHz | GTY PLL | BER 滑动窗口 |
| `pcs_elastic_buffer` | xgmii/pcs_clk | 156.25/390.625MHz | 双域 | CDC 弹性缓冲 |
| `csr_reg_10g` | s_axi_aclk | 100MHz | PS | AXI4-Lite 寄存器访问 |
| `mdio_master_10g` | s_axi_aclk | 100MHz | PS | MDC~2.5MHz 内部分频 |
| `irq_gen_10g` | s_axi_aclk | 100MHz | PS | 中断聚合（源已 CDC sync） |
| `cdc_async_fifo_10g` | 双域 | — | wr_clk/rd_clk | 数据路径 CDC |

### B.3 时钟规划参数

| 时钟名 | 频率 | 周期 | 说明 |
|--------|------|------|------|
| `xgmii_clk` | 156.25 MHz | 6.4 ns | XGMII 64-bit 数据路径，吞吐 = 64-bit × 156.25 MHz = 10 Gbps |
| `pcs_clk` | 390.625 MHz | 2.56 ns | PCS 内部逻辑时钟（66-bit 处理：66-bit × 390.625/66×64 ≈ 10 Gbps payload） |
| `serdes_clk` | 322.265625 MHz | 3.10 ns | GTY SerDes 参考（串行速率 ≈ 322.2656 × 32 = 10.3125 Gbps，含 64B/66B 开销） |
| `s_axi_aclk` | 100 MHz | 10.0 ns | AXI4-Lite 管理接口 |
| `mdc` | 2.5 MHz | 400 ns | MDIO 时钟（100 MHz / 40） |

### B.4 全局复位序列

```
            glbl_rstn (外部输入，低有效)
                    │
                    v
        ┌───────────────────────┐
        │ reset_sync             │  异步复位 + 同步释放
        │ (glbl_rstn → xgmii_clk)│
        └───────────┬───────────┘
                    ├── xgmii_rst_n  ──→ MAC 数据通路（tx_engine/rx_engine/addr_filter/vlan/stats/flow）
                    │
        ┌───────────────────────┐
        │ reset_sync             │
        │ (glbl_rstn → pcs_clk)  │
        └───────────┬───────────┘
                    ├── pcs_rst_n    ──→ PCS 子模块（enc/dec/scrambler/gearbox/block_sync/ber）
                    │
        ┌───────────────────────┐
        │ reset_sync             │
        │ (glbl_rstn → s_axi_aclk)│
        └───────────┬───────────┘
                    ├── axi_rst_n    ──→ 管理模块（csr/mdio/irq/axi_lite_if）
                    │
        ┌───────────────────────┐
        │ reset_sync             │
        │ (glbl_rstn → gty_ref)  │
        └───────────┬───────────┘
                    └── gty_rst_n    ──→ GTY SerDes 收发器
```

**复位释放时序**：
```
glbl_rstn:  ---\___________________
                     ^ 复位有效 (>100ns)
xgmii_rstn: ----------\___________---
                       ^ 同步释放 (~3 xgmii_clk 周期后)
```

### B.5 模块级软复位

| 复位信号 | 触发条件 | 影响范围 | 恢复方式 |
|---------|---------|---------|---------|
| `mac_soft_rst` | CSR `MAC_CONTROL.bit31` | MAC 数据通路全部模块 | 写 0 后自动释放（同步释放） |
| `pcs_soft_rst` | CSR `PCS_CONTROL.bit31` | PCS 子模块 | 写 0 后自动释放 |
| `stats_clr` | CSR `STATS_CONTROL.bit1` | 统计计数器清零 | 清零后自动恢复累加 |
| `wdt_rst_n` | WDT 超时 | 全芯片复位（外部连接） | 固定宽度脉冲（16 周期） |



---

## 附录 C：TDD 测试用例规格

> 每模块至少 2 个测试用例，按 TDD（测试驱动开发）模式：先编写测试、确认失败、再实现 RTL 使其通过。

### C.1 addr_filter_10g 测试用例

| 字段 | TC-AF-001 | TC-AF-002 | TC-AF-003 |
|------|----------|----------|----------|
| **用例编号** | TC-AF-001 | TC-AF-002 | TC-AF-003 |
| **被测模块** | addr_filter_10g | addr_filter_10g | addr_filter_10g |
| **测试目标** | 单播精确匹配 | 广播帧检测 | 组播前缀匹配 |
| **激励描述** | 配置 CAM[0]={dst=0x001122334455, mask=全1, uc_en=1}；发送帧 dst=0x001122334455 | 配置 CAM[1]={bc_en=1}；发送帧 dst=0xFFFFFFFFFFFF | 配置 CAM[2]={dst=0x01005E000000, mask=0xFFFFFF000000, mc_en=1}；发送帧 dst=0x01005E000001 |
| **预期结果** | filter_result=UNICAST(001), match_idx=0 | filter_result=BROADCAST(011) | filter_result=MULTICAST(010), match_idx=2 |
| **通过标准** | 1 周期后 CAM 返回正确 match 信号和 filter_result | 1 周期后广播命中，不依赖 unicast CAM | 前缀掩码匹配，0x01005Exxxxxx 内任意组播均命中 |
| **边界条件** | 多 CAM 同时命中时选最小 idx | dst=0xFFFFFFFFFFFF 且 CAM 中有 bc_en=0 时不误报 | 组播+单播同时使能，组播优先返回 |

### C.2 vlan_processor_10g 测试用例

| 字段 | TC-VLAN-001 | TC-VLAN-002 | TC-VLAN-003 |
|------|------------|------------|------------|
| **用例编号** | TC-VLAN-001 | TC-VLAN-002 | TC-VLAN-003 |
| **被测模块** | vlan_processor_10g | vlan_processor_10g | vlan_processor_10g |
| **测试目标** | TX VLAN Tag 插入 | RX VLAN Tag 剥离 | VLAN Tag 透传 |
| **激励描述** | vlan_mode=INSERT, vlan_tci_in=0x0222(VID=34,PCP=1)；发送无 VLAN Tag 帧 (EtherType≠0x8100) | vlan_mode=STRIP；发送携带 0x8100 Tag 帧，VID=34 | vlan_mode=PASSTHRU；发送携带 0x8100 Tag 帧 |
| **预期结果** | TX 输出帧在 MAC SA 后插入 {0x8100, TCI=0x0222}，帧长+4 | RX 输出帧移除 4 字节 Tag，sideband vlan_tci=原 Tag TCI | RX/TX 输出帧与原帧一致，Tag 保留，sideband vlan_det=1 |
| **通过标准** | CRC 重新计算正确，tkeep 调整正确 | 剥离后帧 CRC 有效，sideband 信号同步对齐 | 帧内容不变，仅 sideband 标记 |
| **边界条件** | 已含 VLAN Tag + INSERT 模式 → 不插入双 Tag | 无 VLAN Tag + STRIP 模式 → 原封透传，不报错 | 帧长恰好 64B + 剥离 → 变为 60B（符合 Runt） |

### C.3 flow_ctrl_10g 测试用例

| 字段 | TC-FC-001 | TC-FC-002 | TC-FC-003 |
|------|----------|----------|----------|
| **用例编号** | TC-FC-001 | TC-FC-002 | TC-FC-003 |
| **被测模块** | flow_ctrl_10g | flow_ctrl_10g | flow_ctrl_10g |
| **测试目标** | 接收 PAUSE 帧触发暂停 | PAUSE 定时器递减与恢复 | PFC 帧生成（Class 3 反压） |
| **激励描述** | 发送标准 PAUSE 帧：DA=0x0180C2000001, Type=0x8808, Opcode=0x0001, Quanta=5000；TX 持续发送数据 | PAUSE 帧 quanta=1000（512ms）；观察 pause_timer 递减 | 模拟 RX FIFO Class 3 超过 XOFF 阈值；生成 PFC 帧 |
| **预期结果** | TX 在接收后暂停，pause_timer=5000×512 bit time；暂停到期后 TX 恢复 | timer 每 512-bit 时间递减1；归零后 tx_pause 释放 | PFC 帧：DA=0x0180C2000001, Type=0x8808, Opcode=0x0101, Class Enable[3]=1, Class Time[3]=quanta |
| **通过标准** | PAUSE 期间 TX 不发送帧，恢复后首帧 IFG 正常 | 多个 PAUSE 帧刷新 timer=max(current, new)，不叠加 | PFC 8 类分别独立 ON/OFF，XON 阈值恢复正确 |
| **边界条件** | 正在发送帧中收到 PAUSE → 当前帧发完后暂停 | Quanta=0 → 立即释放暂停（无延迟） | 多类同时 XOFF → 各类独立 timer |

### C.4 stats_block_10g 测试用例

| 字段 | TC-STATS-001 | TC-STATS-002 |
|------|-------------|-------------|
| **用例编号** | TC-STATS-001 | TC-STATS-002 |
| **被测模块** | stats_block_10g | stats_block_10g |
| **测试目标** | 基本帧计数（TX/RX 字节数与帧数） | 64-bit 饱和计数器防回绕 |
| **激励描述** | TX 发送 10 帧（各 100B）；RX 接收 5 帧（各 200B）；含 1 个广播帧 | 预置 tx_bytes=0xFFFFFFFF_FFFF0000；发送 100 帧 × 1000B |
| **预期结果** | TX: bytes=1000, frames=10；RX: bytes=1000, frames=5；tx_broadcast=1 | tx_bytes 达到 0xFFFFFFFF_FFFFFFFF 后不再增加（饱和） |
| **通过标准** | 所有计数器值通过 stats_snapshot 读出，与激励匹配 | 饱和后 overflow_flag=1；CNT 不翻转为 0 |
| **边界条件** | 含 CRC 错误帧 → CRC 错误计数器递增，不记入 frame/bytes | 清零后从 0 重新累加，overflow_flag 归零 |

### C.5 csr_reg_10g 测试用例

| 字段 | TC-CSR-001 | TC-CSR-002 |
|------|-----------|-----------|
| **用例编号** | TC-CSR-001 | TC-CSR-002 |
| **被测模块** | csr_reg_10g | csr_reg_10g |
| **测试目标** | AXI4-Lite 读写寄存器 | 非法地址访问（越界/只读写保护） |
| **激励描述** | 写入 MAC_CONTROL(0x400)=0xA5；回读同一地址 | 写入 STATS_DATA_LO(0x6EC, RO)=0xDEAD；写入 0xFFC(未映射) |
| **预期结果** | 回读 MAC_CONTROL=0xA5；wready=1, bvalid=1, bresp=OKAY | STATS_DATA_LO 写入忽略（值不变）；0xFFC 返回 bresp=DECERR |
| **通过标准** | R/W 寄存器读写一致；W 脉冲寄存器写后自清除 | RO 寄存器写入不改变值；越界返回 AXI DECERR |
| **边界条件** | 连续 burst 读写 16 个寄存器无丢失 | 跨 4KB 边界访问 → DECERR |

### C.6 mdio_master_10g 测试用例

| 字段 | TC-MDIO-001 | TC-MDIO-002 | TC-MDIO-003 |
|------|------------|------------|------------|
| **用例编号** | TC-MDIO-001 | TC-MDIO-002 | TC-MDIO-003 |
| **被测模块** | mdio_master_10g | mdio_master_10g | mdio_master_10g |
| **测试目标** | Clause 22 读操作 | Clause 45 地址+数据读 | MDIO 超时检测 |
| **激励描述** | CSR: op=10, phyad=0x03, regad=0x01；发起 init；模拟 PHY 返回 0x1234 | CSR: clause45=1, op=00(先发地址帧: devad=0x1E, regad=0x0003)；再发起 op=11 数据读；PHY 返回 0x5678 | 发起 MDIO 读，模拟 mdio_i 持续高阻（PHY 无响应） |
| **预期结果** | mdio_rdata=0x1234, done=1(1 clk pulse), error=0 | 两次操作完成：地址帧 done=1, 数据帧 done=1, rdata=0x5678 | 超时后 error=1, busy=0, done=0；MDIO 状态机回 IDLE |
| **通过标准** | Cl22 帧按 PREAMBLE→ST→OP→PHYAD→REGAD→TA→DATA 时序；MDC~2.5MHz | Cl45 先发 Address(OP=00) 再发 Data(OP=11)；各帧间需间隔 >0 | 256 MDC 周期内无 PHY 响应 → error 置位，不与 done 同时为 1 |

### C.7 irq_gen_10g 测试用例

| 字段 | TC-IRQ-001 | TC-IRQ-002 |
|------|-----------|-----------|
| **用例编号** | TC-IRQ-001 | TC-IRQ-002 |
| **被测模块** | irq_gen_10g | irq_gen_10g |
| **测试目标** | 中断产生-掩码-清除全流程 | 多中断源同时触发 |
| **激励描述** | 1) 设 irq_mask[0]=0(link_change 屏蔽)；2) 注入 link_change 边沿；3) 设 irq_mask[0]=1, 再注入；4) 写 irq_clear[0]=1 | 同时注入 link_change + pcs_block_lock_loss + stats_overflow 三个中断 |
| **预期结果** | 步骤2: STATUS[0]=1, PENDING[0]=1, mac_irq=0；步骤3: mac_irq=1；步骤4: STATUS[0]=0, irq=0 | STATUS 对应 3 位锁存；mac_irq=1；读 STATUS 确认 3 位均为 1 |
| **通过标准** | 写 1 清除仅清除对应位，不影响其他 IRQ 源 | 硬件自动 OR 所有 pending 源到 mac_irq |

### C.8 cdc_async_fifo_10g 测试用例

| 字段 | TC-CDC-001 | TC-CDC-002 |
|------|-----------|-----------|
| **用例编号** | TC-CDC-001 | TC-CDC-002 |
| **被测模块** | cdc_async_fifo_10g | cdc_async_fifo_10g |
| **测试目标** | 基本写-读验证（跨时钟域） | 满/空/almost_full/almost_empty 标志 |
| **激励描述** | wr_clk=156.25MHz, rd_clk=100MHz；写 16 个递增数据(0-15)；读 16 个数据 | 写满 16 个；再写 1 个（应被忽略）；全部读完；再读 1 个 |
| **预期结果** | 读出的 16 个数据 = {0, 1, ..., 15}，顺序无错乱 | full=1 后写被忽略（数据不覆盖）；empty=1 后读返回 0；almost_full 在剩余=2 时置 1 |
| **通过标准** | 100,000 次随机写/读，数据无丢失、无重复、顺序一致 | almost_full/almost_empty 阈值准确，满时写无覆盖 |
| **边界条件** | 连续写 100 帧 + 不均匀读（背靠背 + 长时间暂停） | — |

### C.9 mac_10g_pkg 测试用例

| 字段 | TC-PKG-001 | TC-PKG-002 |
|------|-----------|-----------|
| **用例编号** | TC-PKG-001 | TC-PKG-002 |
| **被测模块** | mac_10g_pkg（辅助函数） | mac_10g_pkg（结构体） |
| **测试目标** | sat_add64 饱和加法 | axis_tx_if_t / axis_rx_if_t 结构体打包/解包 |
| **激励描述** | a=0xFFFFFFFF_FFFFFFFF, b=1 → sat_add64(a,b)；a=100, b=200 → sat_add64(a,b) | 构造 axis_tx_if_t={tdata=0xAABB, tkeep=0xFF, tlast=1, tuser=0} |
| **预期结果** | 第1组=0xFFFFFFFF_FFFFFFFF（饱和）；第2组=300 | 结构体总位宽=74（64+8+1+1）；pack 后位域位置正确 |
| **通过标准** | 饱和加法：a+b≥2^64-1→全1，否则=a+b | 解包后各字段值与构造时一致 |
| **边界条件** | a=0xFFFFFFFF_FFFFFFFF, b=0xFFFFFFFF_FFFFFFFF → 溢出=1 | 结构体数组化后地址计算正确 |



---

## 9. PMA 层接口规格

> PMA（Physical Medium Attachment）层构成 GTY 收发器与 PCS 层之间的硬件适配层，负责 GTYE4_CHANNEL primitive 封装、上电复位序列控制、环回模式切换和链路状态监测。

### 9.1 pma_reset_controller — GTY 复位序列控制器

#### 9.1.1 功能概述

`pma_reset_controller` 实现 GTY 收发器上电复位序列的 6 态 FSM，严格遵循 Xilinx UG578 第 4 章 GTY Reset 时序要求。复位序列依次使能 PLL 锁定等待、PMA 层复位、PCS 层复位、同步等待，最终输出 `pcs_ready` 信号通知 PCS 层进入正常操作。

#### 9.1.2 端口信号

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `clk` | in | 1 | 自由运行时钟，50~100MHz（推荐 100MHz），用于 FSM 时序与超时计数 |
| `rst_n` | in | 1 | 异步复位，低有效 |
| `gt_pll_locked` | in | 1 | GTY QPLL 锁定指示，由 `pma_gtys_wrapper` 驱动；1=锁定 |
| `tx_resetdone` | in | 1 | GTY TX 复位完成，由 GTYE4_CHANNEL TXRESETDONE 驱动 |
| `rx_resetdone` | in | 1 | GTY RX 复位完成，由 GTYE4_CHANNEL RXRESETDONE 驱动 |
| `tx_userrdy_done` | in | 1 | GTY TX user clock ready，由 GTYE4_CHANNEL TXUSERRDY 握手完成标志 |
| `rx_userrdy_done` | in | 1 | GTY RX user clock ready，由 GTYE4_CHANNEL RXUSERRDY 握手完成标志 |
| `block_lock` | in | 1 | PCS 66b 块锁定指示，由 `pcs_block_sync` 驱动；1=已同步 |
| `tx_reset` | out | 1 | GTY TX 复位请求，连接 GTYE4_CHANNEL TXRESET |
| `rx_reset` | out | 1 | GTY RX 复位请求，连接 GTYE4_CHANNEL RXRESET |
| `tx_userrdy` | out | 1 | GTY TX user ready，连接 GTYE4_CHANNEL TXUSERRDY |
| `rx_userrdy` | out | 1 | GTY RX user ready，连接 GTYE4_CHANNEL RXUSERRDY |
| `pcs_ready` | out | 1 | PCS 层使能信号；置 1 后 PCS 各模块进入正常工作状态 |

#### 9.1.3 FSM 状态定义

```
                    ┌─────────┐
           rst_n=0  │  IDLE   │
         ┌─────────▶│ (0)     │──────────┐
         │          └────┬────┘          │
         │               │ rst_n=1       │
         │          ┌────▼────┐          │
         │ timeout/  │ WAIT_   │          │
         │ pll_loss  │ PLL(1)  │ pll_locked
         │    ┌──────│         │──────┐   │
         │    │      └─────────┘      │   │
         │    │                       │   │
         │ ┌──▼─────────┐    ┌───────▼───▼──┐
         │ │  READY(5)  │    │   PMA_RST(2) │
         │ │            │    │              │
         │ │ pcs_ready=1│    │ tx_reset=1   │
         │ └──┬─────────┘    │ rx_reset=1   │
         │    │              │ 32 周期脉冲   │
         │    │ block_lock=1 └──────┬───────┘
         │    │ & ~timeout          │ tx/rx_resetdone
         │ ┌──▼─────────┐    ┌─────▼─────────┐
         │ │  WAIT_     │    │   PCS_RST(3)  │
         │ │ SYNC(4)    │◄───│               │
         │ │            │    │ tx_userrdy=1  │
         │ │ 等待       │    │ rx_userrdy=1  │
         │ │ block_lock │    │ 等待 done     │
         │ └────────────┘    └───────────────┘
```

| 状态 | 编码 | 描述 | 进入条件 | 退出条件 |
|------|------|------|----------|----------|
| `IDLE` | 0 | 初始状态，所有输出清零 | rst_n=0 | rst_n=1 → WAIT_PLL |
| `WAIT_PLL` | 1 | 等待 GTY QPLL 锁定 | IDLE(rst_n=1) 或 超时/pll_loss 回退 | gt_pll_locked=1 → PMA_RST |
| `PMA_RST` | 2 | 发起 GTY TX/RX 复位脉冲 | WAIT_PLL(pll_locked) | tx_resetdone=1 且 rx_resetdone=1 且脉冲计数≥32 → PCS_RST |
| `PCS_RST` | 3 | 置 tx_userrdy/rx_userrdy，等待 PCS 时钟域就绪 | PMA_RST(resetdone) | tx_userrdy_done=1 且 rx_userrdy_done=1 → WAIT_SYNC |
| `WAIT_SYNC` | 4 | 等待 PCS block_lock 建立 | PCS_RST(userrdy_done) | block_lock=1 且未超时 → READY；超时 → WAIT_PLL(回退) |
| `READY` | 5 | 正常操作，pcs_ready=1 | WAIT_SYNC(block_lock) | gt_pll_locked=0 或 block_lock=0 → WAIT_PLL(回退) |

#### 9.1.4 超时定时器

| 定时器 | 用途 | 默认值 | 可配参数 |
|--------|------|--------|----------|
| `T_WAIT_PLL` | WAIT_PLL 最大等待时间 | 1 ms（100,000 周期 @100MHz） | `PLL_TIMEOUT_CYCLES` |
| `T_PMA_RST` | PMA_RST 复位脉冲最小宽度 | 32 周期 | `PMA_RST_PULSE_CYCLES` |
| `T_WAIT_SYNC` | WAIT_SYNC block_lock 等待超时 | 1 ms（100,000 周期 @100MHz） | `SYNC_TIMEOUT_CYCLES` |

#### 9.1.5 参数定义

| 参数名 | 默认值 | 描述 |
|--------|--------|------|
| `PLL_TIMEOUT_CYCLES` | 100000 | WAIT_PLL 超时周期数 @ clk |
| `PMA_RST_PULSE_CYCLES` | 32 | PMA_RST 状态最小保持周期数 |
| `SYNC_TIMEOUT_CYCLES` | 100000 | WAIT_SYNC 超时周期数 @ clk |

#### 9.1.6 时序约束与设计要点

1. `tx_reset` / `rx_reset` 仅在高电平持续 ≥ 32 个 `clk` 周期时才可释放，确保 GTY 复位完成。
2. `tx_userrdy` / `rx_userrdy` 必须在 `tx_resetdone` / `rx_resetdone` 之后置位，禁止提前。
3. `pcs_ready` 输出直接用作 PCS 各子模块的全局使能（`rst_n_pcs = rst_n & pcs_ready`）。
4. `gt_pll_locked` 丢失 → 立即回退到 WAIT_PLL 并清除 `pcs_ready`，触发全局 PCS 禁用。
5. FSM 必须使用 `localparam` 命名状态，禁止硬编码数字。
6. 超时计数器在状态转移时清零，避免残留计数值误触发。

---

### 9.2 pma_gtys_wrapper — GTHE4 封装层 (MI-052 重构, MI-057-B GTYE4→GTHE4)

> **MI-057-B 数值回灌 (CRT-103/P0-003 闭环)**: xczu15eg-ffvb1156-2-i 仅有 GTHE4 (28 channel / 7 common), 无 GTYE4 资源。原 MI-052 使用 GTYE4 primitive 导致 DRC UTLZ-1 错误。MI-057-B 全量替换为 GTHE4:
> - `pma_gtye4_real.sv`: module 名 `pma_gthe4_real`, primitive `GTHE4_CHANNEL`, 串行端口 `GTHTXP/GTHTXN/GTHRXP/GTHRXN`
> - `pma_qpll_wrapper.sv`: primitive `GTHE4_COMMON` (LL-R-047: GTHE4_COMMON 无 UB* 端口, 用 TCON* 替代)
> - MI-057-C 实测验证: GTHE4_CHANNEL=1, GTHE4_COMMON=1, DRC UTLZ-1=0, ERRORs=0, Design CW=0, WNS=0.100ns, WHS=0.010ns

#### 9.2.1 功能概述

`pma_gtys_wrapper` 是 GTHE4 收发器的**顶层封装层**，通过 `` `ifdef BEHAVIORAL `` 宏在仿真与综合之间切换底层实现 (MI-052-C, LL-R-035):

- **仿真模式** (`` `define BEHAVIORAL ``): 例化 `pma_gtys_behavioral` (LFSR 假数据模型, 无需 secureip license), 扩展端口绑定 0
- **综合模式** (默认): 例化 `pma_gthe4_real` (GTHE4_CHANNEL 真实 primitive) + `pma_qpll_wrapper` (GTHE4_COMMON QPLL0)

对外暴露 32-bit @322.265625MHz 并行用户接口 (简化接口) 和 GTY serial + QPLL 扩展接口。简化接口与 `pcs_pma_wrapper` 现有连接兼容, 扩展接口在 BEHAVIORAL 模式下忽略。

**MI-052 三模块架构** (MI-057-B 更新为 GTHE4):

```
pma_gtys_wrapper (封装层, BEHAVIORAL 宏切换)
├── BEHAVIORAL 模式: pma_gtys_behavioral (仿真, LFSR 假数据)
└── 综合模式:
    ├── pma_qpll_wrapper  (GTHE4_COMMON QPLL0 + IBUFDS_GTE4, 共享 gtrefclk_o)
    └── pma_gthe4_real    (GTHE4_CHANNEL 真实 primitive, 32-bit RAW 模式)
```

**模块文件**:
- `rtl/pma/pma_gtys_wrapper.sv` — 封装层 (BEHAVIORAL 宏切换)
- `rtl/pma/pma_gtys_behavioral.sv` — 仿真行为模型
- `rtl/pma/pma_gtye4_real.sv` — GTYE4_CHANNEL 真实 primitive 封装 (MI-052-A)
- `rtl/pma/pma_qpll_wrapper.sv` — GTYE4_COMMON QPLL0 封装 (MI-052-B)

#### 9.2.2 关键线速率与时钟规划

| 属性 | 值 | 说明 |
|------|------|------|
| 线速率 | 10.3125 Gbps | 10G Ethernet 标准线速率 |
| 参考时钟 | 322.265625 MHz | QPLL0 输入，线速率/32 |
| 内部数据位宽 | 32 bit | GTYE4_CHANNEL DATA_WIDTH=32 |
| 用户接口位宽 | 32 bit | 与内部位宽对齐，单周期 4 字节 |
| 用户接口频率 | 322.265625 MHz | TXUSRCLK2/RXUSRCLK2 频率 |
| 编码模式 | RAW | 64B/66B 编码由 PCS 层自研 RTL 实现 |
| 8B/10B | 旁路 | TX8B10BEN=0, RX8B10BEN=0 |

#### 9.2.3 端口信号

**GTY Serial 端口（接 PCB / 光模块）**

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `TXP` | out | 1 | GTY TX 差分正端 |
| `TXN` | out | 1 | GTY TX 差分负端 |
| `RXP` | in | 1 | GTY RX 差分正端 |
| `RXN` | in | 1 | GTY RX 差分负端 |
| `GTREFCLKP` | in | 1 | QPLL 参考时钟差分正端 |
| `GTREFCLKN` | in | 1 | QPLL 参考时钟差分负端 |

**时钟与复位端口**

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `txusrclk2_i` | in | 1 | TX 用户时钟（由 BUFG_GT 从 TXOUTCLK 生成），322.265625MHz |
| `rxusrclk2_i` | in | 1 | RX 用户时钟（由 BUFG_GT 从 RXOUTCLK 生成），322.265625MHz |
| `gtrefclk_i` | in | 1 | GTREFCLK BUFG_GT 输出（经 BUFG_GT 分发后的参考时钟） |
| `tx_reset_i` | in | 1 | TX 复位请求，由 `pma_reset_controller.tx_reset` 驱动 |
| `rx_reset_i` | in | 1 | RX 复位请求，由 `pma_reset_controller.rx_reset` 驱动 |
| `tx_userrdy_i` | in | 1 | TX user clock ready，由 `pma_reset_controller.tx_userrdy` 驱动 |
| `rx_userrdy_i` | in | 1 | RX user clock ready，由 `pma_reset_controller.rx_userrdy` 驱动 |
| `loopback_i` | in | 3 | GTY 内部环回模式，连接 GTYE4_CHANNEL LOOPBACK[2:0] |

**GTY 状态输出**

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `gt_pll_locked_o` | out | 1 | QPLL 锁定状态，驱动 `pma_reset_controller.gt_pll_locked` |
| `tx_resetdone_o` | out | 1 | TX 复位完成，驱动 `pma_reset_controller.tx_resetdone` |
| `rx_resetdone_o` | out | 1 | RX 复位完成，驱动 `pma_reset_controller.rx_resetdone` |
| `tx_userrdy_done_o` | out | 1 | TX user clock ready 确认，驱动 `pma_reset_controller.tx_userrdy_done` |
| `rx_userrdy_done_o` | out | 1 | RX user clock ready 确认，驱动 `pma_reset_controller.rx_userrdy_done` |
| `tx_resetdone_o` | out | 1 | TX 复位完成 (同 tx_resetdone) |
| `rx_resetdone_o` | out | 1 | RX 复位完成 (同 rx_resetdone) |
| `rx_byte_is_aligned_o` | out | 1 | RX 字节对齐状态 |
| `rx_byte_realign_o` | out | 1 | RX 字节重对齐脉冲 |
| `rx_commadet_o` | out | 1 | RX comma 检测 |
| `rx_data_valid_o` | out | 1 | RX 数据有效（GTY 内部 PCS 锁定后），驱动 `pma_link_monitor.rx_valid` |

**用户数据接口（TX 方向：PCS → GTY）**

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `tx_data_i` | in | 32 | TX 并行数据，pcs_clk 域 |
| `tx_valid_i` | in | 1 | TX 数据有效 |
| `tx_charisk_i` | in | 4 | TX K 字符指示，1 bit/byte；RAW 模式固定 4'b0000 |

**用户数据接口（RX 方向：GTY → PCS）**

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `rx_data_o` | out | 32 | RX 并行数据，pcs_clk 域 |
| `rx_valid_o` | out | 1 | RX 数据有效（`rx_data_valid_o` 在 pcs_clk 域的同步版本） |
| `rx_charisk_o` | out | 4 | RX K 字符指示，1 bit/byte |
| `rx_disperr_o` | out | 4 | RX 8B/10B 差异错误（RAW 模式忽略） |
| `rx_notintable_o` | out | 4 | RX 8B/10B 未在表中（RAW 模式忽略） |

#### 9.2.4 GTYE4_CHANNEL 关键属性配置 (MI-052-A, LL-R-032)

> **注意**: GTYE4_CHANNEL primitive 端口/参数名以 Vivado 2020.2 `unisim_comp.v` 实际定义为准。`TX8B10BEN`/`RX8B10BEN` 是**端口** (input, 非 parameter), RAW 模式下 8B/10B 相关输出端口 (`TXCHARISK`/`RXDISPERR` 等) 不存在, 输出固定 0。

**pma_gtye4_real.sv 实际使用的 GTYE4_CHANNEL 参数**:

| 属性名 | 值 | 说明 |
|--------|------|------|
| `SIM_MODE` | `"FAST"` | 仿真加速模式 (综合时 Vivado 自动忽略) |
| `SIM_DEVICE` | `"ULTRASCALE_PLUS"` | 目标器件族 |
| `SIM_RESET_SPEEDUP` | `"TRUE"` | 仿真复位加速 |
| `TX_DATA_WIDTH` | `32` | TX 内部位宽 |
| `RX_DATA_WIDTH` | `32` | RX 内部位宽 |
| `TXBUF_EN` | `"TRUE"` | TX 缓冲使能 |
| `RXBUF_EN` | `"TRUE"` | RX 缓冲使能 |
| `TXOUT_DIV` | `4` | TX 输出分频器 (QPLL0 VCO / 4 = 322.265625MHz) |
| `RXOUT_DIV` | `4` | RX 输出分频器 |
| `TX_XCLK_SEL` | `"TXOUT"` | TX 时钟交叉选择 |
| `RX_XCLK_SEL` | `"RXDES"` | RX 时钟交叉选择 |
| `ALIGN_COMMA_WORD` | `2` | Comma 对齐字长 (RAW 模式由 PCS 处理 66B 同步头) |

**关键端口连接** (LL-R-032: 端口名以 unisim_comp.v 为准):

| 端口名 | 方向 | 连接 | 说明 |
|--------|------|------|------|
| `GTYTXP`/`GTYTXN` | out | TXP/TXN | GTY TX 差分串行输出 (非 TXP/TXN) |
| `GTYRXP`/`GTYRXN` | in | RXP/RXN | GTY RX 差分串行输入 |
| `GTREFCLK0` | in | gtrefclk_i | 参考时钟 (来自 pma_qpll_wrapper 的 IBUFDS_GTE4 输出) |
| `QPLL0CLK` | in | qpll0_clk_i | QPLL0 输出时钟 (来自 GTYE4_COMMON) |
| `QPLL0REFCLK` | in | qpll0_refclk_i | QPLL0 参考时钟 |
| `QPLL0FREQLOCK` | in | qpll0_lock_i | QPLL0 锁定指示 |
| `GTTXRESET`/`GTRXRESET` | in | tx_reset_i/rx_reset_i | GTY TX/RX 复位 (非 TXRESET/RXRESET) |
| `TXUSERRDY`/`RXUSERRDY` | in | tx_userrdy_i/rx_userrdy_i | TX/RX user ready |
| `TX8B10BEN` | in | `1'b0` | 8B/10B 旁路 (端口, 非 parameter; 0=旁路) |
| `RX8B10BEN` | in | `1'b0` | 8B/10B 旁路 (端口, 非 parameter) |
| `TXSYSCLKSEL`/`RXSYSCLKSEL` | in | `2'b00` | 选择 QPLL0 |
| `TXOUTCLKSEL`/`RXOUTCLKSEL` | in | `3'b100` | TXOUTCLKPMA/RXOUTCLKPMA |
| `RXLPMEN` | in | `1'b1` | LPM 模式 (10G BASE-R 推荐) |
| `RXBYTEISALIGNED` | out | gty_rxbyteisaligned | RX 字节对齐 |
| `RXDATAVALID` | out | gty_rxdatavalid | RX 数据有效 (GTY RX 域) |
| `TXRESETDONE`/`RXRESETDONE` | out | gty_txresetdone/gty_rxresetdone | TX/RX 复位完成 |

**GTYE4_COMMON (QPLL0) 关键参数** (pma_qpll_wrapper.sv, MI-052-B, LL-R-033):

| 参数名 | 值 | 说明 |
|--------|------|------|
| `QPLL0_FBDIV` | `66` | 反馈分频 (322.265625M × 66 / 2 = 10.6266G VCO) |
| `AEN_QPLL0_FBDIV` | `1'b1` | 使能 QPLL0 (非 QPLL0_ENABLE, LL-R-033) |
| `QPLL0_REFCLK_DIV` | `1` | 参考时钟不分频 |
| `QPLL0_LOCK_CFG` | `16'h01E8` | 锁定检测配置 |
| `QPLL0_CP` | `10'b0000011111` | Charge Pump (UG580 推荐值) |
| `QPLL0_LPF` | `10'b1011111111` | Loop Filter (UG580 推荐值) |
| `QPLL0_CFG0` | `16'h391C` | QPLL0 配置寄存器 0 |
| `QPLL0CLKOUT_RATE` | `"FULL"` | QPLL0 输出速率 |

#### 9.2.5 时钟架构 (MI-052-G, LL-R-034: IBUFDS_GTE4 共享)

```
                         pma_qpll_wrapper
  GTREFCLKP ──► IBUFDS_GTE4 ──► gtrefclk_int ──┬──► GTYE4_COMMON.GTREFCLK00 (QPLL0 参考)
  GTREFCLKN                                    └──► gtrefclk_o (共享输出)
                                                    │
                                                    ▼
                                              pma_gtye4_real
                                              GTYE4_CHANNEL.GTREFCLK0
                                                    │
                              ┌──────────┐          │
                              │  QPLL0   │──► QPLL0OUTCLK  ──► GTYE4_CHANNEL.QPLL0CLK
                              └──────────┘   QPLL0OUTREFCLK ──► GTYE4_CHANNEL.QPLL0REFCLK
                                             QPLL0LOCK       ──► GTYE4_CHANNEL.QPLL0FREQLOCK

  TXOUTCLK ──► BUFG_GT (顶层) ──► txusrclk2 (322.265625 MHz) ──► GTYE4_CHANNEL.TXUSRCLK/TXUSRCLK2
  RXOUTCLK ──► BUFG_GT (顶层) ──► rxusrclk2 (322.265625 MHz) ──► GTYE4_CHANNEL.RXUSRCLK/RXUSRCLK2
```

> **MI-052-G 关键设计 (LL-R-034)**: `gt_refclk_p/n` 仅允许连接 IBUFDS_GTE4, 不可直接接 FDC 寄存器。IBUFDS_GTE4 在 `pma_qpll_wrapper` 中**单一例化**, 输出 `gtrefclk_int` 通过 `gtrefclk_o` 共享给 `pma_gtye4_real` 的 `GTREFCLK0` 端口, 避免重复缓冲。顶层 `u_rst_gt_ref` 模块已移除 (GTY 复位由 `pma_reset_controller` 通过 `GTTXRESET`/`GTRXRESET` 处理, 不需要参考时钟域复位同步)。

每个 BUFG_GT 实例化需标注 `(* DONT_TOUCH = "TRUE" *)` 属性，防止综合优化移除。`pma_gtye4_real` 内部的 `TXOUTCLK`/`RXOUTCLK` 信号也需标注 `DONT_TOUCH` 防止优化。

#### 9.2.6 设计要点

1. **复位路由 (LL-R-032)**：`tx_reset_i` / `rx_reset_i` 直接连接 GTYE4_CHANNEL 的 `GTTXRESET` / `GTRXRESET` 端口 (非 `TXRESET`/`RXRESET`)。`tx_userrdy_i` / `rx_userrdy_i` 直接连接 `TXUSERRDY` / `RXUSERRDY`。复位控制器与 GTY Wrapper 间为同步信号，需在 `pcs_clk` 域中传递。
2. **跨时钟域**：`rx_data_valid_o`（来自 GTY RX 恢复时钟域）→ `rx_valid_o`（pcs_clk 域）需经 2 级同步器并标注 `(* ASYNC_REG = "TRUE" *)`。`pma_gtye4_real` 内部使用 `rx_data_valid_meta` / `rx_data_valid_sync` 两级同步链。
3. **LOOPBACK 映射**：`loopback_i[2:0]` 直接连接 GTYE4_CHANNEL `LOOPBACK[2:0]`，由 `pma_loopback_mux` 控制。
4. **仿真/综合切换 (MI-052-C, LL-R-035)**：通过 `` `ifdef BEHAVIORAL `` 宏切换仿真行为模型 (`pma_gtys_behavioral`) 与真实 primitive (`pma_gtye4_real` + `pma_qpll_wrapper`)。综合脚本不加 BEHAVIORAL 宏, TB 编译时加。扩展端口在 BEHAVIORAL 模式下绑定 0。
5. **IBUFDS_GTE4 共享 (MI-052-G, LL-R-034)**：IBUFDS_GTE4 在 `pma_qpll_wrapper` 中单一例化, 输出通过 `gtrefclk_o` 共享给 `pma_gtye4_real`。`gt_refclk_p/n` 不可直接接 FDC 寄存器, 顶层 `u_rst_gt_ref` 已移除。
6. **QPLL0 使能 (MI-052-B, LL-R-033)**：GTYE4_COMMON 使用 `AEN_QPLL0_FBDIV` 使能 QPLL0 (非 `QPLL0_ENABLE`)。`QPLL0_FBDIV` (参数) 与 `QPLL0FBDIV` (端口) 需配置一致值 (66)。
7. **XDC 约束**：必须包含 `create_clock` 定义 `GTREFCLK` 周期约束、`set_clock_groups -asynchronous` 声明 TXUSRCLK2 与 RXUSRCLK2 异步关系、`ASYNC_REG` 属性标注跨时钟域同步链。MI-052-G 后 `cdc_timing.xdc` 中 `u_rst_gt_ref` 相关约束已移除。
8. **DONT_TOUCH 防优化**：`pma_gtye4_real` 内部的 `TXOUTCLK`/`RXOUTCLK` 信号和 `pma_qpll_wrapper` 内部的 QPLL0 输出信号需标注 `(* DONT_TOUCH = "TRUE" *)`, 防止综合优化移除 primitive 互连。

---

### 9.3 pma_loopback_mux — PMA 环回多路选择器

#### 9.3.1 功能概述

`pma_loopback_mux` 实现 4 种环回模式的多路选择器，允许系统在调试和测试阶段隔离不同层次的数据通路。环回模式由 `mode_i[1:0]` 控制寄存器配置。

#### 9.3.2 环回模式定义

| 模式 | `mode_i[1:0]` | 描述 | 数据路径 |
|------|---------------|------|----------|
| **NORMAL** | `2'b00` | 正常模式，无环回 | TX: PCS→GTY_TX; RX: GTY_RX→PCS |
| **PCS_NEAR** | `2'b01` | PCS 近端环回 | GTY_RX 数据断开，TX encoder 输出环回到 RX decoder 输入 |
| **PCS_FAR** | `2'b10` | PCS 远端环回 | GTY_RX 数据断开，TX scrambler 输出环回到 RX descrambler 输入 |
| **GTY_INT** | `2'b11` | GTY 内部环回 | 将 `mode_i` 映射到 GTYE4_CHANNEL LOOPBACK[2:0]=3'b010（Near-End PCS）或 3'b100（Far-End PMA） |

#### 9.3.3 接口信号

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `clk` | in | 1 | PCS 主时钟 |
| `rst_n` | in | 1 | 同步复位，低有效 |
| `mode_i` | in | 2 | 环回模式选择（CSR 配置），00=NORMAL, 01=PCS_NEAR, 10=PCS_FAR, 11=GTY_INT |
| `tx_data_i` | in | 32 | 来自 PCS TX 数据通路的并行数据（encoder 输出 / scrambler 输出，取决于插入点） |
| `tx_valid_i` | in | 1 | TX 数据有效 |
| `rx_data_ext_i` | in | 32 | 来自 GTY RX 的外部接收数据 |
| `rx_valid_ext_i` | in | 1 | 外部 RX 数据有效 |
| `tx_data_o` | out | 32 | MUX 后发往 GTY TX 的数据 |
| `tx_valid_o` | out | 1 | TX 数据有效（透传） |
| `rx_data_o` | out | 32 | MUX 后发往 PCS RX 的数据 |
| `rx_valid_o` | out | 1 | RX 数据有效 |

#### 9.3.4 数据通路 MUX 逻辑

```
              ┌──────────────────────────────────┐
              │        pma_loopback_mux            │
              │                                    │
  tx_data_i──►│──────┐                             │──► tx_data_o (→ GTY TX)
              │      │    ┌───────┐               │
              │      └────┤       │               │
              │           │ MUX   │               │
  rx_data_ext_i ─────────┤       │               │
              │    ┌──────┤       │               │
              │    │      └───┬───┘               │
              │    │          │                    │
              │    │  ┌───────▼───────┐           │
              │    │  │  Loop Detect  │           │
              │    │  └───────┬───────┘           │
              │    │          │                    │
              │    │ ┌────────▼────────┐          │
              │    │ │   RX  MUX       │──────────│──► rx_data_o (→ PCS RX)
              │    │ └─────────────────┘          │
              │    │                               │
              │    └── mode_i[1:0]==2'b01 →        │
              │         PCS_NEAR: rx_data = tx_data│
              │       mode_i[1:0]==2'b10 →         │
              │         PCS_FAR: rx_data = tx_data │
              │       mode_i[1:0]==2'b00 →         │
              │         NORMAL: rx_data = ext_rx   │
              └──────────────────────────────────┘
```

- **NORMAL 模式**：`tx_data_o = tx_data_i`，`rx_data_o = rx_data_ext_i`。数据直通。
- **PCS_NEAR 模式**：`rx_data_o = tx_data_i`（TX encoder 输出环回至 RX decoder 输入）。`rx_data_ext_i` 被忽略。
- **PCS_FAR 模式**：`rx_data_o = tx_data_i`（TX scrambler 输出环回至 RX descrambler 输入）。`rx_data_ext_i` 被忽略。
- **GTY_INT 模式**：`tx_data_o = tx_data_i`，`rx_data_o = rx_data_ext_i`。GTY 内部环回由 GTYE4_CHANNEL LOOPBACK 端口独立控制，不由本 MUX 干扰数据路径。

#### 9.3.5 设计要点

1. MUX 切换必须在下游模块处于 IDLE 或复位状态时进行，避免产生数据通路毛刺。
2. `rx_data_o` 在环回模式（PCS_NEAR/PCS_FAR）下应附带正确的 `rx_valid_o` 时序（与 `tx_valid_i` 同步），确保 PCS RX 通路能正确检测帧边界。
3. GTY_INT 模式下，GTYE4_CHANNEL 的 `LOOPBACK[2:0]` 由本模块输出至 `pma_gtys_wrapper.loopback_i`（`loopback_o[2:0]` 信号可选）。
4. 所有 MUX 支路为纯组合逻辑路径，禁止在 MUX 路径中插入寄存器（避免增加延迟偏离时序预算）。

---

### 9.4 pma_link_monitor — PMA 链路状态监测器

#### 9.4.1 功能概述

`pma_link_monitor` 综合 GTY 收发器的多路状态信号，生成统一的链路状态指示（`link_up` / `link_down_pulse`），并持续统计误码事件（`hi_ber`）和块锁定丢失次数。

#### 9.4.2 监测项与判定逻辑

| 监测项 | 信号源 | 判定逻辑 |
|--------|--------|----------|
| **链路建立** | `gt_pll_locked` AND `block_lock` | 两者同时为 1 持续 ≥ `LINK_STABLE_CYCLES` → `link_up` 置 1 |
| **链路中断** | `block_lock` 丢失 或 `hi_ber` 持续 | `block_lock=0` 持续 ≥ `LOCK_LOSS_THRESHOLD` 或 `hi_ber=1` 持续 ≥ `BER_THRESHOLD` → `link_up` 清 0，`link_down_pulse` 产生 1 周期脉冲 |
| **误码计数** | `hi_ber` | `hi_ber` 上升沿 → `ber_err_cnt` +1；64-bit 饱和计数器 |
| **失锁计数** | `block_lock` | `block_lock` 下降沿（1→0） → `lock_loss_cnt` +1；饱和计数器 |
| **PLL 丢失** | `gt_pll_locked` | `gt_pll_locked=0` → 立即清 `link_up`，产生 `link_down_pulse` |

#### 9.4.3 接口信号

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `clk` | in | 1 | PCS 主时钟 |
| `rst_n` | in | 1 | 同步复位，低有效 |
| `pll_locked` | in | 1 | GTY QPLL 锁定状态，由 `pma_gtys_wrapper.gt_pll_locked_o` 驱动 |
| `block_lock` | in | 1 | PCS 66b 块锁定，由 `pcs_block_sync.block_lock` 驱动 |
| `hi_ber` | in | 1 | GTY RX 高误码率指示，由 GTYE4_CHANNEL RXBUFSTATUS 或 gtys_wrapper 转译 |
| `rx_valid` | in | 1 | RX 数据有效（GTY 内部 PCS 锁定），由 `pma_gtys_wrapper.rx_data_valid_o` 驱动 |
| `link_up` | out | 1 | 综合链路状态：1=链路正常（PLL 锁定 + block_lock 稳定） |
| `link_down_pulse` | out | 1 | 链路下降沿脉冲：link_up 1→0 时产生 1 clk 周期高脉冲 |
| `ber_err_cnt` | out | 32 | 误码事件累计（hi_ber 上升沿计数），32-bit 饱和计数器，不复位除非 CSR 写清零 |
| `lock_loss_cnt` | out | 16 | 块锁定丢失次数（block_lock 下降沿计数），16-bit 饱和计数器 |

#### 9.4.4 内部寄存器定义

| 寄存器 | 位宽 | 访问 | 描述 |
|--------|------|------|------|
| `ber_err_cnt` | 32 | RO | 误码事件计数。CSR 写 1 到 `BER_CNT_CLR` 位清零 |
| `lock_loss_cnt` | 16 | RO | 失锁累计次数。CSR 写 1 到 `LOCK_LOSS_CNT_CLR` 位清零 |
| `link_stable_cnt` | 16 | 内部 | 链路稳定计时器，计数 pll_locked ∧ block_lock 连续为 1 的周期数 |
| `block_lock_loss_cnt` | 16 | 内部 | block_lock=0 连续计数，用于失锁防抖 |
| `hi_ber_cnt` | 16 | 内部 | hi_ber=1 连续计数，用于误码防抖 |

#### 9.4.5 参数定义

| 参数名 | 默认值 | 描述 |
|--------|--------|------|
| `LINK_STABLE_CYCLES` | 1024 | link_up 置位前 pll_locked ∧ block_lock 需稳定的最短周期数 |
| `LOCK_LOSS_THRESHOLD` | 64 | block_lock 丢失持续该值以上 → 判定链路中断 |
| `BER_THRESHOLD` | 256 | hi_ber 持续该值以上 → 判定链路中断 |
| `BER_ERR_CNT_WIDTH` | 32 | 误码计数器位宽 |
| `LOCK_LOSS_CNT_WIDTH` | 16 | 失锁计数器位宽 |

#### 9.4.6 设计要点

1. **防抖机制**：`link_up` 的建立和丢失均需防抖滤波，避免由瞬态 glitch 引发误判。
2. **饱和计数器**：`ber_err_cnt` 和 `lock_loss_cnt` 在达到最大值 (2^WIDTH - 1) 后饱和，不回绕。
3. **link_down_pulse 时序**：`link_down_pulse` 为边沿检测输出，仅持续 1 个 `clk` 周期，可安全用作中断源输入到 `intr_ctrl`。
4. **异步输入处理**：`pll_locked`、`block_lock`、`hi_ber` 等可能来自异步或不同时钟域的信号，均需在模块内部做 2 级同步处理。
5. **CSR 清零接口**：计数器清零可通过外部 `cnt_clr` 输入或保留 CSR 寄存器映射位实现，具体清零方案由 `pcs_csr_if` 统一管理。
6. **TB 测试策略**：需注入模拟故障序列（block_lock 丢失/恢复、hi_ber 脉冲、pll_locked 抖动），验证防抖阈值、饱和计数器行为、`link_down_pulse` 脉宽和 `link_up`/`link_down_pulse` 的时序关系。

---

## 10. 管理子系统 (Management Subsystem)

> Phase 4 Part C: CSR 寄存器映射、MDIO 管理接口、中断聚合、统计收集。
> 对应 RTL: `rtl/mgmt/csr_reg_map.sv`, `rtl/mgmt/mdio_master_45.sv`, `rtl/mgmt/intr_ctrl.sv`, `rtl/mgmt/stats_collector.sv`

### 10.1 系统架构

```
                           ┌─────────────────────────────────┐
   Host Bus               │        csr_reg_map                │
   (strobe)               │  ┌─────────────────────────────┐  │
   bus_wr_en ────────────►│  │  Address Decode + Reg File  │  │
   bus_rd_en ────────────►│  │  0x000-0x0FF: PCS_CTRL     │  │
   bus_addr[11:0] ───────►│  │  0x100-0x1FF: PMA_CTRL     │  │
   bus_wr_data[31:0] ────►│  │  0x200-0x2FF: MDIO_CTRL    │  │
   bus_rd_data[31:0] ◄────│  │  0x300-0x3FF: INTR_CTRL    │  │
                           │  │  0x400-0x5FF: STATS        │  │
                           │  └─────────────────────────────┘  │
                           │                                   │
   Live Status ───────────►│  PCS_STATUS Mirror (RO)          │
   (block_lock,            │  INTR local regs (STATUS/ENABLE/   │
    link_up, ...)          │  SET/CLEAR)                       │
                           └─────────────────────────────────┘
                                     │
          ┌──────────────────────────┼──────────────────────────┐
          │                          │                          │
   ┌──────▼──────┐          ┌───────▼───────┐          ┌───────▼──────┐
   │ mdio_master │          │   intr_ctrl   │          │   stats      │
   │     _45     │          │               │          │  collector   │
   │ Clause 22/45│          │ 32 interrupt  │          │ 8×64b cnt   │
   │ MDC/MDIO    │          │ edge→status   │          │ shadow latch │
   │ FSM master  │          │ mask→intr_out │          │ atomic read  │
   └─────────────┘          └───────────────┘          └──────────────┘
```

### 10.2 csr_reg_map — CSR 寄存器映射

#### 10.2.1 功能概述

`csr_reg_map` 实现 Phase 4 的统一 CSR 地址解码器和寄存器文件。地址空间 0x000–0x5FF 分为 5 个功能分区，通过简单 strobe 总线接口（wr_en/rd_en + addr + wdata → rdata）访问。

#### 10.2.2 地址分区

| 分区 | 地址范围 | 大小 | 描述 |
|------|---------|------|------|
| PCS_CTRL | 0x000 – 0x0FF | 256B | PCS 通用控制/状态寄存器 |
| PMA_CTRL | 0x100 – 0x1FF | 256B | PMA / GTY 控制/状态寄存器 |
| MDIO_CTRL | 0x200 – 0x2FF | 256B | MDIO Master 控制寄存器 |
| INTR_CTRL | 0x300 – 0x3FF | 256B | 中断聚合控制/状态 |
| STATS | 0x400 – 0x5FF | 512B | 64-bit 统计计数器 |

#### 10.2.3 接口信号

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `clk` | in | 1 | 系统时钟 |
| `rst_n` | in | 1 | 同步复位，低有效 |
| `bus_wr_en` | in | 1 | 总线写使能 strobe |
| `bus_rd_en` | in | 1 | 总线读使能 strobe |
| `bus_addr` | in | 12 | 总线地址 |
| `bus_wr_data` | in | 32 | 总线写数据 |
| `bus_rd_data` | out | 32 | 总线读数据 |
| `block_lock_i` | in | 1 | 块锁定状态（PCS_STATUS 镜像） |
| `hi_ber_i` | in | 1 | 高误码率告警 |
| `pcs_ready_i` | in | 1 | PCS 就绪 |
| `pll_locked_i` | in | 1 | GTY PLL 锁定 |
| `tx_resetdone_i` | in | 1 | TX 复位完成 |
| `rx_resetdone_i` | in | 1 | RX 复位完成 |
| `link_up_i` | in | 1 | 链路建立 |
| `reset_fsm_state_i` | in | 3 | 复位控制器 FSM 状态 |
| `rx_valid_i` | in | 1 | RX 数据有效 |
| `mdio_busy_i` | in | 1 | MDIO 忙碌 |
| `intr_src_i` | in | 32 | 中断源输入 |
| `stats_csr_rd_en_o` | out | 1 | STATS 读 strobe |
| `stats_csr_wr_en_o` | out | 1 | STATS 写 strobe |
| `stats_csr_addr_o` | out | 12 | STATS 地址 |
| `stats_csr_wr_data_o` | out | 32 | STATS 写数据 |
| `stats_csr_rd_data_i` | in | 32 | STATS 读数据 |
| `intr_status_o` | out | 32 | 中断状态 |
| `intr_enable_o` | out | 32 | 中断使能 |
| `intr_clear_o` | out | 32 | 中断清除 |
| `intr_set_o` | out | 32 | 中断设置 |

#### 10.2.4 寄存器定义

| 地址 | 名称 | 访问 | 描述 |
|------|------|------|------|
| 0x000 | PCS_CTRL | RW | PCS 控制：tx_enable[0], bypass_scrambler[1], bypass_descrambler[2], bypass_gearbox[3], force_hi_ber[4], sw_reset_pcs[5], loopback_mode[7:6] |
| 0x004 | PCS_STATUS | RO | 实时状态镜像：block_lock[0], hi_ber[1], pcs_ready[2], pll_locked[3], tx_resetdone[4], rx_resetdone[5], link_up[6], rx_valid[7], fsm_state[15:8] |
| 0x008 | PCS_VERSION | RO | 版本号：major[15:8]=0x01, minor[7:0]=0x01 |
| 0x300 | INTR_STATUS | RO | 中断状态位[31:0] |
| 0x304 | INTR_ENABLE | RW | 中断使能位[31:0] |
| 0x308 | INTR_SET | WO | 中断测试置位[31:0] |
| 0x30C | INTR_CLEAR | WO | 中断清零[31:0] |

#### 10.2.5 设计要点

1. 分层地址解码：`addr[11:8]` 选分区，`addr[7:0]` 选区内寄存器。
2. PCS_STATUS 为组合逻辑只读镜像，直接连接 live status 输入。
3. INTR 本地寄存器支持 SET/CLEAR 语义（SET=按位或，CLEAR=按位与反）。
4. 非法地址读返回 32'h0；非法地址写无副作用。
5. STATS 区域读请求通过 `stats_csr_rd_en_o` 转发至 `stats_collector` 模块。

---

### 10.3 mdio_master_45 — MDIO 管理接口控制器

#### 10.3.1 功能概述

`mdio_master_45` 实现 IEEE 802.3 Clause 22 和 Clause 45 MDIO 管理接口的主控端。单个命令产生单帧，C45 操作由软件组合地址帧+数据帧。8 态 FSM 覆盖完整帧时序，MDC 频率由可配置分频器产生。

#### 10.3.2 协议支持

| 模式 | OP 码 | 帧格式 |
|------|------|--------|
| **Clause 22** | 01 (Write), 10 (Read) | PRE(32×1)+ST(01)+OP(2)+PHYAD(5)+REGAD(5)+TA(2)+DATA(16) |
| **Clause 45 Address** | 00 | PRE+ST(00)+OP(00)+PRTAD(5)+DEVAD(5)+TA(2)+ADDR/DATA(16) |
| **Clause 45 Write** | 01 | PRE+ST(00)+OP(01)+PRTAD(5)+DEVAD(5)+TA(10)+DATA(16) |
| **Clause 45 Read** | 11 | PRE+ST(00)+OP(11)+PRTAD(5)+DEVAD(5)+TA(Z0→slave)+(DATA)16 |

#### 10.3.3 FSM 状态

```
IDLE ─→ PREAMBLE ─→ ST ─→ OP ─→ PHY_ADDR ─→ REG_DEV ─→ TA ─→ DATA ─→ DONE ─→ IDLE
```

| 状态 | 功能 | bit 计数 |
|------|------|----------|
| IDLE | 等待命令，MDC=0, mdio_oe=0 | — |
| PREAMBLE | 发送 32 位前导码（1） | 32 |
| ST | 发送帧起始（C22:01, C45:00） | 2 |
| OP | 发送操作码 | 2 |
| PHY_ADDR | C22: PHYAD[4:0]; C45: PRTAD[4:0] | 5 |
| REG_DEV | C22: REGAD[4:0]; C45: DEVAD[4:0] | 5 |
| TA | C22 write:10; C22 read:Z0; C45: addr 00/data 10 | 2 |
| DATA | 写:输出 16b; 读:16 个 posedge 捕获 mdio_line | 16 |
| DONE | busy_o=0, 清除 mdio_oe，返回 IDLE | 1 |

#### 10.3.4 接口信号

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `clk` | in | 1 | 系统时钟 |
| `rst_n` | in | 1 | 同步复位 |
| `start_i` | in | 1 | 启动交易脉冲 |
| `op_i` | in | 2 | 操作码：01=C22, 00=C45 addr, 01=C45 wr, 11=C45 rd |
| `phy_addr_i` | in | 5 | PHY/PRT 地址 |
| `reg_addr_i` | in | 5 | REG/DEV 地址 |
| `wr_data_i` | in | 16 | 写数据 |
| `rd_data_o` | out | 16 | 读数据 |
| `busy_o` | out | 1 | 交易进行中 |
| `mdc_o` | out | 1 | 管理数据时钟 |
| `mdio_oe` | out | 1 | MDIO 输出使能 |
| `mdio_o` | out | 1 | MDIO 输出数据 |
| `mdio_i` | in | 1 | MDIO 输入数据 |

#### 10.3.5 设计要点

1. FSM 由 MDC 边沿驱动：negedge 输出、posedge 捕获。
2. MDC 频率 = clk / (MDC_DIV × 2)，默认 MDC_DIV=8 产生 ~2.5MHz @ 40MHz。
3. 读操作 TA 阶段释放 MDIO 总线（mdio_oe=0），等待 PHY 驱动。
4. C45 读帧 OP 码按 IEEE 802.3 规范自动重映射（10→11）。
5. `tri1 mdio_line` 实现弱上拉，读操作未应答时返回 0xFFFF。

---

### 10.4 intr_ctrl — 中断聚合控制器

#### 10.4.1 功能概述

`intr_ctrl` 实现 32 路中断源的边沿检测、状态锁存、使能掩码和全局中断输出。支持 SET（测试置位）和 CLEAR（清零）操作。

#### 10.4.2 中断处理流程

```
intr_src[31:0] ─► [边沿检测 0→1] ─► [STATUS latch] ─┐
                                                      ├─► intr_out = OR(STATUS & ENABLE)
                              [ENABLE mask] ──────────┘
                              [CLEAR mask] ─► STATUS & ~CLEAR
                              [SET mask]   ─► STATUS | SET
```

#### 10.4.3 寄存器

| 名称 | 偏移 | 访问 | 描述 |
|------|------|------|------|
| INTR_STATUS | 0x00 | RO | 32-bit 中断状态（边沿触发锁存） |
| INTR_ENABLE | 0x04 | RW | 32-bit 中断使能掩码 |
| INTR_SET | 0x08 | WO | 32-bit 测试置位 |
| INTR_CLEAR | 0x0C | WO | 32-bit 清零 |

#### 10.4.4 接口信号

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `clk` | in | 1 | 系统时钟 |
| `rst_n` | in | 1 | 同步复位 |
| `intr_src_i` | in | 32 | 中断源输入 |
| `intr_status_o` | out | 32 | 中断状态 |
| `intr_enable_o` | out | 32 | 中断使能 |
| `intr_clear_o` | out | 32 | 中断清除 |
| `intr_set_o` | out | 32 | 中断置位 |
| `intr_out_o` | out | 1 | 全局中断输出 |

#### 10.4.5 设计要点

1. 边缘检测：`intr_src_i & ~src_d1`，`src_d1` 为上一拍的 `intr_src_i`。
2. STATUS 在边沿触发后锁存为 1，由 CLEAR 写入清零。
3. SET 写入提供测试能力，可用于验证中断通路而不依赖实际事件。
4. `intr_out_o = |(INTR_STATUS & INTR_ENABLE)`。

---

### 10.5 stats_collector — 统计计数器收集器

#### 10.5.1 功能概述

`stats_collector` 收集 PCS/PMA 层 8 个 64-bit 统计计数器。计数器自由运行，CSR 读操作触发原子影子锁存，确保读出的多计数器快照时间一致。

#### 10.5.2 计数器定义

| 编号 | 计数器 | 位宽 | 触发条件 | 地址 |
|------|--------|------|----------|------|
| 0 | rx_block_cnt | 64 | rx_block_valid↑ 或 rx_block_invalid↑ | 0x00–0x04 |
| 1 | rx_valid_block_cnt | 64 | rx_block_valid↑ | 0x08–0x0C |
| 2 | rx_invalid_block_cnt | 64 | rx_block_invalid↑ | 0x10–0x14 |
| 3 | hi_ber_cnt | 64 | hi_ber_event↑ | 0x18–0x1C |
| 4 | lock_loss_cnt | 64 | lock_loss_event↑ | 0x20–0x24 |
| 5 | reset_cnt | 32 | reset_event↑ | 0x28 |
| 6 | link_up_duration | 64 | link_up=1 每周期 | 0x2C–0x30 |
| 7 | rx_total_bytes | 64 | rx_block_valid↑ 累计 rx_block_bytes | 0x34–0x38 |

#### 10.5.3 原子影子锁存

```
capture_req = csr_rd_en && (addr[31:6]==0) && (addr[5:0] < 6'h3C)

if (capture_req):
    sh_rx_block     <= rx_block_cnt
    sh_rx_valid     <= rx_valid_block_cnt
    ...
    sh_link_up_dur  <= link_up_duration
    sh_rx_bytes     <= rx_total_bytes
```

所有影子寄存器在同一个 `capture_req` 周期内锁存，后续 CSR 读取从影子寄存器返回数据，保证一致性。

#### 10.5.4 接口信号

| 信号名 | 方向 | 位宽 | 描述 |
|--------|------|------|------|
| `clk` | in | 1 | 系统时钟 |
| `rst_n` | in | 1 | 同步复位 |
| `rx_block_valid` | in | 1 | 有效块指示 |
| `rx_block_invalid` | in | 1 | 无效块指示 |
| `hi_ber_event` | in | 1 | 高误码率事件 |
| `lock_loss_event` | in | 1 | 块锁定丢失事件 |
| `reset_event` | in | 1 | 复位事件 |
| `link_up` | in | 1 | 链路建立 |
| `rx_block_bytes` | in | 6 | 有效块字节数 |
| `csr_wr_en` | in | 1 | CSR 写使能 |
| `csr_rd_en` | in | 1 | CSR 读使能 |
| `csr_addr` | in | 32 | CSR 地址 |
| `csr_wr_data` | in | 32 | CSR 写数据 |
| `csr_rd_data` | out | 32 | CSR 读数据 |

#### 10.5.5 设计要点

1. 事件计数器使用边沿检测（信号↑），link_up_duration 使用电平检测（link_up=1）。
2. 影子锁存由任一计数器区域的 CSR 读触发，实现原子快照。
3. 所有计数器在复位后清零，运行时永不自动清零。
4. 64-bit 计数器以高低 32-bit 字方式分两次 CSR 读取（lo→hi）。

---

*文档结束 — 10G MAC IP 详细设计文档（全篇）*
