// Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
//
// Generic synchronous RAM blocks written so that Yosys infers iCE40
// SB_RAM40_4K block RAMs and Verilator simulates them directly.
//
// This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
// International License, like the rest of the Graphics Gremlin.
//
`default_nettype none

// Single port, registered read (read-before-write).
module pgc_spram #(
    parameter AW = 11,
    parameter DW = 8
) (
    input clk,
    input en,
    input we,
    input [AW-1:0] addr,
    input [DW-1:0] wdata,
    output reg [DW-1:0] rdata
);
    reg [DW-1:0] mem [0:(1<<AW)-1];
`ifndef SYNTHESIS
    integer i;
    initial for (i = 0; i < (1<<AW); i = i + 1) mem[i] = {DW{1'b0}};
`endif
    always @(posedge clk) begin
        if (en) begin
            if (we)
                mem[addr] <= wdata;
            rdata <= mem[addr];
        end
    end
endmodule

// CGA emulator character generator: 4096 x 8 ROM with registered read,
// initialized from pgc_font.hex (made by pgc_mkfont.py in the build
// directory, where Yosys and the simulator run).
module pgc_fontrom (
    input clk,
    input [11:0] addr,
    output reg [7:0] rdata
);
    reg [7:0] mem [0:4095];
    initial $readmemh("pgc_font.hex", mem);
    always @(posedge clk)
        rdata <= mem[addr];
endmodule

// Simple dual port: one write port, one registered read port, same clock.
module pgc_sdpram #(
    parameter AW = 11,
    parameter DW = 8
) (
    input clk,
    input we,
    input [AW-1:0] waddr,
    input [DW-1:0] wdata,
    input re,
    input [AW-1:0] raddr,
    output reg [DW-1:0] rdata
);
    reg [DW-1:0] mem [0:(1<<AW)-1];
`ifndef SYNTHESIS
    integer i;
    initial for (i = 0; i < (1<<AW); i = i + 1) mem[i] = {DW{1'b0}};
`endif
    always @(posedge clk) begin
        if (we)
            mem[waddr] <= wdata;
        if (re)
            rdata <= mem[raddr];
    end
endmodule
