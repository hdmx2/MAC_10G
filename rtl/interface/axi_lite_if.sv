`timescale 1ns / 1ps
//=============================================================================
// axi_lite_if.sv — AXI4-Lite接口适配 (管理接口，32-bit地址/数据)
// 项目: MAC_10G Phase 1
// 遵循: AMBA AXI4-Lite Protocol V2.0
// MI-056 (CRT-105): SLVERR 锁存稳定 + 读通道未映射地址 SLVERR
// MI-056 (CRT-107 P0-014): 解锁码集中引用 mac_10g_pkg::SEC_UNLOCK_CODE
//=============================================================================

import mac_10g_pkg::*;

module axi_lite_if #(
    parameter int ADDR_WIDTH = 12,   // CSR地址位宽 (4KB)
    parameter int DATA_WIDTH = 32    // 数据位宽
) (

    input  logic                     clk,

    input  logic                     rst_n,



    // ====================================================================

    // AXI4-Lite Slave 接口 (连接处理器/管理总线)

    // ====================================================================

    // 写地址通道

    input  logic [ADDR_WIDTH-1:0]    s_axi_awaddr,

    input  logic                     s_axi_awvalid,

    output logic                     s_axi_awready,



    // 写数据通道

    input  logic [DATA_WIDTH-1:0]    s_axi_wdata,

    input  logic [DATA_WIDTH/8-1:0]  s_axi_wstrb,

    input  logic                     s_axi_wvalid,

    output logic                     s_axi_wready,



    // 写响应通道

    output logic [1:0]               s_axi_bresp,

    output logic                     s_axi_bvalid,

    input  logic                     s_axi_bready,



    // 读地址通道

    input  logic [ADDR_WIDTH-1:0]    s_axi_araddr,

    input  logic                     s_axi_arvalid,

    output logic                     s_axi_arready,



    // 读数据通道

    output logic [DATA_WIDTH-1:0]    s_axi_rdata,

    output logic [1:0]               s_axi_rresp,

    output logic                     s_axi_rvalid,

    input  logic                     s_axi_rready,



    // ====================================================================
    // 内部寄存器总线 (连接CSR模块)
    // ====================================================================
    output logic [ADDR_WIDTH-1:0]    reg_addr,
    output logic                     reg_wr_en,
    output logic                     reg_rd_en,
    output logic [DATA_WIDTH-1:0]    reg_wr_data,
    output logic [DATA_WIDTH/8-1:0]  reg_wr_strb,
    input  logic [DATA_WIDTH-1:0]    reg_rd_data,
    input  logic                     reg_rd_ack,
    input  logic                     reg_wr_ack,

    // ====================================================================
    // MI-048-B: 安全访问控制接口
    // ====================================================================
    input  logic                     boot_locked_i,      // 启动锁定状态 (来自 sec_boot_protect)
    output logic                     sec_unlock_wr_o,    // 安全解锁写使能 (→ sec_boot_protect)
    output logic [DATA_WIDTH-1:0]    sec_unlock_data_o,  // 安全解锁码 (→ sec_boot_protect)
    output logic                     sec_access_denied_o // 访问被拒指示 (审计用)
);



    //=========================================================================
    // MI-048-B / MI-056: 安全关键地址检测 + 未映射地址检测
    //=========================================================================
    // 安全关键地址范围: PCS 0x000-0x0FF, PMA 0x100-0x1FF (配置寄存器)
    // 安全解锁寄存器: 0xFF0 (写入 mac_10g_pkg::SEC_UNLOCK_CODE)
    // MI-056 (CRT-107 P0-014): 解锁码集中定义于 mac_10g_pkg, 此处引用, 不再硬编码
    localparam [ADDR_WIDTH-1:0] SEC_UNLOCK_ADDR = 'hFF0;

    wire is_sec_critical = (s_axi_awaddr[11:8] <= 4'h1);  // PCS(0x0) + PMA(0x1)
    wire is_unlock_write = (s_axi_awaddr == SEC_UNLOCK_ADDR) &&
                           (s_axi_wdata == SEC_UNLOCK_CODE);
    wire write_denied    = boot_locked_i && is_sec_critical && !is_unlock_write;

    // MI-056 (CRT-105 P0-012/013): 未映射地址检测
    //   已映射区域: 0x000-0x5FF (PCS/PMA/MDIO/INTR/STATS) + 0xFF0 (解锁寄存器)
    //   写通道: 解锁寄存器 0xFF0 视为已映射; 读通道: 0xFF0 为写只寄存器, 读视为未映射
    wire aw_unmapped = !(s_axi_awaddr[11:8] <= 4'h1 ||  // PCS/PMA
                         (s_axi_awaddr[11:8] >= 4'h2 && s_axi_awaddr[11:8] <= 4'h5) ||  // MDIO/INTR/STATS
                         (s_axi_awaddr == SEC_UNLOCK_ADDR));
    wire ar_unmapped = !(s_axi_araddr[11:8] <= 4'h5);  // 0xFF0 读访问视为未映射

    // MI-056 (CRT-105 P0-012): 写错误 = 安全拒绝 OR 未映射地址
    wire write_err = write_denied | aw_unmapped;

    //=========================================================================
    // AXI4-Lite 状态机 (声明前置, 避免 xvlog 前向引用)
    //=========================================================================
    typedef enum logic [1:0] {
        IDLE,
        WRITE,
        READ,
        RESP
    } state_t;

    state_t wr_state, rd_state;

    //=========================================================================
    // MI-048-B: 访问审计寄存器 (记录最近一次被拒访问)
    //=========================================================================
    logic [ADDR_WIDTH-1:0] denied_addr_r;
    logic                  denied_r;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            denied_addr_r <= '0;
            denied_r      <= 1'b0;
        end else begin
            if (write_err && (wr_state == IDLE)) begin
                denied_addr_r <= s_axi_awaddr;
                denied_r      <= 1'b1;
            end
        end
    end

    assign sec_access_denied_o = denied_r;

    //=========================================================================
    // 写通道状态机 (MI-048-B 安全写保护 + MI-056 SLVERR 锁存)
    //=========================================================================
    // MI-056 (CRT-105 P0-012): 写错误决策在 WRITE→RESP 跳变时锁存,
    //   BRESP 期间不再跟随 awaddr/wdata 组合跳变, 保证响应稳定
    logic wr_err_latched;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            wr_state <= IDLE;
        else begin
            case (wr_state)
                IDLE: begin
                    if (s_axi_awvalid && s_axi_wvalid)
                        wr_state <= WRITE;
                end
                WRITE: begin
                    if (write_err) begin
                        wr_state <= RESP;        // 被拒/未映射: 跳过写入直接响应
                    end else if (reg_wr_ack) begin
                        wr_state <= RESP;
                    end
                end
                RESP: begin
                    if (s_axi_bready)
                        wr_state <= IDLE;
                end
                default: wr_state <= IDLE;
            endcase
        end
    end

    // MI-056 (CRT-105 P0-012): 进入 RESP 时锁存写错误标志
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            wr_err_latched <= 1'b0;
        else if (wr_state == WRITE && (write_err || reg_wr_ack))
            wr_err_latched <= write_err;
    end

    assign s_axi_awready = (wr_state == IDLE);
    assign s_axi_wready  = (wr_state == IDLE);

    // MI-048-B/MI-056: 写操作门控 — 被拒或未映射时不产生 reg_wr_en
    // MI-063-F (TR-007 P1-09): 移除 !reg_wr_ack 条件 — 原 !reg_wr_ack 导致
    //   mac_10g_top.sv 中 reg_wr_ack=1'b1 时 reg_wr_en 恒为 0, 写操作从未发生,
    //   CSR 回读返回 0x0。修复: reg_wr_en 在 WRITE 状态时拉高, reg_wr_ack 仅控制
    //   状态跳转 (WRITE->RESP), 不禁止写使能。
    assign reg_addr      = (rd_state == READ) ? s_axi_araddr : s_axi_awaddr;
    assign reg_wr_en     = (wr_state == WRITE) && !write_err;
    assign reg_wr_data   = s_axi_wdata;
    assign reg_wr_strb   = s_axi_wstrb;

    // MI-048-B: 安全解锁码写入检测
    assign sec_unlock_wr_o   = (wr_state == WRITE) && is_unlock_write;
    assign sec_unlock_data_o = s_axi_wdata;

    // MI-056 (CRT-105 P0-012): 写响应使用锁存值, RESP 期间稳定
    //   SLVERR=2'b10, OKAY=2'b00
    assign s_axi_bresp   = wr_err_latched ? 2'b10 : 2'b00;
    assign s_axi_bvalid  = (wr_state == RESP);

    //=========================================================================
    // 读通道状态机 (MI-056: 未映射地址返回 SLVERR)
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rd_state <= IDLE;
        else begin
            case (rd_state)
                IDLE: begin
                    if (s_axi_arvalid)
                        rd_state <= READ;
                end
                READ: begin
                    if (reg_rd_ack)
                        rd_state <= IDLE;
                end
                default: rd_state <= IDLE;
            endcase
        end
    end

    assign s_axi_arready = (rd_state == IDLE);
    // MI-063-F (TR-007 P1-09): 移除 !reg_rd_ack 条件 — 与 reg_wr_en 同因修复
    //   原 !reg_rd_ack 导致 mac_10g_top.sv 中 reg_rd_ack_combined=1 时 reg_rd_en=0,
    //   csr_reg_map 读 mux (依赖 bus_rd_en) 返回默认 0x0, 回读永远为 0。
    assign reg_rd_en     = (rd_state == READ);

    // MI-056 (CRT-105 P0-013): 读响应 — 未映射地址返回 SLVERR, 否则 OKAY
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axi_rdata <= '0;
            s_axi_rresp <= 2'b00;
            s_axi_rvalid <= 1'b0;
        end else begin
            if (rd_state == READ && reg_rd_ack) begin
                s_axi_rdata  <= reg_rd_data;
                s_axi_rresp  <= ar_unmapped ? 2'b10 : 2'b00;  // SLVERR : OKAY
                s_axi_rvalid <= 1'b1;
            end else if (s_axi_rready && s_axi_rvalid) begin
                s_axi_rvalid <= 1'b0;
            end
        end
    end



    //=========================================================================

    // SVA 断言

    //=========================================================================

    // 写握手合规: AWVALID+WVALID同时有效时，应在有限周期内完成

    property write_handshake_complete;

        @(posedge clk) disable iff (!rst_n)

        (s_axi_awvalid && s_axi_wvalid && wr_state == IDLE) |-> ##[1:32] s_axi_bvalid;

    endproperty



    // 读握手合规

    property read_handshake_complete;

        @(posedge clk) disable iff (!rst_n)

        (s_axi_arvalid && rd_state == IDLE) |-> ##[1:32] s_axi_rvalid;

    endproperty



endmodule

