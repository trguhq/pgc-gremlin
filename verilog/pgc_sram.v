// Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
//
// External SRAM (IS61WV5128, 512Kx8, 10ns) arbiter and pin sequencer.
//
// Ports (index): 0 = flash loader, 1 = ISA host, 2 = video fetch, 3 = CPU.
// Protocol per port: hold req with addr/we/wdata stable; the access is
// accepted in a cycle where gnt[i] is high (gnt is combinational, so a port
// can present its next access in the following cycle). Read data comes
// back with rvalid[i] two cycles after the granting cycle.
//
// Priority: loader > host > video (when urgent) > CPU > video.
//
// Pin timing at 25 MHz (40 ns cycle):
//   read : address driven for one cycle, data captured at the next edge
//          (accesses can be issued back to back).
//   write: two cycles. WE# falls half a cycle after the address is driven and
//          rises together with the next address change, like the original
//          Gremlin MDA/CGA SRAM interface. Data is driven while WE# is low.
//
// This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
// International License, like the rest of the Graphics Gremlin.
//
`default_nettype none
module pgc_sram(
    input clk,
    input reset,

    input  [3:0]  req,
    input  [3:0]  we,
    input  [18:0] addr0, addr1, addr2, addr3,
    input  [7:0]  wdata0, wdata1, wdata2, wdata3,
    input         video_urgent,
    output [3:0]  gnt,
    output reg [3:0] rvalid,
    output reg [7:0] rdata,

    // SRAM pins (tristate handled at top level)
    output reg [18:0] ram_a,
    input  [7:0]  ram_din,
    output reg [7:0] ram_dout,
    output ram_doe,
    output ram_we_l
);

    localparam S_IDLE = 2'd0;
    localparam S_RD   = 2'd1;
    localparam S_W1   = 2'd2;
    localparam S_W2   = 2'd3;

    reg [1:0] st = S_IDLE;
    reg [1:0] cur = 2'd0;       // port owning the access in flight
    reg we_neg = 1'b0;          // write strobe, re-timed to the falling edge

    // A new access may start at the end of an idle cycle, the read cycle
    // or the final write cycle.
    wire can_issue = (st != S_W1);

    // Priority encoder
    reg [3:0] pick;
    always @(*) begin
        pick = 4'b0000;
        if (can_issue) begin
            if (req[0])                       pick = 4'b0001;
            else if (req[1])                  pick = 4'b0010;
            else if (req[2] & video_urgent)   pick = 4'b0100;
            else if (req[3])                  pick = 4'b1000;
            else if (req[2])                  pick = 4'b0100;
        end
    end
    assign gnt = pick;

    wire [1:0] pick_idx = pick[3] ? 2'd3 : pick[2] ? 2'd2 : pick[1] ? 2'd1 : 2'd0;
    reg [18:0] pick_addr;
    reg [7:0]  pick_wdata;
    always @(*) begin
        case (pick_idx)
            2'd0: begin pick_addr = addr0; pick_wdata = wdata0; end
            2'd1: begin pick_addr = addr1; pick_wdata = wdata1; end
            2'd2: begin pick_addr = addr2; pick_wdata = wdata2; end
            default: begin pick_addr = addr3; pick_wdata = wdata3; end
        endcase
    end

    always @(posedge clk) begin
        rvalid <= 4'b0000;
        if (reset) begin
            st <= S_IDLE;
        end else begin
            // Complete the read in flight
            if (st == S_RD) begin
                rdata <= ram_din;
                rvalid[cur] <= 1'b1;
            end
            // Sequence
            if (pick != 4'b0000) begin
                ram_a <= pick_addr;
                cur <= pick_idx;
                if (we[pick_idx]) begin
                    ram_dout <= pick_wdata;
                    st <= S_W1;
                end else begin
                    st <= S_RD;
                end
            end else if (st == S_W1) begin
                st <= S_W2;
            end else begin
                st <= S_IDLE;
            end
        end
    end

    // WE# low from the middle of W1 to the end of W2. we_neg samples
    // "in W1" on the falling edge, so the first half of every W1 (including
    // back-to-back writes) keeps WE# high while the new address settles.
    always @(negedge clk)
        we_neg <= (st == S_W1);

    wire we_active = ((st == S_W1) & we_neg) | (st == S_W2);
    assign ram_we_l = ~we_active;
    assign ram_doe = we_active;

endmodule
