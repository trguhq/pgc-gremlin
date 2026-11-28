// Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
//
// Display path. Two pel sources share the 256 x 12-bit look-up table, as on
// the real card where the memory card and the emulator card share the PEL
// bus:
//
//   high-function: line prefetch of display memory (line * 640 + x in SRAM)
//                  into a two-line buffer, one byte per pel;
//   CGA emulator : line prefetch of character/attribute (or graphics) words
//                  from the emulator RAM into a small buffer, then the 8x16
//                  character ROM, attribute, cursor and blink logic, or the
//                  graphics bit-pair shifter, producing the same PEL values
//                  as the emulator card (U34/U37):
//                    text     : {0, ~colour[3:0], x, x, x}
//                    graphics : {1, 1, 1, 1, 1, phase, C1, C0}
//                  The firmware loads the LUT so these show CGA colours.
//
// The source is chosen by FUNCTION bit 1 (EM0H): 1 = high-function, 0 =
// emulator (from the firmware: 2Ah/22h in high-function mode, 20h/30h in CGA
// emulation).
//
// Timing: 25 MHz pel clock, 820 pels per line (640 active, sync 652-747).
// The vertical timing follows the "state length memory" written by the 8088
// (processor card U35/U36): vertical states 1-7 at 10010 + 2s are line
// counts; active = states 6, 7, 1, then front porch = state 2, vertical sync
// = state 3, back porch = states 4 and 5. The firmware writes 480 active
// lines in a 508-line frame for high-function mode and 400 (CGA rows)
// centred in the same 508 lines for emulation. The horizontal states are not
// used (their total and active width are the same in both modes).
//
// This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
// International License, like the rest of the Graphics Gremlin.
//
`default_nettype none
module pgc_video #(
    parameter H_TOTAL    = 820,
    parameter H_ACTIVE   = 640,
    parameter H_SYNC_ON  = 652,
    parameter H_SYNC_OFF = 748,
    parameter HSYNC_POL  = 1'b0,     // 0 = active low
    parameter VSYNC_POL  = 1'b0,
    parameter [18:0] ERAM_BASE = 19'h50000
) (
    input clk,
    input reset,

    input [127:0] stateparam,       // 16 x 8 state length memory
    input display_enable,           // 0 = blank output
    input cpu_blank_n,              // control register bit 0: 0 = CPU owns LUT

    // Emulator card registers
    input [5:0] func,               // FUNCTION (34000)
    input [7:0] sa0, sa1, sa2, sa3, // STARTADD words (34001/3/5/7)
    input [7:0] cursor_mask,        // CURSOR (36001)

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

    // ------------------------------------------------------------------
    // Emulator register decode
    // ------------------------------------------------------------------
    wire emu      = ~func[1];       // EM0H = 0: emulator drives the PEL bus
    wire em_gfx   = func[0];        // EM1H: graphics
    wire em_intenh = func[3];       // attribute bit 7 = background intensity
    wire em_charl = func[4];        // blink phase: hide chars with attr bit 7
    wire em_80    = func[5] & ~func[0];   // EM2H: 80-column text
    // Start / cursor byte addresses within the 16KB display half
    wire [13:0] em_start = {sa0[6:1], sa1[7:1], 1'b0};
    wire        em_half  = sa1[0];
    wire [13:0] em_cursor = {sa2[6:1], sa3[7:1], 1'b0};

    // ------------------------------------------------------------------
    // Raster timing
    // ------------------------------------------------------------------
    reg [9:0] h = 10'd0;
    reg [9:0] v = 10'd0;            // line within the frame (0 = first active line)

    // Vertical sequencer. The frame is the cycle of vertical states
    // 6, 7, 1 (displayed lines), 2, 3 (sync), 4, 5. Like the PGC's
    // sequencer, each state's length (in lines) is read from the state
    // length memory when that state begins, so a new table takes effect
    // state by state. (IBM's diagnostic loads timing tables and counts the
    // lines between two vertical interrupts right afterwards; latching the
    // whole table at frame start gives a short first frame and fails it.)
    // A length of 0 (registers not written yet) uses the firmware's
    // high-function value.
    reg [2:0] vstate = 3'd6;
    reg [7:0] vcnt = 8'd160;        // lines left in this state, this one included

    function [7:0] vlen(input [2:0] st);
        reg [7:0] r, d;
        begin
            r = stateparam[(8 + st) * 8 +: 8];
            case (st)
                3'd2, 3'd3: d = 8'd2;
                3'd4, 3'd5: d = 8'd12;
                default:    d = 8'd160;
            endcase
            vlen = (r != 8'd0) ? r : d;
        end
    endfunction

    wire [2:0] vnext = (vstate == 3'd7) ? 3'd1 : vstate + 3'd1;
    wire st_last = (vcnt == 8'd1);
    wire v_shown = (vstate == 3'd6) || (vstate == 3'd7) || (vstate == 3'd1);
    wire h_end = (h == H_TOTAL - 1);
    wire v_end = (vstate == 3'd5) && st_last;     // last line of the frame
    // Is the next line a displayed one?
    wire next_shown = v_end || (vstate == 3'd6) || (vstate == 3'd7) ||
                      ((vstate == 3'd1) && !st_last);

    always @(posedge clk) begin
        vblank_start <= 1'b0;
        if (reset) begin
            h <= 10'd0;
            v <= 10'd0;
            vstate <= 3'd6;
            vcnt <= vlen(3'd6);
        end else begin
            if (h_end) begin
                h <= 10'd0;
                v <= v_end ? 10'd0 : v + 10'd1;
                if (st_last) begin
                    vstate <= vnext;
                    vcnt <= vlen(vnext);
                end else begin
                    vcnt <= vcnt - 8'd1;
                end
                if ((vstate == 3'd1) && st_last)
                    vblank_start <= 1'b1;
            end else begin
                h <= h + 10'd1;
            end
        end
    end

    assign in_hsync = (h >= H_SYNC_ON) && (h < H_SYNC_OFF);
    assign in_vsync = (vstate == 3'd3);
    assign in_vblank = !v_shown;
    assign disp_active = (h < H_ACTIVE) && v_shown;
    assign h_inactive = (h >= H_ACTIVE);

    // ------------------------------------------------------------------
    // Line prefetch: during line n, fetch line n+1 (line 0 during the last
    // line of the frame) into the other half of the buffer. Requests stop
    // 3 pels before the end of the line so every read (rvalid comes 2 cycles
    // after the grant) lands before the line changes.
    // ------------------------------------------------------------------
    wire [9:0] fetch_line = v_end ? 10'd0 : (v + 10'd1);
    wire fetch_this_line = next_shown && (fetch_line < 10'd512);
    wire fetch_window = fetch_this_line && (h < H_TOTAL - 3);

    // High-function: 640 bytes per line ------------------------------------
    reg [9:0] fx = 10'd0;           // next x to request
    reg [9:0] wx = 10'd0;           // next x to write into the buffer
    wire [18:0] hf_base = {fetch_line, 9'd0} + {2'd0, fetch_line, 7'd0};   // * 640
    wire hf_req = fetch_window && (fx < 10'd640);
    wire [18:0] hf_addr = hf_base + {9'd0, fx};
    // Ramp: by pel h at least h*25/32 (~h*640/820) bytes requested
    wire [14:0] h25 = {h, 4'b0} + {1'b0, h, 3'b0} + {5'b0, h};
    wire hf_urgent = (fx <= h25[14:5] + 10'd8);

    // Emulator: 40 or 80 words (2 bytes each) per line ---------------------
    reg [7:0] ej = 8'd0;            // next byte to request
    reg [7:0] ew = 8'd0;            // next byte returned
    reg [7:0] e_lo;                 // even byte waiting for its odd partner
    wire [7:0] e_nbytes = em_80 ? 8'd160 : 8'd80;
    // Byte offset of the line start: text row * (2 * columns), graphics
    // (CGA line / 2) * 80 with the CGA odd/even bank in address bit 13.
    wire [5:0] e_row = fetch_line[9:4];
    wire [6:0] e_l2 = fetch_line[8:2];
    wire e_bank = fetch_line[1];
    wire [13:0] e_line_off = em_gfx ? ({1'b0, e_l2, 6'd0} + {3'd0, e_l2, 4'd0}) :
                             em_80  ? ({1'b0, e_row, 7'd0} + {3'd0, e_row, 5'd0}) :
                                      ({2'd0, e_row, 6'd0} + {4'd0, e_row, 4'd0});
    function [13:0] e_byte(input [7:0] j);
        reg [13:0] s;
        begin
            s = em_start + e_line_off + {6'd0, j};
            e_byte = em_gfx ? {e_bank, s[12:0]} : s;
        end
    endfunction
    wire [13:0] e_req_byte = e_byte(ej);
    wire [13:0] e_ret_byte = e_byte(ew);
    wire e_req = fetch_window && (ej < e_nbytes);

    // Port 2 is shared: the emulator fetch replaces the high-function fetch
    assign req = emu ? e_req : hf_req;
    assign addr = emu ? (ERAM_BASE + {4'd0, em_half, e_req_byte}) : hf_addr;
    assign urgent = emu ? 1'b1 : hf_urgent;

    // Cursor position found during the fetch, per buffer half
    reg [1:0] cur_hit = 2'b00;
    reg [6:0] cur_k0 = 7'd0, cur_k1 = 7'd0;

    always @(posedge clk) begin
        if (reset || h_end) begin
            fx <= 10'd0;
            wx <= 10'd0;
            ej <= 8'd0;
            ew <= 8'd0;
            // During line v+1 the fetch fills half (v+2)[0] = v[0]: clear it
            if (h_end)
                cur_hit[v[0]] <= 1'b0;
        end else begin
            if (gnt) begin
                fx <= fx + 10'd1;
                ej <= ej + 8'd1;
            end
            if (rvalid) begin
                wx <= wx + 10'd1;
                ew <= ew + 8'd1;
                if (!ew[0]) begin
                    e_lo <= rdata;
                    if (emu && !em_gfx && e_ret_byte == em_cursor) begin
                        cur_hit[fetch_line[0]] <= 1'b1;
                        if (fetch_line[0]) cur_k1 <= ew[7:1];
                        else cur_k0 <= ew[7:1];
                    end
                end
            end
        end
    end

    // High-function line buffer: 2 x 1024 x 8 (640 used per line)
    wire [7:0] lb_q;
    pgc_sdpram #(.AW(11), .DW(8)) linebuf (
        .clk(clk),
        .we(rvalid & ~emu),
        .waddr({fetch_line[0], wx}),
        .wdata(rdata),
        .re(1'b1),
        .raddr({v[0], h}),
        .rdata(lb_q)
    );

    // Emulator line buffer: 2 x 128 words of {odd byte, even byte}
    wire [6:0] e_disp_k = em_80 ? h[9:3] : {1'b0, h[9:4]};
    wire [15:0] eb_q;
    pgc_sdpram #(.AW(8), .DW(16)) emubuf (
        .clk(clk),
        .we(rvalid & emu & ew[0]),
        .waddr({fetch_line[0], ew[7:1]}),
        .wdata({rdata, e_lo}),
        .re(1'b1),
        .raddr({v[0], e_disp_k}),
        .rdata(eb_q)
    );

    // Character generator, 256 characters x 16 lines (U25, loaded at build
    // time from pgc_font.hex; see pgc_mkfont.py)
    wire [3:0] e_ra = v[3:0];
    wire [7:0] font_q;
    pgc_fontrom font (
        .clk(clk),
        .addr({eb_q[7:0], e_ra}),
        .rdata(font_q)
    );

    // ------------------------------------------------------------------
    // Emulator pel pipeline
    //   t0: buffer read      t1: font read     t2: pel computed -> t3
    // ------------------------------------------------------------------
    reg [9:0] h1, h2;
    reg [15:0] ew1;
    reg [6:0] k1;
    reg cur1;
    reg [7:0] emu_pel;
    wire cur_hit_now = cur_hit[v[0]];
    wire [6:0] cur_k_now = v[0] ? cur_k1 : cur_k0;
    always @(posedge clk) begin
        // t1
        h1 <= h;
        k1 <= e_disp_k;
        // t2
        h2 <= h1;
        ew1 <= eb_q;
        cur1 <= cur_hit_now && (k1 == cur_k_now) && cursor_mask[e_ra[3:1]];
    end

    wire [2:0] dot_i = em_80 ? h2[2:0] : h2[3:1];
    wire dot = font_q[3'd7 - dot_i];
    wire [7:0] attr = ew1[15:8];
    wire char_en = ~(em_charl & attr[7]);
    wire fore = cur1 | (char_en & dot);
    wire [3:0] colour = fore ? attr[3:0] : {attr[7] & em_intenh, attr[6:4]};
    wire [7:0] gbyte = h2[3] ? ew1[15:8] : ew1[7:0];
    wire [1:0] gpair = h2[2:1];
    wire gc1 = gbyte[3'd7 - {gpair, 1'b0}];
    wire gc0 = gbyte[3'd6 - {gpair, 1'b0}];
    always @(posedge clk)
        emu_pel <= em_gfx ? {5'b11111, h2[0], gc1, gc0} : {1'b0, ~colour, 3'b000};

    // High-function pel delayed to the same stage
    reg [7:0] hf_pel1, hf_pel2;
    always @(posedge clk) begin
        hf_pel1 <= lb_q;
        hf_pel2 <= hf_pel1;
    end

    wire [7:0] pel = emu ? emu_pel : hf_pel2;

    // ------------------------------------------------------------------
    // LUT: two 256 x 8 RAMs (R/G nibbles and B nibble).
    // The 8088 writes words to 0x30000 + 2*index: even byte = R<<4|G,
    // odd byte = B (low nibble). Reads borrow the pel read port.
    // ------------------------------------------------------------------
    wire [7:0] lut_rg_q, lut_b_q;
    wire [7:0] lut_raddr = lut_re ? lut_index : pel;

    pgc_sdpram #(.AW(8), .DW(8)) lut_rg (
        .clk(clk), .we(lut_we & ~lut_odd), .waddr(lut_index), .wdata(lut_wdata),
        .re(1'b1), .raddr(lut_raddr), .rdata(lut_rg_q));
    pgc_sdpram #(.AW(8), .DW(8)) lut_b (
        .clk(clk), .we(lut_we & lut_odd), .waddr(lut_index), .wdata(lut_wdata),
        .re(1'b1), .raddr(lut_raddr), .rdata(lut_b_q));

    reg lut_odd_q = 1'b0;
    always @(posedge clk)
        lut_odd_q <= lut_odd;
    assign lut_rdata = lut_odd_q ? {4'hF, lut_b_q[3:0]} : lut_rg_q;

    // ------------------------------------------------------------------
    // Output: h,v (t0) -> pel (t3) -> LUT (t4) -> DAC registers (t5)
    // ------------------------------------------------------------------
    reg [3:0] act_d, hs_d, vs_d;
    always @(posedge clk) begin
        act_d <= {act_d[2:0], disp_active & display_enable & cpu_blank_n};
        hs_d <= {hs_d[2:0], in_hsync};
        vs_d <= {vs_d[2:0], in_vsync};

        hsync <= hs_d[3] ^ ~HSYNC_POL;
        vsync <= vs_d[3] ^ ~VSYNC_POL;
        pix_de <= act_d[3];
        if (act_d[3]) begin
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

    wire _unused = &{1'b0, stateparam[71:0], h25[4:0], h1, sa2[0], sa2[7], sa0[0], sa0[7],
                     sa3[0], e_line_off[13], wx[9:0]};

endmodule
