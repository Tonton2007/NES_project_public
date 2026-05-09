// apu_stub.v
// Minimal APU stub. Matches the port list of the real FPGANES APU module so
// nes.v compiles. Returns silence and never requests DMA. Swap for the real
// apu.v once video bring-up is working.
//
// Port list mirrors apu.v line 624.

module APU(
    input         clk,
    input         ce,
    input         reset,
    input  [4:0]  ADDR,
    input  [7:0]  DIN,
    output [7:0]  DOUT,
    input         MW,
    input         MR,
    input  [4:0]  audio_channels,
    output [15:0] Sample,
    output        DmaReq,
    input         DmaAck,
    output [15:0] DmaAddr,
    input  [7:0]  DmaData,
    output        odd_or_even,
    output        IRQ
);

    // CPU sees zeros on read. Most writes are simply ignored.
    assign DOUT       = 8'h00;
    assign Sample     = 16'h0000;
    assign DmaReq     = 1'b0;
    assign DmaAddr    = 16'h0000;
    assign IRQ        = 1'b0;

    // odd_or_even must still toggle - DmaController in nes.v uses it to decide
    // even/odd cycles for sprite DMA. APU drives it low on reset and toggles
    // each ce cycle. Keeping that behavior so DMA works correctly.
    reg internal_clock;
    always @(posedge clk) begin
        if (reset)
            internal_clock <= 1'b0;
        else if (ce)
            internal_clock <= ~internal_clock;
    end
    assign odd_or_even = internal_clock;

    // Suppress unused-input warnings
    wire _unused = &{1'b0, ADDR, DIN, MW, MR, audio_channels, DmaAck, DmaData, 1'b0};

endmodule
