// Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
//
// Verilator testbench for pgc_core:
//   * IS61WV5128 SRAM model (512KB, asynchronous)
//   * SPI flash model (READ 0x03) holding the IBM firmware at 0x0F0000
//   * ISA host model (memory and I/O read/write cycles, honours IOCHRDY)
//   * --emu: CGA emulator jumper on (the firmware then boots in CGA emulation
//     display mode and the host-side CGA registers are tested); --hf: ask
//     for high-function display through C630C
//   * frame grabber on the RGB/sync outputs
//
// Flow: power up, let the core copy the firmware from flash and boot, poll
// the self-test results at C63FB-C63FE, send commands through the output
// FIFO (C6000 / C6300 / C6301) like a host driver, wait for them to be
// consumed, then grab a video frame and dump the framebuffer.
//
// Usage: Vpgc_core --fw pgc_fw.bin [--cmd "ascii commands"]... [--out prefix]
//                  [--max-boot-cycles N] [--settle-frames N] [--progress N]
//                  [--emu] [--hf]
//
// This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
// International License, like the rest of the Graphics Gremlin.

#include "Vpgc_core.h"
#include "verilated.h"
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

static Vpgc_core *top;
static uint64_t cycles = 0;
static std::vector<uint8_t> sram(512 * 1024, 0);
static std::vector<uint8_t> flash(1024 * 1024, 0xFF);
static const uint32_t FW_FLASH_ADDR = 0x0F0000;
static const int V_SYNC_ON = 482;           // must match pgc_video.v

// ---------------------------------------------------------------- SPI flash
struct FlashModel {
    bool prev_sck = false;
    int nbits = 0;
    uint32_t shreg = 0;
    uint32_t addr = 0;
    int dbit = 0;
    uint8_t cmd = 0;
    bool miso = false;
} fl;

static void flash_step() {
    bool cs_n = top->spi_cs_n;
    bool sck = top->spi_sck;
    if (cs_n) {
        fl.nbits = 0;
        fl.dbit = 0;
    } else {
        if (sck && !fl.prev_sck) {          // rising edge: sample MOSI
            if (fl.nbits < 32) {
                fl.shreg = (fl.shreg << 1) | (top->spi_mosi & 1);
                if (++fl.nbits == 32) {
                    fl.cmd = fl.shreg >> 24;
                    fl.addr = fl.shreg & 0xFFFFFF;
                }
            }
        }
        if (!sck && fl.prev_sck) {          // falling edge: shift out data
            if (fl.nbits >= 32 && fl.cmd == 0x03) {
                fl.miso = (flash[fl.addr & 0xFFFFF] >> (7 - fl.dbit)) & 1;
                if (++fl.dbit == 8) {
                    fl.dbit = 0;
                    fl.addr++;
                }
            }
        }
    }
    fl.prev_sck = sck;
}

// ---------------------------------------------------------------- video grab
struct Grab {
    bool prev_vs = true;
    int h = 0, v = 0;
    bool synced = false;
    int frames = 0;
    std::vector<uint8_t> rgb = std::vector<uint8_t>(640 * 480 * 3, 0);
} vg;

static void video_sample() {
    bool vs = top->vsync;                   // active low
    if (!vs && vg.prev_vs) {
        vg.v = V_SYNC_ON;                   // vsync starts at this line, h 0
        vg.h = 0;
        if (vg.synced) vg.frames++;
        vg.synced = true;
    } else if (vg.synced) {
        if (++vg.h == 820) {
            vg.h = 0;
            if (++vg.v == 508) vg.v = 0;
        }
    }
    vg.prev_vs = vs;
    if (vg.synced && vg.h < 640 && vg.v < 480) {
        uint8_t *p = &vg.rgb[(vg.v * 640 + vg.h) * 3];
        p[0] = (top->red << 2) | (top->red >> 4);
        p[1] = (top->green << 1) | (top->green >> 6);
        p[2] = (top->blue << 2) | (top->blue >> 4);
    }
}

// ---------------------------------------------------------------- clocking
static void half(int clk) {
    top->clk = clk;
    top->ram_din = sram[top->ram_a & 0x7FFFF];
    top->spi_miso = fl.miso;
    top->eval();
    if (!top->ram_we_l && top->ram_doe)
        sram[top->ram_a & 0x7FFFF] = top->ram_dout;
    top->ram_din = sram[top->ram_a & 0x7FFFF];
    flash_step();
}

static void tick() {
    half(1);
    half(0);
    cycles++;
    video_sample();
}

static void run(uint64_t n) {
    while (n--) tick();
}

// ---------------------------------------------------------------- ISA host
static void bus_idle() {
    top->bus_memr_l = 1;
    top->bus_memw_l = 1;
    top->bus_ior_l = 1;
    top->bus_iow_l = 1;
    top->bus_aen = 0;
}

static int isa_cycle(uint32_t a, bool io, bool wr, uint8_t d) {
    top->bus_a = a;
    top->bus_din = d;
    run(2);
    if (io) {
        if (wr) top->bus_iow_l = 0; else top->bus_ior_l = 0;
    } else {
        if (wr) top->bus_memw_l = 0; else top->bus_memr_l = 0;
    }
    run(15);                                // ~600 ns strobe
    int waits = 0;
    while (!top->bus_rdy && waits < 10000) { run(1); waits++; }
    run(1);
    int r = top->bus_dir ? top->bus_dout : -1;
    bus_idle();
    run(4);
    return r;
}

static int memr(uint32_t a) { return isa_cycle(a, false, false, 0); }
static void memw(uint32_t a, uint8_t d) { isa_cycle(a, false, true, d); }
static void iow(uint32_t a, uint8_t d) { isa_cycle(a, true, true, d); }

static const uint32_t COMM = 0xC6000;

// Send bytes through the output FIFO the way IBM documents it.
static bool fifo_send(const std::string &s, uint64_t timeout) {
    uint64_t start = cycles;
    size_t i = 0;
    while (i < s.size()) {
        int wp = memr(COMM + 0x300);
        int rp = memr(COMM + 0x301);
        if (wp < 0 || rp < 0) return false;
        int n = 0;
        while (i < s.size() && ((wp + 1) & 0xFF) != rp) {
            memw(COMM + wp, (uint8_t)s[i++]);
            wp = (wp + 1) & 0xFF;
            n++;
        }
        if (n) memw(COMM + 0x300, wp);
        else run(2000);
        if (cycles - start > timeout) return false;
    }
    return true;
}

static bool fifo_drain(uint64_t timeout) {
    uint64_t start = cycles;
    while (cycles - start < timeout) {
        if (memr(COMM + 0x300) == memr(COMM + 0x301)) return true;
        run(5000);
    }
    return false;
}

// ---------------------------------------------------------------- output
static void save_ppm(const char *name, const std::vector<uint8_t> &rgb) {
    FILE *f = fopen(name, "wb");
    if (!f) return;
    fprintf(f, "P6 640 480 255\n");
    fwrite(rgb.data(), 1, rgb.size(), f);
    fclose(f);
}

static void save_fb(const char *name) {
    FILE *f = fopen(name, "wb");
    if (!f) return;
    fprintf(f, "P5 640 480 255\n");
    fwrite(sram.data(), 1, 640 * 480, f);
    fclose(f);
}

int main(int argc, char **argv) {
    Verilated::commandArgs(argc, argv);
    std::string fw = "pgc_fw.bin", out = "pgc_sim";
    std::vector<std::string> cmds;
    uint64_t max_boot = 40000000;
    int settle_frames = 3;
    int progress = 0;
    bool hf = false;
    bool emu = false;
    for (int i = 1; i < argc; i++) {
        std::string a = argv[i];
        if (a == "--fw" && i + 1 < argc) fw = argv[++i];
        else if (a == "--cmd" && i + 1 < argc) cmds.push_back(argv[++i]);
        else if (a == "--out" && i + 1 < argc) out = argv[++i];
        else if (a == "--max-boot-cycles" && i + 1 < argc) max_boot = strtoull(argv[++i], 0, 0);
        else if (a == "--settle-frames" && i + 1 < argc) settle_frames = atoi(argv[++i]);
        else if (a == "--progress" && i + 1 < argc) progress = atoi(argv[++i]);
        else if (a == "--hf") hf = true;
        else if (a == "--emu") emu = true;
    }

    FILE *f = fopen(fw.c_str(), "rb");
    if (!f) { fprintf(stderr, "cannot open firmware %s\n", fw.c_str()); return 2; }
    size_t n = fread(&flash[FW_FLASH_ADDR], 1, 0x10000, f);
    fclose(f);
    printf("firmware: %zu bytes from %s at flash 0x%06X\n", n, fw.c_str(), FW_FLASH_ADDR);

    top = new Vpgc_core;
    bus_idle();
    top->bus_a = 0;
    top->emu_enable = emu;              // switch 1: CGA emulator jumper
    top->comm_alt = 0;
    top->reset = 1;
    run(20);
    top->reset = 0;

    // Boot: firmware copy from flash
    while (!top->cpu_running && cycles < max_boot) run(1000);
    printf("[%10llu] firmware loaded from flash, CPU released from reset\n",
           (unsigned long long)cycles);
    for (int i = 0; i < 16; i++) {
        if (sram[0x60000 + i] != flash[FW_FLASH_ADDR + i]) {
            printf("ERROR: SRAM firmware copy mismatch at %d\n", i);
            return 1;
        }
    }

    // Self test: C63FB=A5 (CPU), C63FC=5A (ROM low), C63FD=55 (ROM high),
    // C63FE=AA (RAM)
    int st[4] = {0, 0, 0, 0};
    while (cycles < max_boot) {
        run(200000);
        for (int i = 0; i < 4; i++) st[i] = memr(COMM + 0x3FB + i);
        if (st[3] == 0xAA || st[3] == 0xFF) break;
    }
    printf("[%10llu] self test C63FB..C63FE = %02X %02X %02X %02X  (expect A5 5A 55 AA)\n",
           (unsigned long long)cycles, st[0] & 0xFF, st[1] & 0xFF, st[2] & 0xFF, st[3] & 0xFF);
    printf("             firmware version C63F8..C63F9 = %02X %02X, display flags C630C/D = %02X %02X\n",
           memr(COMM + 0x3F8) & 0xFF, memr(COMM + 0x3F9) & 0xFF,
           memr(COMM + 0x30C) & 0xFF, memr(COMM + 0x30D) & 0xFF);
    bool post_ok = st[0] == 0xA5 && st[1] == 0x5A && st[2] == 0x55 && st[3] == 0xAA;

    // Let the firmware settle into its command loop
    run(2000000);

    // Display request (C630C): 0 = high-function graphics, 1 = CGA emulation.
    // The firmware boots in CGA emulation and acknowledges in C630D.
    if (hf) {
        memw(COMM + 0x30C, 0);
        uint64_t t0 = cycles;
        int samples = 0;
        while (memr(COMM + 0x30D) != 0 && cycles - t0 < 150000000) {
            if (getenv("PGC_SAMPLE_PC") && samples < 3) {
                // Collect code fetch addresses (ROM range) to find a stuck loop
                std::vector<int> hist(0x10000, 0);
                for (int k = 0; k < 20000; k++) {
                    run(1);
                    uint32_t ad = top->dbg_cpu_addr;
                    if (ad < 0x10000) hist[ad]++;
                }
                printf("  code fetch addresses:");
                for (int k = 0; k < 0x10000; k++) if (hist[k] > 20) printf(" %05X", k);
                printf("\n");
                samples++;
            } else {
                run(20000);
            }
        }
        printf("[%10llu] display request 0 (high-function): acknowledge C630D = %02X\n",
               (unsigned long long)cycles, memr(COMM + 0x30D) & 0xFF);
    }

    // CGA emulator host path: emulator RAM at B8000 and the register shadows
    // the firmware reads (3D8/3D9 -> C63D8/9, 6845 data -> C63E0 + index).
    bool cga_ok = true;
    if (emu) {
        memw(0xB8000, 0x41);
        memw(0xB8001, 0x1E);
        memw(0xBFFFF, 0x5A);
        int c0 = memr(0xB8000), c1 = memr(0xB8001), c2 = memr(0xBFFFF);
        iow(0x3D4, 0x0E);
        iow(0x3D5, 0x01);
        iow(0x3D4, 0x0F);
        iow(0x3D5, 0x23);
        iow(0x3D8, 0x09);
        iow(0x3D9, 0x30);
        int r0e = memr(COMM + 0x3EE), r0f = memr(COMM + 0x3EF);
        int m8 = memr(COMM + 0x3D8), m9 = memr(COMM + 0x3D9);
        int st3da = isa_cycle(0x3DA, true, false, 0);
        cga_ok = c0 == 0x41 && c1 == 0x1E && c2 == 0x5A && r0e == 0x01 && r0f == 0x23 &&
                 m8 == 0x09 && m9 == 0x30 && st3da >= 0;
        printf("[%10llu] CGA host path: B8000=%02X B8001=%02X BFFFF=%02X R14/R15 shadow=%02X %02X "
               "3D8/3D9 shadow=%02X %02X 3DA=%02X -> %s\n", (unsigned long long)cycles,
               c0 & 0xFF, c1 & 0xFF, c2 & 0xFF, r0e & 0xFF, r0f & 0xFF, m8 & 0xFF, m9 & 0xFF,
               st3da & 0xFF, cga_ok ? "ok" : "MISMATCH");
    }

    bool cmd_ok = true;
    for (auto &c : cmds) {
        printf("[%10llu] sending: %s\n", (unsigned long long)cycles, c.c_str());
        if (!fifo_send(c, 200000000)) { printf("ERROR: FIFO send timeout\n"); cmd_ok = false; break; }
        if (!fifo_drain(400000000)) { printf("ERROR: FIFO not drained\n"); cmd_ok = false; break; }
        printf("[%10llu] consumed (rp == wp == %02X)\n", (unsigned long long)cycles,
               memr(COMM + 0x301) & 0xFF);
    }

    // Error FIFO (only filled when the host sets the error enable flag)
    int ewp = memr(COMM + 0x304), erp = memr(COMM + 0x305);
    if (ewp != erp) printf("error FIFO has %d bytes\n", (ewp - erp) & 0xFF);

    // Let drawing finish and grab a full frame
    int f0 = vg.frames;
    int last_report = f0;
    while (vg.frames < f0 + settle_frames) {
        run(10000);
        if (progress && vg.frames >= last_report + progress) {
            last_report = vg.frames;
            int nz = 0;
            for (int i = 0; i < 640 * 480; i++) nz += sram[i] != 0;
            printf("[%10llu] frame %d: %d non-zero pels, C6300..C630F:", (unsigned long long)cycles,
                   vg.frames - f0, nz);
            for (int i = 0; i < 16; i++) printf(" %02X", memr(COMM + 0x300 + i) & 0xFF);
            printf(" cpu@%05X\n", top->dbg_cpu_addr);
        }
    }
    save_ppm((out + "_video.ppm").c_str(), vg.rgb);
    save_fb((out + "_fb.pgm").c_str());
    printf("[%10llu] wrote %s_video.ppm (VGA output) and %s_fb.pgm (raw framebuffer)\n",
           (unsigned long long)cycles, out.c_str(), out.c_str());

    // Simple framebuffer statistics
    int hist[256] = {0};
    for (int i = 0; i < 640 * 480; i++) hist[sram[i]]++;
    printf("framebuffer colours:");
    for (int i = 0; i < 256; i++) if (hist[i]) printf(" %d:%d", i, hist[i]);
    printf("\n");

    if (getenv("PGC_DUMP_LUT_SHADOW")) {
        printf("LUT shadow (display line 481, x 0..31):");
        for (int i = 0; i < 32; i++) printf(" %02X", sram[481 * 640 + i]);
        printf("\n");
    }
    printf("firmware version C63F8..C63F9 = %02X %02X\n",
           memr(COMM + 0x3F8) & 0xFF, memr(COMM + 0x3F9) & 0xFF);

    top->final();
    delete top;
    printf("RESULT: self-test %s, CGA host path %s, commands %s\n", post_ok ? "PASS" : "FAIL",
           emu ? (cga_ok ? "PASS" : "FAIL") : "not tested", cmds.empty() ? "none" : (cmd_ok ? "consumed" : "FAILED"));
    return post_ok && cga_ok && cmd_ok ? 0 : 1;
}
