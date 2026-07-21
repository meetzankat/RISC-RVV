`timescale 1ns/1ps
//==========================================================================
// alu.v
// Scalar ALU. Implements every RV32I register-register / register-
// immediate arithmetic, logic, shift and compare operation, selected
// by the alu_op code produced by scalar_ctrl. Also produces the
// individual branch-condition flags used by control flow logic.
//==========================================================================
`include "rv32i_rvv_defines.vh"

module alu (
    input  wire [31:0] a,
    input  wire [31:0] b,
    input  wire [4:0]  alu_op,
    output reg  [31:0] result,

    // dedicated comparator operand pair for branches. Branches need
    // rs1 vs rs2 compared directly, but `a`/`b` above are simultaneously
    // used for address generation (a=rs1, b=imm) on load/store/jalr, so a
    // second always-rs1-vs-rs2 input pair avoids that conflict entirely.
    input  wire [31:0] cmp_a,
    input  wire [31:0] cmp_b,

    // branch condition outputs (computed from cmp_a,cmp_b; control unit
    // selects the relevant one based on funct3 for BRANCH instructions)
    output wire        flag_eq,
    output wire        flag_ne,
    output wire        flag_lt,   // signed  cmp_a < cmp_b
    output wire        flag_ge,   // signed  cmp_a >= cmp_b
    output wire        flag_ltu,  // unsigned cmp_a < cmp_b
    output wire        flag_geu   // unsigned cmp_a >= cmp_b
);

    wire signed [31:0] a_s = a;
    wire signed [31:0] b_s = b;
    wire signed [31:0] cmp_a_s = cmp_a;
    wire signed [31:0] cmp_b_s = cmp_b;

    assign flag_eq  = (cmp_a == cmp_b);
    assign flag_ne  = (cmp_a != cmp_b);
    assign flag_lt  = (cmp_a_s <  cmp_b_s);
    assign flag_ge  = (cmp_a_s >= cmp_b_s);
    assign flag_ltu = (cmp_a  <  cmp_b);
    assign flag_geu = (cmp_a  >= cmp_b);

    always @(*) begin
        case (alu_op)
            `ALU_ADD:    result = a + b;
            `ALU_SUB:    result = a - b;
            `ALU_SLL:    result = a << b[4:0];
            `ALU_SLT:    result = (a_s < b_s) ? 32'd1 : 32'd0;
            `ALU_SLTU:   result = (a  < b)    ? 32'd1 : 32'd0;
            `ALU_XOR:    result = a ^ b;
            `ALU_SRL:    result = a >> b[4:0];
            `ALU_SRA:    result = a_s >>> b[4:0];
            `ALU_OR:     result = a | b;
            `ALU_AND:    result = a & b;
            `ALU_PASS_B: result = b;
            default:     result = 32'b0;
        endcase
    end

endmodule