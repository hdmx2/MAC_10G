`timescale 1ns / 1ps
//===========================================================================
// Module:     stats_collector
// WBS:        WBS-4-C.5
// Phase:      REFACTOR — GREEN + SVA assertions + cover properties
// Description: PCS/PMA statistics collector with 8 counters and atomic
//              shadow-latch on CSR read. Counters free-run; shadow registers
//              capture a consistent snapshot on any CSR read.
//===========================================================================
module stats_collector (
    input  logic         clk,
    input  logic         rst_n,

    input  logic         rx_block_valid,
    input  logic         rx_block_invalid,
    input  logic         hi_ber_event,
    input  logic         lock_loss_event,
    input  logic         reset_event,
    input  logic         link_up,
    input  logic [5:0]   rx_block_bytes,

    input  logic         csr_wr_en,
    input  logic         csr_rd_en,
    input  logic [31:0]  csr_addr,
    input  logic [31:0]  csr_wr_data,
    output logic [31:0]  csr_rd_data,
    // MI-058-C5 / P1-031: 读有效脉冲 (供 stats_cdc_bridge 握手, 1 周期延迟)
    //   capture_req 当周期捕获影子, 下一周期 csr_rd_valid_o=1 且 csr_rd_data 稳定
    output logic         csr_rd_valid_o
);

    //===================================================================
    // Live counters (free-running)
    //===================================================================
    logic [63:0] rx_block_cnt, rx_valid_block_cnt, rx_invalid_block_cnt;
    logic [63:0] hi_ber_cnt, lock_loss_cnt, link_up_duration;
    logic [63:0] rx_total_bytes;
    logic [31:0] reset_cnt;

    //===================================================================
    // Shadow registers (captured on CSR read)
    //===================================================================
    logic [63:0] sh_rx_block, sh_rx_valid, sh_rx_invalid;
    logic [63:0] sh_hi_ber, sh_lock_loss, sh_link_up_dur;
    logic [63:0] sh_rx_bytes;
    logic [31:0] sh_reset_cnt;

    //===================================================================
    // Edge detection on event pulses
    //===================================================================
    logic valid_d1, invalid_d1, hi_ber_d1, lock_loss_d1, reset_d1;

    wire valid_rise    = rx_block_valid    & ~valid_d1;
    wire invalid_rise  = rx_block_invalid  & ~invalid_d1;
    wire hi_ber_rise   = hi_ber_event      & ~hi_ber_d1;
    wire lock_loss_rise = lock_loss_event  & ~lock_loss_d1;
    wire reset_rise    = reset_event       & ~reset_d1;

    //===================================================================
    // Address decode
    //===================================================================
    localparam ADDR_RX_BLOCK_CNT_LO   = 32'h00;
    localparam ADDR_RX_VALID_CNT_LO   = 32'h08;
    localparam ADDR_RX_INVALID_CNT_LO = 32'h10;
    localparam ADDR_HI_BER_CNT_LO     = 32'h18;
    localparam ADDR_LOCK_LOSS_CNT_LO  = 32'h20;
    localparam ADDR_RESET_CNT         = 32'h28;
    localparam ADDR_LINK_UP_DUR_LO    = 32'h2C;
    localparam ADDR_RX_BYTES_LO       = 32'h34;

    // capture triggers on any read to counter range (0x00-0x3B, 64B window)
    wire capture_req = csr_rd_en && (csr_addr[31:6] == 26'h0) && (csr_addr[5:0] < 6'h3C);

    //===================================================================
    // CSR read mux (combinational)
    //===================================================================
    always_comb begin
        csr_rd_data = 32'h0;
        case (csr_addr[5:0])
            // rx_block_cnt
            6'h00: csr_rd_data = sh_rx_block[31:0];
            6'h04: csr_rd_data = sh_rx_block[63:32];
            // rx_valid_block_cnt
            6'h08: csr_rd_data = sh_rx_valid[31:0];
            6'h0C: csr_rd_data = sh_rx_valid[63:32];
            // rx_invalid_block_cnt
            6'h10: csr_rd_data = sh_rx_invalid[31:0];
            6'h14: csr_rd_data = sh_rx_invalid[63:32];
            // hi_ber_cnt
            6'h18: csr_rd_data = sh_hi_ber[31:0];
            6'h1C: csr_rd_data = sh_hi_ber[63:32];
            // lock_loss_cnt
            6'h20: csr_rd_data = sh_lock_loss[31:0];
            6'h24: csr_rd_data = sh_lock_loss[63:32];
            // reset_cnt
            6'h28: csr_rd_data = {32'h0, sh_reset_cnt};
            // link_up_duration
            6'h2C: csr_rd_data = sh_link_up_dur[31:0];
            6'h30: csr_rd_data = sh_link_up_dur[63:32];
            // rx_total_bytes
            6'h34: csr_rd_data = sh_rx_bytes[31:0];
            6'h38: csr_rd_data = sh_rx_bytes[63:32];
            default: csr_rd_data = 32'h0;
        endcase
    end

    //===================================================================
    // MI-058-C5 / P1-031: 读有效延迟寄存器 (capture_req 后 1 周期置位)
    //===================================================================
    logic capture_d1;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            capture_d1 <= 1'b0;
        else
            capture_d1 <= capture_req;
    end
    assign csr_rd_valid_o = capture_d1;

    //===================================================================
    // Main sequential logic
    //===================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_block_cnt         <= 64'h0;
            rx_valid_block_cnt   <= 64'h0;
            rx_invalid_block_cnt <= 64'h0;
            hi_ber_cnt           <= 64'h0;
            lock_loss_cnt        <= 64'h0;
            reset_cnt            <= 32'h0;
            link_up_duration     <= 64'h0;
            rx_total_bytes       <= 64'h0;

            sh_rx_block     <= 64'h0;
            sh_rx_valid     <= 64'h0;
            sh_rx_invalid   <= 64'h0;
            sh_hi_ber       <= 64'h0;
            sh_lock_loss    <= 64'h0;
            sh_reset_cnt    <= 32'h0;
            sh_link_up_dur  <= 64'h0;
            sh_rx_bytes     <= 64'h0;

            {valid_d1, invalid_d1, hi_ber_d1, lock_loss_d1, reset_d1} <= '0;
        end else begin
            // --- Update delayed signals for edge detection ---
            valid_d1      <= rx_block_valid;
            invalid_d1    <= rx_block_invalid;
            hi_ber_d1     <= hi_ber_event;
            lock_loss_d1  <= lock_loss_event;
            reset_d1      <= reset_event;

            // --- Atomic shadow capture (on any counter-region read) ---
            if (capture_req) begin
                sh_rx_block     <= rx_block_cnt;
                sh_rx_valid     <= rx_valid_block_cnt;
                sh_rx_invalid   <= rx_invalid_block_cnt;
                sh_hi_ber       <= hi_ber_cnt;
                sh_lock_loss    <= lock_loss_cnt;
                sh_reset_cnt    <= reset_cnt;
                sh_link_up_dur  <= link_up_duration;
                sh_rx_bytes     <= rx_total_bytes;
            end

            // --- Accumulate counters ---
            // rx_block_cnt: increments on any valid OR invalid block
            if (valid_rise || invalid_rise)
                rx_block_cnt <= rx_block_cnt + 1;

            if (valid_rise) begin
                rx_valid_block_cnt <= rx_valid_block_cnt + 1;
                rx_total_bytes     <= rx_total_bytes + {58'h0, rx_block_bytes};
            end

            if (invalid_rise)
                rx_invalid_block_cnt <= rx_invalid_block_cnt + 1;

            if (hi_ber_rise)
                hi_ber_cnt <= hi_ber_cnt + 1;

            if (lock_loss_rise)
                lock_loss_cnt <= lock_loss_cnt + 1;

            if (reset_rise)
                reset_cnt <= reset_cnt + 1;

            // link_up_duration: increments every clock when link_up=1
            if (link_up)
                link_up_duration <= link_up_duration + 1;
        end
    end

`ifdef XSIM
    //==========================================================================
    // SVA Assertions & Cover
    //==========================================================================

    // 1. All counters and shadows cleared during/after reset
    ASRT_RESET_CLEARS: assert property (@(posedge clk)
        !rst_n |-> (rx_block_cnt == '0) && (rx_valid_block_cnt == '0) &&
                   (rx_invalid_block_cnt == '0) && (hi_ber_cnt == '0) &&
                   (lock_loss_cnt == '0) && (reset_cnt == '0) &&
                   (link_up_duration == '0) && (rx_total_bytes == '0)
    ) else $error("counters not zero during reset");

    // 2. Shadow registers cleared during reset
    ASRT_SHADOW_RESET_CLEAR: assert property (@(posedge clk)
        !rst_n |-> (sh_rx_block == '0) && (sh_rx_valid == '0) &&
                   (sh_rx_invalid == '0) && (sh_hi_ber == '0) &&
                   (sh_lock_loss == '0) && (sh_reset_cnt == '0) &&
                   (sh_link_up_dur == '0) && (sh_rx_bytes == '0)
    ) else $error("shadow regs not zero during reset");

    // 3. rx_block_cnt increments strictly on valid_rise OR invalid_rise
    ASRT_BLOCK_CNT_INC: assert property (@(posedge clk) disable iff (!rst_n)
        !valid_rise && !invalid_rise |=> $stable(rx_block_cnt)
    ) else $error("rx_block_cnt changed without valid/invalid rise");

    // 4. rx_valid_block_cnt increments only on valid_rise
    ASRT_VALID_CNT_INC: assert property (@(posedge clk) disable iff (!rst_n)
        !valid_rise |=> $stable(rx_valid_block_cnt)
    ) else $error("rx_valid_block_cnt changed without valid_rise");

    // 5. rx_total_bytes only changes on valid_rise
    ASRT_BYTES_INC: assert property (@(posedge clk) disable iff (!rst_n)
        !valid_rise |=> $stable(rx_total_bytes)
    ) else $error("rx_total_bytes changed without valid_rise");

    // 6. hi_ber_cnt increments only on hi_ber_rise
    ASRT_HIBER_INC: assert property (@(posedge clk) disable iff (!rst_n)
        !hi_ber_rise |=> $stable(hi_ber_cnt)
    ) else $error("hi_ber_cnt changed without hi_ber_rise");

    // 7. lock_loss_cnt increments only on lock_loss_rise
    ASRT_LOCKLOSS_INC: assert property (@(posedge clk) disable iff (!rst_n)
        !lock_loss_rise |=> $stable(lock_loss_cnt)
    ) else $error("lock_loss_cnt changed without lock_loss_rise");

    // 8. reset_cnt increments only on reset_rise
    ASRT_RESETCNT_INC: assert property (@(posedge clk) disable iff (!rst_n)
        !reset_rise |=> $stable(reset_cnt)
    ) else $error("reset_cnt changed without reset_rise");

    // 9. link_up_duration stable when link_up deasserts
    ASRT_LINKUP_INC: assert property (@(posedge clk) disable iff (!rst_n)
        $fell(link_up) |=> $stable(link_up_duration)
    ) else $error("link_up_duration changed after link_up fell");

    // 10. Shadow capture on read — atomic snapshot consistency
    //     On the cycle after a capture_req, shadows match live counters
    property p_shadow_consistent;
        @(posedge clk) disable iff (!rst_n)
        capture_req |=>
        (sh_rx_block     == $past(rx_block_cnt))     &&
        (sh_rx_valid     == $past(rx_valid_block_cnt)) &&
        (sh_rx_invalid   == $past(rx_invalid_block_cnt)) &&
        (sh_hi_ber       == $past(hi_ber_cnt))       &&
        (sh_lock_loss    == $past(lock_loss_cnt))    &&
        (sh_reset_cnt    == $past(reset_cnt))        &&
        (sh_link_up_dur  == $past(link_up_duration)) &&
        (sh_rx_bytes     == $past(rx_total_bytes));
    endproperty

    ASRT_SHADOW_CONSISTENT: assert property (p_shadow_consistent)
    else $error("shadow registers inconsistent with live counters");

    // --- Cover Properties ---

    // C1: rx_block_cnt increments (valid block)
    COV_VALID_BLOCK: cover property (@(posedge clk) disable iff (!rst_n)
        valid_rise
    );

    // C2: rx_block_cnt increments (invalid block)
    COV_INVALID_BLOCK: cover property (@(posedge clk) disable iff (!rst_n)
        invalid_rise
    );

    // C3: hi_ber event
    COV_HI_BER: cover property (@(posedge clk) disable iff (!rst_n)
        hi_ber_rise
    );

    // C4: lock_loss event
    COV_LOCK_LOSS: cover property (@(posedge clk) disable iff (!rst_n)
        lock_loss_rise
    );

    // C5: reset event
    COV_RESET_EVENT: cover property (@(posedge clk) disable iff (!rst_n)
        reset_rise
    );

    // C6: link_up_duration running
    COV_LINK_UP_DUR: cover property (@(posedge clk) disable iff (!rst_n)
        link_up_duration > 10
    );

    // C7: shadow capture on CSR read
    COV_SHADOW_CAPTURE: cover property (@(posedge clk) disable iff (!rst_n)
        capture_req
    );

    // C8: Multiple event types in same cycle
    COV_MULTI_EVENT: cover property (@(posedge clk) disable iff (!rst_n)
        valid_rise && hi_ber_rise
    );

`endif

endmodule
