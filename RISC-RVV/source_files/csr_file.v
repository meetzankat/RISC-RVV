`timescale 1ns/1ps
//==========================================================================
// csr_file.v  - Synthesis-clean minimal CSR file
//==========================================================================
module csr_file (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [11:0] raddr,
    output reg  [31:0] rdata,
    input  wire        we,
    input  wire [11:0] waddr,
    input  wire [31:0] wdata
);
    (* ram_style = "distributed" *)
    reg [31:0] csrs [0:63];

    wire [5:0] raddr6 = raddr[5:0];
    wire [5:0] waddr6 = waddr[5:0];

    always @(posedge clk)
        rdata <= csrs[raddr6];

    always @(posedge clk)
        if (we) csrs[waddr6] <= wdata;

endmodule
