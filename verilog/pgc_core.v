// Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
//
// PGC core: everything except the FPGA pins, PLL and tristate buffers, so
// that the same module can be simulated with Verilator (pgc_sim.cpp).
//
// PGC 8088 memory map, from the processor card logic diagram (U20-U24) and
// checked against the firmware (see README.md and pgc_docs/):
//   00000-07FFF  ROM U44            08000-0FFFF  ROM U43
//   10000-1001F  video state length memory (16 x 8, even addresses,
//                write only): 10000+2s = horizontal state s, 10010+2s =
//                vertical state s
//   18000-1FFFF  emulator RAM: one 16KB half (FUNCTION bit 2) mirrored
//   28000-2FFFF  2KB local RAM (6116), mirrored; host sees 28000-283FF
//   30000/30001  LUT write, index = A8..A1: even = R<<4|G, odd = B
//   32000 (even) MODE: latches address bits A4..A1 = multi-pel write mode,
//                A5 = BOARDEN (aliases 3200A, 32020-3203F)
//   32001        control (U68): b0 CPU BLANK (0 = CPU owns the LUT, display
//                blanked), b2:1 nibble write enables, b5:4 / b7:6 CPU /
//                display memory board select
//   34000        FUNCTION, 34001 STARTADD, 36001 CURSOR (emulator card)
//   38000        LUT read R<<4|G; 38001 = {W1 emulator jumper, 1, 1, EM0H, B}
//   3C001        INIT strobe (presets the video sequencer; maps nothing)
//   80000-FFFFF  display memory, 1KB per line, 512 lines (x < 640 used),
//                EXCEPT where A19 & A9 & A8: ROM U43 (this is how the reset
//                vector at FFFF0 is reached)
//
// SRAM layout (19-bit addresses):
//   00000-4FFFF  display memory, 512 lines, line * 640 + x
//   50000-57FFF  emulator RAM (16K x 16 as bytes: even = char, odd = attr)
//   60000-6FFFF  firmware ROM image (copied from SPI flash at power up)
//
// This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
// International License, like the rest of the Graphics Gremlin.
//
`default_nettype none
module pgc_core #(
    parameter SKIP_FLASH = 0,               // simulation: SRAM preloaded
    parameter [23:0] FW_FLASH_ADDR = 24'h0F0000,
    parameter [7:0] IRQ_VECTOR = 8'h40,     // firmware vectors 40h-7Fh all
                                            // reach the vblank dispatcher
    parameter USE_BUS_WAIT = 1,
    parameter DBG_NO_IRQ = 0,               // debug: never raise the vblank irq
    parameter DBG_TEST_N = 2,               // debug: 0/1 ties TEST#, 2 = ~hsync
    parameter TURBO_MHZ = 25,               // overclocked 8088 (cpu_turbo = 1):
    parameter TURBO_T = 0                   //   clock, minimum bus cycle (pgc_cpu.v)
) (
    input clk,
    input reset,

    // ISA bus
    input [19:0] bus_a,
    input bus_ior_l,
    input bus_iow_l,
    input bus_memr_l,
    input bus_memw_l,
    input bus_aen,
    input [7:0] bus_din,
    output [7:0] bus_dout,
    output bus_dir,
    output bus_rdy,

    // SRAM
    output [18:0] ram_a,
    input [7:0] ram_din,
    output [7:0] ram_dout,
    output ram_doe,
    output ram_we_l,

    // SPI flash
    output spi_cs_n,
    output spi_sck,
    output spi_mosi,
    input spi_miso,

    // Video
    output hsync,
    output vsync,
    output [5:0] red,
    output [6:0] green,
    output [5:0] blue,
    output [3:0] pix_r,             // 4-bit pixel + DE for the HDMI board
    output [3:0] pix_g,
    output [3:0] pix_b,
    output pix_de,

    // Configuration
    input emu_enable,
    input comm_alt,
    input cpu_turbo,                        // 1 = overclocked 8088 (asynchronous)

    // Debug
    output cpu_running,
    output [19:0] dbg_cpu_addr,
    output [19:0] dbg_lb_addr,      // debug: local bus address
    output dbg_lb_write,            // debug: a local bus write starts this cycle
    output [7:0] dbg_lb_wdata
);

    localparam [18:0] VRAM_BASE = 19'h00000;
    localparam [18:0] ERAM_BASE = 19'h50000;
    localparam [18:0] ROM_BASE  = 19'h60000;

    // ------------------------------------------------------------------
    // Boot loader
    // ------------------------------------------------------------------
    wire fl_req, fl_gnt, fl_done_w;
    wire [18:0] fl_addr;
    wire [7:0] fl_wdata;
    wire fl_cs_n, fl_sck, fl_mosi;

    pgc_flash #(.FLASH_ADDR(FW_FLASH_ADDR), .SRAM_BASE(ROM_BASE)) loader (
        .clk(clk), .reset(reset),
        .spi_cs_n(fl_cs_n), .spi_sck(fl_sck), .spi_mosi(fl_mosi),
        .spi_miso(spi_miso),
        .req(fl_req), .addr(fl_addr), .wdata(fl_wdata), .gnt(fl_gnt),
        .done(fl_done_w)
    );

    wire boot_done = (SKIP_FLASH != 0) ? 1'b1 : fl_done_w;
    assign spi_cs_n = (SKIP_FLASH != 0) ? 1'b1 : fl_cs_n;
    assign spi_sck = fl_sck;
    assign spi_mosi = fl_mosi;

    wire cpu_reset = reset | ~boot_done;
    assign cpu_running = ~cpu_reset;

    // ------------------------------------------------------------------
    // SRAM arbiter
    // ------------------------------------------------------------------
    wire h_req, h_we, h_gnt, h_rvalid;
    wire [18:0] h_addr;
    wire [7:0] h_wdata;
    wire v_req, v_gnt, v_rvalid, v_urgent;
    wire [18:0] v_addr;
    reg c_req = 1'b0;
    reg c_we = 1'b0;
    reg [18:0] c_addr = 19'd0;
    reg [7:0] c_wdata = 8'd0;
    wire c_gnt, c_rvalid;
    wire [3:0] gnt, rvalid;
    wire [7:0] sram_rdata;

    pgc_sram sram (
        .clk(clk), .reset(reset),
        .req({c_req, v_req, h_req, fl_req & ~boot_done}),
        .we({c_we, 1'b0, h_we, 1'b1}),
        .addr0(fl_addr), .addr1(h_addr), .addr2(v_addr), .addr3(c_addr),
        .wdata0(fl_wdata), .wdata1(h_wdata), .wdata2(8'h00), .wdata3(c_wdata),
        .video_urgent(v_urgent),
        .gnt(gnt), .rvalid(rvalid), .rdata(sram_rdata),
        .ram_a(ram_a), .ram_din(ram_din), .ram_dout(ram_dout),
        .ram_doe(ram_doe), .ram_we_l(ram_we_l)
    );
    assign fl_gnt = gnt[0];
    assign h_gnt = gnt[1];   assign h_rvalid = rvalid[1];
    assign v_gnt = gnt[2];   assign v_rvalid = rvalid[2];
    assign c_gnt = gnt[3];   assign c_rvalid = rvalid[3];

    // ------------------------------------------------------------------
    // 2KB local RAM (host communication area + 8088 stack/variables)
    // Host has priority; the CPU retries if the host used the cycle.
    // ------------------------------------------------------------------
    wire hc_en, hc_we;
    wire [10:0] hc_addr;
    wire [7:0] hc_wdata;
    reg cc_en = 1'b0;
    reg cc_we = 1'b0;
    reg [10:0] cc_addr = 11'd0;
    reg [7:0] cc_wdata = 8'd0;
    wire [7:0] comm_q;

    pgc_spram #(.AW(11), .DW(8)) commram (
        .clk(clk),
        .en(hc_en | cc_en),
        .we(hc_en ? hc_we : cc_we),
        .addr(hc_en ? hc_addr : cc_addr),
        .wdata(hc_en ? hc_wdata : cc_wdata),
        .rdata(comm_q)
    );

    // ------------------------------------------------------------------
    // Host interface
    // ------------------------------------------------------------------
    wire v_in_vblank, v_in_hsync, v_in_vsync, v_disp_active, v_vblank_start, v_h_inactive;

    pgc_host #(.USE_BUS_WAIT(USE_BUS_WAIT), .ERAM_BASE(ERAM_BASE)) host (
        .clk(clk), .reset(reset),
        .bus_a(bus_a), .bus_ior_l(bus_ior_l), .bus_iow_l(bus_iow_l),
        .bus_memr_l(bus_memr_l), .bus_memw_l(bus_memw_l), .bus_aen(bus_aen),
        .bus_din(bus_din), .bus_dout(bus_dout), .bus_dir(bus_dir), .bus_rdy(bus_rdy),
        .emu_enable(emu_enable), .comm_alt(comm_alt),
        .comm_en(hc_en), .comm_we(hc_we), .comm_addr(hc_addr),
        .comm_wdata(hc_wdata), .comm_rdata(comm_q),
        .sram_req(h_req), .sram_we(h_we), .sram_addr(h_addr),
        .sram_wdata(h_wdata), .sram_gnt(h_gnt), .sram_rvalid(h_rvalid),
        .sram_rdata(sram_rdata),
        .eram_bank(function_reg[2]),
        .stat_retrace(v_h_inactive), .stat_vretrace(v_in_vblank),
        .host_wrote_comm()
    );

    // ------------------------------------------------------------------
    // CPU
    // ------------------------------------------------------------------
    wire lb_req, lb_wr;
    wire [19:0] lb_addr;
    wire [7:0] lb_wdata;
    reg lb_ack = 1'b0;
    reg [7:0] lb_rdata = 8'hFF;
    reg int_pending = 1'b0;
    wire int_ack;

    pgc_cpu #(.TURBO_MHZ(TURBO_MHZ), .TURBO_T(TURBO_T)) cpu (
        .clk(clk), .reset(cpu_reset), .turbo(cpu_turbo),
        .lb_req(lb_req), .lb_addr(lb_addr), .lb_wr(lb_wr), .lb_wdata(lb_wdata),
        .lb_ack(lb_ack), .lb_rdata(lb_rdata),
        .intr(int_pending), .int_vector(IRQ_VECTOR), .int_ack(int_ack),
        .test_n(DBG_TEST_N == 2 ? ~v_in_hsync : DBG_TEST_N[0]),
        .io_access(), .dbg_addr(dbg_cpu_addr)
    );

    // Vertical interrupt: set at the start of vertical blanking, cleared
    // by the interrupt acknowledge cycle.
    always @(posedge clk) begin
        if (cpu_reset)
            int_pending <= 1'b0;
        else if (v_vblank_start && DBG_NO_IRQ == 0)
            int_pending <= 1'b1;
        else if (int_ack)
            int_pending <= 1'b0;
    end

    // ------------------------------------------------------------------
    // Registers
    // ------------------------------------------------------------------
    reg [127:0] stateparam = 128'd0;
    reg [7:0] nibble_reg = 8'd0;     // 32001 (bits 2:1 = nibble write enables)
    reg [3:0] accel = 4'd0;          // MODE: multi-pel write mode M3..M0
    reg boarden = 1'b0;              // MODE: A5 ("BOARDEN", function TBD)
    reg [7:0] function_reg = 8'd0;
    reg [7:0] startadd0 = 8'd0;      // 34001: start address high
    reg [7:0] startadd1 = 8'd0;      // 34003: start address low + display half
    reg [7:0] startadd2 = 8'd0;      // 34005: cursor address high
    reg [7:0] startadd3 = 8'd0;      // 34007: cursor address low
    reg [7:0] cursor_reg = 8'd0;
    reg init_strobe = 1'b0;          // pulse on INIT reads (video preset TBD)

    // LUT access strobes to the video block
    reg lut_we = 1'b0;
    reg lut_re = 1'b0;
    reg lut_odd = 1'b0;
    reg [7:0] lut_index = 8'd0;
    reg [7:0] lut_wdata = 8'd0;
    wire [7:0] lut_rdata;

    // ------------------------------------------------------------------
    // CPU address decode
    // ------------------------------------------------------------------
    wire [19:0] A = lb_addr;
    assign dbg_lb_addr = lb_addr;
    assign dbg_lb_write = lb_req & lb_wr & ~lb_ack & (cst == C_IDLE);
    assign dbg_lb_wdata = lb_wdata;
    wire sel_rom   = (A[19:16] == 4'h0);
    wire sel_state = (A[19:15] == 5'b00010);
    wire sel_eram  = (A[19:15] == 5'b00011);
    wire sel_comm  = (A[19:15] == 5'b00101);
    wire sel_wreg  = (A[19:15] == 5'b00110);
    wire sel_rreg  = (A[19:15] == 5'b00111);
    wire sel_rom2a = A[19] & A[9] & A[8];       // U24: ROM U43 alias
    wire sel_vram  = A[19] & ~sel_rom2a;

    wire [9:0] vx = A[9:0];
    wire [9:0] vline = {1'b0, A[18:10]};
    wire vx_ok = (vx < 10'd640);
    wire [18:0] vline_base = {vline, 9'd0} + {2'd0, vline, 7'd0};

    // x mod 20 = 4 * ((x >> 2) mod 5) + (x & 3); 16 = 1 (mod 5)
    function [2:0] mod5_8(input [7:0] n);
        reg [4:0] s;
        reg [4:0] t;
        begin
            s = {1'b0, n[7:4]} + {1'b0, n[3:0]};         // 0..30
            t = {4'b0, s[4]} + {1'b0, s[3:0]};            // 0..16
            case (t)
                5'd0, 5'd5, 5'd10, 5'd15: mod5_8 = 3'd0;
                5'd1, 5'd6, 5'd11, 5'd16: mod5_8 = 3'd1;
                5'd2, 5'd7, 5'd12:        mod5_8 = 3'd2;
                5'd3, 5'd8, 5'd13:        mod5_8 = 3'd3;
                default:                  mod5_8 = 3'd4;
            endcase
        end
    endfunction
    wire [2:0] vx_m5 = mod5_8(vx[9:2]);
    wire [9:0] vgroup = vx - {5'd0, vx_m5, vx[1:0]};   // first pel of the 20-pel group

    // Multi-pel writes. The mode register latches address bits A4..A1 as
    // M3..M0 (memory card U52). On the real card an FPLA/FPLS pair turns
    // them into bank (RAS) and lane enables; the model here, consistent with
    // the firmware's usage and MAME's observations, is:
    //   banks (M3:M2): 00 target bank, 01 all five, 10 up to target, 11 from target
    //   lanes (M1:M0): 00 target lane, 01 all four, 10 up to target, 11 from target
    // where target bank = (x / 4) mod 5 and target lane = x mod 4. Every
    // enabled pel of the 20-pel group gets the same byte.
    reg [2:0] fb_lo, fb_hi;
    reg [1:0] fj_lo, fj_hi;
    always @(*) begin
        case (accel[3:2])
            2'b00: begin fb_lo = vx_m5; fb_hi = vx_m5; end
            2'b01: begin fb_lo = 3'd0;  fb_hi = 3'd4;  end
            2'b10: begin fb_lo = 3'd0;  fb_hi = vx_m5; end
            default: begin fb_lo = vx_m5; fb_hi = 3'd4; end
        endcase
        case (accel[1:0])
            2'b00: begin fj_lo = vx[1:0]; fj_hi = vx[1:0]; end
            2'b01: begin fj_lo = 2'd0;    fj_hi = 2'd3;    end
            2'b10: begin fj_lo = 2'd0;    fj_hi = vx[1:0]; end
            default: begin fj_lo = vx[1:0]; fj_hi = 2'd3;  end
        endcase
    end

    // ------------------------------------------------------------------
    // Local bus state machine
    // ------------------------------------------------------------------
    localparam C_IDLE   = 4'd0;
    localparam C_COMM   = 4'd1;
    localparam C_COMM_W = 4'd2;
    localparam C_SRAM   = 4'd3;
    localparam C_SRAM_R = 4'd4;
    localparam C_FILL   = 4'd5;
    localparam C_LUTRD  = 4'd6;
    localparam C_LUTRD2 = 4'd7;
    localparam C_FRD    = 4'd8;     // nibble-masked write: read the pel
    localparam C_FRD2   = 4'd9;     //   merge, then write it in C_FILL

    reg [3:0] cst = C_IDLE;
    // NIBBLE bits 2/1 enable the high/low nibble of CPU writes to display
    // memory (memory card U58: separate high and low nibble WE per lane).
    // With one of them off, every pel of the write is read, merged and
    // written back. (IBM's display memory test checks this.)
    wire nib_masked = (nibble_reg[2:1] != 2'b11);
    reg [7:0] f_data;
    function [7:0] nib_merge(input [7:0] old, input [7:0] d, input [1:0] en);
        nib_merge = {en[1] ? d[7:4] : old[7:4], en[0] ? d[3:0] : old[3:0]};
    endfunction
    reg [18:0] fbase;               // line base + first pel of the group
    reg [2:0] f_b, f_bhi;           // bank loop
    reg [1:0] f_j, f_jlo, f_jhi;    // lane loop
    wire f_last_j = (f_j == f_jhi);
    wire f_last = f_last_j & (f_b == f_bhi);
    wire [2:0] f_b_next = f_last_j ? f_b + 3'd1 : f_b;
    wire [1:0] f_j_next = f_last_j ? f_jlo : f_j + 2'd1;
    wire [18:0] f_addr_next = fbase + {14'd0, f_b_next, 2'b00} + {17'd0, f_j_next};

    always @(posedge clk) begin
        lb_ack <= 1'b0;
        lut_we <= 1'b0;
        lut_re <= 1'b0;
        cc_en <= 1'b0;
        init_strobe <= 1'b0;
        if (cpu_reset) begin
            cst <= C_IDLE;
            c_req <= 1'b0;
            accel <= 4'd0;
        end else begin
            case (cst)
                C_IDLE: if (lb_req & ~lb_ack) begin
                    lb_rdata <= 8'hFF;
                    if (sel_rom | sel_rom2a) begin
                        if (lb_wr) begin
                            lb_ack <= 1'b1;             // ROM: ignore writes
                        end else begin
                            c_req <= 1'b1;
                            c_we <= 1'b0;
                            c_addr <= sel_rom ? ROM_BASE + {3'd0, A[15:0]}
                                              : ROM_BASE + {4'd1, A[14:0]};
                            cst <= C_SRAM;
                        end
                    end else if (sel_eram) begin
                        c_req <= 1'b1;
                        c_we <= lb_wr;
                        c_wdata <= lb_wdata;
                        c_addr <= ERAM_BASE + {4'd0, function_reg[2], A[13:0]};
                        cst <= C_SRAM;
                    end else if (sel_vram) begin
                        if (lb_wr & vx_ok) begin
                            fbase <= VRAM_BASE + vline_base + {9'd0, vgroup};
                            f_b <= fb_lo;
                            f_bhi <= fb_hi;
                            f_j <= fj_lo;
                            f_jlo <= fj_lo;
                            f_jhi <= fj_hi;
                            c_addr <= VRAM_BASE + vline_base + {9'd0, vgroup} +
                                      {14'd0, fb_lo, 2'b00} + {17'd0, fj_lo};
                            c_wdata <= lb_wdata;
                            f_data <= lb_wdata;
                            c_we <= ~nib_masked;
                            c_req <= 1'b1;
                            cst <= nib_masked ? C_FRD : C_FILL;
                        end else if (lb_wr) begin
                            lb_ack <= 1'b1;             // x >= 640: dropped
                        end else if (vx_ok) begin
                            c_req <= 1'b1;
                            c_we <= 1'b0;
                            c_addr <= VRAM_BASE + vline_base + {9'd0, vx};
                            cst <= C_SRAM;
                        end else begin
                            lb_ack <= 1'b1;
                        end
                    end else if (sel_comm) begin
                        cc_en <= 1'b1;
                        cc_we <= lb_wr;
                        cc_addr <= A[10:0];
                        cc_wdata <= lb_wdata;
                        cst <= C_COMM;
                    end else if (sel_state) begin
                        if (lb_wr)                      // write only (74LS189)
                            stateparam[{A[4:1], 3'b000} +: 8] <= lb_wdata;
                        lb_ack <= 1'b1;
                    end else if (sel_wreg) begin
                        if (lb_wr) begin
                            case (A[14:13])
                                2'b00: begin    // 30000: LUT
                                    lut_we <= 1'b1;
                                    lut_odd <= A[0];
                                    lut_index <= A[8:1];
                                    lut_wdata <= lb_wdata;
                                end
                                2'b01: begin    // 32000
                                    // MODE WT (even): latches address bits,
                                    // A4..A1 = write mode, A5 = BOARDEN.
                                    // NIBBLE WT (odd): data.
                                    if (A[0]) begin
                                        nibble_reg <= lb_wdata;
                                    end else begin
                                        accel <= A[4:1];
                                        boarden <= A[5];
                                    end
                                end
                                2'b10: begin    // 34000
                                    if (!A[0])
                                        function_reg <= lb_wdata;
                                    else case (A[2:1])    // 74LS670 register file
                                        2'd0: startadd0 <= lb_wdata;
                                        2'd1: startadd1 <= lb_wdata;
                                        2'd2: startadd2 <= lb_wdata;
                                        default: startadd3 <= lb_wdata;
                                    endcase
                                end
                                default: begin  // 36000
                                    cursor_reg <= lb_wdata;
                                end
                            endcase
                        end
                        lb_ack <= 1'b1;
                    end else if (sel_rreg) begin
                        case (A[14:13])
                            2'b00: begin        // 38000: LUT read
                                lut_re <= 1'b1;
                                lut_odd <= A[0];
                                lut_index <= A[8:1];
                                cst <= C_LUTRD;
                            end
                            2'b10: begin        // 3C001: INIT strobe
                                if (A[0])
                                    init_strobe <= 1'b1;
                                lb_ack <= 1'b1;
                            end
                            default: lb_ack <= 1'b1;
                        endcase
                    end else begin
                        lb_ack <= 1'b1;         // unmapped: reads FF
                    end
                end

                C_COMM: begin
                    // If the host used the RAM in the cycle we asked for it,
                    // the CPU access did not happen: retry.
                    if (hc_en) begin
                        cc_en <= 1'b1;
                    end else begin
                        cst <= C_COMM_W;
                    end
                end
                C_COMM_W: begin
                    lb_rdata <= comm_q;
                    lb_ack <= 1'b1;
                    cst <= C_IDLE;
                end

                C_SRAM: begin
                    if (c_gnt) begin
                        c_req <= 1'b0;
                        if (c_we) begin
                            lb_ack <= 1'b1;
                            cst <= C_IDLE;
                        end else begin
                            cst <= C_SRAM_R;
                        end
                    end
                end
                C_SRAM_R: begin
                    if (c_rvalid) begin
                        lb_rdata <= sram_rdata;
                        lb_ack <= 1'b1;
                        cst <= C_IDLE;
                    end
                end

                C_FILL: begin
                    // One SRAM write per grant over the enabled banks/lanes
                    if (c_gnt) begin
                        if (f_last) begin
                            c_req <= 1'b0;
                            lb_ack <= 1'b1;
                            cst <= C_IDLE;
                        end else begin
                            f_b <= f_b_next;
                            f_j <= f_j_next;
                            c_addr <= f_addr_next;
                            if (nib_masked) begin
                                c_we <= 1'b0;
                                cst <= C_FRD;
                            end
                        end
                    end
                end
                C_FRD: begin
                    if (c_gnt) begin
                        c_req <= 1'b0;
                        cst <= C_FRD2;
                    end
                end
                C_FRD2: begin
                    if (c_rvalid) begin
                        c_wdata <= nib_merge(sram_rdata, f_data, nibble_reg[2:1]);
                        c_we <= 1'b1;
                        c_req <= 1'b1;
                        cst <= C_FILL;
                    end
                end

                C_LUTRD: cst <= C_LUTRD2;
                C_LUTRD2: begin
                    // 38001 also returns the emulator jumper (D7) and EM0H (D4);
                    // D6/D5 float (light pen inputs not drawn).
                    lb_rdata <= lut_odd ? {emu_enable, 2'b11, function_reg[1], lut_rdata[3:0]}
                                        : lut_rdata;
                    lb_ack <= 1'b1;
                    cst <= C_IDLE;
                end

                default: cst <= C_IDLE;
            endcase
        end
    end

`ifdef PGC_TRACE_LUT
    // Debug (Verilator -DPGC_TRACE_LUT): print LUT writes
    always @(posedge clk)
        if (lut_we)
            $display("LUT write index %0d %s = %02x", lut_index, lut_odd ? "B " : "RG", lut_wdata);
`endif

    // ------------------------------------------------------------------
    // Video
    // ------------------------------------------------------------------
    pgc_video #(.ERAM_BASE(ERAM_BASE)) video (
        .clk(clk), .reset(reset),
        .stateparam(stateparam),
        .display_enable(1'b1),
        .cpu_blank_n(nibble_reg[0]),
        .func(function_reg[5:0]),
        .sa0(startadd0), .sa1(startadd1), .sa2(startadd2), .sa3(startadd3),
        .cursor_mask(cursor_reg),
        .req(v_req), .addr(v_addr), .urgent(v_urgent),
        .gnt(v_gnt), .rvalid(v_rvalid), .rdata(sram_rdata),
        .lut_we(lut_we), .lut_odd(lut_odd), .lut_index(lut_index),
        .lut_wdata(lut_wdata), .lut_re(lut_re), .lut_rdata(lut_rdata),
        .hsync(hsync), .vsync(vsync), .red(red), .green(green), .blue(blue),
        .pix_r(pix_r), .pix_g(pix_g), .pix_b(pix_b), .pix_de(pix_de),
        .vblank_start(v_vblank_start), .in_hsync(v_in_hsync),
        .in_vsync(v_in_vsync), .in_vblank(v_in_vblank),
        .disp_active(v_disp_active),
        .h_inactive(v_h_inactive)
    );

    wire _unused = &{1'b0, boarden, nibble_reg, function_reg, init_strobe,
                     v_in_vsync, fl_req};

endmodule
