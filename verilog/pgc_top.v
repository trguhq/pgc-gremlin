// Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
//
// FPGA top level for the PGC bitstream. Same pins as cga_top/mda_top plus
// the configuration SPI flash pins (used after configuration to load the
// IBM 8088 firmware into SRAM). Pin constraints: pgc.pcf.
//
// Two boards are supported from this one file:
//   * the original Graphics Gremlin (pins: pgc.pcf). The TTL (RGBI)
//     connector is held idle: no sync and black, because the PGC's
//     30.49 kHz timing must not reach a 15.7 kHz CGA (or 18.4 kHz MDA)
//     monitor. The composite jack and J6 carry the VGA green channel (same
//     op-amp, U6C), so no composite monitor should be connected either;
//   * the Graphics Gremlin HDMI board (github.com/yeokm1/graphics-gremlin-hdmi,
//     pins: pgc_hdmi.pcf), built with -DPGC_HDMI: the RGBI pins become the
//     TFP410 DVI transmitter interface (see pgc_hdmiport.v).
// The VGA connector works the same on both.
//
// Clock: 10 MHz oscillator -> PLL -> 25.000 MHz (the PGC's 40 ns pel clock,
// half of its 50 MHz oscillator). Everything runs in this one clock domain.
//
// Switches (bitstream 3 is selected with switches 3 and 4 closed):
//   switch 1 ("switch3" pin): closed = CGA emulator enabled (B8000, 3Dx).
//                             Leave open when another CGA/EGA/VGA card is in
//                             the machine.
//   switch 2 ("switch2" pin): closed = overclocked 8088 (TURBO_MHZ /
//                             TURBO_T, by default about 2.2x), open = the
//                             original 8 MHz. Can be flipped while running.
// The communication area address (the card's jumper W2) is a build option:
// COMM_ALT = 1 moves it from C6000 to C6400.
//
// This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
// International License, like the rest of the Graphics Gremlin.
//
`default_nettype none
module pgc_top #(
    parameter COMM_ALT = 0,         // 1: communication area at C6400
    parameter TURBO_MHZ = 25,       // overclocked CPU clock (switch 2 closed)
    parameter TURBO_T = 0           // and minimum bus cycle (0 = memory speed)
) (
    // Clocks
    input clk_10m,
    input clk_14m318,
    input clk_bus,

    // Bus reset
    input busreset,

    // ISA bus
    input[19:0] bus_a,
    input bus_ior_l,
    input bus_iow_l,
    input bus_memr_l,
    input bus_memw_l,
    inout[7:0] bus_d,
    output bus_dir,
    output bus_rdy,
    output bus_0ws_l,
    input bus_aen,
    input bus_ale,

    // RAM
    output ram_we_l,
    output[18:0] ram_a,
    inout[7:0] ram_d,

    // Video outputs
`ifdef PGC_HDMI
    output hdmi_red,
    output hdmi_grn,
    output hdmi_blu,
    output hdmi_int,
    output hdmi_grn_int,
    output hdmi_hs,
    output hdmi_vs,
    output hdmi_de,
    output hdmi_clk,
`else
    output hsync,
    output vsync,
    output vid_en_l,
    output d_r,
    output d_g,
    output d_b,
    output d_r2,
    output d_g2,
    output d_b2,
`endif
    output vga_hsync,
    output vga_vsync,
    output[5:0] red,
    output[6:0] green,
    output[5:0] blue,

    // Config switches
    input switch2,
    input switch3,

    // Configuration SPI flash (shared with the FPGA configuration port)
    output spi_cs_n,
    output spi_sck,
    output spi_mosi,
    input spi_miso
    );

    wire clk;
    wire pll_lock;

`ifdef SYNTHESIS
    // 10 MHz * (79+1) / 2^5 = 25.000 MHz (VCO 800 MHz)
    SB_PLL40_PAD #(
            .FEEDBACK_PATH("SIMPLE"),
            .DIVR(4'd0),
            .DIVF(7'd79),
            .DIVQ(3'd5),
            .FILTER_RANGE(3'd1)
        ) pgc_pll (
            .LOCK(pll_lock),
            .RESETB(1'b1),
            .BYPASS(1'b0),
            .PACKAGEPIN(clk_10m),
            .PLLOUTGLOBAL(clk)
        );
`else
    assign clk = clk_10m;
    assign pll_lock = 1'b1;
`endif

    // Power-on reset: hold for a while after the PLL locks.
    reg [15:0] por = 16'd0;
    wire reset = ~por[15];
    always @(posedge clk) begin
        if (!pll_lock)
            por <= 16'd0;
        else if (!por[15])
            por <= por + 16'd1;
    end

    wire [7:0] bus_out;
    wire [7:0] ram_dout;
    wire ram_doe;
    wire pgc_hsync, pgc_vsync;
    wire [3:0] pix_r, pix_g, pix_b;
    wire pix_de;

    assign bus_d = bus_dir ? bus_out : 8'hzz;
    assign ram_d = ram_doe ? ram_dout : 8'hzz;

    pgc_core #(.TURBO_MHZ(TURBO_MHZ), .TURBO_T(TURBO_T)) core (
        .clk(clk),
        .reset(reset),
        .bus_a(bus_a),
        .bus_ior_l(bus_ior_l),
        .bus_iow_l(bus_iow_l),
        .bus_memr_l(bus_memr_l),
        .bus_memw_l(bus_memw_l),
        .bus_aen(bus_aen),
        .bus_din(bus_d),
        .bus_dout(bus_out),
        .bus_dir(bus_dir),
        .bus_rdy(bus_rdy),
        .ram_a(ram_a),
        .ram_din(ram_d),
        .ram_dout(ram_dout),
        .ram_doe(ram_doe),
        .ram_we_l(ram_we_l),
        .spi_cs_n(spi_cs_n),
        .spi_sck(spi_sck),
        .spi_mosi(spi_mosi),
        .spi_miso(spi_miso),
        .hsync(pgc_hsync),
        .vsync(pgc_vsync),
        .red(red),
        .green(green),
        .blue(blue),
        .pix_r(pix_r),
        .pix_g(pix_g),
        .pix_b(pix_b),
        .pix_de(pix_de),
        .emu_enable(switch3),
        .comm_alt(COMM_ALT != 0),
        .cpu_turbo(switch2),
        .cpu_running(),
        .dbg_cpu_addr(),
        .dbg_lb_addr(),
        .dbg_lb_write(),
        .dbg_lb_wdata()
    );

    assign vga_hsync = pgc_hsync;
    assign vga_vsync = pgc_vsync;

`ifdef PGC_HDMI
`ifdef PGC_HDMI_NODITHER
    pgc_hdmiport #(.DITHER(0)) hdmi (
`else
    pgc_hdmiport #(.DITHER(1)) hdmi (
`endif
        .clk(clk),
        .r(pix_r), .g(pix_g), .b(pix_b), .de(pix_de),
        .hsync(pgc_hsync), .vsync(pgc_vsync),
        .hdmi_red(hdmi_red), .hdmi_grn(hdmi_grn), .hdmi_blu(hdmi_blu),
        .hdmi_int(hdmi_int), .hdmi_grn_int(hdmi_grn_int),
        .hdmi_hs(hdmi_hs), .hdmi_vs(hdmi_vs), .hdmi_de(hdmi_de),
        .hdmi_clk(hdmi_clk)
    );
`else
    // TTL (RGBI) connector J4: deliberately idle.
    //
    // J4 is driven through U3 (74ALVC164245, B side at 5V); vid_en_l is its
    // active-low output enable (2OE). The monitors made for this connector
    // (IBM 5153 CGA, 15.7 kHz; IBM 5151 MDA, 18.4 kHz) are fixed-frequency
    // CRTs, and the PGC's 30.49 kHz horizontal sync is far outside what they
    // accept: a wrong horizontal rate can overstress a monitor's horizontal
    // output stage, so it must never reach this connector. The real PGC had
    // no TTL output either (its 5175 monitor is analog, and its CGA emulation
    // also ran at 30 kHz on that monitor).
    //
    // All J4 outputs are therefore held low with the buffer enabled, so the
    // levels are defined (not floating): no sync pulses at all and black
    // video. A CGA or MDA monitor sees the same thing as an idle card and
    // free-runs at its own frequency.
    assign vid_en_l = 1'b0;
    assign hsync = 1'b0;
    assign vsync = 1'b0;
    assign d_r = 1'b0;
    assign d_g = 1'b0;
    assign d_b = 1'b0;
    assign d_r2 = 1'b0;
    assign d_g2 = 1'b0;
    assign d_b2 = 1'b0;
    wire _unused_pix = &{1'b0, pix_r, pix_g, pix_b, pix_de};
`endif

    assign bus_0ws_l = 1'b1;

    wire _unused = &{1'b0, clk_14m318, clk_bus, busreset, bus_ale};

endmodule
