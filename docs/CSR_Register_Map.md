# MAC_10G Phase 4 CSR 寄存器映射表

> 文档编号：MAC10G-ICD-001（沿用 `MAC10G-<TYPE>-001` 页头体系；编号待配置管理员确认）
>
> 版本：V1.0 | 日期：2026-08-10 | WBS-4-C.2
>
> 适用范围：PCS + PMA 管理层（`pcs_csr_if` 聚合接口）
>
> 总线协议：AXI4-Lite (32-bit data, single-beat R/W)

---

## 1. 地址分区

| 分区 | 地址范围 | 大小 | 描述 |
|------|---------|------|------|
| PCS_CTRL | 0x000 – 0x0FF | 256B | PCS 通用控制/状态寄存器 |
| PMA_CTRL | 0x100 – 0x1FF | 256B | PMA / GTY 控制/状态寄存器 |
| MDIO_CTRL | 0x200 – 0x2FF | 256B | MDIO Master (Clause 22/45) 控制 |
| INTR_CTRL | 0x300 – 0x3FF | 256B | 中断聚合控制/状态 |
| STATS | 0x400 – 0x5FF | 512B | 64-bit 统计计数器（原子锁存） |

---

## 2. 寄存器详细定义

### 2.1 PCS 控制/状态 (0x000 – 0x0FF)

#### 0x000 — PCS_CTRL (RW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 0 | tx_enable | RW | 0 | TX 数据通路使能 (1=enable) |
| 1 | bypass_scrambler | RW | 0 | 旁路加扰器 (1=bypass) |
| 2 | bypass_descrambler | RW | 0 | 旁路解扰器 (1=bypass) |
| 3 | bypass_gearbox | RW | 0 | 旁路 gearbox (1=bypass) |
| 4 | force_hi_ber | RW | 0 | 强制注入 hi_ber 告警 (测试用) |
| 5 | sw_reset_pcs | RW | 0 | PCS 软复位 (自清除脉冲) |
| 7:6 | loopback_mode | RW | 2'd0 | 环回模式: 00=Normal, 01=PCS Near-end, 10=PCS Far-end, 11=GTY Internal |
| 31:8 | — | — | 0 | Reserved |

#### 0x004 — PCS_STATUS (RO)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 0 | block_lock | RO | 0 | 64B/66B 块同步锁定状态 |
| 1 | hi_ber | RO | 0 | 高误码率告警 |
| 2 | pcs_ready | RO | 0 | PCS 层就绪 (加扰/解扰/gearbox/block_sync 全部就绪) |
| 3 | pll_locked | RO | 0 | GTY QPLL 锁定 |
| 4 | tx_resetdone | RO | 0 | GTY TX 复位完成 |
| 5 | rx_resetdone | RO | 0 | GTY RX 复位完成 |
| 6 | link_up | RO | 0 | 链路建立 (block_lock + pll_locked + !hi_ber) |
| 7 | rx_valid | RO | 0 | RX 数据有效指示 |
| 15:8 | fsm_state | RO | 0 | 复位控制器 FSM 当前状态 (0=IDLE,5=READY) |
| 31:16 | — | — | 0 | Reserved |

#### 0x008 — PCS_VERSION (RO)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 7:0 | minor_ver | RO | 0x01 | 次版本号 |
| 15:8 | major_ver | RO | 0x01 | 主版本号 |
| 31:16 | build_id | RO | 0x0001 | 构建标识 |

#### 0x00C — PCS_BER_CONFIG (RW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 15:0 | ber_threshold | RW | 16'd100 | BER 监测窗口误码阈值 |
| 23:16 | ber_window_size | RW | 8'd100 | BER 监测窗口大小 (×10^4 块) |
| 31:24 | — | — | 0 | Reserved |

#### 0x010 — PCS_BER_STATUS (RO)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | window_err_cnt | RO | 0 | 当前 BER 窗口误码计数 |

---

### 2.2 PMA/GTY 控制/状态 (0x100 – 0x1FF)

#### 0x100 — PMA_CTRL (RW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 0 | soft_reset_pma | RW | 0 | PMA 软复位 (自清除脉冲，触发完整复位序列) |
| 1 | tx_invert | RW | 0 | GTY TX 极性反转 |
| 2 | rx_invert | RW | 0 | GTY RX 极性反转 |
| 3 | tx_disable | RW | 0 | GTY TX 禁用 |
| 4 | rx_disable | RW | 0 | GTY RX 禁用 |
| 7:5 | — | — | 0 | Reserved |
| 31:8 | — | — | 0 | Reserved |

#### 0x104 — PMA_STATUS (RO)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 0 | tx_resetdone | RO | 0 | GTY TX 复位完成 |
| 1 | rx_resetdone | RO | 0 | GTY RX 复位完成 |
| 2 | pll_locked | RO | 0 | GTY QPLL 锁定 |
| 3 | tx_userrdy_done | RO | 0 | GTY TX USERRDY 确认 |
| 4 | rx_userrdy_done | RO | 0 | GTY RX USERRDY 确认 |
| 5 | tx_ready | RO | 0 | GTY TX 接口就绪 (可接受数据) |
| 7:6 | reset_state | RO | 0 | 复位 FSM 状态 (0=IDLE,5=READY) |
| 31:8 | — | — | 0 | Reserved |

#### 0x108 — PMA_RESET_CONFIG (RW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 15:0 | pll_timeout_cycles | RW | 200 | PLL 锁定超时周期数 |
| 23:16 | pma_rst_pulse_cycles | RW | 32 | PMA 复位脉冲宽度 |
| 31:24 | sync_timeout_cycles | RW | 200 | 同步等待超时周期数 |

#### 0x10C — PMA_LINK_CONFIG (RW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 15:0 | link_stable_cycles | RW | 256 | 链路稳定判定周期数 |
| 23:16 | link_down_cycles | RW | 64 | 链路断开判定周期数 |
| 31:24 | — | — | 0 | Reserved |

#### 0x110 — PMA_LINK_STATUS (RO)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 0 | link_up | RO | 0 | PMA 链路建立 |
| 1 | link_down_pulse | RO | 0 | 链路断开脉冲 (上升沿即自清) |
| 15:2 | — | — | 0 | Reserved |
| 31:16 | lock_loss_cnt | RO | 0 | 当前失锁计数快照 |

---

### 2.3 MDIO 控制 (0x200 – 0x2FF)

#### 0x200 — MDIO_CTRL (RW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 0 | cmd_start | RW | 0 | MDIO 命令启动 (写 1 触发，完成后自清) |
| 2:1 | op | RW | 2'd0 | 操作码: 00=Addr, 01=Write, 11=Read, 10=Read-Inc |
| 3 | clause45_en | RW | 0 | Clause 45 使能 (0=Clause 22, 1=Clause 45) |
| 4 | verbose_err | RW | 0 | 详细错误报告使能 |
| 31:5 | — | — | 0 | Reserved |

#### 0x204 — MDIO_PHYADR (RW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 4:0 | phy_addr | RW | 5'd0 | PHY 地址 (Clause 22) / PRTAD (Clause 45) |
| 9:5 | devad | RW | 5'd0 | DEVAD (仅 Clause 45 有效) |
| 31:10 | — | — | 0 | Reserved |

#### 0x208 — MDIO_REGADR (RW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 15:0 | reg_addr | RW | 16'd0 | 寄存器地址 (Clause 22: 5-bit, Clause 45: 16-bit) |
| 31:16 | — | — | 0 | Reserved |

#### 0x20C — MDIO_WRDATA (RW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 15:0 | wr_data | RW | 16'd0 | 写入数据 |
| 31:16 | — | — | 0 | Reserved |

#### 0x210 — MDIO_RDDATA (RO)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 15:0 | rd_data | RO | 16'd0 | 读取数据 (上次 Read 操作结果) |
| 31:16 | — | — | 0 | Reserved |

#### 0x214 — MDIO_STATUS (RO)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 0 | busy | RO | 0 | MDIO 忙标志 (命令执行中) |
| 1 | done | RO | 0 | MDIO 操作完成 (读此寄存器后自清) |
| 2 | err | RO | 0 | MDIO 错误 (TA 位未响应 / 超时) |
| 31:3 | — | — | 0 | Reserved |

#### 0x218 — MDIO_CLKDIV (RW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 7:0 | mdc_div_ratio | RW | 8'd25 | MDC 时钟分频比 (f_mdc = f_clk / (2*(ratio+1))) |
| 31:8 | — | — | 0 | Reserved |

---

### 2.4 中断控制 (0x300 – 0x3FF)

#### 中断源映射

| Bit | Source | 描述 |
|-----|--------|------|
| 0 | LINK_UP | 链路建立事件 (上升沿) |
| 1 | LINK_DOWN | 链路断开事件 (下降沿) |
| 2 | HI_BER | 高误码率告警 (上升沿) |
| 3 | BLOCK_LOCK_CHG | 块同步状态变化 |
| 4 | MDIO_DONE | MDIO 操作完成 |
| 5 | MDIO_ERR | MDIO 操作错误 |
| 6 | STATS_OVF | 统计计数器上溢 |
| 7 | RESET_SEQ_DONE | 复位序列完成 |
| 31:8 | — | Reserved |

#### 0x300 — INTR_STATUS (RO)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | intr_status | RO | 0 | 中断状态寄存器 (bit=1 表示中断已触发) |

#### 0x304 — INTR_ENABLE (RW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | intr_enable | RW | 0 | 中断使能寄存器 (bit=1 使能对应中断源) |

#### 0x308 — INTR_SET (WO)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | intr_set | WO | — | 软件置位寄存器 (写 1 强制触发对应中断，测试用) |

#### 0x30C — INTR_CLEAR (WO)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | intr_clear | WO | — | 中断清除寄存器 (写 1 清除对应中断状态) |

---

### 2.5 统计计数器 (0x400 – 0x5FF)

> **原子读取机制**：向 0x5FC (STATS_SNAPSHOT) 或 0x660 bit0 写入触发全部计数器锁存到影子寄存器。
> 影子寄存器冻结后，软件可分次读取各计数器 Hi/Lo 32-bit 而值不变（MI-067：任何位于 0x400-0x43F 的读也会重新捕获一次影子，保证单次读取内部一致）。
> **清零机制（MI-067）**：向 0x660 (STATS_CTRL) 写 bit1 清零全部计数器与溢出标志（PCS 域 + MAC 域），写 bit2 只清溢出标志。

#### 0x400 — RX_BLOCK_CNT_LO (RO-SHADOW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | rx_block_cnt_lo | RO | 0 | RX 总块数 [31:0] |

#### 0x404 — RX_BLOCK_CNT_HI (RO-SHADOW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | rx_block_cnt_hi | RO | 0 | RX 总块数 [63:32] |

#### 0x408 — RX_VALID_BLOCK_CNT_LO (RO-SHADOW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | rx_valid_block_cnt_lo | RO | 0 | RX 有效块数 [31:0] |

#### 0x40C — RX_VALID_BLOCK_CNT_HI (RO-SHADOW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | rx_valid_block_cnt_hi | RO | 0 | RX 有效块数 [63:32] |

#### 0x410 — RX_INVALID_BLOCK_CNT_LO (RO-SHADOW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | rx_invalid_block_cnt_lo | RO | 0 | RX 无效块数 [31:0] |

#### 0x414 — RX_INVALID_BLOCK_CNT_HI (RO-SHADOW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | rx_invalid_block_cnt_hi | RO | 0 | RX 无效块数 [63:32] |

#### 0x418 — HI_BER_CNT_LO (RO-SHADOW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | hi_ber_cnt_lo | RO | 0 | HiBER 告警次数 [31:0] |

#### 0x41C — HI_BER_CNT_HI (RO-SHADOW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | hi_ber_cnt_hi | RO | 0 | HiBER 告警次数 [63:32] |

#### 0x420 — LOCK_LOSS_CNT_LO (RO-SHADOW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | lock_loss_cnt_lo | RO | 0 | 失锁次数 [31:0] |

#### 0x424 — LOCK_LOSS_CNT_HI (RO-SHADOW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | lock_loss_cnt_hi | RO | 0 | 失锁次数 [63:32] |

#### 0x428 — RESET_CNT (RO-SHADOW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | reset_cnt | RO | 0 | 复位序列执行次数 |

#### 0x42C — LINK_UP_DURATION_LO (RO-SHADOW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | link_up_duration_lo | RO | 0 | 链路建立累计时长 (pcs_clk 周期) [31:0] |

#### 0x430 — LINK_UP_DURATION_HI (RO-SHADOW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | link_up_duration_hi | RO | 0 | 链路建立累计时长 (pcs_clk 周期) [63:32] |

#### 0x434 — RX_TOTAL_BYTES_LO (RO-SHADOW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | rx_total_bytes_lo | RO | 0 | RX 总字节数 [31:0] |

#### 0x438 — RX_TOTAL_BYTES_HI (RO-SHADOW)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | rx_total_bytes_hi | RO | 0 | RX 总字节数 [63:32] |

#### 0x5FC — STATS_SNAPSHOT (WO)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 31:0 | snapshot | WO | — | 写任意值触发全部计数器原子锁存到影子寄存器 |

#### 0x5F0 — STATS_OVERFLOW_STATUS (RO)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 0 | rx_block_ovf | RO | 0 | rx_block_cnt 上溢 |
| 1 | rx_valid_block_ovf | RO | 0 | rx_valid_block_cnt 上溢 |
| 2 | rx_invalid_block_ovf | RO | 0 | rx_invalid_block_cnt 上溢 |
| 3 | hi_ber_ovf | RO | 0 | hi_ber_cnt 上溢 |
| 4 | lock_loss_ovf | RO | 0 | lock_loss_cnt 上溢 |
| 5 | reset_ovf | RO | 0 | reset_cnt 上溢 |
| 6 | duration_ovf | RO | 0 | link_up_duration 上溢 |
| 7 | rx_bytes_ovf | RO | 0 | rx_total_bytes 上溢 |
| 31:8 | — | — | 0 | Reserved |

> MI-067：溢出标志为**粘滞位**，计数器本身仍按回绕语义累加；软件读到置位后应累加 2^32（或 2^64）基数。清除方式：写 0x660 bit2 (CLEAR_OVF) 或 bit1 (CLEAR_ALL)。

#### 0x440 – 0x470 — MAC 统计寄存器（RO-SNAPSHOT，MI-067 新增）

> 数据源为 xgmii_clk 域的 MAC 计数器（`stats_block_10g` 影子 + RX 丢弃计数），经握手 CDC 一次性搬到 s_axi_aclk 域，读取值来自最近一次快照（周期 65536 个 xgmii_clk ≈ 419 µs，或软件写 0x5FC/0x660 bit0 触发）。

| 地址 | 名称 | 说明 |
|------|------|------|
| 0x440 | MAC_TX_FRAME_CNT | TX 帧数 |
| 0x444 | MAC_TX_BYTE_CNT_LO | TX 字节数 [31:0] |
| 0x448 | MAC_TX_BYTE_CNT_HI | TX 字节数 [47:32]（高 16 位保留为 0） |
| 0x44C | MAC_TX_PAUSE_CNT | TX PAUSE 帧数 |
| 0x450 | MAC_RX_FRAME_CNT | RX 帧数 |
| 0x454 | MAC_RX_BYTE_CNT_LO | RX 字节数 [31:0] |
| 0x458 | MAC_RX_BYTE_CNT_HI | RX 字节数 [47:32]（高 16 位保留为 0） |
| 0x45C | MAC_RX_RUNT_JABBER_CNT | [31:16]=jabber 次数, [15:0]=runt 次数 |
| 0x460 | MAC_RX_FCS_ERR_CNT | FCS 错误帧数 |
| 0x464 | MAC_RX_PAUSE_CNT | RX PAUSE 帧数 |
| 0x468 | MAC_RX_GOOD_CNT | 正常接收帧数 |
| 0x46C | MAC_STATS_OVF | [10:0]=MAC 计数器溢出(饱和)标志, [11]=RX FIFO 整帧丢弃计数溢出。位定义：0=tx_frame 1=tx_byte 2=tx_pause 3=rx_frame 4=rx_byte 5=rx_runt 6=rx_jabber 7=rx_fcs_err 8=rx_pause 9=rx_good |
| 0x470 | RX_DROP_CNT | RX FIFO 满导致整帧丢弃的帧数（按帧计，非按拍） |

> MAC 计数器为**饱和**计数（到达最大值后停止自增，不再回绕），溢出即"饱和标志"；RX_DROP_CNT 为回绕计数并配 0x46C[11] 溢出位。两者均由 0x660 bit1 (CLEAR_ALL) 清零。

#### 0x660 — STATS_CTRL (R/W，自清，MI-067 实现)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 0 | SNAPSHOT | W1P | 0 | 触发一次统计快照（MAC 域统计锁存 + 握手搬移；PCS 域影子在读取时自动捕获） |
| 1 | CLEAR_ALL | W1P | 0 | 清零全部统计计数器与溢出标志（PCS 域 + MAC 域，含 RX_DROP_CNT） |
| 2 | CLEAR_OVF | W1P | 0 | 只清溢出标志（保留计数值）；MAC 侧饱和标志仅由 CLEAR_ALL 清除 |
| 31:3 | — | — | 0 | Reserved |

> 该寄存器为**自清**：写入后下一拍产生跨时钟域单比特脉冲，随后寄存器回 0，读回恒为 0（读 0 表示无挂起请求）。跨域方式为 `cdc_pulse_sync`（单比特），不引入多比特 CDC。

---

## 3. 访问约束

| 规则 | 说明 |
|------|------|
| 32-bit 对齐 | 所有寄存器按 32-bit 地址对齐，最低 2-bit 地址忽略 |
| 只读寄存器写忽略 | 对 RO 寄存器的写操作返回 OKAY 但数据丢弃 |
| 只写寄存器读返回零 | 对 WO 寄存器的读操作返回 0 |
| 保留位读返回零 | 所有保留位读操作返回 0 |
| 未实现地址 | 未映射地址读返回 0，写操作无效果并返回 OKAY |
| 影子寄存器 | 0x400-0x5FC 读取的是上次 SNAPSHOT 锁存值，非实时计数器；0x440-0x470 为 MAC 域快照值（MI-067） |

---

## 4. 资料追溯

| 编号 | 来源 | 关联内容 |
|------|------|---------|
| REF-1 | Phase4_Development_Plan.md §2 Part C | CSR 分区定义、模块清单 |
| REF-2 | Detailed_Design.md §5 | MAC 层 CSR 参考架构 (csr_reg_10g) |
| REF-3 | pma_reset_controller.sv | RESET_CONFIG 参数、FSM 状态编码 |
| REF-4 | pma_link_monitor.sv | LINK_CONFIG 参数、统计事件源 |
| REF-5 | pma_loopback_mux.sv | loopback_mode 编码定义 |
| REF-6 | pma_gtys_wrapper.sv | GTY 状态信号 |
| REF-7 | IEEE 802.3-2022 Clause 45 | MDIO 帧格式、OP 编码 |
| REF-8 | AMBA AXI4-Lite Specification | 总线握手协议 |
