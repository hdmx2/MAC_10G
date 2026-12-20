`timescale 1ns / 1ps
//===========================================================================
// Module:     csr_reg_map
// WBS:        WBS-4-C.2
// Phase:      GREEN — full register map with address decode, live status
//              mirror, and sub-module routing
// Description: Phase 4 unified CSR address decoder and register file.
//              Maps 0x000-0x5FF: PCS 0x000-0x0FF, PMA 0x100-0x1FF,
//              MDIO 0x200-0x2FF, INTR 0x300-0x3FF, STATS 0x400-0x5FF.
//===========================================================================
module csr_reg_map (
    input  logic         clk,
    input  logic         rst_n,

    // Bus interface (simple strobe)
    input  logic         bus_wr_en,
    input  logic         bus_rd_en,
    input  logic [11:0]  bus_addr,
    input  logic [31:0]  bus_wr_data,
    output logic [31:0]  bus_rd_data,

    // Live status mirror inputs
    input  logic         block_lock_i,
    input  logic         hi_ber_i,
    input  logic         pcs_ready_i,
    input  logic         pll_locked_i,
    input  logic         tx_resetdone_i,
    input  logic         rx_resetdone_i,
    input  logic         link_up_i,
    input  logic [2:0]   reset_fsm_state_i,

    // Statistics sub-module interface
    output logic         stats_csr_rd_en_o,
    output logic         stats_csr_wr_en_o,   // MI-056 (P0-019): 统计区真实写使能 (0x400-0x5FF)
    output logic [31:0]  stats_csr_addr_o,
    input  logic [31:0]  stats_csr_rd_data_i,

    // MI-067: STATS_CTRL (0x660) 自清控制寄存器
    //   bit0=SNAPSHOT 触发一次统计快照, bit1=CLEAR_ALL 清零全部计数器, bit2=CLEAR_OVF 只清溢出标志
    output logic         stats_ctrl_wr_o,     // 单周期写选通 (与 stats_ctrl_o 同拍有效)
    output logic [2:0]   stats_ctrl_o,        // 写 1 有效, 次拍自清; 读回 0

    // Interrupt sub-module interface
    output logic         intr_csr_wr_en_o,
    output logic         intr_csr_rd_en_o,
    output logic [31:0]  intr_csr_addr_o,
    output logic [31:0]  intr_csr_wr_data_o,
    input  logic [31:0]  intr_csr_rd_data_i,

    // MDIO sub-module interface
    output logic         mdio_start_o,
    output logic [1:0]   mdio_op_o,
    output logic [4:0]   mdio_phy_addr_o,
    output logic [4:0]   mdio_devad_o,
    output logic [15:0]  mdio_reg_addr_o,
    output logic [15:0]  mdio_wr_data_o,
    input  logic         mdio_busy_i,
    input  logic         mdio_done_i,
    input  logic         mdio_err_i,
    input  logic [15:0]  mdio_rd_data_i,

    // MI-059-C3 / P2-017: MAC 地址过滤配置输出 (s_axi_aclk 域)
    //   由 MAC 区域寄存器 (0x600-0x60F) 聚合而成, 供顶层 CDC 同步至 xgmii_clk
    output logic [47:0]  mac_addr_o,        // {MAC_ADDR_HIGH[15:0], MAC_ADDR_LOW[31:0]}
    output logic [63:0]  hash_table_o,      // {HASH_TABLE_HIGH[31:0], HASH_TABLE_LOW[31:0]}
    // MI-065-SEC: PCS_CTRL 导出给数据面使能 (bit0=tx_enable, bit1=rx_enable, 复位 0)
    output logic [31:0]  pcs_ctrl_o,
    // 0011: PMA_CTRL 导出 (bit1=tx_invert, bit2=rx_invert, bit3=tx_disable, bit4=rx_disable)
    output logic [31:0]  pma_ctrl_o,
    // 0011: 自清控制位改为单拍脉冲输出 (读回恒 0, 与 DD/CSR 映射一致)
    output logic         pcs_sw_reset_o,      // PCS_CTRL[5] sw_reset_pcs
    output logic         pma_soft_reset_o,    // PMA_CTRL[0] soft_reset_pma
    // MI-064: 安全状态可观测输入 (只读, 0x610-0x617)
    input  logic [31:0]  sec_status_i,
    input  logic         sec_access_denied_i,
    input  logic         mdio_wr_denied_i,
    // 0016: 802.1Q VLAN 配置 (0x640/0x644), 供顶层 CDC 同步至 xgmii_clk
    output logic [2:0]   vlan_ctrl_o,         // {passthru_en, rx_strip_en, tx_insert_en}
    output logic [15:0]  vlan_tci_o,          // {PCP[2:0], DEI, VID[11:0]}
    // 0017: VLAN 事件计数 (只读, s_axi_aclk 域, 经 MAC 统计快照握手搬移)
    //   0x648 VLAN_INS_CNT / 0x64C VLAN_STRIP_CNT / 0x650 VLAN_SHORT_CNT
    //   清零: STATS_CTRL.CLEAR_ALL (与其它统计计数器一致)
    input  logic [31:0]  vlan_ins_cnt_i,
    input  logic [31:0]  vlan_strip_cnt_i,
    input  logic [31:0]  vlan_short_cnt_i
);

    //===================================================================
    // Address partition constants
    //===================================================================
    localparam ADDR_MASK_PCS   = 12'h000;   // 0x000-0x0FF
    localparam ADDR_MASK_PMA   = 12'h100;   // 0x100-0x1FF
    localparam ADDR_MASK_MDIO  = 12'h200;   // 0x200-0x2FF
    localparam ADDR_MASK_INTR  = 12'h300;   // 0x300-0x3FF
    localparam ADDR_MASK_STATS = 12'h400;   // 0x400-0x5FF
    // MI-059-C3 / P2-017: MAC 区域 (0x600-0x6FF)
    localparam ADDR_MASK_MAC   = 12'h600;   // 0x600-0x6FF

    wire in_pcs   = (bus_addr[11:8] == 4'h0);
    wire in_pma   = (bus_addr[11:8] == 4'h1);
    wire in_mdio  = (bus_addr[11:8] == 4'h2);
    wire in_intr  = (bus_addr[11:8] == 4'h3);
    wire in_stats = (bus_addr[11:8] >= 4'h4) && (bus_addr[11:8] <= 4'h5);
    // MI-059-C3 / P2-017: MAC 区域译码
    wire in_mac   = (bus_addr[11:8] == 4'h6);

    //===================================================================
    // PCS register file (0x000-0x0FF, 64 entries × 32-bit)
    //===================================================================
    localparam int PCS_REG_COUNT = 64;
    logic [31:0] pcs_regs [0:PCS_REG_COUNT-1];
    wire [5:0]   pcs_idx = bus_addr[7:2];

    //===================================================================
    // PMA register file (0x100-0x1FF, 64 entries × 32-bit)
    //===================================================================
    localparam int PMA_REG_COUNT = 64;
    logic [31:0] pma_regs [0:PMA_REG_COUNT-1];
    wire [5:0]   pma_idx = bus_addr[7:2];

    //===================================================================
    // MI-059-C3 / P2-017: MAC register file (0x600-0x6FF, 4 entries)
    //   idx 0: MAC_ADDR_LOW   (0x600) mac_addr[31:0]
    //   idx 1: MAC_ADDR_HIGH  (0x604) mac_addr[47:32] in bits[15:0], [31:16] reserved
    //   idx 2: HASH_TABLE_LOW (0x608) hash_table[31:0]
    //   idx 3: HASH_TABLE_HIGH(0x60C) hash_table[63:32]
    //   注: 使用独立命名寄存器 (非数组), 避免 XSim 2020.2 数组元素在
    //       continuous assign 中可能的求值问题
    //===================================================================
    localparam int MAC_REG_COUNT = 4;
    logic [31:0] mac_addr_low_reg, mac_addr_high_reg;
    logic [31:0] hash_table_low_reg, hash_table_high_reg;
    wire [1:0]   mac_idx = bus_addr[3:2];

    //===================================================================
    // MDIO local registers (0x200-0x20F)
    //===================================================================
    logic [31:0] mdio_ctrl_reg, mdio_data_reg;
    logic        mdio_cmd_pending;
    logic [4:0]  mdio_local_phy_addr;

    //===================================================================
    // Interrupt pass-through wires
    //===================================================================
    wire p2p_wr = in_intr && bus_wr_en;
    wire p2p_rd = in_intr && bus_rd_en;

    //===================================================================
    // Statistics pass-through wires
    //===================================================================
    wire stats_rd = in_stats && bus_rd_en;
    // MI-067: 补真实写使能 (原 stats_csr_wr_en_o 无驱动悬空, 统计计数器无法清零)
    wire stats_wr = in_stats && bus_wr_en;

    //===================================================================
    // PCS register write / read
    // MI-058-C4 / P1-026: 保留寄存器复位初始化 (避免读 X)
    //===================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pcs_regs[0]  <= 32'h0;   // PCS_CTRL
            pcs_regs[1]  <= 32'h0;   // PCS_STATUS (RO, overridden by mirror)
            pcs_regs[2]  <= 32'h0101_0001; // PCS_VERSION (RO)
            pcs_regs[3]  <= 32'h0000_0064; // PCS_BER_CONFIG: thresh=100, window=100
            pcs_regs[4]  <= 32'h0;   // PCS_BER_STATUS (RO)
            // MI-058-C4 / P1-026: 保留寄存器初始化为 0 (避免仿真读 X)
            for (int i = 5; i < PCS_REG_COUNT; i++) begin
                pcs_regs[i] <= 32'h0;
            end
        end else if (in_pcs && bus_wr_en && pcs_idx < 6'd58) begin
            case (pcs_idx)
                // 0011: bit5=sw_reset_pcs 自清 — 存储位恒 0, 脉冲由 pcs_sw_reset_pulse 产生
                6'd0: pcs_regs[0] <= bus_wr_data & 32'hFFFF_FFDF;  // PCS_CTRL
                6'd3: pcs_regs[3] <= bus_wr_data;       // PCS_BER_CONFIG
                default: ;  // RO registers ignore writes
            endcase
        end
    end

    // Live PCS_STATUS mirror (combinational, overrides reg_file[1])
    wire [31:0] pcs_status_mirror = {
        13'h0,                              // [31:19] Reserved
        reset_fsm_state_i,                  // [18:16] FSM state (3 bits)
        9'h0,                               // [15:9]  Reserved
        1'b0,                               // [8]   Reserved
        link_up_i,                          // [7]   link_up
        1'b0,                               // [6]   Reserved
        rx_resetdone_i,                     // [5]   rx_resetdone
        pll_locked_i,                       // [4]   pll_locked
        tx_resetdone_i,                     // [3]   tx_resetdone
        pcs_ready_i,                        // [2]   pcs_ready
        hi_ber_i,                           // [1]   hi_ber
        block_lock_i                        // [0]   block_lock
    };

    //===================================================================
    // PMA register write / read
    // MI-058-C4 / P1-026: 保留寄存器复位初始化 (避免读 X)
    //===================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pma_regs[0]  <= 32'h0;   // PMA_CTRL
            pma_regs[1]  <= 32'h0;   // PMA_STATUS (RO)
            // MI-058-C4 / P1-026: 保留寄存器初始化为 0
            for (int i = 2; i < PMA_REG_COUNT; i++) begin
                pma_regs[i] <= 32'h0;
            end
        end else if (in_pma && bus_wr_en && pma_idx < 6'd58) begin
            case (pma_idx)
                // 0011: bit0=soft_reset_pma 自清 — 存储位恒 0, 脉冲由 pma_soft_reset_pulse 产生
                6'd0: pma_regs[0] <= bus_wr_data & 32'hFFFF_FFFE;  // PMA_CTRL
                default: ;  // RO registers
            endcase
        end
    end

    // Live PMA_STATUS mirror
    wire [31:0] pma_status_mirror = {
        28'h0,                              // [31:4] Reserved
        pcs_ready_i,                        // [3]   pcs_ready (echo)
        pll_locked_i,                       // [2]   pll_locked
        rx_resetdone_i,                     // [1]   rx_resetdone
        tx_resetdone_i                      // [0]   tx_resetdone
    };

    //===================================================================
    // MI-059-C3 / P2-017: MAC register write (0x600-0x60F)
    //   MAC_ADDR_HIGH 仅保留 [15:0], 高 16 位为保留位 (写入忽略, 读出为 0)
    //===================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mac_addr_low_reg    <= 32'h0;
            mac_addr_high_reg   <= 32'h0;
            hash_table_low_reg  <= 32'h0;
            hash_table_high_reg <= 32'h0;
        end else if (in_mac && bus_wr_en && (bus_addr[7:4] == 4'h0)) begin
            // MI-059-C3: 直接使用 bus_addr[3:2] 而非 wire mac_idx, 避免 delta-cycle
            //   竞争 (wire 更新滞后于 bus_addr blocking 赋值, always_ff 可能看到
            //   新 bus_addr 但旧 mac_idx, 导致写错寄存器)
            case (bus_addr[3:2])
                2'd0: mac_addr_low_reg    <= bus_wr_data;                  // MAC_ADDR_LOW
                2'd1: mac_addr_high_reg   <= {16'h0, bus_wr_data[15:0]};   // MAC_ADDR_HIGH (高16位屏蔽)
                2'd2: hash_table_low_reg  <= bus_wr_data;                  // HASH_TABLE_LOW
                2'd3: hash_table_high_reg <= bus_wr_data;                  // HASH_TABLE_HIGH
                default: ;
            endcase
        end
    end

    // MI-059-C3 / P2-017: 聚合输出 (组合逻辑, 直接由寄存器读出)
    assign mac_addr_o     = {mac_addr_high_reg[15:0], mac_addr_low_reg};
    assign hash_table_o   = {hash_table_high_reg,     hash_table_low_reg};

    //===================================================================
    // 0016: VLAN 配置寄存器 (DD §5.2 / 寄存器图 0x640-0x647)
    //   0x640 VLAN_CONTROL: bit0=tx_insert_en, bit1=rx_strip_en, bit2=passthru_en
    //   0x644 VLAN_TCI    : [15:0] = {PCP[2:0], DEI, VID[11:0]}
    //   复位值 0 → VLAN 功能默认关闭, 收发行为与未启用一致
    //===================================================================
    logic [2:0]  vlan_ctrl_reg;
    logic [15:0] vlan_tci_reg;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            vlan_ctrl_reg <= 3'b000;
            vlan_tci_reg  <= 16'h0;
        end else if (in_mac && bus_wr_en) begin
            case (bus_addr[7:2])
                6'h10: vlan_ctrl_reg <= bus_wr_data[2:0];    // 0x640
                6'h11: vlan_tci_reg  <= bus_wr_data[15:0];   // 0x644
                default: ;
            endcase
        end
    end

    assign vlan_ctrl_o = vlan_ctrl_reg;
    assign vlan_tci_o  = vlan_tci_reg;

    //===================================================================
    // MI-067: STATS_CTRL (0x660, R/W, 自清)
    //   HLD §7.5.2 已定义该寄存器 (bit0=snapshot, bit1=clear), 本批实现并扩展:
    //     bit0 SNAPSHOT : 触发一次统计快照 (MAC 域 stats_block + 统计库传输)
    //     bit1 CLEAR_ALL: 清零全部统计计数器 (MAC 域 + PCS 域) 与溢出标志
    //     bit2 CLEAR_OVF: 只清溢出标志 (保留计数值)
    //   写入后下一拍由 stats_ctrl_wr_o 选通输出给顶层跨域脉冲同步, 随后自清,
    //   因此读回恒为 0 (无挂起请求)。
    //===================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            stats_ctrl_o    <= 3'b000;
            stats_ctrl_wr_o <= 1'b0;
        end else begin
            if (in_mac && bus_wr_en && (bus_addr[7:2] == 6'h18)) begin  // 0x660
                stats_ctrl_o    <= bus_wr_data[2:0];
                stats_ctrl_wr_o <= 1'b1;
            end else begin
                stats_ctrl_o    <= 3'b000;   // 自清: 读回 0
                stats_ctrl_wr_o <= 1'b0;
            end
        end
    end

    // MI-065-SEC: PCS_CTRL 复位值 0 → tx_enable=rx_enable=0 (PRD S-002.4 默认关闭)
    //   注: 与原 pcs_regs[0] 复位值一致, 此处只做只读导出, 不改变写入路径
    assign pcs_ctrl_o     = pcs_regs[0];

    // 0011: 自清控制位 → 单拍脉冲 (写 1 当拍有效, 次拍自清, 读回恒 0)
    logic pcs_sw_reset_pulse, pma_soft_reset_pulse;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pcs_sw_reset_pulse   <= 1'b0;
            pma_soft_reset_pulse <= 1'b0;
        end else begin
            pcs_sw_reset_pulse   <= in_pcs && bus_wr_en && (pcs_idx == 6'd0) && bus_wr_data[5];
            pma_soft_reset_pulse <= in_pma && bus_wr_en && (pma_idx == 6'd0) && bus_wr_data[0];
        end
    end

    assign pcs_sw_reset_o   = pcs_sw_reset_pulse;
    assign pma_soft_reset_o = pma_soft_reset_pulse;
    // 0011: PMA_CTRL 只读导出 (bit0 恒 0, 其余为真实写入值)
    assign pma_ctrl_o       = pma_regs[0];

    //===================================================================
    // MDIO local register management (0x200-0x20F)
    //===================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mdio_ctrl_reg      <= 32'h0;
            mdio_data_reg      <= 32'h0;
            mdio_cmd_pending   <= 1'b0;
            mdio_local_phy_addr <= 5'h0;
        end else begin
            // MDIO_CTRL write: bit31=start, bit30=clause45_en, bits[29:28]=op, bits[20:16]=phy_addr, bits[4:0]=devad
            if (in_mdio && bus_wr_en && bus_addr[7:2] == 6'd0) begin
                mdio_ctrl_reg    <= bus_wr_data;
                mdio_cmd_pending <= bus_wr_data[31];  // start command
                mdio_local_phy_addr <= bus_wr_data[20:16];
            end else if (mdio_done_i || mdio_err_i) begin
                mdio_cmd_pending <= 1'b0;
            end

            // MDIO_DATA write: wr_data[15:0] → mdio_wr_data_o
            if (in_mdio && bus_wr_en && bus_addr[7:2] == 6'd1) begin
                mdio_data_reg <= bus_wr_data;
            end else if (mdio_done_i && !mdio_err_i) begin
                mdio_data_reg <= {16'h0, mdio_rd_data_i};
            end
        end
    end

    wire mdio_rdy    = !mdio_busy_i;
    wire [31:0] mdio_status_mirror = {29'h0, mdio_err_i, mdio_done_i, mdio_busy_i};

    //===================================================================
    // Sub-module routing outputs
    //===================================================================
    // Statistics: pass-through read/write strobe
    assign stats_csr_rd_en_o  = stats_rd;
    assign stats_csr_wr_en_o  = stats_wr;        // MI-067: 真实写使能 (原悬空)
    assign stats_csr_addr_o   = {20'h0, bus_addr};

    //===================================================================
    // Interrupt: pass-through read/write (status/enable owned by intr_ctrl)
    //===================================================================
    // Interrupt: pass-through read/write strobe
    assign intr_csr_wr_en_o  = p2p_wr;
    assign intr_csr_rd_en_o  = p2p_rd;
    assign intr_csr_addr_o   = {20'h0, bus_addr};
    assign intr_csr_wr_data_o = bus_wr_data;

    // MDIO control outputs
    assign mdio_start_o    = mdio_cmd_pending && mdio_rdy;
    assign mdio_op_o       = mdio_ctrl_reg[29:28];
    assign mdio_phy_addr_o = mdio_local_phy_addr;
    assign mdio_devad_o    = mdio_ctrl_reg[4:0];
    assign mdio_reg_addr_o = mdio_ctrl_reg[15:0];
    assign mdio_wr_data_o  = mdio_data_reg[15:0];

    //===================================================================
    // Read data mux
    //===================================================================
    always_comb begin
        bus_rd_data = 32'h0;
        if (bus_rd_en) begin
            if (in_pcs) begin
                if (pcs_idx == 6'd1)
                    bus_rd_data = pcs_status_mirror;
                else if (pcs_idx < PCS_REG_COUNT)
                    bus_rd_data = pcs_regs[pcs_idx];
            end else if (in_pma) begin
                if (pma_idx == 6'd1)
                    bus_rd_data = pma_status_mirror;
                else if (pma_idx < PMA_REG_COUNT)
                    bus_rd_data = pma_regs[pma_idx];
            end else if (in_mdio) begin
                case (bus_addr[7:2])
                    6'd0: bus_rd_data = mdio_ctrl_reg;
                    6'd1: bus_rd_data = mdio_data_reg;
                    6'd2: bus_rd_data = mdio_status_mirror;
                    default: bus_rd_data = 32'h0;
                endcase
            end else if (in_intr) begin
                bus_rd_data = intr_csr_rd_data_i;
            end else if (in_stats) begin
                bus_rd_data = stats_csr_rd_data_i;
            end else if (in_mac) begin
                // 0x600-0x60F config, 0x610-0x617 security status (read-only)
                case (bus_addr[7:2])
                    6'd0: bus_rd_data = mac_addr_low_reg;
                    6'd1: bus_rd_data = mac_addr_high_reg;
                    6'd2: bus_rd_data = hash_table_low_reg;
                    6'd3: bus_rd_data = hash_table_high_reg;
                    6'd4: bus_rd_data = sec_status_i;
                    6'd5: bus_rd_data = {30'h0, mdio_wr_denied_i, sec_access_denied_i};
                    // 0016: VLAN_CONTROL / VLAN_TCI
                    6'h10: bus_rd_data = {29'h0, vlan_ctrl_reg};
                    6'h11: bus_rd_data = {16'h0, vlan_tci_reg};
                    // 0017: VLAN 事件计数 (只读, 快照值; 写忽略)
                    6'h12: bus_rd_data = vlan_ins_cnt_i;      // 0x648
                    6'h13: bus_rd_data = vlan_strip_cnt_i;    // 0x64C
                    6'h14: bus_rd_data = vlan_short_cnt_i;    // 0x650
                    // MI-067: 0x660 STATS_CTRL 为自清写寄存器, 读回 0
                    6'h18: bus_rd_data = 32'h0;
                    default: bus_rd_data = 32'h0;
                endcase
            end
        end
    end

`ifdef XSIM
    //===================================================================
    // SVA Assertions (REFACTOR)
    //===================================================================
    `define CSR_ASSERT(clk, rst, cond, msg) \
        assert property (@(posedge clk) disable iff (!rst) (cond)) else $error("SVA FAIL: %s", msg)

    // SVA-1: After reset, PCS_CTRL must be 0
    `CSR_ASSERT(clk, rst_n, $past(rst_n,,,@(posedge clk)) && !$past(rst_n, 2,,@(posedge clk)) |-> pcs_regs[0] == 32'h0, "PCS_CTRL=0 after reset");

    // SVA-2: PCS_VERSION never changes after reset is released
    `CSR_ASSERT(clk, rst_n, $stable(pcs_regs[2]), "PCS_VERSION stable");

    // SVA-3: RO PCS_STATUS write ignored — register file unchanged
    // MI-045: SVA 影子寄存器, 无复位 (仅在断言中比较相对变化, 复位期间不检查)
    logic [31:0] pcs_status_reg_before;
    always_ff @(posedge clk) pcs_status_reg_before <= pcs_regs[1];
    `CSR_ASSERT(clk, rst_n,
        (in_pcs && bus_wr_en && pcs_idx == 6'd1)
        |=>
        pcs_regs[1] == $past(pcs_status_reg_before),
        "RO PCS_STATUS write ignored");

    // SVA-4: RO PCS_VERSION write ignored
    `CSR_ASSERT(clk, rst_n,
        (in_pcs && bus_wr_en && pcs_idx == 6'd2)
        |=>
        $stable(pcs_regs[2]),
        "RO PCS_VERSION write ignored");

    // SVA-5: Address decode mutual exclusion — at most one region active
    // MI-059-C3 / P2-017: 加入 in_mac 区域
    `CSR_ASSERT(clk, rst_n,
        $onehot0({in_pcs, in_pma, in_mdio, in_intr, in_stats, in_mac}),
        "address decode one-hot0");

    // SVA-6: bus_rd_en with in_stats drives stats_csr_rd_en_o
    `CSR_ASSERT(clk, rst_n,
        bus_rd_en && in_stats |-> stats_csr_rd_en_o,
        "stats read routed");

    //===================================================================
    // Cover Properties
    //===================================================================
    cover property (@(posedge clk) disable iff (!rst_n)
        (in_pcs && bus_wr_en && pcs_idx == 6'd0 && bus_wr_data == 32'h5)
        ##1 (in_pcs && bus_rd_en && pcs_idx == 6'd0 && bus_rd_data == 32'h5));
    // COVER-1: PCS_CTRL write-read round-trip

    cover property (@(posedge clk) disable iff (!rst_n)
        (in_pma && bus_wr_en && pma_idx == 6'd0));
    // COVER-2: PMA_CTRL write

    cover property (@(posedge clk) disable iff (!rst_n)
        mdio_start_o);
    // COVER-3: MDIO command issued

    cover property (@(posedge clk) disable iff (!rst_n)
        (in_intr && bus_wr_en && bus_addr[7:2] == 6'd2)
        ##1 (in_intr && bus_rd_en && bus_addr[7:2] == 6'd0));
    // COVER-4: INTR SET then read STATUS

    cover property (@(posedge clk) disable iff (!rst_n)
        (in_intr && bus_wr_en && bus_addr[7:2] == 6'd3)
        ##1 (in_intr && bus_rd_en && bus_addr[7:2] == 6'd0));
    // COVER-5: INTR CLEAR then read STATUS

    cover property (@(posedge clk) disable iff (!rst_n)
        (in_stats && bus_rd_en));
    // COVER-6: STATS region read

    cover property (@(posedge clk) disable iff (!rst_n)
        block_lock_i && pll_locked_i && link_up_i);
    // COVER-7: All PCS_STATUS live flags asserted simultaneously

    cover property (@(posedge clk) disable iff (!rst_n)
        mdio_done_i && !mdio_err_i && mdio_rd_data_i != 32'h0);
    // COVER-8: Successful MDIO read with data

`endif

endmodule
