`timescale 1ns / 1ps
//==============================================================================
// mdio_master_45 — IEEE 802.3 Clause 22/45 MDIO Master Controller
// WBS-4-C.3  |  Phase 4 Batch 3  |  GREEN — Full Implementation V2
//
// One command = one MDIO frame (single transaction).
//   C22 Write: op=01  →  ST01+OP01+PHY+REG+TA10+DATA
//   C22 Read:  op=10  →  ST01+OP10+PHY+REG+TAZ0+DATA(slave)
//   C45 Addr:  op=00  →  ST00+OP00+PHY+DEV+TA10+DATA(reg_addr)
//   C45 Write: op=01  →  ST00+OP01+PHY+DEV+TA10+DATA
//   C45 Read:  op=10  →  ST00+OP11+PHY+DEV+TAZ0+DATA(slave)
//==============================================================================
module mdio_master_45 #(
    parameter int MDC_DIV = 50
) (
    input  logic            clk,
    input  logic            rst_n,

    input  logic            cmd_valid,
    input  logic [1:0]      op,
    input  logic [4:0]      phy_addr,
    input  logic [4:0]      devad,
    input  logic [15:0]     reg_addr,
    input  logic [15:0]     wr_data,
    input  logic            clause45_en,

    // MI-048-C: MDIO 访问控制
    input  logic            wr_protect_en_i,   // 写保护使能 (高=禁止写操作)
    output logic            wr_denied_o,        // 写操作被拒指示 (审计用)

    output logic            busy,
    output logic            done,
    output logic [15:0]     rd_data,
    output logic            err,

    output logic            mdc,
    output logic            mdio_oe,
    output logic            mdio_out,
    input  logic            mdio_in
);

    localparam int MDC_CNT_W = $clog2(MDC_DIV);
    localparam int BIT_W     = 6;  // 0..63

    //==========================================================================
    // MDC Generation (free-running during transaction)
    //==========================================================================
    logic [MDC_CNT_W-1:0] mdc_cnt;
    logic                 mdc_posedge, mdc_negedge;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mdc_cnt <= '0;
            mdc     <= 1'b0;
        end else if (busy) begin
            if (mdc_cnt == MDC_DIV-1) begin
                mdc_cnt <= '0;
                mdc     <= ~mdc;
            end else begin
                mdc_cnt <= mdc_cnt + 1'b1;
            end
        end else begin
            mdc_cnt <= '0;
            mdc     <= 1'b0;
        end
    end

    assign mdc_posedge  = busy && (mdc_cnt == MDC_DIV-1) && !mdc;
    assign mdc_negedge  = busy && (mdc_cnt == MDC_DIV-1) &&  mdc;

    //==========================================================================
    // FSM State
    //==========================================================================
    typedef enum logic [3:0] {
        S_IDLE,
        S_PREAMBLE,     // 32 ones
        S_ST,           // 2 bits: C22=01, C45=00
        S_OP,           // 2 bits
        S_PHY_ADDR,     // 5 bits
        S_REG_DEV,      // 5 bits: REGADDR(C22) or DEVAD(C45)
        S_TA,           // 2 bits: write=10, read=Z0
        S_DATA,         // 16 bits
        S_DONE
    } state_t;

    state_t state;
    logic [BIT_W-1:0] bit_cnt;
    logic [5:0]       phase_bits_comb;  // bits needed for current phase (combinational, 0..32)

    // Saved command
    logic [1:0]  s_op;
    logic [4:0]  s_phy;
    logic [4:0]  s_dev;
    logic [15:0] s_reg;
    logic [15:0] s_wdata;
    logic        s_c45;
    logic        is_read;
    logic [BIT_W-1:0] next_bit_comb;

    // Read data shift register
    logic [15:0] rd_shift;
    logic [3:0]  rd_bit_cnt;  // 0..15 for read capture

    //==========================================================================
    // MI-048-C: MDIO 写保护逻辑
    //==========================================================================
    // C22 Write: op=01, C45 Write: op=01, C45 Addr: op=00 (设置寄存器地址)
    wire is_write_op  = (op == 2'b01) || (clause45_en && op == 2'b00);
    wire write_blocked = wr_protect_en_i && is_write_op;

    assign wr_denied_o = write_blocked && cmd_valid && !busy && (state == S_IDLE);

    //==========================================================================
    // FSM
    //==========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= S_IDLE;
            bit_cnt    <= '0;
            s_op       <= '0;
            s_phy      <= '0;
            s_dev      <= '0;
            s_reg      <= '0;
            s_wdata    <= '0;
            s_c45      <= 1'b0;
            is_read    <= 1'b0;
            rd_shift   <= 16'd0;
            rd_bit_cnt <= 4'd0;
            rd_data    <= 16'd0;
            busy       <= 1'b0;
            done       <= 1'b0;
            err        <= 1'b0;
            mdio_oe    <= 1'b0;
            mdio_out   <= 1'b0;
        end else begin
            done  <= 1'b0;
            err   <= 1'b0;

            // Accept command
            if (state == S_IDLE && cmd_valid && !busy) begin
                if (write_blocked) begin
                    // MI-048-C: 写保护拒绝 — 不启动传输, 返回错误
                    err   <= 1'b1;
                    done  <= 1'b1;
                    busy  <= 1'b0;
                    state <= S_IDLE;
                end else begin
                    s_op    <= op;
                    s_phy   <= phy_addr;
                    s_dev   <= devad;
                    s_reg   <= reg_addr;
                    s_wdata <= wr_data;
                    s_c45   <= clause45_en;
                    // MI-058-C4 / P1-028: 修复 is_read 重复赋值
                    //   C22 read: op=10
                    //   C45 read: op=10 或 op=11 (spec 允许两种)
                    //   C45 addr (op=00) 是写操作 (设置寄存器地址), 不是读
                    is_read <= (op == 2'b10) || (op == 2'b11);
                    state   <= S_PREAMBLE;
                    bit_cnt <= '0;
                    busy    <= 1'b1;
                    rd_shift <= 16'd0;
                    rd_bit_cnt <= 4'd0;
                end
            end

            // MDC-driven phase advance
            if (busy && mdc_negedge) begin
                next_bit_comb = bit_cnt + 1'b1;

                if (next_bit_comb >= phase_bits_comb) begin
                    // Advance to next phase
                    bit_cnt <= '0;
                    case (state)
                        S_PREAMBLE: state <= S_ST;
                        S_ST:       state <= S_OP;
                        S_OP:       state <= S_PHY_ADDR;
                        S_PHY_ADDR: state <= S_REG_DEV;
                        S_REG_DEV:  state <= S_TA;
                        S_TA:       state <= S_DATA;
                        S_DATA:     state <= S_DONE;
                        default:    state <= S_IDLE;
                    endcase
                end else begin
                    bit_cnt <= next_bit_comb;
                end
            end

            // MDIO output
            if (busy && mdc_negedge) begin
                mdio_oe  <= 1'b0;
                mdio_out <= 1'b0;

                case (state)
                    S_PREAMBLE: begin
                        mdio_oe  <= 1'b1;
                        mdio_out <= 1'b1;
                    end
                    S_ST: begin
                        mdio_oe  <= 1'b1;
                        mdio_out <= (bit_cnt == 0) ? 1'b0 : (s_c45 ? 1'b0 : 1'b1);
                    end
                    S_OP: begin
                        mdio_oe  <= 1'b1;
                        // C45 addr frame: op=00; C45 read frame: op=10→11(per spec)
                        if (s_c45 && (s_op == 2'b10 || s_op == 2'b11)) begin
                            mdio_out <= (bit_cnt == 0) ? 1'b1 : 1'b1;  // 11 for read
                        end else begin
                            mdio_out <= (bit_cnt == 0) ? s_op[1] : s_op[0];
                        end
                    end
                    S_PHY_ADDR: begin
                        mdio_oe  <= 1'b1;
                        mdio_out <= s_phy[4 - bit_cnt];
                    end
                    S_REG_DEV: begin
                        mdio_oe  <= 1'b1;
                        mdio_out <= s_dev[4 - bit_cnt];
                    end
                    S_TA: begin
                        if (is_read) begin
                            mdio_oe <= 1'b0;  // release bus
                        end else begin
                            mdio_oe  <= 1'b1;
                            mdio_out <= (bit_cnt == 0) ? 1'b1 : 1'b0;
                        end
                    end
                    S_DATA: begin
                        if (is_read) begin
                            mdio_oe <= 1'b0;  // slave drives
                        end else if (s_c45 && s_op == 2'b00) begin
                            // C45 address: send reg_addr
                            mdio_oe  <= 1'b1;
                            mdio_out <= s_reg[15 - bit_cnt];
                        end else begin
                            mdio_oe  <= 1'b1;
                            mdio_out <= s_wdata[15 - bit_cnt];
                        end
                    end
                    default: mdio_oe <= 1'b0;
                endcase
            end

            // MDIO read capture on posedge
            if (busy && mdc_posedge && state == S_DATA && is_read) begin
                if (rd_bit_cnt < 16) begin
                    rd_shift   <= {rd_shift[14:0], mdio_in};
                    rd_bit_cnt <= rd_bit_cnt + 1'b1;
                end
            end

            // Done
            if (state == S_DONE) begin
                busy    <= 1'b0;
                done    <= 1'b1;
                rd_data <= rd_shift;
                mdio_oe <= 1'b0;
                state   <= S_IDLE;
            end
        end
    end

    // phase_bits for initial assignment
    always_comb begin
        case (state)
            S_PREAMBLE: phase_bits_comb = 6'd32;
            S_ST:       phase_bits_comb = 5'd2;
            S_OP:       phase_bits_comb = 5'd2;
            S_PHY_ADDR: phase_bits_comb = 5'd5;
            S_REG_DEV:  phase_bits_comb = 5'd5;
            S_TA:       phase_bits_comb = 5'd2;
            S_DATA:     phase_bits_comb = 5'd16;
            default:    phase_bits_comb = 5'd0;
        endcase
    end

`ifdef XSIM
    //==========================================================================
    // SVA Assertions & Cover
    //==========================================================================

    // --- Safety Assertions ---

    // 1. busy must not assert when rst_n is low
    ASRT_NO_BUSY_IN_RESET: assert property (@(posedge clk)
        !rst_n |-> !busy
    ) else $error("busy asserted during reset");

    // 2. done and busy must never be simultaneously asserted
    ASRT_NOT_BUSY_AND_DONE: assert property (@(posedge clk)
        !(busy && done)
    ) else $error("busy and done both asserted");

    // 3. MDC must be stable when not busy
    ASRT_MDC_IDLE_LOW: assert property (@(posedge clk)
        !busy |=> $past(!busy) |-> mdc == 1'b0
    ) else $error("mdc not low when idle");

    // 4. mdio_oe must be low when not busy
    ASRT_MDIO_OE_IDLE: assert property (@(posedge clk) disable iff (!rst_n)
        !busy |-> mdio_oe == 1'b0
    ) else $error("mdio_oe high while idle");

    // 5. FSM never hits dead state
    ASRT_FSM_KNOWN: assert property (@(posedge clk) disable iff (!rst_n)
        state inside {S_IDLE, S_PREAMBLE, S_ST, S_OP, S_PHY_ADDR, S_REG_DEV, S_TA, S_DATA, S_DONE}
    ) else $error("FSM in illegal state");

    // 6. done is single-cycle pulse
    ASRT_DONE_PULSE: assert property (@(posedge clk) disable iff (!rst_n)
        done |=> !done
    ) else $error("done not a single-cycle pulse");

    // 7. busy→done: busy rises, then eventually done + !busy in same cycle
    ASRT_BUSY_DONE_SEQ: assert property (@(posedge clk) disable iff (!rst_n)
        $rose(busy) |-> ##[0:$] done
    ) else $error("busy rose but done never asserted");

    // --- Cover Properties ---

    // C1: C22 write transaction
    COV_C22_WRITE: cover property (@(posedge clk) disable iff (!rst_n)
        cmd_valid && !clause45_en && op == 2'b01 ##1
        $rose(busy) ##[0:$] done
    );

    // C2: C22 read transaction
    COV_C22_READ: cover property (@(posedge clk) disable iff (!rst_n)
        cmd_valid && !clause45_en && op == 2'b10 ##1
        $rose(busy) ##[0:$] done
    );

    // C3: C45 address transaction
    COV_C45_ADDR: cover property (@(posedge clk) disable iff (!rst_n)
        cmd_valid && clause45_en && op == 2'b00 ##1
        $rose(busy) ##[0:$] done
    );

    // C4: C45 write transaction
    COV_C45_WRITE: cover property (@(posedge clk) disable iff (!rst_n)
        cmd_valid && clause45_en && op == 2'b01 ##1
        $rose(busy) ##[0:$] done
    );

    // C5: C45 read transaction
    COV_C45_READ: cover property (@(posedge clk) disable iff (!rst_n)
        cmd_valid && clause45_en && op == 2'b10 ##1
        $rose(busy) ##[0:$] done
    );

    // C6: back-to-back transactions
    COV_B2B: cover property (@(posedge clk) disable iff (!rst_n)
        done ##1 cmd_valid
    );

`endif

endmodule
