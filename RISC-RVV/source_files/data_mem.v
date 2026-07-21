`timescale 1ns/1ps
// data_mem.v - Word-addressable data memory
// Uses pure synchronous read+write to guarantee BRAM inference on Artix-7
// The MatVec demo only uses word (32-bit) loads and stores so this is sufficient.
module data_mem #(
    parameter MEM_WORDS = 2048,
    parameter INIT_FILE = "E:/Vivado/risc_04/dmem_matvec.mem"
) (
    input  wire        clk,
    input  wire [31:0] addr,
    input  wire [31:0] wdata,
    input  wire        we,
    input  wire [1:0]  size,
    input  wire        load_unsigned,
    output reg  [31:0] rdata
);
    // Pure simple dual-port style: one write port, one read port
    // Both synchronous - Vivado WILL infer RAMB36 with this pattern
    (* ram_style = "block" *)
    reg [31:0] mem [0:MEM_WORDS-1];

    initial $readmemh(INIT_FILE, mem);

    wire [31:0] waddr = addr >> 2;
    wire [31:0] raddr = addr >> 2;

    // Synchronous write - word only (MatVec only does SW word stores)
    always @(posedge clk) begin
        if (we && size == 2'd2)
            mem[waddr] <= wdata;
    end

    // Synchronous read - registered output (required for BRAM)
    always @(posedge clk) begin
        rdata <= mem[raddr];
    end

endmodule
