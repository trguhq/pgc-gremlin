// Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
//
// ISA (host PC) side of the PGC:
//   * C6000-C63FF : 1KB communication area = the first half of the PGC's
//                   2KB local RAM (the real card forces CPUAD10 low for host
//                   accesses). Jumper W2 / switch 2 moves it to C6400-C67FF.
//   * B8000-BFFFF : CGA emulator RAM, when the emulator is enabled: one
//                   16KB half (selected by FUNCTION bit 2, "BANK") mirrored
//                   twice, like the 8088's view at 18000-1FFFF.
//   * 3D0-3DF     : CGA registers, when the emulator is enabled. As on the
//                   processor card (U5/U8/U9), host accesses land in the
//                   PGC's local RAM, where the firmware picks them up:
//                     3D0/3D2/3D4/3D6 -> RAM 0x3D0-0x3D6 (the host
//                                        address); the data byte also
//                                        clocks the 5-bit 6845 index latch
//                                        (U9), on reads too
//                     3D1/3D3/3D5/3D7 -> RAM 0x3E0 + index
//                     3D8-3DF         -> RAM 0x3D8-0x3DF
//                   (the IBM diagnostic detects the emulator by writing
//                   55h/AAh to C63D4 and reading them back from port 3D4)
//                   3DA reads come from hardware (U28): D0 = horizontal
//                   display inactive, D3 = vertical blanking; D1/D2 float.
//
// Host strobes are asynchronous; they are synchronized to clk and the
// access is performed early in the bus cycle. Like the real card (whose U8
// FPLA pulls I/O CH RDY low for every host access), every access except the
// 3DA status read holds IOCHRDY low until it is done: until the read data is
// on the bus, or the write data has been taken (USE_BUS_WAIT = 1). That
// makes the board independent of the PC's ISA clock and wait states: without
// it, comm-area reads needed MEMR# to last about 200 ns, and a fast PC with
// short 8-bit cycles read the previous byte. IOCHRDY goes low combinationally
// as soon as a strobe for the board appears, and an access is taken by level
// (once per strobe), so one that arrives while the sequencer is busy waits
// instead of being missed. IOCHRDY is never held longer than about 2.5 us.
//
// This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
// International License, like the rest of the Graphics Gremlin.
//
`default_nettype none
module pgc_host #(
    parameter USE_BUS_WAIT = 1,
    parameter [18:0] ERAM_BASE = 19'h50000
) (
    input clk,
    input reset,

    input [19:0] bus_a,
    input bus_ior_l,
    input bus_iow_l,
    input bus_memr_l,
    input bus_memw_l,
    input bus_aen,
    input [7:0] bus_din,
    output reg [7:0] bus_dout,
    output bus_dir,
    output bus_rdy,

    input emu_enable,
    input comm_alt,

    // Local RAM port (host has priority; 1-cycle read latency)
    output reg comm_en,
    output reg comm_we,
    output reg [10:0] comm_addr,
    output reg [7:0] comm_wdata,
    input [7:0] comm_rdata,

    // Emulator RAM in SRAM (port 1 of pgc_sram)
    output reg sram_req,
    output reg sram_we,
    output reg [18:0] sram_addr,
    output reg [7:0] sram_wdata,
    input sram_gnt,
    input sram_rvalid,
    input [7:0] sram_rdata,
    input eram_bank,                // FUNCTION bit 2

    // Status for 3DA
    input stat_retrace,             // bit 0: horizontal display inactive
    input stat_vretrace,            // bit 3: vertical blanking

    // Debug / activity
    output reg host_wrote_comm
);

    // ------------------------------------------------------------------
    // Address decode (combinational on the raw bus)
    // ------------------------------------------------------------------
    wire mem_comm = (bus_a[19:10] == {9'b1100_0110_0, comm_alt});    // C6000 or C6400, 1KB
    wire [10:0] comm_off = {1'b0, bus_a[9:0]};
    wire [18:0] eram_addr = ERAM_BASE + {4'd0, eram_bank, bus_a[13:0]};

    wire mem_eram = emu_enable & (bus_a[19:15] == 5'b10111);         // B8000-BFFFF
    wire io_cga   = emu_enable & ~bus_aen & (bus_a[15:4] == 12'h03D);

    // Every 3Dx port reads back (3DA from the status buffer, the rest from
    // the local RAM).
    wire io_readable = io_cga;
    assign bus_dir = ((mem_comm | mem_eram) & ~bus_memr_l) |
                     (io_readable & ~bus_ior_l);

    // ------------------------------------------------------------------
    // Synchronizers. An access is taken once per strobe: `seen` is set when
    // the sequencer takes it and cleared once no strobe is active.
    // ------------------------------------------------------------------
    reg [1:0] memr_s = 2'b11, memw_s = 2'b11, ior_s = 2'b11, iow_s = 2'b11;
    always @(posedge clk) begin
        memr_s <= {memr_s[0], bus_memr_l};
        memw_s <= {memw_s[0], bus_memw_l};
        ior_s  <= {ior_s[0],  bus_ior_l};
        iow_s  <= {iow_s[0],  bus_iow_l};
    end
    reg seen = 1'b0;
    wire no_strobe = memr_s[1] & memw_s[1] & ior_s[1] & iow_s[1];
    wire take_memr = ~seen & ~memr_s[1];
    wire take_memw = ~seen & ~memw_s[1];
    wire take_ior  = ~seen & ~ior_s[1];
    wire take_iow  = ~seen & ~iow_s[1];

    // A strobe for the board, straight from the bus (3DA reads excluded:
    // the status buffer answers at once, as on the card)
    wire stb_board = ((mem_comm | mem_eram) & (~bus_memr_l | ~bus_memw_l)) |
                     (io_cga & (~bus_iow_l | (~bus_ior_l & (bus_a[3:0] != 4'hA))));

    // ------------------------------------------------------------------
    // Access sequencer
    // ------------------------------------------------------------------
    localparam S_IDLE    = 3'd0;
    localparam S_WDELAY  = 3'd1;
    localparam S_COMM_RD = 3'd2;
    localparam S_SRAM    = 3'd3;
    localparam S_SRAM_RD = 3'd4;
    localparam S_COMM_RD2 = 3'd5;

    reg [2:0] st = S_IDLE;
    reg [1:0] wdelay;
    reg [2:0] kind;                 // what the latched cycle targets
    localparam K_COMM = 3'd0, K_ERAM = 3'd1, K_IO = 3'd2;
    reg is_write;
    reg [19:0] a_q;
    reg [4:0] crtc_index = 5'd0;
    reg wait_hold = 1'b0;           // the sequencer has an access in progress
    reg rd_even = 1'b0;             // read of 3D0/2/4/6: reload the index latch
    reg [5:0] wait_cnt = 6'd0;      // IOCHRDY time limit
    reg wait_abort = 1'b0;

    // Local RAM address of a 3Dx port
    function [10:0] io_ram_addr(input [3:0] a, input [4:0] idx);
        if (a[3] | ~a[0])
            io_ram_addr = {7'b0111101, a};          // 0x3D0 + n (even, 3D8-3DF)
        else
            io_ram_addr = {6'b011111, idx};         // 0x3E0 + index
    endfunction

    wire [7:0] status_3da = {4'b1111, stat_vretrace, 2'b11, stat_retrace};

    // IOCHRDY: low from the start of the strobe until the access is done
    wire hold_bus = wait_hold | (stb_board & ~seen);
    assign bus_rdy = (USE_BUS_WAIT != 0) ? ~(hold_bus & ~wait_abort) : 1'b1;

    always @(posedge clk) begin
        if (no_strobe) begin
            wait_cnt <= 6'd0;
            wait_abort <= 1'b0;
        end else if (hold_bus & ~wait_abort) begin
            wait_cnt <= wait_cnt + 6'd1;
            if (wait_cnt == 6'd61)          // 2.5 us: give the bus back
                wait_abort <= 1'b1;
        end
    end

    always @(posedge clk) begin
        comm_en <= 1'b0;
        comm_we <= 1'b0;
        host_wrote_comm <= 1'b0;
        if (no_strobe)
            seen <= 1'b0;
        if (reset) begin
            st <= S_IDLE;
            sram_req <= 1'b0;
            wait_hold <= 1'b0;
            seen <= 1'b0;
        end else begin
            // Live status register for polling loops
            if (io_cga & ~bus_ior_l & (bus_a[3:0] == 4'hA))
                bus_dout <= status_3da;

            case (st)
                S_IDLE: begin
                    wait_hold <= 1'b0;
                    if (take_memr & (mem_comm | mem_eram)) begin
                        seen <= 1'b1;
                        wait_hold <= 1'b1;
                        a_q <= bus_a;
                        is_write <= 1'b0;
                        if (mem_comm) begin
                            comm_en <= 1'b1;
                            comm_addr <= comm_off;
                            st <= S_COMM_RD;
                        end else begin
                            sram_req <= 1'b1;
                            sram_we <= 1'b0;
                            sram_addr <= eram_addr;
                            st <= S_SRAM;
                        end
                    end else if (take_memw & (mem_comm | mem_eram)) begin
                        seen <= 1'b1;
                        wait_hold <= 1'b1;
                        a_q <= bus_a;
                        is_write <= 1'b1;
                        kind <= mem_comm ? K_COMM : K_ERAM;
                        comm_addr <= comm_off;
                        wdelay <= 2'd2;
                        st <= S_WDELAY;
                    end else if (take_ior & io_readable) begin
                        seen <= 1'b1;
                        a_q <= bus_a;
                        if (bus_a[3:0] != 4'hA) begin
                            wait_hold <= 1'b1;
                            comm_en <= 1'b1;
                            comm_addr <= io_ram_addr(bus_a[3:0], crtc_index);
                            rd_even <= ~bus_a[3] & ~bus_a[0];
                            st <= S_COMM_RD;
                        end
                    end else if (take_iow & io_cga) begin
                        seen <= 1'b1;
                        wait_hold <= 1'b1;
                        a_q <= bus_a;
                        is_write <= 1'b1;
                        kind <= K_IO;
                        wdelay <= 2'd2;
                        st <= S_WDELAY;
                    end
                end
                S_WDELAY: begin
                    // ISA write data is valid shortly after the strobe; wait
                    // a couple of cycles beyond synchronization, then latch
                    // (IOCHRDY keeps the strobe and data there meanwhile).
                    if (wdelay != 2'd0) begin
                        wdelay <= wdelay - 2'd1;
                    end else begin
                        case (kind)
                            K_COMM: begin
                                comm_en <= 1'b1;
                                comm_we <= 1'b1;
                                comm_wdata <= bus_din;
                                host_wrote_comm <= 1'b1;
                                wait_hold <= 1'b0;
                                st <= S_IDLE;
                            end
                            K_ERAM: begin
                                sram_req <= 1'b1;
                                sram_we <= 1'b1;
                                sram_addr <= ERAM_BASE + {4'd0, eram_bank, a_q[13:0]};
                                sram_wdata <= bus_din;
                                st <= S_SRAM;
                            end
                            default: begin  // K_IO
                                comm_en <= 1'b1;
                                comm_we <= 1'b1;
                                comm_wdata <= bus_din;
                                comm_addr <= io_ram_addr(a_q[3:0], crtc_index);
                                if (a_q[3] == 1'b0 && a_q[0] == 1'b0)
                                    crtc_index <= bus_din[4:0];     // 6845 index
                                wait_hold <= 1'b0;
                                st <= S_IDLE;
                            end
                        endcase
                    end
                end
                S_COMM_RD: begin
                    // comm_en was registered last edge; the RAM latches
                    // its output at this edge.
                    st <= S_COMM_RD2;
                end
                S_COMM_RD2: begin
                    bus_dout <= comm_rdata;
                    if (rd_even)
                        crtc_index <= comm_rdata[4:0];
                    rd_even <= 1'b0;
                    wait_hold <= 1'b0;
                    st <= S_IDLE;
                end
                S_SRAM: begin
                    if (sram_gnt) begin
                        sram_req <= 1'b0;
                        if (is_write)
                            wait_hold <= 1'b0;
                        st <= is_write ? S_IDLE : S_SRAM_RD;
                    end
                end
                S_SRAM_RD: begin
                    if (sram_rvalid) begin
                        bus_dout <= sram_rdata;
                        wait_hold <= 1'b0;
                        st <= S_IDLE;
                    end
                end
                default: st <= S_IDLE;
            endcase
        end
    end

endmodule
