`timescale 1ns/1ps
//==========================================================================
// regfile.v  - Synthesis-clean scalar register file
// 32×32-bit, x0 hardwired to 0.
// Vivado infers this as distributed RAM (LUT-RAM) automatically.
//==========================================================================
module regfile (
    input  wire        clk,
    input  wire        we,
    input  wire [4:0]  rd_addr,
    input  wire [31:0] rd_data,
    input  wire [4:0]  rs1_addr,
    input  wire [4:0]  rs2_addr,
    output wire [31:0] rs1_data,
    output wire [31:0] rs2_data
);
    // 31 registers (x1..x31); x0 is always 0
    (* ram_style = "distributed" *)
    reg [31:0] regs [1:31];

    assign rs1_data = (rs1_addr == 5'd0) ? 32'b0 : regs[rs1_addr];
    assign rs2_data = (rs2_addr == 5'd0) ? 32'b0 : regs[rs2_addr];

    always @(posedge clk) begin
        if (we && rd_addr != 5'd0)
            regs[rd_addr] <= rd_data;
    end
endmodule