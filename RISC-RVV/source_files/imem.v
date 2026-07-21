`timescale 1ns/1ps
// imem.v - Instruction memory, read-only BRAM
module imem #(
    parameter MEM_WORDS = 1024,
    parameter INIT_FILE = "E:/Vivado/risc_04/imem_prog.mem"
) (
    input  wire        clk,
    input  wire [31:0] addr,
    output reg  [31:0] data
);
    (* ram_style = "block" *)
    reg [31:0] mem [0:MEM_WORDS-1];

    initial $readmemh(INIT_FILE, mem);

    // Pure synchronous registered read - guaranteed BRAM inference
    always @(posedge clk)
        data <= mem[addr[31:2]];

endmodule
