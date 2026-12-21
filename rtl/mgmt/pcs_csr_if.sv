`timescale 1ns / 1ps
//==============================================================================
// OBSOLETE (0015): 顶层未例化（真实 CSR 路径为 csr_reg_map），仅自身 TB 使用；
//   已从综合/回归清单移除，文件保留仅作参考，勿新增引用。
// pcs_csr_if — PCS/PMA CSR Register Aggregation (AXI4-Lite Slave)
// WBS-4-C.1  |  Phase 4 Batch 3  |  GREEN — Full Implementation
//
// Address Map: docs/CSR_Register_Map.md
//==============================================================================
module pcs_csr_if #(
    parameter int           ADDR_WIDTH = 12,
    parameter int           DATA_WIDTH = 32
) (
    // AXI4-Lite Slave Interface
    input  logic                    s_axi_aclk,
    input  logic                    s_axi_aresetn,

    // Write Address Channel
    input  logic [ADDR_WIDTH-1:0]   s_axi_awaddr,
    input  logic                    s_axi_awvalid,
    output logic                    s_axi_awready,

    // Write Data Channel
    input  logic [DATA_WIDTH-1:0]   s_axi_wdata,
    input  logic [DATA_WIDTH/8-1:0] s_axi_wstrb,
    input  logic                    s_axi_wvalid,
    output logic                    s_axi_wready,

    // Write Response Channel
    output logic [1:0]              s_axi_bresp,
    output logic                    s_axi_bvalid,
    input  logic                    s_axi_bready,

    // Read Address Channel
    input  logic [ADDR_WIDTH-1:0]   s_axi_araddr,
    input  logic                    s_axi_arvalid,
    output logic                    s_axi_arready,

    // Read Data Channel
    output logic [DATA_WIDTH-1:0]   s_axi_rdata,
    output logic [1:0]              s_axi_rresp,
    output logic                    s_axi_rvalid,
    input  logic                    s_axi_rready,

    // PCS Status Inputs
    input  logic                    block_lock_i,
    input  logic                    hi_ber_i,
    input  logic                    pcs_ready_i,
    input  logic                    rx_valid_i,

    // PMA Status Inputs
    input  logic                    pll_locked_i,
    input  logic                    tx_resetdone_i,
    input  logic                    rx_resetdone_i,
    input  logic                    tx_userrdy_done_i,
    input  logic                    rx_userrdy_done_i,
    input  logic                    link_up_i,
    input  logic                    link_down_pulse_i,
    input  logic [31:0]             ber_err_cnt_i,
    input  logic [15:0]             lock_loss_cnt_i,
    input  logic [2:0]              reset_fsm_state_i,

    // PCS/PMA Control Outputs
    output logic                    tx_enable_o,
    output logic                    bypass_scrambler_o,
    output logic                    bypass_descrambler_o,
    output logic                    bypass_gearbox_o,
    output logic                    force_hi_ber_o,
    output logic                    sw_reset_pcs_o,
    output logic [1:0]              loopback_mode_o,

    // PMA Control Outputs
    output logic                    soft_reset_pma_o,
    output logic                    tx_invert_o,
    output logic                    rx_invert_o,
    output logic                    tx_disable_o,
    output logic                    rx_disable_o,

    // MDIO Interface
    output logic                    mdio_cmd_start_o,
    output logic [1:0]              mdio_op_o,
    output logic                    mdio_clause45_en_o,
    output logic [4:0]              mdio_phy_addr_o,
    output logic [4:0]              mdio_devad_o,
    output logic [15:0]             mdio_reg_addr_o,
    output logic [15:0]             mdio_wr_data_o,
    input  logic                    mdio_busy_i,
    input  logic                    mdio_done_i,
    input  logic                    mdio_err_i,
    input  logic [15:0]             mdio_rd_data_i,

    // Interrupt Interface
    output logic [31:0]             intr_status_o,
    output logic [31:0]             intr_enable_o,
    output logic [31:0]             intr_set_o,
    output logic [31:0]             intr_clear_o,

    // Statistics Interface
    output logic                    stats_snapshot_o,
    input  logic [31:0]             stats_shadow_data_i [0:13],
    input  logic [31:0]             stats_overflow_i
);

    //==========================================================================
    // Internal Register Array (256 entries × 32-bit for 0x000-0x5FF)
    //==========================================================================
    localparam int REG_COUNT = 384;  // 0x000-0x5FF → 0x600 bytes → 384 words
    logic [DATA_WIDTH-1:0]   reg_file [0:REG_COUNT-1];
    logic [DATA_WIDTH-1:0]   reg_file_next [0:REG_COUNT-1];

    //==========================================================================
    // Address Mapping: byte_addr[11:2] → reg_index
    //==========================================================================
    function automatic int addr2reg(input logic [ADDR_WIDTH-1:0] addr);
        return int'(addr[ADDR_WIDTH-1:2]);  // 32-bit aligned
    endfunction

    function automatic logic is_valid_addr(input logic [ADDR_WIDTH-1:0] addr);
        return (addr[ADDR_WIDTH-1:2] < REG_COUNT);
    endfunction

    //==========================================================================
    // Register Access Permission Classification
    //==========================================================================
    function automatic logic is_ro(input int idx);
        // RO: 0x004(PCS_STATUS), 0x008(VERSION), 0x010(BER_STATUS),
        //     0x104(PMA_STATUS), 0x110(LINK_STATUS),
        //     0x210(MDIO_RDDATA), 0x214(MDIO_STATUS),
        //     0x300(INTR_STATUS),
        //     0x400-0x430, 0x434-0x438(STATS counters), 0x5F0(STATS_OVF)
        case (idx)
            12'h004/4, 12'h008/4, 12'h010/4,
            12'h104/4, 12'h110/4,
            12'h210/4, 12'h214/4,
            12'h300/4,
            12'h400/4, 12'h404/4, 12'h408/4, 12'h40C/4,
            12'h410/4, 12'h414/4, 12'h418/4, 12'h41C/4,
            12'h420/4, 12'h424/4, 12'h428/4,
            12'h42C/4, 12'h430/4, 12'h434/4, 12'h438/4,
            12'h5F0/4: return 1'b1;
            default:   return 1'b0;
        endcase
    endfunction

    function automatic logic is_wo(input int idx);
        // WO: 0x308(INTR_SET), 0x30C(INTR_CLEAR), 0x5FC(STATS_SNAPSHOT)
        case (idx)
            12'h308/4, 12'h30C/4, 12'h5FC/4: return 1'b1;
            default: return 1'b0;
        endcase
    endfunction

    //==========================================================================
    // AXI4-Lite Write State Machine
    //==========================================================================
    typedef enum logic [1:0] {
        W_IDLE,
        W_DATA,
        W_RESP
    } wstate_t;

    wstate_t wstate, wstate_next;
    logic [ADDR_WIDTH-1:0] awaddr_reg;

    always_ff @(posedge s_axi_aclk or negedge s_axi_aresetn) begin
        if (!s_axi_aresetn) begin
            wstate    <= W_IDLE;
            awaddr_reg <= '0;
        end else begin
            wstate    <= wstate_next;
            if (wstate == W_IDLE && s_axi_awvalid && s_axi_awready)
                awaddr_reg <= s_axi_awaddr;
        end
    end

    always_comb begin
        wstate_next = wstate;
        case (wstate)
            W_IDLE: begin
                if (s_axi_awvalid && s_axi_awready)
                    wstate_next = W_DATA;
            end
            W_DATA: begin
                if (s_axi_wvalid && s_axi_wready)
                    wstate_next = W_RESP;
            end
            W_RESP: begin
                if (s_axi_bvalid && s_axi_bready)
                    wstate_next = W_IDLE;
            end
        endcase
    end

    assign s_axi_awready = (wstate == W_IDLE);
    assign s_axi_wready  = (wstate == W_DATA);
    assign s_axi_bresp   = 2'b00;  // OKAY
    assign s_axi_bvalid  = (wstate == W_RESP);

    //==========================================================================
    // AXI4-Lite Read State Machine
    //==========================================================================
    typedef enum logic [0:0] {
        R_IDLE,
        R_RESP
    } rstate_t;

    rstate_t rstate, rstate_next;
    logic [ADDR_WIDTH-1:0] araddr_reg;

    always_ff @(posedge s_axi_aclk or negedge s_axi_aresetn) begin
        if (!s_axi_aresetn) begin
            rstate    <= R_IDLE;
            araddr_reg <= '0;
        end else begin
            rstate    <= rstate_next;
            if (rstate == R_IDLE && s_axi_arvalid && s_axi_arready)
                araddr_reg <= s_axi_araddr;
        end
    end

    always_comb begin
        rstate_next = rstate;
        case (rstate)
            R_IDLE: begin
                if (s_axi_arvalid && s_axi_arready)
                    rstate_next = R_RESP;
            end
            R_RESP: begin
                if (s_axi_rvalid && s_axi_rready)
                    rstate_next = R_IDLE;
            end
        endcase
    end

    assign s_axi_arready = (rstate == R_IDLE);

    //==========================================================================
    // Read Data Path
    //==========================================================================
    logic [ADDR_WIDTH-1:0] read_addr;
    assign read_addr = (rstate == R_IDLE) ? s_axi_araddr : araddr_reg;

    always_comb begin
        automatic int read_idx;
        s_axi_rdata = 32'd0;
        s_axi_rresp = 2'b00;

        if (is_valid_addr(read_addr)) begin
            read_idx = addr2reg(read_addr);
            if (is_wo(read_idx))
                s_axi_rdata = 32'd0;
            else
                s_axi_rdata = reg_file[read_idx];
        end else begin
            s_axi_rdata = 32'd0;
            s_axi_rresp = 2'b11;  // DECERR for out-of-range
        end
    end

    assign s_axi_rvalid = (rstate == R_RESP);

    //==========================================================================
    // Write Data Path — compute next register values
    //==========================================================================
    logic [ADDR_WIDTH-1:0] write_addr;
    assign write_addr = (wstate == W_IDLE) ? s_axi_awaddr : awaddr_reg;

    always_comb begin
        automatic int wi, w_idx;
        // Default: hold all
        for (wi = 0; wi < REG_COUNT; wi++)
            reg_file_next[wi] = reg_file[wi];

        // AXI Write: conditional update for RW registers
        if (wstate == W_DATA && s_axi_wvalid && s_axi_wready) begin
            if (is_valid_addr(write_addr)) begin
                w_idx = addr2reg(write_addr);
                if (!is_ro(w_idx) && !is_wo(w_idx)) begin
                    // 0011: 自清位不落盘 — bit5=sw_reset_pcs / bit0=soft_reset_pma
                    if (w_idx == 12'h000/4)
                        reg_file_next[w_idx] = s_axi_wdata & 32'hFFFF_FFDF;
                    else if (w_idx == 12'h100/4)
                        reg_file_next[w_idx] = s_axi_wdata & 32'hFFFF_FFFE;
                    else
                        reg_file_next[w_idx] = s_axi_wdata;
                end
                else if (is_wo(w_idx))
                    reg_file_next[w_idx] = s_axi_wdata;  // WO accepts writes
            end
        end

        // ---- RO Status Register Live Mirroring (overrides hold) ----

        // PCS_STATUS (0x004)
        reg_file_next[12'h004/4] = {
            16'd0,
            8'd0,                    // reserved
            rx_valid_i,              // bit 7
            link_up_i,               // bit 6
            rx_resetdone_i,          // bit 5
            tx_resetdone_i,          // bit 4
            pll_locked_i,            // bit 3
            pcs_ready_i,             // bit 2
            hi_ber_i,                // bit 1
            block_lock_i             // bit 0
        };
        reg_file_next[12'h004/4][15:8] = {5'd0, reset_fsm_state_i};

        // PCS_VERSION (0x008) — fixed
        reg_file_next[12'h008/4] = 32'h0001_0101;

        // PCS_BER_STATUS (0x010)
        reg_file_next[12'h010/4] = ber_err_cnt_i;

        // PMA_STATUS (0x104)
        reg_file_next[12'h104/4] = {
            24'd0,
            tx_userrdy_done_i, rx_userrdy_done_i,
            pll_locked_i,
            rx_resetdone_i,
            tx_resetdone_i
        };
        reg_file_next[12'h104/4][7:6] = reset_fsm_state_i[1:0];

        // PMA_LINK_STATUS (0x110)
        reg_file_next[12'h110/4] = {16'd0, lock_loss_cnt_i, 2'd0, link_down_pulse_i, link_up_i};

        // MDIO_RDDATA (0x210)
        reg_file_next[12'h210/4] = {16'd0, mdio_rd_data_i};

        // MDIO_STATUS (0x214)
        reg_file_next[12'h214/4] = {29'd0, mdio_err_i, mdio_done_i, mdio_busy_i};

        // STATS shadow data routing (0x400-0x438)
        reg_file_next[12'h400/4] = stats_shadow_data_i[0];
        reg_file_next[12'h404/4] = stats_shadow_data_i[1];
        reg_file_next[12'h408/4] = stats_shadow_data_i[2];
        reg_file_next[12'h40C/4] = stats_shadow_data_i[3];
        reg_file_next[12'h410/4] = stats_shadow_data_i[4];
        reg_file_next[12'h414/4] = stats_shadow_data_i[5];
        reg_file_next[12'h418/4] = stats_shadow_data_i[6];
        reg_file_next[12'h41C/4] = stats_shadow_data_i[7];
        reg_file_next[12'h420/4] = stats_shadow_data_i[8];
        reg_file_next[12'h424/4] = stats_shadow_data_i[9];
        reg_file_next[12'h428/4] = stats_shadow_data_i[10];
        reg_file_next[12'h42C/4] = stats_shadow_data_i[11];
        reg_file_next[12'h430/4] = stats_shadow_data_i[12];
        reg_file_next[12'h434/4] = stats_shadow_data_i[13];
        reg_file_next[12'h438/4] = 32'd0;

        // STATS_OVERFLOW_STATUS (0x5F0)
        reg_file_next[12'h5F0/4] = stats_overflow_i;
    end

    //==========================================================================
    // Register File — sequential
    //==========================================================================
    genvar gi;
    generate
        for (gi = 0; gi < REG_COUNT; gi++) begin : gen_reg
            always_ff @(posedge s_axi_aclk or negedge s_axi_aresetn) begin
                if (!s_axi_aresetn)
                    reg_file[gi] <= 32'd0;
                else
                    reg_file[gi] <= reg_file_next[gi];
            end
        end
    endgenerate

    //==========================================================================
    // Control Output Derivation (combinational from reg_file)
    //==========================================================================

    // PCS_CTRL (0x000)
    assign tx_enable_o          = reg_file[12'h000/4][0];
    assign bypass_scrambler_o   = reg_file[12'h000/4][1];
    assign bypass_descrambler_o = reg_file[12'h000/4][2];
    assign bypass_gearbox_o     = reg_file[12'h000/4][3];
    assign force_hi_ber_o       = reg_file[12'h000/4][4];
    assign loopback_mode_o      = reg_file[12'h000/4][7:6];
    assign tx_invert_o          = reg_file[12'h100/4][1];
    assign rx_invert_o          = reg_file[12'h100/4][2];
    assign tx_disable_o         = reg_file[12'h100/4][3];
    assign rx_disable_o         = reg_file[12'h100/4][4];

    // MDIO_CTRL (0x200)
    assign mdio_cmd_start_o     = reg_file[12'h200/4][0];
    assign mdio_op_o            = reg_file[12'h200/4][2:1];
    assign mdio_clause45_en_o   = reg_file[12'h200/4][3];

    // MDIO_PHYADR (0x204)
    assign mdio_phy_addr_o      = reg_file[12'h204/4][4:0];
    assign mdio_devad_o         = reg_file[12'h204/4][9:5];

    // MDIO_REGADR (0x208)
    assign mdio_reg_addr_o      = reg_file[12'h208/4][15:0];

    // MDIO_WRDATA (0x20C)
    assign mdio_wr_data_o       = reg_file[12'h20C/4][15:0];

    // INTR (0x300-0x30C)
    assign intr_status_o        = reg_file[12'h300/4];
    assign intr_enable_o        = reg_file[12'h304/4];
    assign intr_set_o           = reg_file[12'h308/4];
    assign intr_clear_o         = reg_file[12'h30C/4];

    // Self-clearing pulse outputs — 0011: 单拍脉冲, 读回 0
    logic sw_reset_pcs_p, soft_reset_pma_p;

    always_ff @(posedge s_axi_aclk or negedge s_axi_aresetn) begin
        if (!s_axi_aresetn) begin
            sw_reset_pcs_p   <= 1'b0;
            soft_reset_pma_p <= 1'b0;
        end else begin
            sw_reset_pcs_p   <= (wstate == W_DATA) && s_axi_wvalid && s_axi_wready &&
                                is_valid_addr(write_addr) && (write_addr[11:2] == 12'h000/4) &&
                                s_axi_wdata[5];
            soft_reset_pma_p <= (wstate == W_DATA) && s_axi_wvalid && s_axi_wready &&
                                is_valid_addr(write_addr) && (write_addr[11:2] == 12'h100/4) &&
                                s_axi_wdata[0];
        end
    end

    assign sw_reset_pcs_o   = sw_reset_pcs_p;
    assign soft_reset_pma_o = soft_reset_pma_p;

    assign stats_snapshot_o = reg_file[12'h5FC/4][0];

    //==========================================================================
    // SVA Assertions & Coverage (XSim 2020.2 via `ifdef XSIM)
    //==========================================================================
`ifdef XSIM
    // AW+W must arrive while same write is in-flight
    property p_wr_handshake;
        @(posedge s_axi_aclk) disable iff(!s_axi_aresetn)
        (s_axi_awvalid && s_axi_awready) |=> (s_axi_wvalid && s_axi_wready);
    endproperty
    a_wr_handshake: assert property(p_wr_handshake)
        else $error("AW handshake not followed by W handshake");

    // W followed by B in next cycle
    property p_wr_resp;
        @(posedge s_axi_aclk) disable iff(!s_axi_aresetn)
        (s_axi_wvalid && s_axi_wready) |=> (s_axi_bvalid);
    endproperty
    a_wr_resp: assert property(p_wr_resp)
        else $error("W handshake not followed by B valid");

    // AR and R handshake chain
    property p_rd_handshake;
        @(posedge s_axi_aclk) disable iff(!s_axi_aresetn)
        (s_axi_arvalid && s_axi_arready) |=> (s_axi_rvalid && s_axi_rready);
    endproperty
    a_rd_handshake: assert property(p_rd_handshake)
        else $error("AR handshake not followed by R handshake");

    // Write data propagates to output after 1 cycle
    property p_wr_propagate(bit [4:0] bit_idx);
        @(posedge s_axi_aclk) disable iff(!s_axi_aresetn)
        (s_axi_wvalid && s_axi_wready && (write_addr[11:2] == 0))
        |=> (tx_enable_o == $past(s_axi_wdata[0],,,@(posedge s_axi_aclk)));
    endproperty
    a_wr_propagate_txen: assert property(p_wr_propagate(0));

    // Unmapped read returns SLVERR (resp=3)
    property p_unmapped_rderr;
        @(posedge s_axi_aclk) disable iff(!s_axi_aresetn)
        (s_axi_rvalid && s_axi_rready && (araddr_reg[11:2] >= REG_COUNT))
        |-> (s_axi_rresp == 2'b11);
    endproperty
    a_unmapped_rderr: assert property(p_unmapped_rderr);

    // Coverage: all register partitions accessed
    c_pcs_ctrl_wr:    cover property(@(posedge s_axi_aclk) (wstate == W_DATA && write_addr[11:4] == 8'h00));
    c_pcs_status_rd:  cover property(@(posedge s_axi_aclk) (rstate == R_RESP && araddr_reg[11:4] == 8'h00));
    c_pma_ctrl_wr:    cover property(@(posedge s_axi_aclk) (wstate == W_DATA && write_addr[11:4] == 8'h10));
    c_mdio_ctrl_wr:   cover property(@(posedge s_axi_aclk) (wstate == W_DATA && write_addr[11:4] == 8'h20));
    c_intr_wr:        cover property(@(posedge s_axi_aclk) (wstate == W_DATA && write_addr[11:4] == 8'h30));
    c_stats_rd:       cover property(@(posedge s_axi_aclk) (rstate == R_RESP && araddr_reg[11:4] == 8'h40));
`endif

endmodule
