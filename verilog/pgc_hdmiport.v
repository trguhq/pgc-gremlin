// Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
//
// Output stage for the Graphics Gremlin HDMI board
// (https://github.com/yeokm1/graphics-gremlin-hdmi), which replaces the RGBI
// connector with a TI TFP410 DVI transmitter driven by five colour lines.
// On that board (schematic rev 2.4, sheet "HDMI") the TFP410's 24-bit input
// is wired as:
//
//   red   DATA23..16 = { RED, INT,     RED, RED, 0, 0, 0, 0 }
//   green DATA15..8  = { GRN, GRN_INT, GRN, GRN, 0, 0, 0, 0 }
//   blue  DATA7..0   = { BLU, INT,     BLU, BLU, 0, 0, 0, 0 }
//
// The other 19 data inputs are tied to ground on the board, and the
// TFP410's configuration pins are strapped, so each pixel can only be one of
// 32 colours: four levels per channel (00, 40, B0, F0) with red and blue
// sharing their intensity bit. The PGC's 12-bit colours can therefore not be
// sent exactly; the full 4096-colour palette is only available on the VGA
// connector.
//
// What this module does instead (DITHER = 1, the default):
//
//   * The four native levels are used for the 4-bit LUT values 0, 5, 10 and
//     15, which are exactly the CGA levels (00, 55, AA, FF), so every CGA
//     colour comes out solid, as on the HDMI board's own CGA bitstreams.
//   * Every other value v is shown as a static ordered-dither mix of the two
//     neighbouring native levels (4x4 Bayer matrix): v = 5*s + k is drawn
//     with level s+1 on k/5 of the pixels (3, 6, 10 or 13 of 16), level s
//     on the rest. Averaged over a few pixels this reproduces all 16 levels
//     per channel, i.e. all 4096 PGC colours, without flicker.
//   * Red and blue share the intensity bit. When their dithered choices
//     need different intensity bits, the conflict alternates in a
//     checkerboard: on half the pixels blue follows red's intensity, on the
//     other half red follows blue's (keeping each channel's colour bit). The
//     error therefore averages between the two channels.
//
// DITHER = 0 gives plain rounding to the nearest native level instead.
//
// Like the HDMI board's own cga_hdmiport.v, outputs are registered on the
// pixel clock and the pixel clock itself is sent to the TFP410.
//
// This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
// International License, like the rest of the Graphics Gremlin.
//
`default_nettype none
module pgc_hdmiport #(
    parameter DITHER = 1
) (
    input clk,
    input [3:0] r,
    input [3:0] g,
    input [3:0] b,
    input de,
    input hsync,
    input vsync,                    // active low (from pgc_video)

    output reg hdmi_red,
    output reg hdmi_grn,
    output reg hdmi_blu,
    output reg hdmi_int,
    output reg hdmi_grn_int,
    output reg hdmi_hs,
    output reg hdmi_vs,
    output reg hdmi_de,
    output hdmi_clk
);

    // Pixel position within the active picture (only the low bits matter)
    reg [1:0] x = 2'd0;
    reg [1:0] y = 2'd0;
    reg de_q = 1'b0;
    always @(posedge clk) begin
        de_q <= de;
        if (de)
            x <= x + 2'd1;
        else
            x <= 2'd0;
        if (!vsync)
            y <= 2'd0;
        else if (de_q & ~de)
            y <= y + 2'd1;
    end

    // 4x4 Bayer threshold, 0..15
    function [3:0] bayer(input [1:0] yy, input [1:0] xx);
        case ({yy, xx})
            4'h0: bayer = 4'd0;   4'h1: bayer = 4'd8;   4'h2: bayer = 4'd2;   4'h3: bayer = 4'd10;
            4'h4: bayer = 4'd12;  4'h5: bayer = 4'd4;   4'h6: bayer = 4'd14;  4'h7: bayer = 4'd6;
            4'h8: bayer = 4'd3;   4'h9: bayer = 4'd11;  4'hA: bayer = 4'd1;   4'hB: bayer = 4'd9;
            4'hC: bayer = 4'd15;  4'hD: bayer = 4'd7;   4'hE: bayer = 4'd13;  default: bayer = 4'd5;
        endcase
    endfunction

    wire [3:0] tau = (DITHER != 0) ? bayer(y, x) : 4'd8;

    // 4-bit value -> native level index 0..3 ({colour bit, intensity bit}):
    // v = 5*seg + k; step up to seg+1 on n(k)/16 of the pixels.
    function [1:0] level(input [3:0] v, input [3:0] t);
        reg [1:0] seg;
        reg [2:0] k;
        reg [4:0] n;
        begin
            if (v >= 4'd15)      begin seg = 2'd3; k = 3'd0; end
            else if (v >= 4'd10) begin seg = 2'd2; k = v - 4'd10; end
            else if (v >= 4'd5)  begin seg = 2'd1; k = v - 4'd5;  end
            else                 begin seg = 2'd0; k = v[2:0];    end
            case (k)
                3'd1: n = 5'd3;
                3'd2: n = 5'd6;
                3'd3: n = 5'd10;
                3'd4: n = 5'd13;
                default: n = 5'd0;
            endcase
            level = seg + (({1'b0, t} < n) ? 2'd1 : 2'd0);
        end
    endfunction

    wire [1:0] lr = level(r, tau);
    wire [1:0] lg = level(g, tau);
    wire [1:0] lb = level(b, tau);

    // Shared red/blue intensity: on a conflict, alternate in a checkerboard
    wire alt = (DITHER != 0) ? (x[0] ^ y[0]) : 1'b1;
    wire rb_i = (lr[0] == lb[0]) ? lr[0] : (alt ? lr[0] : lb[0]);

    always @(posedge clk) begin
        hdmi_red     <= lr[1];
        hdmi_blu     <= lb[1];
        hdmi_int     <= rb_i;
        hdmi_grn     <= lg[1];
        hdmi_grn_int <= lg[0];
        hdmi_hs      <= hsync;
        hdmi_vs      <= vsync;
        hdmi_de      <= de;
    end

    assign hdmi_clk = clk;

endmodule
