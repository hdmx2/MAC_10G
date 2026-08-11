`timescale 1ns / 1ps
//=============================================================================
// axi_lite_if.sv — AXI4-Lite接口适配 (管理接口，32-bit地址/数据)
// 项目: MAC_10G Phase 1
// 遵循: AMBA AXI4-Lite Protocol V2.0
//=============================================================================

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
    input  logic                     reg_wr_ack
);

    //=========================================================================
    // AXI4-Lite 状态机
    //=========================================================================
    typedef enum logic [1:0] {
        IDLE,
        WRITE,
        READ,
        RESP
    } state_t;

    state_t wr_state, rd_state;

    //=========================================================================
    // 写通道状态机
    //=========================================================================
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
                    if (reg_wr_ack)
                        wr_state <= RESP;
                end
                RESP: begin
                    if (s_axi_bready)
                        wr_state <= IDLE;
                end
                default: wr_state <= IDLE;
            endcase
        end
    end

    assign s_axi_awready = (wr_state == IDLE);
    assign s_axi_wready  = (wr_state == IDLE);

    assign reg_addr      = s_axi_awaddr;
    assign reg_wr_en     = (wr_state == WRITE) && !reg_wr_ack;
    assign reg_wr_data   = s_axi_wdata;
    assign reg_wr_strb   = s_axi_wstrb;

    assign s_axi_bresp   = 2'b00;  // OKAY
    assign s_axi_bvalid  = (wr_state == RESP);

    //=========================================================================
    // 读通道状态机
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
    assign reg_rd_en     = (rd_state == READ) && !reg_rd_ack;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axi_rdata <= '0;
            s_axi_rresp <= 2'b00;
            s_axi_rvalid <= 1'b0;
        end else begin
            if (rd_state == READ && reg_rd_ack) begin
                s_axi_rdata  <= reg_rd_data;
                s_axi_rresp  <= 2'b00;  // OKAY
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
