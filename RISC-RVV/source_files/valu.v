`timescale 1ns/1ps
`include "rv32i_rvv_defines.vh"
module valu (
    input  wire [31:0] vs2_elem,
    input  wire [31:0] vs1_elem,
    input  wire [31:0] vd_elem_in,
    input  wire        mask_bit,
    input  wire [4:0]  valu_op,
    output reg  [31:0] result,
    output reg         cmp_result
);
    wire signed [31:0] s_vs2 = vs2_elem;
    wire signed [31:0] s_vs1 = vs1_elem;
    always @(*) begin
        result = 32'b0; cmp_result = 1'b0;
        case (valu_op)
            `VALU_ADD:   result = vs2_elem + vs1_elem;
            `VALU_SUB:   result = vs2_elem - vs1_elem;
            `VALU_RSUB:  result = vs1_elem - vs2_elem;
            `VALU_AND:   result = vs2_elem & vs1_elem;
            `VALU_OR:    result = vs2_elem | vs1_elem;
            `VALU_XOR:   result = vs2_elem ^ vs1_elem;
            `VALU_MIN:   result = (s_vs2 < s_vs1) ? vs2_elem : vs1_elem;
            `VALU_MAX:   result = (s_vs2 > s_vs1) ? vs2_elem : vs1_elem;
            `VALU_MINU:  result = (vs2_elem < vs1_elem) ? vs2_elem : vs1_elem;
            `VALU_MAXU:  result = (vs2_elem > vs1_elem) ? vs2_elem : vs1_elem;
            `VALU_SLL:   result = vs2_elem << vs1_elem[4:0];
            `VALU_SRL:   result = vs2_elem >> vs1_elem[4:0];
            `VALU_SRA:   result = s_vs2 >>> vs1_elem[4:0];
            `VALU_MUL:   result = vs2_elem * vs1_elem;
            `VALU_MACC:  result = vd_elem_in + (vs1_elem * vs2_elem);
            `VALU_MADD:  result = (vs1_elem * vd_elem_in) + vs2_elem;
            `VALU_NMSAC: result = vd_elem_in - (vs1_elem * vs2_elem);
            `VALU_WMUL:  result = vs2_elem * vs1_elem;
            `VALU_WMULU: result = vs2_elem * vs1_elem;
            `VALU_WMACC: result = vd_elem_in + (vs1_elem * vs2_elem);
            `VALU_SEQ:   begin cmp_result=(vs2_elem==vs1_elem); result={31'b0,cmp_result}; end
            `VALU_SNE:   begin cmp_result=(vs2_elem!=vs1_elem); result={31'b0,cmp_result}; end
            `VALU_SLT:   begin cmp_result=(s_vs2<s_vs1);        result={31'b0,cmp_result}; end
            `VALU_SLTU:  begin cmp_result=(vs2_elem<vs1_elem);  result={31'b0,cmp_result}; end
            `VALU_SLE:   begin cmp_result=(s_vs2<=s_vs1);       result={31'b0,cmp_result}; end
            `VALU_SGT:   begin cmp_result=(s_vs2>s_vs1);        result={31'b0,cmp_result}; end
            `VALU_SGTU:  begin cmp_result=(vs2_elem>vs1_elem);  result={31'b0,cmp_result}; end
            `VALU_MERGE: result = mask_bit ? vs1_elem : vs2_elem;
            `VALU_MV:    result = vs1_elem;
            default:     result = vs2_elem;
        endcase
    end
endmodule
