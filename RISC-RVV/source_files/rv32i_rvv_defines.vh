//==========================================================================
// rv32i_rvv_defines.vh
// Shared opcode / funct3 / funct7 encodings and control enums for the
// RV32I + RVV control unit project.
//==========================================================================
`ifndef RV32I_RVV_DEFINES_VH
`define RV32I_RVV_DEFINES_VH

//--------------------------------------------------------------------------
// RV32I major opcodes (inst[6:0])
//--------------------------------------------------------------------------
`define OP_LOAD     7'b0000011
`define OP_STORE     7'b0100011
`define OP_BRANCH    7'b1100011
`define OP_JALR      7'b1100111
`define OP_JAL       7'b1101111
`define OP_OP_IMM    7'b0010011   // register-immediate ALU
`define OP_OP        7'b0110011   // register-register ALU
`define OP_AUIPC     7'b0010111
`define OP_LUI       7'b0110111
`define OP_SYSTEM    7'b1110011   // ecall/ebreak/csr
`define OP_VECTOR    7'b1010111   // RVV major opcode (OP-V)

//--------------------------------------------------------------------------
// funct3 for OP_IMM / OP (RV32I ALU ops)
//--------------------------------------------------------------------------
`define F3_ADD_SUB   3'b000
`define F3_SLL       3'b001
`define F3_SLT       3'b010
`define F3_SLTU      3'b011
`define F3_XOR       3'b100
`define F3_SRL_SRA   3'b101
`define F3_OR        3'b110
`define F3_AND       3'b111

//--------------------------------------------------------------------------
// funct3 for BRANCH
//--------------------------------------------------------------------------
`define F3_BEQ       3'b000
`define F3_BNE       3'b001
`define F3_BLT       3'b100
`define F3_BGE       3'b101
`define F3_BLTU      3'b110
`define F3_BGEU      3'b111

//--------------------------------------------------------------------------
// funct3 for LOAD/STORE (width)
//--------------------------------------------------------------------------
`define F3_BYTE      3'b000   // lb / sb
`define F3_HALF      3'b001   // lh / sh
`define F3_WORD      3'b010   // lw / sw
`define F3_BYTE_U    3'b100   // lbu
`define F3_HALF_U    3'b101   // lhu

//--------------------------------------------------------------------------
// funct3 for SYSTEM (CSR)
//--------------------------------------------------------------------------
`define F3_PRIV      3'b000   // ecall/ebreak
`define F3_CSRRW     3'b001
`define F3_CSRRS     3'b010
`define F3_CSRRC     3'b011
`define F3_CSRRWI    3'b101
`define F3_CSRRSI    3'b110
`define F3_CSRRCI    3'b111

//--------------------------------------------------------------------------
// funct7 (distinguishes ADD/SUB and SRL/SRA)
//--------------------------------------------------------------------------
`define F7_ADD       7'b0000000
`define F7_SUB       7'b0100000
`define F7_SRL       7'b0000000
`define F7_SRA       7'b0100000

//--------------------------------------------------------------------------
// RVV (Vector) funct3 field selects the operand-encoding family
// inst[14:12]
//--------------------------------------------------------------------------
`define VF3_OPIVV    3'b000   // vector-vector
`define VF3_OPFVV    3'b001   // float vector-vector (unused, F-ext)
`define VF3_OPMVV    3'b010   // vector-vector (mask/integer reduce etc.)
`define VF3_OPIVI    3'b011   // vector-immediate
`define VF3_OPIVX    3'b100   // vector-scalar(x)
`define VF3_OPFVF    3'b101   // float vector-scalar
`define VF3_OPMVX    3'b110   // vector-scalar (mask/integer reduce etc.)
`define VF3_OPCFG    3'b111   // vsetvli / vsetivli / vsetvl (cfg instructions)

//--------------------------------------------------------------------------
// RVV funct6 (inst[31:26]) - selects the vector operation within a family
// These mirror the RVV v1.0 spec encodings for the subset we implement.
//--------------------------------------------------------------------------
`define VF6_VADD       6'b000000
`define VF6_VSUB       6'b000010
`define VF6_VRSUB      6'b000011
`define VF6_VMINU      6'b000100
`define VF6_VMIN       6'b000101
`define VF6_VMAXU      6'b000110
`define VF6_VMAX       6'b000111
`define VF6_VAND       6'b001001
`define VF6_VOR        6'b001010
`define VF6_VXOR       6'b001011
`define VF6_VRGATHER   6'b001100
`define VF6_VSLIDEUP   6'b001110
`define VF6_VSLIDEDOWN 6'b001111
`define VF6_VADC       6'b010000
`define VF6_VMERGE_MV  6'b010111  // vmerge.v*m / vmv.v.*
`define VF6_VMSEQ      6'b011000
`define VF6_VMSNE      6'b011001
`define VF6_VMSLTU     6'b011010
`define VF6_VMSLT      6'b011011
`define VF6_VMSLEU     6'b011100
`define VF6_VMSLE      6'b011101
`define VF6_VMSGTU     6'b011110
`define VF6_VMSGT      6'b011111
`define VF6_VSLL       6'b100101
`define VF6_VSRL       6'b101000
`define VF6_VSRA       6'b101001
`define VF6_VNSRL      6'b101100
`define VF6_VNSRA      6'b101101
`define VF6_VREDSUM    6'b000000  // (OPMVV) shares 000000 w/ vadd but diff f3 family
`define VF6_VREDAND    6'b000001
`define VF6_VREDOR     6'b000010
`define VF6_VREDXOR    6'b000011
`define VF6_VREDMINU   6'b000100
`define VF6_VREDMIN    6'b000101
`define VF6_VREDMAXU   6'b000110
`define VF6_VREDMAX    6'b000111
`define VF6_VMUL       6'b100101  // OPMVV/OPMVX family
`define VF6_VMULH      6'b100111
`define VF6_VMACC      6'b101101
`define VF6_VNMSAC     6'b101111
`define VF6_VMADD      6'b101001
`define VF6_VWMUL      6'b111011
`define VF6_VWMULU     6'b111000
`define VF6_VWMACC     6'b111101
`define VF6_VWMACCU    6'b111100
`define VF6_VCOMPRESS  6'b010111  // OPMVV (different f3 than vmerge)
`define VF6_VFADD      6'b000000  // OPFVV
`define VF6_VFSUB      6'b000010
`define VF6_VFMUL      6'b100100  // OPFVV
`define VF6_VFDIV      6'b100000
`define VF6_VFMACC     6'b101100
`define VF6_VFMIN      6'b000100
`define VF6_VFMAX      6'b000110
`define VF6_VFSQRT     6'b010011  // OPFVV unary, vs1 selects sqrt
`define VF6_VFCVT      6'b010010  // OPFVV unary, vs1 selects cvt direction

//--------------------------------------------------------------------------
// Vector unit-stride load/store funct fields
// inst[6:0]=OP_VECTOR(1010111)? NO: loads/stores use their own major opcodes
// In RVV v1.0: vector loads use OP_LOAD_FP-style major opcode 0000111,
// vector stores use 0100111. We follow that here.
//--------------------------------------------------------------------------
`define OP_VLOAD      7'b0000111
`define OP_VSTORE     7'b0100111
`define VMOP_UNIT_STRIDE 3'b000   // inst[27:26]==00 -> unit stride (mop field)
`define VWIDTH_8      3'b000
`define VWIDTH_16     3'b101
`define VWIDTH_32     3'b110
`define VWIDTH_64     3'b111

//--------------------------------------------------------------------------
// ALU operation codes used internally by scalar control -> ALU datapath
//--------------------------------------------------------------------------
`define ALU_ADD   5'd0
`define ALU_SUB   5'd1
`define ALU_SLL   5'd2
`define ALU_SLT   5'd3
`define ALU_SLTU  5'd4
`define ALU_XOR   5'd5
`define ALU_SRL   5'd6
`define ALU_SRA   5'd7
`define ALU_OR    5'd8
`define ALU_AND   5'd9
`define ALU_PASS_B 5'd10   // for LUI

//--------------------------------------------------------------------------
// Vector ALU op codes used internally by vector control -> vector lanes
//--------------------------------------------------------------------------
`define VALU_ADD     5'd0
`define VALU_SUB     5'd1
`define VALU_RSUB    5'd2
`define VALU_AND     5'd3
`define VALU_OR      5'd4
`define VALU_XOR     5'd5
`define VALU_MIN     5'd6
`define VALU_MAX     5'd7
`define VALU_MINU    5'd8
`define VALU_MAXU    5'd9
`define VALU_SLL     5'd10
`define VALU_SRL     5'd11
`define VALU_SRA     5'd12
`define VALU_MUL     5'd13
`define VALU_MACC    5'd14
`define VALU_MADD    5'd15
`define VALU_NMSAC   5'd16
`define VALU_WMUL    5'd17
`define VALU_WMULU   5'd18
`define VALU_WMACC   5'd19
`define VALU_SEQ     5'd20
`define VALU_SNE     5'd21
`define VALU_SLT     5'd22
`define VALU_SLTU    5'd23
`define VALU_SLE     5'd24
`define VALU_SGT     5'd25
`define VALU_SGTU    5'd26
`define VALU_MERGE   5'd27
`define VALU_MV      5'd28
`define VALU_SLIDEUP 5'd29
`define VALU_SLIDEDN 5'd30
`define VALU_GATHER  5'd31
// Reductions and FP share the opcode space via a separate "class" signal
// (see vector_ctrl: v_red_en, v_fp_en) so 5 bits is enough for the
// integer/permute set above; reduction kind reuses VALU_ADD/MIN/MAX/AND/OR/XOR
// with v_red_en=1, and FP ops reuse ADD/SUB/MUL/MACC/MIN/MAX with v_fp_en=1
// plus dedicated VALU_FDIV/VALU_FSQRT/VALU_FCVT below.
`define VALU_FDIV    5'd1  // alias under v_fp_en (distinct decode in lanes)
`define VALU_FSQRT   5'd2
`define VALU_FCVT_XF 5'd3
`define VALU_FCVT_FX 5'd4

`endif
