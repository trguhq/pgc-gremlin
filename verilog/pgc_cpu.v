// Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
//
// CPU wrapper: z8086 soft core (github.com/nand2mario/z8086, Apache-2.0,
// fetched and patched at build time by pgc.mk) plus an adapter that turns
// its 16-bit bus into one or two 8-bit "local bus" transfers, the way the
// real PGC's 8088 sees the world.
//
// Speed: the PGC's 8088 runs at 8 MHz (CPUCLK) on an 8-bit bus, and the
// IBM diagnostic measures it (an empty loop must run 2432-2736 times per
// frame). z8086 executes one microcode step per clock and finishes a bus
// cycle as soon as the memory answers, so at 25 MHz it is more than twice
// as fast. The wrapper therefore
//   * runs z8086 on a clock enable at EXACT_MHZ/CLK_MHZ of clk (8.000 MHz
//     from 25 MHz: 8 enables every 25 clocks), and
//   * lets every bus transfer take at least EXACT_T CPU clocks per byte
//     (the 8088's T1-T4), counted from the clock that issued it, so a word
//     takes two 8088 bus cycles. Slower memory simply adds wait states.
//
// Overclocking: while `turbo` is high (DIP switch 2 closed) it uses
// TURBO_MHZ and TURBO_T instead. The default, 25 MHz with no minimum bus
// cycle (TURBO_T = 0: as fast as the memory answers), runs about 2.2 times
// as fast as the original. The input may change at any time; IBM's
// diagnostic then reports the CPU as too fast (timing test, error 0Eh).
//
// Local bus protocol (to pgc_core):
//   lb_req is held high with lb_addr/lb_wr/lb_wdata stable until pgc_core
//   pulses lb_ack for one cycle. For reads, lb_rdata is valid while lb_ack
//   is high. pgc_core must ignore lb_req during the cycle lb_ack is high.
//
// This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
// International License, like the rest of the Graphics Gremlin.
//
`default_nettype none
module pgc_cpu #(
    parameter CLK_MHZ = 25,         // clk frequency in MHz
    parameter EXACT_MHZ = 8,        // the PGC's 8088
    parameter EXACT_T = 4,          // 8088 bus cycle, in CPU clocks
    parameter TURBO_MHZ = 25,       // overclocked (turbo = 1): up to CLK_MHZ
    parameter TURBO_T = 0           //   minimum bus cycle; 0 = memory speed
) (
    input clk,
    input reset,
    input turbo,                    // asynchronous (DIP switch)

    // Local bus master
    output reg lb_req,
    output reg [19:0] lb_addr,
    output reg lb_wr,
    output reg [7:0] lb_wdata,
    input lb_ack,
    input [7:0] lb_rdata,

    // Interrupt: level request, acknowledge pulse, vector supplied on INTA
    input intr,
    input [7:0] int_vector,
    output reg int_ack,

    // 8088 TEST# pin (sampled by the WAIT instruction)
    input test_n,

    // Debug
    output reg io_access,       // pulses on any (unexpected) I/O cycle
    output [19:0] dbg_addr
);

    wire [19:0] c_addr;
    wire [15:0] c_dout;
    reg  [15:0] c_din = 16'h0000;
    wire c_rd, c_wr, c_io, c_word, c_inta;
    wire c_ready;

    assign dbg_addr = c_addr;

    // ------------------------------------------------------------------
    // CPU clock enable: ce_num pulses every CLK_MHZ clocks, evenly spread
    // ------------------------------------------------------------------
    reg [1:0] turbo_s = 2'b00;      // synchronizer
    wire fast = turbo_s[1];
    wire [6:0] ce_num = fast ? TURBO_MHZ : EXACT_MHZ;
    reg [6:0] ce_acc = 7'd0;
    reg ce = 1'b0;
    always @(posedge clk) begin
        turbo_s <= {turbo_s[0], turbo};
        if (ce_acc + ce_num >= CLK_MHZ) begin
            ce_acc <= ce_acc + ce_num - CLK_MHZ;
            ce <= 1'b1;
        end else begin
            ce_acc <= ce_acc + ce_num;
            ce <= 1'b0;
        end
    end

    // CPU clocks after the issuing one before ready may be given: one byte
    // takes T clocks (T1..T4 -> ready seen at the end of clock T-1), a word
    // 2T; 0 when there is no minimum
    function [3:0] min_clocks(input integer t, input word);
        integer n;
        begin
            n = word ? 2 * t - 2 : t - 2;
            min_clocks = (n > 0) ? n : 0;
        end
    endfunction
    wire [3:0] need_b = fast ? min_clocks(TURBO_T, 1'b0) : min_clocks(EXACT_T, 1'b0);
    wire [3:0] need_w = fast ? min_clocks(TURBO_T, 1'b1) : min_clocks(EXACT_T, 1'b1);

    z8086 cpu (
        .clk(clk),
        .ce(ce),
        .reset_n(~reset),
        .addr(c_addr),
        .din(c_din),
        .dout(c_dout),
        .wr(c_wr),
        .rd(c_rd),
        .io(c_io),
        .word(c_word),
        .ready(c_ready),
        .intr(intr),
        .nmi(1'b0),
        .test_n(test_n),
        .inta(c_inta)
    );

    // ------------------------------------------------------------------
    // Bus adapter. z8086 raises rd/wr/inta for one CPU clock and then waits
    // for ready, which it samples at its clock enable. A request is taken
    // in the first clk cycle it is visible; ready is given at the enable
    // that ends CPU clock number `need` after the one that issued it (or
    // later, when the memory is slower).
    // ------------------------------------------------------------------
    localparam S_IDLE = 2'd0;
    localparam S_B0   = 2'd1;
    localparam S_B1   = 2'd2;
    localparam S_DONE = 2'd3;

    reg [1:0] state = S_IDLE;
    reg word_q;
    reg [7:0] hi_wdata;
    reg [3:0] nce;                  // CPU clocks since the request was taken
    reg [3:0] need;

    assign c_ready = ce & (state == S_DONE) & (nce >= need);

    always @(posedge clk) begin
        int_ack <= 1'b0;
        io_access <= 1'b0;
        if (reset) begin
            state <= S_IDLE;
            lb_req <= 1'b0;
        end else begin
            if (state != S_IDLE && ce && nce != 4'hF)
                nce <= nce + 4'd1;
            case (state)
                S_IDLE: begin
                    nce <= 4'd0;
                    if (c_inta) begin
                        // Interrupt acknowledge (two INTA cycles on the 8088)
                        c_din <= {8'h00, int_vector};
                        int_ack <= 1'b1;
                        need <= need_w;
                        state <= S_DONE;
                    end else if ((c_rd | c_wr) & c_io) begin
                        // The PGC 8088 has no I/O-mapped peripherals.
                        c_din <= 16'hFFFF;
                        io_access <= 1'b1;
                        need <= need_b;
                        state <= S_DONE;
                    end else if (c_rd | c_wr) begin
                        lb_req <= 1'b1;
                        lb_addr <= c_addr;
                        lb_wr <= c_wr;
                        lb_wdata <= c_dout[7:0];
                        hi_wdata <= c_dout[15:8];
                        word_q <= c_word;
                        need <= c_word ? need_w : need_b;
                        state <= S_B0;
                    end
                end
                S_B0: begin
                    if (lb_ack) begin
                        c_din[7:0] <= lb_rdata;
                        if (word_q) begin
                            lb_addr <= lb_addr + 20'd1;
                            lb_wdata <= hi_wdata;
                            state <= S_B1;
                        end else begin
                            lb_req <= 1'b0;
                            c_din[15:8] <= 8'h00;
                            state <= S_DONE;
                        end
                    end
                end
                S_B1: begin
                    if (lb_ack) begin
                        c_din[15:8] <= lb_rdata;
                        lb_req <= 1'b0;
                        state <= S_DONE;
                    end
                end
                S_DONE: begin
                    if (c_ready)
                        state <= S_IDLE;
                end
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
