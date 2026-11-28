// Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
//
// CPU wrapper: z8086 soft core (github.com/nand2mario/z8086, Apache-2.0,
// fetched and patched at build time by pgc.mk) plus an adapter that turns
// its 16-bit bus into one or two 8-bit "local bus" transfers, the way the
// real PGC's 8088 sees the world.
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
module pgc_cpu(
    input clk,
    input reset,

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
    reg  c_ready = 1'b0;

    assign dbg_addr = c_addr;

    z8086 cpu (
        .clk(clk),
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

    localparam S_IDLE = 2'd0;
    localparam S_B0   = 2'd1;
    localparam S_B1   = 2'd2;

    reg [1:0] state = S_IDLE;
    reg word_q;
    reg [7:0] hi_wdata;

    always @(posedge clk) begin
        c_ready <= 1'b0;
        int_ack <= 1'b0;
        io_access <= 1'b0;
        if (reset) begin
            state <= S_IDLE;
            lb_req <= 1'b0;
        end else begin
            case (state)
                S_IDLE: begin
                    if (c_inta) begin
                        // Interrupt acknowledge: supply the vector number.
                        c_din <= {8'h00, int_vector};
                        c_ready <= 1'b1;
                        int_ack <= 1'b1;
                    end else if ((c_rd | c_wr) & c_io) begin
                        // The PGC 8088 has no I/O-mapped peripherals.
                        c_din <= 16'hFFFF;
                        c_ready <= 1'b1;
                        io_access <= 1'b1;
                    end else if (c_rd | c_wr) begin
                        lb_req <= 1'b1;
                        lb_addr <= c_addr;
                        lb_wr <= c_wr;
                        lb_wdata <= c_dout[7:0];
                        hi_wdata <= c_dout[15:8];
                        word_q <= c_word;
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
                            c_ready <= 1'b1;
                            state <= S_IDLE;
                        end
                    end
                end
                S_B1: begin
                    if (lb_ack) begin
                        c_din[15:8] <= lb_rdata;
                        lb_req <= 1'b0;
                        c_ready <= 1'b1;
                        state <= S_IDLE;
                    end
                end
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
