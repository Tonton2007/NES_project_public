module rom_mem (
    input         clk,
    input  [13:0] prg_addr,    // 16K PRG
    output reg [7:0] prg_dout,
    input  [12:0] chr_addr,    // 8K CHR
    output reg [7:0] chr_dout
);
    reg [7:0] prg_rom [0:16383];
    reg [7:0] chr_rom [0:8191];
    
    initial begin
        $readmemh("prg.hex", prg_rom);
        $readmemh("chr.hex", chr_rom);
    end
    
    always @(posedge clk) begin
        prg_dout <= prg_rom[prg_addr];
        chr_dout <= chr_rom[chr_addr];
    end
endmodule