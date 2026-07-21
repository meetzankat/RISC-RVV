`timescale 1ns/1ps
//==========================================================================
// decoder.v
// Combinational instruction decoder for RV32I + RVV.
//
// Splits the 32-bit instruction word into its fields, and produces
// high-level "is_xxx" classification flags that scalar_ctrl / vector_ctrl
// use to drive their FSMs. This module does NOT sequence anything -
// it is pure combinational decode logic, shared by both control units.
//==========================================================================
`include "rv32i_rvv_defines.vh"

module decoder (
    input  wire [31:0] instr,

    // raw fields
    output wire [6:0]  opcode,
    output wire [4:0]  rd,
    output wire [4:0]  rs1,
    output wire [4:0]  rs2,
    output wire [2:0]  funct3,
    output wire [6:0]  funct7,
    output wire [11:0] csr_addr,

    // immediates, already sign/zero extended as appropriate
    output wire [31:0] imm_i,
    output wire [31:0] imm_s,
    output wire [31:0] imm_b,
    output wire [31:0] imm_u,
    output wire [31:0] imm_j,
    output wire [4:0]  shamt,

    // vector-specific fields
    output wire [4:0]  vd,
    output wire [4:0]  vs1,
    output wire [4:0]  vs2,
    output wire        vm,        // mask bit (inst[25])
    output wire [2:0]  v_nf,      // unused here (segment loads) - kept for completeness
    output wire [2:0]  v_width,   // width field for vector ld/st (inst[14:12])
    output wire [1:0]  v_mop,     // addressing mode for vector ld/st (inst[27:26])
    output wire [10:0] zimm11,    // vsetvli immediate (inst[30:20])
    output wire [9:0]  zimm10,    // vsetivli immediate (inst[29:20])
    output wire [4:0]  uimm5,     // vsetivli 5-bit unsigned immediate (rs1 field, inst[19:15])
    output wire [4:0]  v_simm5,   // sign-extended 5-bit immediate for vadd.vi etc (inst[19:15] as signed)

    // instruction-class flags
    output wire        is_load,
    output wire        is_store,
    output wire        is_branch,
    output wire        is_jal,
    output wire        is_jalr,
    output wire        is_op_imm,
    output wire        is_op,
    output wire        is_auipc,
    output wire        is_lui,
    output wire        is_system,
    output wire        is_csr,
    output wire        is_ecall,
    output wire        is_ebreak,
    output wire        is_vload,
    output wire        is_vstore,
    output wire        is_vcfg,        // vsetvli / vsetivli / vsetvl
    output wire        is_vsetvli,
    output wire        is_vsetivli,
    output wire        is_vsetvl,
    output wire        is_vop_ivv,     // OPIVV  family (vd,vs2,vs1)
    output wire        is_vop_ivx,     // OPIVX  family (vd,vs2,rs1)
    output wire        is_vop_ivi,     // OPIVI  family (vd,vs2,imm)
    output wire        is_vop_mvv,     // OPMVV  family (integer reduce/mul/mac)
    output wire        is_vop_mvx,     // OPMVX  family
    output wire        is_vop_fvv,     // OPFVV  family (FP)
    output wire        is_vop_fvf      // OPFVF  family (FP scalar)
);

    assign opcode   = instr[6:0];
    assign rd       = instr[11:7];
    assign rs1      = instr[19:15];
    assign rs2      = instr[24:20];
    assign funct3   = instr[14:12];
    assign funct7   = instr[31:25];
    assign csr_addr = instr[31:20];
    assign shamt    = instr[24:20];

    // standard RV32I immediates
    assign imm_i = {{20{instr[31]}}, instr[31:20]};
    assign imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
    assign imm_b = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
    assign imm_u = {instr[31:12], 12'b0};
    assign imm_j = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

    // vector fields
    assign vd      = instr[11:7];
    assign vs1     = instr[19:15];
    assign vs2     = instr[24:20];
    assign vm      = instr[25];
    assign v_width = instr[14:12];
    assign v_mop   = instr[27:26];
    assign v_nf    = instr[31:29];
    assign zimm11  = instr[30:20];
    assign zimm10  = instr[29:20];
    assign uimm5   = instr[19:15];
    assign v_simm5 = instr[19:15]; // caller sign-extends 5->32 as needed

    // instruction classes
    assign is_load     = (opcode == `OP_LOAD);
    assign is_store    = (opcode == `OP_STORE);
    assign is_branch   = (opcode == `OP_BRANCH);
    assign is_jal      = (opcode == `OP_JAL);
    assign is_jalr     = (opcode == `OP_JALR);
    assign is_op_imm   = (opcode == `OP_OP_IMM);
    assign is_op       = (opcode == `OP_OP);
    assign is_auipc    = (opcode == `OP_AUIPC);
    assign is_lui      = (opcode == `OP_LUI);
    assign is_system   = (opcode == `OP_SYSTEM);
    assign is_csr      = is_system && (funct3 != `F3_PRIV);
    assign is_ecall    = is_system && (funct3 == `F3_PRIV) && (instr[31:20] == 12'h000);
    assign is_ebreak   = is_system && (funct3 == `F3_PRIV) && (instr[31:20] == 12'h001);

    assign is_vload    = (opcode == `OP_VLOAD);
    assign is_vstore   = (opcode == `OP_VSTORE);

    assign is_vop_ivv  = (opcode == `OP_VECTOR) && (funct3 == `VF3_OPIVV);
    assign is_vop_ivx  = (opcode == `OP_VECTOR) && (funct3 == `VF3_OPIVX);
    assign is_vop_ivi  = (opcode == `OP_VECTOR) && (funct3 == `VF3_OPIVI);
    assign is_vop_mvv  = (opcode == `OP_VECTOR) && (funct3 == `VF3_OPMVV);
    assign is_vop_mvx  = (opcode == `OP_VECTOR) && (funct3 == `VF3_OPMVX);
    assign is_vop_fvv  = (opcode == `OP_VECTOR) && (funct3 == `VF3_OPFVV);
    assign is_vop_fvf  = (opcode == `OP_VECTOR) && (funct3 == `VF3_OPFVF);

    wire is_vcfg_op    = (opcode == `OP_VECTOR) && (funct3 == `VF3_OPCFG);
    assign is_vcfg     = is_vcfg_op;
    // vsetvli : inst[31]    == 0
    // vsetivli: inst[31:30] == 11
    // vsetvl  : inst[31]    == 1, inst[30]==0  (uses rs2 as vtype source)
    assign is_vsetvli   = is_vcfg_op && (instr[31] == 1'b0);
    assign is_vsetivli  = is_vcfg_op && (instr[31:30] == 2'b11);
    assign is_vsetvl    = is_vcfg_op && (instr[31:30] == 2'b10);

endmodule