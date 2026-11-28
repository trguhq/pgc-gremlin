// Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
//
// Testbench for pgc_hdmiport.v (Icarus Verilog: make -f pgc.mk test-hdmi).
//
//  1. The 16 CGA colours (4-bit levels 0/5/10/15) must come out solid (the
//     same on every pixel of a 4x4 block) and exact.
//  2. Every 4-bit level must average, over a 4x4 block, to within 1/32 of
//     its intended value (the native levels for 0, 5, 10, 15 and linear
//     interpolation between them).
//  3. Pure saturated colours that need different red/blue intensity bits
//     are reported (they are shown as an average of two neighbours).
//  4. A 640x448 chart of all 4096 PGC colours is written as seen by the
//     TFP410 (pgc_hdmi_chart.ppm) next to the exact colours
//     (pgc_vga_chart.ppm).
//
// This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
// International License, like the rest of the Graphics Gremlin.
//
`timescale 1ns/1ns
`default_nettype none
module pgc_hdmiport_tb;
    reg clk = 1'b0;
    reg [3:0] r = 0, g = 0, b = 0;
    reg de = 1'b0, hs = 1'b1, vs = 1'b1;
    wire hr, hg, hb, hi, hgi, ohs, ovs, ode, hc;

    pgc_hdmiport dut (
        .clk(clk), .r(r), .g(g), .b(b), .de(de), .hsync(hs), .vsync(vs),
        .hdmi_red(hr), .hdmi_grn(hg), .hdmi_blu(hb), .hdmi_int(hi), .hdmi_grn_int(hgi),
        .hdmi_hs(ohs), .hdmi_vs(ovs), .hdmi_de(ode), .hdmi_clk(hc));

    // 8-bit channel value the TFP410 sees: {C, I, C, C, 0000}
    function [7:0] lvl(input c, input i);
        lvl = {c, i, c, c, 4'b0000};
    endfunction

    // Intended value of a 4-bit level: native levels at 0/5/10/15 (0x00,
    // 0x40, 0xB0, 0xF0), linear in between. Returned x5 to stay integer.
    function integer target5(input [3:0] v);
        integer s, k, lo, hi_;
        begin
            if (v == 15) target5 = 240 * 5;
            else begin
                s = v / 5; k = v % 5;
                lo = (s == 0) ? 0 : (s == 1) ? 64 : 176;
                hi_ = (s == 0) ? 64 : (s == 1) ? 176 : 240;
                target5 = lo * 5 + (hi_ - lo) * k;
            end
        end
    endfunction

    task tick;
        begin
            #20 clk = 1'b1;
            #20 clk = 1'b0;
        end
    endtask

    // Run one 4x4 block of a flat colour (four short lines, sync between) and
    // collect the 16 output pixels.
    integer sr, sg, sb, solid, n;
    reg [7:0] first_r, first_g, first_b;
    task block(input [3:0] rr, input [3:0] gg, input [3:0] bb);
        integer line, px;
        begin
            sr = 0; sg = 0; sb = 0; solid = 1; n = 0;
            vs = 1'b0; tick; tick; vs = 1'b1; tick;
            for (line = 0; line < 4; line = line + 1) begin
                r = rr; g = gg; b = bb;
                for (px = 0; px < 5; px = px + 1) begin
                    de = (px < 4);
                    tick;
                    if (ode) begin
                        sr = sr + lvl(hr, hi); sg = sg + lvl(hg, hgi); sb = sb + lvl(hb, hi);
                        if (n == 0) begin
                            first_r = lvl(hr, hi); first_g = lvl(hg, hgi); first_b = lvl(hb, hi);
                        end else if (lvl(hr, hi) != first_r || lvl(hg, hgi) != first_g ||
                                     lvl(hb, hi) != first_b) begin
                            solid = 0;
                        end
                        n = n + 1;
                    end
                end
                de = 1'b0; tick; tick;
                if (ode) begin
                    sr = sr + lvl(hr, hi); sg = sg + lvl(hg, hgi); sb = sb + lvl(hb, hi); n = n + 1;
                end
            end
        end
    endtask

    integer i, v, errs, f, fv, x, y, idx;
    reg [11:0] cga [0:15];
    reg [7:0] ex;
    initial begin
        errs = 0;
        // 1. CGA colours: solid and exact
        cga[0]=12'h000; cga[1]=12'h00A; cga[2]=12'h0A0; cga[3]=12'h0AA; cga[4]=12'hA00; cga[5]=12'hA0A;
        cga[6]=12'hA50; cga[7]=12'hAAA; cga[8]=12'h555; cga[9]=12'h55F; cga[10]=12'h5F5; cga[11]=12'h5FF;
        cga[12]=12'hF55; cga[13]=12'hF5F; cga[14]=12'hFF5; cga[15]=12'hFFF;
        for (i = 0; i < 16; i = i + 1) begin
            block(cga[i][11:8], cga[i][7:4], cga[i][3:0]);
            ex = target5(cga[i][11:8]) / 5;
            if (!solid || n != 16 || first_r != target5(cga[i][11:8]) / 5 ||
                first_g != target5(cga[i][7:4]) / 5 || first_b != target5(cga[i][3:0]) / 5) begin
                $display("FAIL CGA colour %0d (%03h): solid=%0d R %02x G %02x B %02x", i, cga[i],
                         solid, first_r, first_g, first_b);
                errs = errs + 1;
            end
        end
        $display("CGA colours: %0s", errs == 0 ? "all 16 solid and exact" : "errors");

        // 2. Every level, as grey (no red/blue conflict): average vs target
        for (v = 0; v < 16; v = v + 1) begin
            block(v, v, v);
            // sum of 16 pixels vs 16 * target: allow 1/32 of full scale
            if ((sr * 5 - 16 * target5(v)) > 16 * 5 * 8 || (16 * target5(v) - sr * 5) > 16 * 5 * 8 ||
                sr != sg || sr != sb) begin
                $display("FAIL level %0d: average %0d, target %0d", v, sr / 16, target5(v) / 5);
                errs = errs + 1;
            end else begin
                $display("level %2d: average %3d (target %3d)", v, sr / 16, target5(v) / 5);
            end
        end

        // 3. Saturated colours with a red/blue intensity conflict
        block(15, 0, 0);
        $display("pure red   (F,0,0): average R %0d G %0d B %0d", sr / 16, sg / 16, sb / 16);
        block(0, 0, 15);
        $display("pure blue  (0,0,F): average R %0d G %0d B %0d", sr / 16, sg / 16, sb / 16);
        block(15, 0, 15);
        $display("magenta    (F,0,F): average R %0d G %0d B %0d", sr / 16, sg / 16, sb / 16);

        // 4. Chart of all 4096 colours: 64 x 64 cells of 10 x 7 pixels
        f = $fopen("pgc_hdmi_chart.ppm", "w");
        fv = $fopen("pgc_vga_chart.ppm", "w");
        $fwrite(f, "P3 640 448 255\n");
        $fwrite(fv, "P3 640 448 255\n");
        vs = 1'b0; tick; tick; vs = 1'b1; tick;
        for (y = 0; y < 448; y = y + 1) begin
            for (x = 0; x <= 640; x = x + 1) begin
                if (x < 640) begin
                    idx = (y / 7) * 64 + (x / 10);
                    r = idx[11:8]; g = idx[7:4]; b = idx[3:0];
                    de = 1'b1;
                    $fwrite(fv, "%0d %0d %0d\n", r * 17, g * 17, b * 17);
                end else begin
                    de = 1'b0;
                end
                tick;
                if (ode)
                    $fwrite(f, "%0d %0d %0d\n", lvl(hr, hi), lvl(hg, hgi), lvl(hb, hi));
            end
            de = 1'b0; tick; tick;
        end
        $fclose(f);
        $fclose(fv);

        $display("RESULT: %0s", errs == 0 ? "PASS" : "FAIL");
        $finish;
    end
endmodule
