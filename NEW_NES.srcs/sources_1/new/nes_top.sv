//------------------------------------------------------------------------------
// nes_top.sv  --  Multi-mapper version with PS-side USB controller bridge
// Top-level for FPGA NES on Zybo Z7-20.
//
// HISTORY:
//   v1: NROM-128 only, no controller, hardcoded MAPPER_FLAGS for DEMO.nes.
//   v2: Added Zynq PS bridge for USB controller via AXI joypad register.
//   v3: Multi-mapper-ready cart_memory + mapper_flags.vh include
//   v4 (this): drops the include - MAPPER_FLAGS is a literal hex value pasted
//              from nes_to_mem.py output. Easier to swap, no include-path
//              gymnastics.
//
// To swap ROMs:
//   1. Run: python nes_to_mem.py YourGame.nes
//      Produces prg_rom.mem, chr_rom.mem, and prints a MAPPER_FLAGS hex value.
//   2. Paste that hex value into MAPPER_FLAGS below.
//   3. Update cart_memory parameter overrides if the script reports different
//      PRG_SIZE_LOG2 / CHR_SIZE_LOG2 / CHR_IS_RAM than the current values.
//   4. Rebuild bitstream.
//
// Quick reference for common games:
//   Concentration Room (NROM-128, vertical):  32'h04004100
//   Donkey Kong (NROM-128, vertical):         32'h04004100
//   Donkey Kong (NROM-256, vertical):         32'h08004200
//   Super Mario Bros. (NROM-256, vertical):   32'h08004200
//   Run the script to confirm for any specific ROM.
//
// Clocking:
//   125 MHz sysclk -> Clocking Wizard "clk_wiz_0":
//     clk_out1 = 27.000 MHz  (HDMI pixel)
//     clk_out2 = 135.000 MHz (HDMI 5x serial)
//     clk_out3 = 21.477 MHz  (NES master clock)
//
// The PS provides its own 100 MHz FCLK_CLK0 internally to the AXI interconnect
// and joypad bridge - we don't need to feed it a clock from the PL.
//------------------------------------------------------------------------------

`default_nettype none

module nes_top (
    input  wire        sysclk,

    // HDMI TX
    output wire        hdmi_tx_clk_p,
    output wire        hdmi_tx_clk_n,
    output wire [2:0]  hdmi_tx_p,
    output wire [2:0]  hdmi_tx_n,
    input  wire        hdmi_tx_hpd,

    output wire [3:0]  led,

    // Zynq PS DDR3 - these go straight to the physical DDR pins
    inout  wire [14:0] DDR_addr,
    inout  wire [2:0]  DDR_ba,
    inout  wire        DDR_cas_n,
    inout  wire        DDR_ck_n,
    inout  wire        DDR_ck_p,
    inout  wire        DDR_cke,
    inout  wire        DDR_cs_n,
    inout  wire [3:0]  DDR_dm,
    inout  wire [31:0] DDR_dq,
    inout  wire [3:0]  DDR_dqs_n,
    inout  wire [3:0]  DDR_dqs_p,
    inout  wire        DDR_odt,
    inout  wire        DDR_ras_n,
    inout  wire        DDR_reset_n,
    inout  wire        DDR_we_n,

    // Zynq PS fixed I/O - clock, JTAG, MIO pins, USB
    inout  wire        FIXED_IO_ddr_vrn,
    inout  wire        FIXED_IO_ddr_vrp,
    inout  wire [53:0] FIXED_IO_mio,
    inout  wire        FIXED_IO_ps_clk,
    inout  wire        FIXED_IO_ps_porb,
    inout  wire        FIXED_IO_ps_srstb
);

    //--------------------------------------------------------------------------
    // Clocking
    //--------------------------------------------------------------------------
    wire clk_pixel, clk_pixel_x5, clk_nes, clk_locked;

    clk_wiz_0 u_clk_wiz (
        .clk_in1  (sysclk),
        .reset    (1'b0),
        .locked   (clk_locked),
        .clk_out1 (clk_pixel),
        .clk_out2 (clk_pixel_x5),
        .clk_out3 (clk_nes)
    );

    // Reset synchronizers - one per clock domain
    reg [3:0] rst_pixel_sr = 4'b1111;
    always @(posedge clk_pixel or negedge clk_locked) begin
        if (!clk_locked) rst_pixel_sr <= 4'b1111;
        else             rst_pixel_sr <= {rst_pixel_sr[2:0], 1'b0};
    end
    wire reset_pixel = rst_pixel_sr[3];

    reg [3:0] rst_nes_sr = 4'b1111;
    always @(posedge clk_nes or negedge clk_locked) begin
        if (!clk_locked) rst_nes_sr <= 4'b1111;
        else             rst_nes_sr <= {rst_nes_sr[2:0], 1'b0};
    end
    wire reset_nes = rst_nes_sr[3];

    //==========================================================================
    // NES core (FPGANES)
    //
    // MAPPER_FLAGS bit layout (per FPGANES MultiMapper):
    //   [7:0]   = mapper number
    //   [13:8]  = PRG size in 16KB banks
    //   [14]    = mirroring (0=horizontal, 1=vertical)
    //   [15]    = chr_allow / has CHR-RAM
    //   [16]    = battery
    //   [29:26] = CHR size in 8KB banks
    //
    // Replace the value below with whatever nes_to_mem.py reports for your
    // target ROM. The value below is for NROM-128, vertical mirroring,
    // CHR-ROM (Concentration Room / DEMO.nes).
    //==========================================================================
    localparam [31:0] MAPPER_FLAGS = 32'h08004200;  // NROM-256, vertical mirroring, 32KB PRG, 8KB CHR

    wire [5:0]  nes_color;
    wire [15:0] nes_sample;
    wire        joypad_strobe;
    wire [1:0]  joypad_clock_w;
    wire [4:0]  audio_channels = 5'b00000;

    wire [21:0] memory_addr;
    wire        memory_read_cpu, memory_read_ppu, memory_write;
    wire [7:0]  memory_dout;
    wire [7:0]  memory_din_cpu, memory_din_ppu;

    wire [8:0]  nes_cycle, nes_scanline;
    wire [31:0] dbgadr;
    wire [1:0]  dbgctr;

    //--------------------------------------------------------------------------
    // Joypad data routing
    // Player 1 controller bit comes from the AXI joypad bridge (PS-side USB).
    // Player 2 is unused for now.
    //--------------------------------------------------------------------------
    wire ctrl1_data;
    wire [1:0] joypad_data = {1'b0, ctrl1_data};

    NES nes_core (
        .clk           (clk_nes),
        .reset         (reset_nes),
        .ce            (1'b1),
        .mapper_flags  (MAPPER_FLAGS),
        .sample        (nes_sample),
        .color         (nes_color),
        .joypad_strobe (joypad_strobe),
        .joypad_clock  (joypad_clock_w),
        .joypad_data   (joypad_data),
        .audio_channels(audio_channels),
        .memory_addr   (memory_addr),
        .memory_read_cpu(memory_read_cpu),
        .memory_din_cpu(memory_din_cpu),
        .memory_read_ppu(memory_read_ppu),
        .memory_din_ppu(memory_din_ppu),
        .memory_write  (memory_write),
        .memory_dout   (memory_dout),
        .cycle         (nes_cycle),
        .scanline      (nes_scanline),
        .dbgadr        (dbgadr),
        .dbgctr        (dbgctr)
    );

    //==========================================================================
    // Block Design (Zynq PS + AXI Interconnect + nes_joypad_axi bridge)
    //==========================================================================
  

    //==========================================================================
    // PPU pixel -> framebuffer write port
    //==========================================================================
    wire [8:0] cyc = nes_cycle;
    wire [8:0] scn = nes_scanline;

    wire visible_scanline = (scn < 9'd240);
    wire visible_dot      = (cyc >= 9'd1) && (cyc <= 9'd256);
    wire fb_we            = visible_scanline && visible_dot;
    wire [7:0] fb_wx      = cyc[7:0] - 8'd1;
    wire [7:0] fb_wy      = scn[7:0];

    //==========================================================================
    // Cart memory backing store
    //
    // PRG_SIZE_LOG2 / CHR_SIZE_LOG2:
    //   These should be at least large enough to hold the loaded ROM. Keep
    //   them small for the BRAM budget. nes_to_mem.py prints the right
    //   values for whichever ROM you're loading.
    //
    //     NROM-128 (16KB PRG, 8KB CHR):  PRG_SIZE_LOG2=14, CHR_SIZE_LOG2=13
    //     NROM-256 (32KB PRG, 8KB CHR):  PRG_SIZE_LOG2=15, CHR_SIZE_LOG2=13
    //     MMC1 Zelda (128KB, CHR-RAM):   PRG_SIZE_LOG2=17, CHR_SIZE_LOG2=13
    //     MMC3 SMB3 (256KB, 256KB):      PRG_SIZE_LOG2=18, CHR_SIZE_LOG2=18
    //
    // CHR_IS_RAM:
    //   0 = CHR-ROM, loaded from chr_rom.mem (NROM, MMC3, MMC1+CHR-ROM)
    //   1 = CHR-RAM, zero-initialized, writable (UNROM, AxROM, MMC1+CHR-RAM)
    //==========================================================================
    cart_memory #(
        .PRG_SIZE_LOG2(15),     // 32 KB - matches current prg_rom.mem / NROM-256
        .CHR_SIZE_LOG2(13),     //  8 KB - matches current chr_rom.mem / NROM CHR-ROM
        .CHR_IS_RAM(1'b0)       // CHR-ROM
    ) u_cart (
        .clk            (clk_nes),
        .ce             (1'b1),
        .memory_addr    (memory_addr),
        .memory_read_cpu(memory_read_cpu),
        .memory_read_ppu(memory_read_ppu),
        .memory_write   (memory_write),
        .memory_dout    (memory_dout),
        .memory_din_cpu (memory_din_cpu),
        .memory_din_ppu (memory_din_ppu)
    );

    //==========================================================================
    // HDMI core
    //==========================================================================
    wire [9:0]  cx, cy;
    wire [23:0] rgb;
    wire [2:0]  tmds;
    wire        tmds_clock;

    hdmi #(
        .VIDEO_ID_CODE        (2),
        .DVI_OUTPUT           (1'b0),
        .VIDEO_REFRESH_RATE   (60.0),
        .AUDIO_RATE           (32000),
        .AUDIO_BIT_WIDTH      (16),
        .START_X              (0),
        .START_Y              (0)
    ) u_hdmi (
        .clk_pixel_x5         (clk_pixel_x5),
        .clk_pixel            (clk_pixel),
        .clk_audio            (1'b0),
        .reset                (reset_pixel),
        .rgb                  (rgb),
        .audio_sample_word    ('{16'd0, 16'd0}),
        .tmds                 (tmds),
        .tmds_clock           (tmds_clock),
        .cx                   (cx),
        .cy                   (cy),
        .frame_width          (),
        .frame_height         (),
        .screen_width         (),
        .screen_height        ()
    );

    //==========================================================================
    // NES framebuffer -> HDMI mapper
    //==========================================================================
    nes_video u_nes_video (
        .clk_pixel  (clk_pixel),
        .reset      (reset_pixel),
        .cx         (cx),
        .cy         (cy),
        .rgb        (rgb),

        .clk_nes    (clk_nes),
        .fb_we      (fb_we),
        .fb_wx      (fb_wx),
        .fb_wy      (fb_wy),
        .fb_wcolor  (nes_color)
    );

    //==========================================================================
    // TMDS differential outputs
    //==========================================================================
    OBUFDS #(.IOSTANDARD("TMDS_33")) obufds_d0  (.I(tmds[0]),    .O(hdmi_tx_p[0]),   .OB(hdmi_tx_n[0]));
    OBUFDS #(.IOSTANDARD("TMDS_33")) obufds_d1  (.I(tmds[1]),    .O(hdmi_tx_p[1]),   .OB(hdmi_tx_n[1]));
    OBUFDS #(.IOSTANDARD("TMDS_33")) obufds_d2  (.I(tmds[2]),    .O(hdmi_tx_p[2]),   .OB(hdmi_tx_n[2]));
    OBUFDS #(.IOSTANDARD("TMDS_33")) obufds_clk (.I(tmds_clock), .O(hdmi_tx_clk_p),  .OB(hdmi_tx_clk_n));

    //==========================================================================
    // LEDs - status indicators
    //==========================================================================
    reg [24:0] hb_pixel = 0;
    always @(posedge clk_pixel) hb_pixel <= hb_pixel + 1'b1;

    reg [24:0] hb_nes = 0;
    always @(posedge clk_nes) hb_nes <= hb_nes + 1'b1;

    assign led[0] = clk_locked;       // PLL locked
    assign led[1] = hdmi_tx_hpd;      // HDMI sink connected
    assign led[2] = hb_pixel[24];     // Pixel clock alive
    assign led[3] = hb_nes[24];       // NES clock alive

endmodule

`default_nettype wire


