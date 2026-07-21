`timescale 1ns/1ps
//==========================================================================
// scalar_ctrl.v  -  Synthesis-clean RV32I scalar control unit
//
// Added vs simulation version:
//   - FETCH_WAIT state: absorbs the 1-cycle BRAM read latency of imem
//   - instr_latch_en: tells cpu_top when to latch imem_data → instr
//   - All initial blocks removed (reset logic only via rst_n)
//==========================================================================
`include "rv32i_rvv_defines.vh"

module scalar_ctrl (
    input  wire        clk,
    input  wire        rst_n,

    input  wire [31:0] instr,
    input  wire [31:0] pc,
    output reg  [31:0] pc_next,
    output reg         pc_we,
    output reg         instr_latch_en,  // pulse: tells top to latch imem→instr

    // decoded fields
    input  wire [6:0]  opcode,
    input  wire [4:0]  rd_f,  rs1_f, rs2_f,
    input  wire [2:0]  funct3,
    input  wire [6:0]  funct7,
    input  wire [11:0] csr_addr,
    input  wire [31:0] imm_i, imm_s, imm_b, imm_u, imm_j,
    input  wire [4:0]  shamt,
    input  wire        is_load, is_store, is_branch, is_jal, is_jalr,
    input  wire        is_op_imm, is_op, is_auipc, is_lui,
    input  wire        is_system, is_csr, is_ecall, is_ebreak,
    input  wire        is_vload, is_vstore, is_vcfg,
    input  wire [6:0]  vec_opcode_check,

    // register file
    output reg  [4:0]  rf_rs1_addr, rf_rs2_addr,
    input  wire [31:0] rf_rs1_data, rf_rs2_data,
    output reg         rf_we,
    output reg  [4:0]  rf_rd_addr,
    output reg  [31:0] rf_rd_data,

    // ALU
    output reg  [31:0] alu_a, alu_b,
    output reg  [4:0]  alu_op,
    input  wire [31:0] alu_result,
    output reg  [31:0] cmp_a, cmp_b,
    input  wire        flag_eq, flag_ne, flag_lt, flag_ge, flag_ltu, flag_geu,

    // data memory
    output reg  [31:0] dmem_addr, dmem_wdata,
    output reg         dmem_we,
    output reg  [1:0]  dmem_size,
    output reg         dmem_load_unsigned,
    input  wire [31:0] dmem_rdata,

    // CSR
    output reg         csr_we,
    output reg  [11:0] csr_we_addr,
    output reg  [31:0] csr_wdata,
    input  wire [31:0] csr_rdata,

    // vector handoff
    output reg         vec_dispatch,
    input  wire        vec_done,
    output reg  [31:0] x_rs1_to_vec, x_rs2_to_vec,
    input  wire [31:0] vec_scalar_result,
    input  wire        vec_scalar_result_valid,
    input  wire [31:0] vec_new_vl,
    input  wire        vec_new_vl_valid,

    output reg         core_halted,
    output reg  [31:0] last_csr_rd_value
);

    // ── FSM states ───────────────────────────────────────────────────────
    localparam S_FETCH      = 4'd0;
    localparam S_FETCH_WAIT = 4'd1;   // absorb BRAM read latency
    localparam S_DECODE     = 4'd2;
    localparam S_EXECUTE    = 4'd3;
    localparam S_MEMORY     = 4'd4;
    localparam S_WRITEBACK  = 4'd5;
    localparam S_VEC_DISPATCH = 4'd6;
    localparam S_VEC_WAIT     = 4'd7;
    localparam S_MEM_WAIT     = 4'd8;
    localparam S_HALT          = 4'd9;

    reg [3:0] state, next_state;

    always @(posedge clk or negedge rst_n)
        if (!rst_n) state <= S_FETCH;
        else        state <= next_state;

    // ── Latched instruction fields ────────────────────────────────────────
    reg [31:0] pc_l;
    reg [4:0]  rd_l, rs1_l, rs2_l;
    reg [2:0]  funct3_l;
    reg [6:0]  funct7_l;
    reg [11:0] csr_addr_l;
    reg [31:0] imm_i_l, imm_s_l, imm_b_l, imm_u_l, imm_j_l;
    reg        is_load_l, is_store_l, is_branch_l, is_jal_l, is_jalr_l;
    reg        is_op_imm_l, is_op_l, is_auipc_l, is_lui_l;
    reg        is_system_l, is_csr_l, is_ecall_l;
    reg [31:0] rs1_data_l, rs2_data_l;

    wire is_vec_now = is_vload || is_vstore || is_vcfg || (opcode == `OP_VECTOR);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) pc_l <= 32'b0;
        else if (state == S_DECODE) begin
            pc_l        <= pc;
            rd_l        <= rd_f;     rs1_l   <= rs1_f; rs2_l    <= rs2_f;
            funct3_l    <= funct3;   funct7_l <= funct7;
            csr_addr_l  <= csr_addr;
            imm_i_l     <= imm_i;   imm_s_l  <= imm_s; imm_b_l  <= imm_b;
            imm_u_l     <= imm_u;   imm_j_l  <= imm_j;
            is_load_l   <= is_load;   is_store_l  <= is_store;
            is_branch_l <= is_branch; is_jal_l    <= is_jal;
            is_jalr_l   <= is_jalr;   is_op_imm_l <= is_op_imm;
            is_op_l     <= is_op;     is_auipc_l  <= is_auipc;
            is_lui_l    <= is_lui;    is_system_l <= is_system;
            is_csr_l    <= is_csr;    is_ecall_l  <= is_ecall;
            rs1_data_l  <= rf_rs1_data;
            rs2_data_l  <= rf_rs2_data;
        end
    end

    // ── Next-state logic ─────────────────────────────────────────────────
    always @(*) begin
        next_state = state;
        case (state)
            S_FETCH:        next_state = S_FETCH_WAIT;
            S_FETCH_WAIT:   next_state = S_DECODE;          // imem_data now valid
            S_DECODE:       next_state = is_vec_now ? S_VEC_DISPATCH : S_EXECUTE;
            S_EXECUTE:      next_state = (is_load_l||is_store_l) ? S_MEMORY : S_WRITEBACK;
            S_MEMORY:       next_state = S_MEM_WAIT;
            S_MEM_WAIT:     next_state = S_WRITEBACK;
            S_WRITEBACK:    next_state = is_ecall_l ? S_HALT : S_FETCH;
            S_VEC_DISPATCH: next_state = S_VEC_WAIT;
            S_VEC_WAIT:     next_state = vec_done ? S_FETCH : S_VEC_WAIT;
            S_HALT:         next_state = S_HALT;
            default:        next_state = S_FETCH;
        endcase
    end

    // ── ALU opcode decode (uses latched fields) ───────────────────────────
    reg [4:0] alu_op_comb;
    always @(*) begin
        alu_op_comb = `ALU_ADD;
        if (is_op_imm_l || is_op_l) begin
            case (funct3_l)
                `F3_ADD_SUB: alu_op_comb = (is_op_l && funct7_l==`F7_SUB) ? `ALU_SUB : `ALU_ADD;
                `F3_SLL:     alu_op_comb = `ALU_SLL;
                `F3_SLT:     alu_op_comb = `ALU_SLT;
                `F3_SLTU:    alu_op_comb = `ALU_SLTU;
                `F3_XOR:     alu_op_comb = `ALU_XOR;
                `F3_SRL_SRA: alu_op_comb = (funct7_l==`F7_SRA) ? `ALU_SRA : `ALU_SRL;
                `F3_OR:      alu_op_comb = `ALU_OR;
                `F3_AND:     alu_op_comb = `ALU_AND;
                default:     alu_op_comb = `ALU_ADD;
            endcase
        end else if (is_lui_l) alu_op_comb = `ALU_PASS_B;
    end

    reg [31:0] imm_sel;
    always @(*) begin
        case (1'b1)
            is_op_imm_l: imm_sel = imm_i_l;
            is_load_l:   imm_sel = imm_i_l;
            is_jalr_l:   imm_sel = imm_i_l;
            is_store_l:  imm_sel = imm_s_l;
            is_auipc_l:  imm_sel = imm_u_l;
            is_lui_l:    imm_sel = imm_u_l;
            is_jal_l:    imm_sel = imm_j_l;
            default:     imm_sel = imm_i_l;
        endcase
    end

    reg branch_cond;
    always @(*) begin
        case (funct3_l)
            `F3_BEQ:  branch_cond = flag_eq;
            `F3_BNE:  branch_cond = flag_ne;
            `F3_BLT:  branch_cond = flag_lt;
            `F3_BGE:  branch_cond = flag_ge;
            `F3_BLTU: branch_cond = flag_ltu;
            `F3_BGEU: branch_cond = flag_geu;
            default:  branch_cond = 1'b0;
        endcase
    end

    reg [1:0] mem_sz;
    reg       mem_u;
    always @(*) begin
        case (funct3_l)
            `F3_BYTE, `F3_BYTE_U: mem_sz = 2'd0;
            `F3_HALF, `F3_HALF_U: mem_sz = 2'd1;
            default:               mem_sz = 2'd2;
        endcase
        mem_u = (funct3_l==`F3_BYTE_U)||(funct3_l==`F3_HALF_U);
    end

    // ── Combinational output block ────────────────────────────────────────
    always @(*) begin
        // safe defaults
        pc_next           = pc + 4;
        pc_we             = 1'b0;
        instr_latch_en    = 1'b0;
        rf_rs1_addr       = rs1_f;
        rf_rs2_addr       = rs2_f;
        rf_we             = 1'b0;
        rf_rd_addr        = rd_l;
        rf_rd_data        = 32'b0;
        alu_a             = rs1_data_l;
        alu_b             = is_op_l ? rs2_data_l : imm_sel;
        alu_op            = alu_op_comb;
        cmp_a             = rs1_data_l;
        cmp_b             = rs2_data_l;
        dmem_addr         = alu_result;
        dmem_wdata        = rs2_data_l;
        dmem_we           = 1'b0;
        dmem_size         = mem_sz;
        dmem_load_unsigned = mem_u;
        csr_we            = 1'b0;
        csr_we_addr       = csr_addr_l;
        csr_wdata         = 32'b0;
        vec_dispatch      = 1'b0;
        x_rs1_to_vec      = rf_rs1_data;
        x_rs2_to_vec      = rf_rs2_data;
        core_halted       = (state == S_HALT);
        last_csr_rd_value = csr_rdata;

        case (state)
            S_FETCH: begin
                // nothing - BRAM read is initiated by the combinational addr=pc
            end

            S_FETCH_WAIT: begin
                // imem_data now valid; pulse latch_en so top captures it
                instr_latch_en = 1'b1;
            end

            S_DECODE: begin
                // combinational register reads happen here
            end

            S_EXECUTE: begin
                if (is_jal_l) begin
                    pc_next = pc_l + imm_j_l; pc_we = 1'b1;
                end else if (is_jalr_l) begin
                    pc_next = (rs1_data_l + imm_i_l) & ~32'h1; pc_we = 1'b1;
                end else if (is_branch_l) begin
                    pc_next = branch_cond ? (pc_l + imm_b_l) : (pc_l + 4);
                    pc_we   = 1'b1;
                end
            end

            S_MEMORY: begin
                dmem_addr  = alu_result;
                dmem_wdata = rs2_data_l;
                dmem_we    = is_store_l;
            end

            S_WRITEBACK: begin
                if (is_op_imm_l||is_op_l) begin
                    rf_we=1'b1; rf_rd_data=alu_result;
                end else if (is_load_l) begin
                    rf_we=1'b1; rf_rd_data=dmem_rdata;
                end else if (is_jal_l||is_jalr_l) begin
                    rf_we=1'b1; rf_rd_data=pc_l+4;
                end else if (is_auipc_l) begin
                    rf_we=1'b1; rf_rd_data=pc_l+imm_u_l;
                end else if (is_lui_l) begin
                    rf_we=1'b1; rf_rd_data=imm_u_l;
                end else if (is_csr_l) begin
                    rf_we=1'b1; rf_rd_data=csr_rdata;
                    csr_we=1'b1;
                    case (funct3_l)
                        `F3_CSRRW:  csr_wdata=rs1_data_l;
                        `F3_CSRRS:  csr_wdata=csr_rdata|rs1_data_l;
                        `F3_CSRRC:  csr_wdata=csr_rdata&~rs1_data_l;
                        `F3_CSRRWI: csr_wdata={27'b0,rs1_l};
                        `F3_CSRRSI: csr_wdata=csr_rdata|{27'b0,rs1_l};
                        `F3_CSRRCI: csr_wdata=csr_rdata&~{27'b0,rs1_l};
                        default:    csr_wdata=csr_rdata;
                    endcase
                end
                if (!is_jal_l && !is_jalr_l && !is_branch_l) begin
                    pc_next=pc_l+4; pc_we=1'b1;
                end
            end

            S_VEC_DISPATCH: begin
                vec_dispatch = 1'b1;
                x_rs1_to_vec = rf_rs1_data;
                x_rs2_to_vec = rf_rs2_data;
            end

            S_VEC_WAIT: begin
                if (vec_done) begin
                    pc_next = pc_l + 4; pc_we = 1'b1;
                    if (vec_scalar_result_valid) begin
                        rf_we=1'b1; rf_rd_addr=rd_l; rf_rd_data=vec_scalar_result;
                    end else if (vec_new_vl_valid) begin
                        rf_we=1'b1; rf_rd_addr=rd_l; rf_rd_data=vec_new_vl;
                    end
                end
            end

            S_HALT: core_halted = 1'b1;
        endcase
    end
endmodule