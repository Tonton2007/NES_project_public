//------------------------------------------------------------------------------
// nes_video.sv (revised)
// Bridges a 256x240 NES framebuffer to a 720x480p HDMI scan.
// True dual-port BRAM: write port runs on clk_nes, read port on clk_pixel.
// 7-series BRAM handles this CDC natively (no extra synchronization needed
// because each port has independent timing).
//------------------------------------------------------------------------------

`default_nettype none

module nes_video (
    // Read side - HDMI clock domain
    input  wire        clk_pixel,
    input  wire        reset,
    input  wire [9:0]  cx,
    input  wire [9:0]  cy,
    output reg  [23:0] rgb,

    // Write side - NES clock domain
    input  wire        clk_nes,
    input  wire        fb_we,
    input  wire [7:0]  fb_wx,        // 0..255 NES pixel x
    input  wire [7:0]  fb_wy,        // 0..239 NES pixel y
    input  wire [5:0]  fb_wcolor     // NES palette index
);

    //--------------------------------------------------------------------------
    // Active-region map: center 512x480 NES image in 720x480 HDMI active.
    //--------------------------------------------------------------------------
    localparam int H_ACTIVE = 720;
    localparam int V_ACTIVE = 480;
    localparam int NES_W    = 256;
    localparam int NES_H    = 240;
    localparam int IMG_W    = NES_W * 2;
    localparam int IMG_H    = NES_H * 2;
    localparam int H_OFFSET = (H_ACTIVE - IMG_W)/2;  // 104

    wire in_active = (cx < H_ACTIVE) && (cy < V_ACTIVE);
    wire in_image  = in_active
                     && (cx >= H_OFFSET)
                     && (cx <  H_OFFSET + IMG_W);

    wire [7:0] nes_x_next = (cx - H_OFFSET) >> 1;
    wire [7:0] nes_y_next = cy[8:1];

    //--------------------------------------------------------------------------
    // True dual-port framebuffer: 256x240 = 61,440 bytes (8-bit cells, low
    // 6 bits used for palette index). Inferred as block RAM with independent
    // clocks on each port.
    //--------------------------------------------------------------------------
    (* ram_style = "block" *)
    reg [7:0] framebuffer [0:NES_W*NES_H-1];

    // Init pattern - solid dark gray so we can tell whether NES writes are
    // happening (anything that's not dark gray means the NES wrote there)
    integer i;
    initial begin
        for (i = 0; i < NES_W*NES_H; i = i + 1)
            framebuffer[i] = 8'h2D;  // NES palette 0x2D - medium gray
    end

    // Read port - HDMI clock domain
    wire [15:0] fb_raddr = {nes_y_next, nes_x_next};
    reg  [7:0]  fb_rdata;
    always @(posedge clk_pixel) begin
        fb_rdata <= framebuffer[fb_raddr];
    end

    // Write port - NES clock domain
    wire [15:0] fb_waddr = {fb_wy, fb_wx};
    always @(posedge clk_nes) begin
        if (fb_we)
            framebuffer[fb_waddr] <= {2'b00, fb_wcolor};
    end

    //--------------------------------------------------------------------------
    // NES palette ROM (24-bit RGB).
    //--------------------------------------------------------------------------
    reg [23:0] palette [0:63];
    initial begin
        palette[ 0] = 24'h545454; palette[ 1] = 24'h001E74;
        palette[ 2] = 24'h081090; palette[ 3] = 24'h300088;
        palette[ 4] = 24'h440064; palette[ 5] = 24'h5C0030;
        palette[ 6] = 24'h540400; palette[ 7] = 24'h3C1800;
        palette[ 8] = 24'h202A00; palette[ 9] = 24'h083A00;
        palette[10] = 24'h004000; palette[11] = 24'h003C00;
        palette[12] = 24'h00323C; palette[13] = 24'h000000;
        palette[14] = 24'h000000; palette[15] = 24'h000000;
        palette[16] = 24'h989698; palette[17] = 24'h084CC4;
        palette[18] = 24'h3032EC; palette[19] = 24'h5C1EE4;
        palette[20] = 24'h8814B0; palette[21] = 24'hA01464;
        palette[22] = 24'h982220; palette[23] = 24'h783C00;
        palette[24] = 24'h545A00; palette[25] = 24'h287200;
        palette[26] = 24'h087C00; palette[27] = 24'h007628;
        palette[28] = 24'h006678; palette[29] = 24'h000000;
        palette[30] = 24'h000000; palette[31] = 24'h000000;
        palette[32] = 24'hECEEEC; palette[33] = 24'h4C9AEC;
        palette[34] = 24'h787CEC; palette[35] = 24'hB062EC;
        palette[36] = 24'hE454EC; palette[37] = 24'hEC58B4;
        palette[38] = 24'hEC6A64; palette[39] = 24'hD48820;
        palette[40] = 24'hA0AA00; palette[41] = 24'h74C400;
        palette[42] = 24'h4CD020; palette[43] = 24'h38CC6C;
        palette[44] = 24'h38B4CC; palette[45] = 24'h3C3C3C;
        palette[46] = 24'h000000; palette[47] = 24'h000000;
        palette[48] = 24'hECEEEC; palette[49] = 24'hA8CCEC;
        palette[50] = 24'hBCBCEC; palette[51] = 24'hD4B2EC;
        palette[52] = 24'hECAEEC; palette[53] = 24'hECAED4;
        palette[54] = 24'hECB4B0; palette[55] = 24'hE4C490;
        palette[56] = 24'hCCD278; palette[57] = 24'hB4DE78;
        palette[58] = 24'hA8E290; palette[59] = 24'h98E2B4;
        palette[60] = 24'hA0D6E4; palette[61] = 24'hA0A2A0;
        palette[62] = 24'h000000; palette[63] = 24'h000000;
    end

    //--------------------------------------------------------------------------
    // Output stage
    //--------------------------------------------------------------------------
    reg in_image_d;
    always @(posedge clk_pixel) begin
        in_image_d <= in_image;
        if (reset) begin
            rgb <= 24'h000000;
        end else if (in_image_d) begin
            rgb <= palette[fb_rdata[5:0]];
        end else begin
            rgb <= 24'h000000;
        end
    end

endmodule

`default_nettype wire
