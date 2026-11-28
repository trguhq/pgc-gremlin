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
// so each channel has four levels (0x00, 0x40, 0xB0, 0xF0), and red and blue
// share their intensity bit. That reproduces the 16 CGA colours exactly but
// only 32 colours in total, so the PGC's 4096-colour palette is quantized
// here; the full palette is only available on the VGA connector.
//
// Quantization (in 4-bit LUT units, the levels are 0, 4, 11 and 15):
//   green: nearest level.
//   red/blue: pick the shared intensity bit that gives the smaller total
//   error, then the nearest level for each channel with that bit.
//
// Like the HDMI board's own cga_hdmiport.v, outputs are registered on the
// pixel clock and the pixel clock itself is sent to the TFP410.
//
// This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
// International License, like the rest of the Graphics Gremlin.
//
`default_nettype none
module pgc_hdmiport(
    input clk,
    input [3:0] r,
    input [3:0] g,
    input [3:0] b,
    input de,
    input hsync,
    input vsync,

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

    // Level of a channel for colour bit c and intensity bit i
    function [3:0] level(input c, input i);
        level = c ? (i ? 4'd15 : 4'd11) : (i ? 4'd4 : 4'd0);
    endfunction

    function [3:0] absdiff(input [3:0] x, input [3:0] y);
        absdiff = (x > y) ? x - y : y - x;
    endfunction

    // Best colour bit for value v with a given intensity bit
    function best_c(input [3:0] v, input i);
        best_c = absdiff(v, level(1'b1, i)) < absdiff(v, level(1'b0, i));
    endfunction

    function [3:0] err(input [3:0] v, input i);
        err = absdiff(v, level(best_c(v, i), i));
    endfunction

    // Red/blue share the intensity bit
    wire [4:0] err_i0 = {1'b0, err(r, 1'b0)} + {1'b0, err(b, 1'b0)};
    wire [4:0] err_i1 = {1'b0, err(r, 1'b1)} + {1'b0, err(b, 1'b1)};
    wire rb_i = (err_i1 < err_i0);

    // Green has its own intensity bit: nearest of 0, 4, 11, 15
    wire g_i = (g >= 4'd3 && g <= 4'd7) || (g >= 4'd13);
    wire g_c = (g >= 4'd8);

    always @(posedge clk) begin
        hdmi_red     <= best_c(r, rb_i);
        hdmi_blu     <= best_c(b, rb_i);
        hdmi_int     <= rb_i;
        hdmi_grn     <= g_c;
        hdmi_grn_int <= g_i;
        hdmi_hs      <= hsync;
        hdmi_vs      <= vsync;
        hdmi_de      <= de;
    end

    assign hdmi_clk = clk;

endmodule
