//------------------------------------------------------------------------------
// hdmi_top.sv (revised)
// Drives a 256x240 NES-format framebuffer to HDMI 720x480p60 with 2x scale +
// horizontal pillarbox. Framebuffer is currently a checkerboard preloaded in
// nes_video.sv; later, the write port will come from the PPU.
//------------------------------------------------------------------------------

`default_nettype none

module hdmi_top (
    input  wire        sysclk,
    output wire        hdmi_tx_clk_p,
    output wire        hdmi_tx_clk_n,
    output wire [2:0]  hdmi_tx_p,
    output wire [2:0]  hdmi_tx_n,
    input  wire        hdmi_tx_hpd,
    output wire [3:0]  led
);

    //--------------------------------------------------------------------------
    // Clocking (unchanged from previous bring-up)
    //--------------------------------------------------------------------------
    wire clk_pixel, clk_pixel_x5, clk_locked;

    clk_wiz_0 u_clk_wiz (
        .clk_in1  (sysclk),
        .reset    (1'b0),
        .locked   (clk_locked),
        .clk_out1 (clk_pixel),
        .clk_out2 (clk_pixel_x5)
    );

    reg [3:0] reset_sr = 4'b1111;
    always @(posedge clk_pixel or negedge clk_locked) begin
        if (!clk_locked) reset_sr <= 4'b1111;
        else             reset_sr <= {reset_sr[2:0], 1'b0};
    end
    wire reset = reset_sr[3];

    //--------------------------------------------------------------------------
    // HDMI core
    //--------------------------------------------------------------------------
    wire [9:0] cx, cy;
    wire [23:0] rgb;
    wire [2:0] tmds;
    wire       tmds_clock;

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
        .reset                (reset),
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

    //--------------------------------------------------------------------------
    // NES framebuffer -> HDMI mapper.
    // Write port tied off; nes_video preloads a checkerboard.
    //--------------------------------------------------------------------------
    nes_video u_nes_video (
        .clk_pixel  (clk_pixel),
        .reset      (reset),
        .cx         (cx),
        .cy         (cy),
        .fb_we      (1'b0),
        .fb_waddr   (16'd0),
        .fb_wdata   (8'd0),
        .rgb        (rgb)
    );

    //--------------------------------------------------------------------------
    // TMDS differential outputs
    //--------------------------------------------------------------------------
    OBUFDS #(.IOSTANDARD("TMDS_33")) obufds_d0  (.I(tmds[0]),    .O(hdmi_tx_p[0]),   .OB(hdmi_tx_n[0]));
    OBUFDS #(.IOSTANDARD("TMDS_33")) obufds_d1  (.I(tmds[1]),    .O(hdmi_tx_p[1]),   .OB(hdmi_tx_n[1]));
    OBUFDS #(.IOSTANDARD("TMDS_33")) obufds_d2  (.I(tmds[2]),    .O(hdmi_tx_p[2]),   .OB(hdmi_tx_n[2]));
    OBUFDS #(.IOSTANDARD("TMDS_33")) obufds_clk (.I(tmds_clock), .O(hdmi_tx_clk_p),  .OB(hdmi_tx_clk_n));

    //--------------------------------------------------------------------------
    // LEDs
    //--------------------------------------------------------------------------
    reg [24:0] heartbeat = 0;
    always @(posedge clk_pixel) heartbeat <= heartbeat + 1'b1;

    assign led[0] = clk_locked;
    assign led[1] = hdmi_tx_hpd;
    assign led[2] = heartbeat[24];
    assign led[3] = (cy >= 10'd480);

endmodule

`default_nettype wire

