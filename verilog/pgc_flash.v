// Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
//
// Boot loader: after configuration, read the PGC 8088 firmware (64KB, the
// IBM ROMs U44 then U43) from the configuration SPI flash and copy it into
// the external SRAM. The CPU is held in reset until 'done'.
//
// The firmware image is NOT part of this repository (IBM copyright). It is
// programmed into the flash separately, by default at offset 0x0F0000, the
// last 64KB of the 1MB SST26VF080A (see pgc.mk "prog-fw").
//
// SPI mode 0, standard READ (0x03), SCK = clk/2.
//
// This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
// International License, like the rest of the Graphics Gremlin.
//
`default_nettype none
module pgc_flash #(
    parameter [23:0] FLASH_ADDR = 24'h0F0000,
    parameter [16:0] LENGTH     = 17'h10000,
    parameter [18:0] SRAM_BASE  = 19'h60000,
    parameter [15:0] START_DELAY = 16'd2500   // ~100us at 25MHz
) (
    input clk,
    input reset,

    output reg spi_cs_n,
    output reg spi_sck,
    output reg spi_mosi,
    input spi_miso,

    // SRAM write port
    output reg req,
    output reg [18:0] addr,
    output reg [7:0] wdata,
    input gnt,

    output reg done
);

    localparam S_WAIT  = 3'd0;
    localparam S_CMD   = 3'd1;
    localparam S_DATA  = 3'd2;
    localparam S_STORE = 3'd3;
    localparam S_END   = 3'd4;

    reg [2:0] st = S_WAIT;
    reg [15:0] delay = 16'd0;
    reg [31:0] shift_out;
    reg [5:0] bitcnt;
    reg [7:0] shift_in;
    reg [16:0] remaining;

    initial begin
        spi_cs_n = 1'b1;
        spi_sck = 1'b0;
        spi_mosi = 1'b0;
        req = 1'b0;
        done = 1'b0;
    end

    always @(posedge clk) begin
        if (reset) begin
            st <= S_WAIT;
            delay <= 16'd0;
            spi_cs_n <= 1'b1;
            spi_sck <= 1'b0;
            req <= 1'b0;
            done <= 1'b0;
        end else begin
            case (st)
                S_WAIT: begin
                    delay <= delay + 16'd1;
                    if (delay == START_DELAY) begin
                        spi_cs_n <= 1'b0;
                        shift_out <= {8'h03, FLASH_ADDR};
                        spi_mosi <= 1'b0;   // first bit of 0x03
                        bitcnt <= 6'd32;
                        st <= S_CMD;
                    end
                end
                S_CMD: begin
                    // Rising edge: flash samples MOSI. Falling edge: next bit.
                    if (!spi_sck) begin
                        spi_sck <= 1'b1;
                    end else begin
                        spi_sck <= 1'b0;
                        shift_out <= {shift_out[30:0], 1'b0};
                        spi_mosi <= shift_out[30];
                        bitcnt <= bitcnt - 6'd1;
                        if (bitcnt == 6'd1) begin
                            bitcnt <= 6'd8;
                            remaining <= LENGTH;
                            addr <= SRAM_BASE;
                            st <= S_DATA;
                        end
                    end
                end
                S_DATA: begin
                    // Flash shifts out on the falling edge; sample on rising.
                    if (!spi_sck) begin
                        spi_sck <= 1'b1;
                        shift_in <= {shift_in[6:0], spi_miso};
                        bitcnt <= bitcnt - 6'd1;
                    end else begin
                        spi_sck <= 1'b0;
                        if (bitcnt == 6'd0) begin
                            wdata <= shift_in;
                            req <= 1'b1;
                            st <= S_STORE;
                        end
                    end
                end
                S_STORE: begin
                    if (gnt) begin
                        req <= 1'b0;
                        addr <= addr + 19'd1;
                        remaining <= remaining - 17'd1;
                        bitcnt <= 6'd8;
                        if (remaining == 17'd1)
                            st <= S_END;
                        else
                            st <= S_DATA;
                    end
                end
                S_END: begin
                    spi_cs_n <= 1'b1;
                    done <= 1'b1;
                end
                default: st <= S_WAIT;
            endcase
        end
    end

endmodule
