`timescale 1ns/1ps
//==========================================================================
// v0_mask.v
// Mask register v0, modeled as a flat NUMELEM-bit array, one bit per
// element lane. Written by compare ops (vmseq/vmslt/...), read by
// vmerge.v*m and by masked vector ops (vm bit == 0 case).
//==========================================================================
module v0_mask #(
    parameter NUMELEM = 16,
    parameter IDXW     = 6
) (
    input  wire clk,
    input  wire we,
    input  wire [IDXW-1:0] widx,
    input  wire wdata,
    input  wire [IDXW-1:0] ridx,
    output wire rbit
);
    reg [NUMELEM-1:0] bits;
    integer k;
    initial bits = {NUMELEM{1'b0}};

    assign rbit = bits[ridx];

    always @(posedge clk) begin
        if (we) bits[widx] <= wdata;
    end
endmodule