// Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
//
// High-function display path:
//   raster timing (820x508 total, 640x480 active, 25 MHz pel clock, the
//   PGC's native 30.49 kHz / 60.0 Hz) -> line prefetch from SRAM into a
//   two-line buffer -> 256 x 12-bit look-up table -> 6/7/6-bit VGA DAC.
//
// Framebuffer layout in SRAM: line * 640 + x (the CPU's 1KB-per-line window
// is compacted by pgc_core).
//
// TODO: the real PGC derives its timing from a 16 x 8 "state length memory"
// written by the 8088 (0x10000-0x1001F). The values are captured in pgc_core
// and passed in as 'stateparam', but this version still uses fixed timing.
//
// This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
// International License, like the rest of the Graphics Gremlin.
//
`default_nettype none
module pgc_video #(
    // Defaults follow the firmware's state length values as decoded from the
    // processor card (horizontal unit = 4 pels, each state N+1 units; vertical
    // states N lines): active 640 | front 12 | sync 96 | back 72 = 820 pels,
    // active 480 | front 2 | sync 2 | back 24 = 508 lines. Which states are
    // sync is set by an FPLA (U32) whose contents are unknown: LIKELY.
    parameter H_TOTAL   = 820,
    parameter H_ACTIVE  = 640,
    parameter H_SYNC_ON = 652,
    parameter H_SYNC_OFF = 748,
    parameter V_TOTAL   = 508,
    parameter V_ACTIVE  = 480,
    parameter V_SYNC_ON = 482,
    parameter V_SYNC_OFF = 484,
    parameter HSYNC_POL = 1'b0,     // 0 = active low
    parameter VSYNC_POL = 1'b0
) (
    input clk,
    input reset,

    input [127:0] stateparam,       // 16 x 8 state length memory (unused yet)
    input display_enable,           // 0 = blank output (e.g. emulator mode)
    input cpu_blank_n,              // control register bit 0: 0 = CPU owns LUT

    // SRAM read port (port 2 of pgc_sram)
    output req,
    output [18:0] addr,
    output urgent,
    input gnt,
    input rvalid,
    input [7:0] rdata,

    // LUT access from the 8088
    input lut_we,
    input lut_odd,                  // 0: even byte (R,G nibbles) 1: odd byte (B)
    input [7:0] lut_index,
    input [7:0] lut_wdata,
    input lut_re,
    output [7:0] lut_rdata,

    // Video out
    output reg hsync,
    output reg vsync,
    output reg [5:0] red,
    output reg [6:0] green,
    output reg [5:0] blue,
    // Same pixel as 4-bit R,G,B plus data enable (for the HDMI board's TFP410)
    output reg [3:0] pix_r,
    output reg [3:0] pix_g,
    output reg [3:0] pix_b,
    output reg pix_de,

    // Status
    output reg vblank_start,        // one-cycle pulse at the start of vblank
    output in_hsync,
    output in_vsync,
    output in_vblank,
    output disp_active,
    output h_inactive               // horizontal display inactive (3DA bit 0)
);

    reg [9:0] h = 10'd0;
    reg [9:0] v = 10'd0;

    wire h_end = (h == H_TOTAL - 1);
    wire v_end = (v == V_TOTAL - 1);

    always @(posedge clk) begin
        vblank_start <= 1'b0;
        if (reset) begin
            h <= 10'd0;
            v <= 10'd0;
        end else begin
            if (h_end) begin
                h <= 10'd0;
                if (v_end)
                    v <= 10'd0;
                else
                    v <= v + 10'd1;
                if (v == V_ACTIVE - 1)
                    vblank_start <= 1'b1;
            end else begin
                h <= h + 10'd1;
            end
        end
    end

    assign in_hsync = (h >= H_SYNC_ON) && (h < H_SYNC_OFF);
    assign in_vsync = (v >= V_SYNC_ON) && (v < V_SYNC_OFF);
    assign in_vblank = (v >= V_ACTIVE);
    assign disp_active = (h < H_ACTIVE) && (v < V_ACTIVE);
    assign h_inactive = (h >= H_ACTIVE);

    // ------------------------------------------------------------------
    // Line prefetch: during line n, fetch line n+1 (line 0 during the last
    // line of the frame) into the other half of the line buffer.
    // ------------------------------------------------------------------
    wire [9:0] fetch_line = v_end ? 10'd0 : (v + 10'd1);
    wire fetch_this_line = (fetch_line < V_ACTIVE);

    reg [9:0] fx = 10'd0;           // next x to request
    reg [9:0] wx = 10'd0;           // next x to write into the buffer

    // fetch_line * 640 = (fetch_line << 9) + (fetch_line << 7)
    wire [18:0] fetch_base = {fetch_line, 9'd0} + {2'd0, fetch_line, 7'd0};

    // Stop issuing 3 pels before the end of the line so that every read
    // returns (rvalid is 2 cycles after the grant) before the line changes.
    assign req = fetch_this_line && (fx < 10'd640) && (h < H_TOTAL - 3);
    assign addr = fetch_base + {9'd0, fx};

    // Ramp: by pel h of the line we want at least h*25/32 (~h*640/820)
    // bytes requested, so the whole line is in by the end of the line.
    wire [14:0] h25 = {h, 4'b0} + {1'b0, h, 3'b0} + {5'b0, h};
    wire [9:0] target = h25[14:5];
    assign urgent = (fx <= target + 10'd8);

    always @(posedge clk) begin
        if (reset || h_end) begin
            fx <= 10'd0;
            wx <= 10'd0;
        end else begin
            if (gnt)
                fx <= fx + 10'd1;
            if (rvalid)
                wx <= wx + 10'd1;
        end
    end

    // Two-line buffer: 2 x 1024 x 8 (640 used per line)
    wire [7:0] lb_q;
    pgc_sdpram #(.AW(11), .DW(8)) linebuf (
        .clk(clk),
        .we(rvalid),
        .waddr({fetch_line[0], wx}),
        .wdata(rdata),
        .re(1'b1),
        .raddr({v[0], h}),
        .rdata(lb_q)
    );

    // ------------------------------------------------------------------
    // LUT: two 256 x 8 RAMs (R/G nibbles and B nibble).
    // The 8088 writes words to 0x30000 + 2*index: even byte = R<<4|G,
    // odd byte = B (low nibble). Reads borrow the pixel read port.
    // ------------------------------------------------------------------
    wire [7:0] lut_rg_q, lut_b_q;
    wire [7:0] pel = lb_q;
    wire [7:0] lut_raddr = lut_re ? lut_index : pel;

    pgc_sdpram #(.AW(8), .DW(8)) lut_rg (
        .clk(clk), .we(lut_we & ~lut_odd), .waddr(lut_index), .wdata(lut_wdata),
        .re(1'b1), .raddr(lut_raddr), .rdata(lut_rg_q));
    pgc_sdpram #(.AW(8), .DW(8)) lut_b (
        .clk(clk), .we(lut_we & lut_odd), .waddr(lut_index), .wdata(lut_wdata),
        .re(1'b1), .raddr(lut_raddr), .rdata(lut_b_q));

    reg lut_re_q = 1'b0;
    reg lut_odd_q = 1'b0;
    always @(posedge clk) begin
        lut_re_q <= lut_re;
        lut_odd_q <= lut_odd;
    end
    assign lut_rdata = lut_odd_q ? {4'hF, lut_b_q[3:0]} : lut_rg_q;

    // ------------------------------------------------------------------
    // Output pipeline: h,v -> line buffer (1) -> LUT (2) -> DAC regs (3)
    // ------------------------------------------------------------------
    reg [2:0] act_d, hs_d, vs_d;
    always @(posedge clk) begin
        act_d <= {act_d[1:0], disp_active & display_enable & cpu_blank_n};
        hs_d <= {hs_d[1:0], in_hsync};
        vs_d <= {vs_d[1:0], in_vsync};

        hsync <= hs_d[1] ^ ~HSYNC_POL;
        vsync <= vs_d[1] ^ ~VSYNC_POL;
        pix_de <= act_d[1];
        if (act_d[1]) begin
            red   <= {lut_rg_q[7:4], lut_rg_q[7:6]};
            green <= {lut_rg_q[3:0], lut_rg_q[3:1]};
            blue  <= {lut_b_q[3:0],  lut_b_q[3:2]};
            pix_r <= lut_rg_q[7:4];
            pix_g <= lut_rg_q[3:0];
            pix_b <= lut_b_q[3:0];
        end else begin
            red   <= 6'd0;
            green <= 7'd0;
            blue  <= 6'd0;
            pix_r <= 4'd0;
            pix_g <= 4'd0;
            pix_b <= 4'd0;
        end
    end

    wire _unused = &{1'b0, stateparam, lut_re_q, h25[4:0]};

endmodule
