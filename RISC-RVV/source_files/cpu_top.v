`timescale 1ns/1ps
`include "rv32i_rvv_defines.vh"
module cpu_top #(
    parameter IMEM_WORDS  = 1024,
    parameter DMEM_WORDS  = 2048,
    parameter VLEN        = 512,
    parameter NUMELEM     = 16,
    parameter IDXW        = 4
) (
    input  wire        clk,
    input  wire        rst_n,
    output reg         core_halted,
    output reg  [31:0] result_reg
);


    //--------------------------------------------------------------------
    // Program counter
    //--------------------------------------------------------------------
    reg  [31:0] pc;
    wire [31:0] pc_next;
    wire        pc_we;

    always @(posedge clk or negedge rst_n)
        if (!rst_n) pc <= 32'b0;
        else if (pc_we) pc <= pc_next;

    //--------------------------------------------------------------------
    // Instruction memory (registered read → 1-cycle latency)
    //--------------------------------------------------------------------
    wire [31:0] imem_data;

        imem #(.MEM_WORDS(1024)) u_imem (
        .clk(clk), .addr(pc), .data(imem_data)
    );

    // The scalar FSM has a FETCH_WAIT state that absorbs the 1-cycle BRAM
    // latency, so imem_data is valid on the cycle after pc changes.
    // We latch it here so the decoder always sees a stable instruction.
    reg  [31:0] instr;
    reg         fetch_done;  // set by FSM, cleared at FETCH

    // instr is held stable once fetched; scalar_ctrl drives fetch_done
    wire        instr_latch_en;  // from scalar_ctrl: "latch this cycle's imem_data"
    always @(posedge clk or negedge rst_n)
        if (!rst_n) instr <= 32'h00000013;  // NOP (addi x0,x0,0)
        else if (instr_latch_en) instr <= imem_data;

    //--------------------------------------------------------------------
    // Decoder
    //--------------------------------------------------------------------
    wire [6:0]  opcode;
    wire [4:0]  rd_f, rs1_f, rs2_f;
    wire [2:0]  funct3;
    wire [6:0]  funct7;
    wire [11:0] csr_addr;
    wire [31:0] imm_i, imm_s, imm_b, imm_u, imm_j;
    wire [4:0]  shamt;
    wire [4:0]  vd_f, vs1_f, vs2_f;
    wire        vm_f;
    wire [2:0]  v_nf, v_width;
    wire [1:0]  v_mop;
    wire [10:0] zimm11;
    wire [9:0]  zimm10;
    wire [4:0]  uimm5, v_simm5;
    wire is_load, is_store, is_branch, is_jal, is_jalr;
    wire is_op_imm, is_op, is_auipc, is_lui;
    wire is_system, is_csr, is_ecall, is_ebreak;
    wire is_vload, is_vstore, is_vcfg, is_vsetvli, is_vsetivli, is_vsetvl;
    wire is_vop_ivv, is_vop_ivx, is_vop_ivi, is_vop_mvv, is_vop_mvx, is_vop_fvv, is_vop_fvf;

    decoder u_decoder (
        .instr(instr),
        .opcode(opcode), .rd(rd_f), .rs1(rs1_f), .rs2(rs2_f),
        .funct3(funct3), .funct7(funct7), .csr_addr(csr_addr),
        .imm_i(imm_i), .imm_s(imm_s), .imm_b(imm_b), .imm_u(imm_u), .imm_j(imm_j),
        .shamt(shamt),
        .vd(vd_f), .vs1(vs1_f), .vs2(vs2_f), .vm(vm_f),
        .v_nf(v_nf), .v_width(v_width), .v_mop(v_mop),
        .zimm11(zimm11), .zimm10(zimm10), .uimm5(uimm5), .v_simm5(v_simm5),
        .is_load(is_load), .is_store(is_store), .is_branch(is_branch),
        .is_jal(is_jal), .is_jalr(is_jalr), .is_op_imm(is_op_imm), .is_op(is_op),
        .is_auipc(is_auipc), .is_lui(is_lui), .is_system(is_system), .is_csr(is_csr),
        .is_ecall(is_ecall), .is_ebreak(is_ebreak),
        .is_vload(is_vload), .is_vstore(is_vstore), .is_vcfg(is_vcfg),
        .is_vsetvli(is_vsetvli), .is_vsetivli(is_vsetivli), .is_vsetvl(is_vsetvl),
        .is_vop_ivv(is_vop_ivv), .is_vop_ivx(is_vop_ivx), .is_vop_ivi(is_vop_ivi),
        .is_vop_mvv(is_vop_mvv), .is_vop_mvx(is_vop_mvx),
        .is_vop_fvv(is_vop_fvv), .is_vop_fvf(is_vop_fvf)
    );

    wire [5:0] funct6 = instr[31:26];

    //--------------------------------------------------------------------
    // Scalar register file
    //--------------------------------------------------------------------
    wire [4:0]  rf_rs1_addr, rf_rs2_addr, rf_rd_addr;
    wire [31:0] rf_rs1_data, rf_rs2_data, rf_rd_data;
    wire        rf_we;

    regfile u_regfile (
        .clk(clk), .we(rf_we), .rd_addr(rf_rd_addr), .rd_data(rf_rd_data),
        .rs1_addr(rf_rs1_addr), .rs2_addr(rf_rs2_addr),
        .rs1_data(rf_rs1_data), .rs2_data(rf_rs2_data)
    );

    //--------------------------------------------------------------------
    // Scalar ALU
    //--------------------------------------------------------------------
    wire [31:0] alu_a, alu_b, alu_result;
    wire [4:0]  alu_op;
    wire [31:0] cmp_a, cmp_b;
    wire flag_eq, flag_ne, flag_lt, flag_ge, flag_ltu, flag_geu;

    alu u_alu (
        .a(alu_a), .b(alu_b), .alu_op(alu_op), .result(alu_result),
        .cmp_a(cmp_a), .cmp_b(cmp_b),
        .flag_eq(flag_eq), .flag_ne(flag_ne), .flag_lt(flag_lt), .flag_ge(flag_ge),
        .flag_ltu(flag_ltu), .flag_geu(flag_geu)
    );

    //--------------------------------------------------------------------
    // CSR file
    //--------------------------------------------------------------------
    wire        csr_we;
    wire [11:0] csr_we_addr;
    wire [31:0] csr_wdata, csr_rdata;

    csr_file u_csr (
        .clk(clk), .rst_n(rst_n),
        .raddr(csr_addr), .rdata(csr_rdata),
        .we(csr_we), .waddr(csr_we_addr), .wdata(csr_wdata)
    );

    //--------------------------------------------------------------------
    // Shared data memory + arbitration
    //--------------------------------------------------------------------
    wire [31:0] s_dmem_addr, s_dmem_wdata, dmem_rdata;
    wire        s_dmem_we;
    wire [1:0]  s_dmem_size;
    wire        s_dmem_load_unsigned;
    wire [31:0] v_dmem_addr, v_dmem_wdata;
    wire        v_dmem_we, v_dmem_req;
    wire [1:0]  v_dmem_size;

    reg         vec_in_flight;
    always @(posedge clk or negedge rst_n)
        if (!rst_n)               vec_in_flight <= 1'b0;
        else if (vec_dispatch)    vec_in_flight <= 1'b1; 
        else if (vec_done)        vec_in_flight <= 1'b0;

    wire mem_arb_vec = vec_in_flight;

        data_mem #(.MEM_WORDS(2048)) u_dmem (
        .clk(clk),
        .addr   (mem_arb_vec ? v_dmem_addr  : s_dmem_addr),
        .wdata  (mem_arb_vec ? v_dmem_wdata : s_dmem_wdata),
        .we     (mem_arb_vec ? v_dmem_we    : s_dmem_we),
        .size   (mem_arb_vec ? v_dmem_size  : s_dmem_size),
        .load_unsigned(s_dmem_load_unsigned),
        .rdata(dmem_rdata)
    );

    //--------------------------------------------------------------------
    // Vector register file
    //--------------------------------------------------------------------
    wire [4:0] vrf_vs1_addr, vrf_vs2_addr, vrf_vd_addr, vrf_vd_full_addr, vrf_vd_rd_addr;
    wire [IDXW-1:0] vrf_vs1_idx, vrf_vs2_idx, vrf_vd_idx, vrf_vd_rd_idx;
    wire [31:0] vrf_vs1_data, vrf_vs2_data, vrf_vd_data, vrf_vd_rd_data;
    wire        vrf_vd_we, vrf_vd_we_full;
    wire [31:0] vrf_vd_full_fill;

    vregfile #(.VLEN(VLEN), .ELEMW(32), .NUMELEM(NUMELEM), .IDXW(4)) u_vregfile (
        .clk(clk),
        .vs1_addr(vrf_vs1_addr), .vs1_idx(vrf_vs1_idx), .vs1_data(vrf_vs1_data),
        .vs2_addr(vrf_vs2_addr), .vs2_idx(vrf_vs2_idx), .vs2_data(vrf_vs2_data),
        .vd_rd_addr(vrf_vd_rd_addr), .vd_rd_idx(vrf_vd_rd_idx), .vd_rd_data(vrf_vd_rd_data),
        .vd_we(vrf_vd_we), .vd_addr(vrf_vd_addr), .vd_idx(vrf_vd_idx), .vd_data(vrf_vd_data),
        .vd_we_full(vrf_vd_we_full), .vd_full_addr(vrf_vd_full_addr), .vd_full_fill(vrf_vd_full_fill)
    );

    //--------------------------------------------------------------------
    // Vector ALU
    //--------------------------------------------------------------------
    wire [31:0] valu_vs2_elem, valu_vs1_elem, valu_vd_elem_in, valu_result;
    wire        valu_mask_bit, valu_cmp_result;
    wire [4:0]  valu_op;

    valu u_valu (
        .vs2_elem(valu_vs2_elem), .vs1_elem(valu_vs1_elem),
        .vd_elem_in(valu_vd_elem_in), .mask_bit(valu_mask_bit),
        .valu_op(valu_op), .result(valu_result), .cmp_result(valu_cmp_result)
    );

    //--------------------------------------------------------------------
    // Mask register v0
    //--------------------------------------------------------------------
    wire        v0_we;
    wire [IDXW-1:0] v0_widx, v0_ridx;
    wire        v0_wdata, v0_rbit;

    v0_mask #(.NUMELEM(NUMELEM), .IDXW(4)) u_v0mask (
        .clk(clk), .we(v0_we), .widx(v0_widx), .wdata(v0_wdata),
        .ridx(v0_ridx), .rbit(v0_rbit)
    );

    //--------------------------------------------------------------------
    // Scalar ↔ vector handshake wires
    //--------------------------------------------------------------------
    wire        vec_dispatch, vec_done;
    wire [31:0] x_rs1_to_vec, x_rs2_to_vec;
    wire [31:0] vec_scalar_result, vec_new_vl;
    wire        vec_scalar_result_valid, vec_new_vl_valid;
    wire [31:0] vl_reg;
    wire [2:0]  vsew_reg;
    wire [3:0]  vlmul_reg;

    //--------------------------------------------------------------------
    // Scalar control unit
    //--------------------------------------------------------------------
    wire halted_wire;

    scalar_ctrl u_scalar_ctrl (
        .clk(clk), .rst_n(rst_n),
        .instr(instr), .pc(pc), .pc_next(pc_next), .pc_we(pc_we),
        .instr_latch_en(instr_latch_en),   // NEW: tell top when to latch imem_data
        .opcode(opcode), .rd_f(rd_f), .rs1_f(rs1_f), .rs2_f(rs2_f),
        .funct3(funct3), .funct7(funct7), .csr_addr(csr_addr),
        .imm_i(imm_i), .imm_s(imm_s), .imm_b(imm_b), .imm_u(imm_u), .imm_j(imm_j),
        .shamt(shamt),
        .is_load(is_load), .is_store(is_store), .is_branch(is_branch),
        .is_jal(is_jal), .is_jalr(is_jalr), .is_op_imm(is_op_imm), .is_op(is_op),
        .is_auipc(is_auipc), .is_lui(is_lui), .is_system(is_system), .is_csr(is_csr),
        .is_ecall(is_ecall), .is_ebreak(is_ebreak),
        .is_vload(is_vload), .is_vstore(is_vstore), .is_vcfg(is_vcfg),
        .vec_opcode_check(opcode),
        .rf_rs1_addr(rf_rs1_addr), .rf_rs2_addr(rf_rs2_addr),
        .rf_rs1_data(rf_rs1_data), .rf_rs2_data(rf_rs2_data),
        .rf_we(rf_we), .rf_rd_addr(rf_rd_addr), .rf_rd_data(rf_rd_data),
        .alu_a(alu_a), .alu_b(alu_b), .alu_op(alu_op), .alu_result(alu_result),
        .cmp_a(cmp_a), .cmp_b(cmp_b),
        .flag_eq(flag_eq), .flag_ne(flag_ne), .flag_lt(flag_lt), .flag_ge(flag_ge),
        .flag_ltu(flag_ltu), .flag_geu(flag_geu),
        .dmem_addr(s_dmem_addr), .dmem_wdata(s_dmem_wdata), .dmem_we(s_dmem_we),
        .dmem_size(s_dmem_size), .dmem_load_unsigned(s_dmem_load_unsigned),
        .dmem_rdata(dmem_rdata),
        .csr_we(csr_we), .csr_we_addr(csr_we_addr), .csr_wdata(csr_wdata), .csr_rdata(csr_rdata),
        .vec_dispatch(vec_dispatch), .vec_done(vec_done),
        .x_rs1_to_vec(x_rs1_to_vec), .x_rs2_to_vec(x_rs2_to_vec),
        .vec_scalar_result(vec_scalar_result), .vec_scalar_result_valid(vec_scalar_result_valid),
        .vec_new_vl(vec_new_vl), .vec_new_vl_valid(vec_new_vl_valid),
        .core_halted(halted_wire), .last_csr_rd_value()
    );

    //--------------------------------------------------------------------
    // Vector control unit
    //--------------------------------------------------------------------
    vector_ctrl #(.VLEN(VLEN), .ELEMW(32), .NUMELEM(NUMELEM), .IDXW(4)) u_vector_ctrl (
        .clk(clk), .rst_n(rst_n),
        .vec_dispatch(vec_dispatch), .vec_done(vec_done),
        .vd_f(vd_f), .vs1_f(vs1_f), .vs2_f(vs2_f), .vm_f(vm_f),
        .funct3(funct3), .funct6(funct6), .v_width(v_width),
        .is_vload(is_vload), .is_vstore(is_vstore),
        .is_vsetvli(is_vsetvli), .is_vsetivli(is_vsetivli), .is_vsetvl(is_vsetvl),
        .is_vop_ivv(is_vop_ivv), .is_vop_ivx(is_vop_ivx), .is_vop_ivi(is_vop_ivi),
        .is_vop_mvv(is_vop_mvv), .is_vop_mvx(is_vop_mvx),
        .zimm11(zimm11), .zimm10(zimm10), .uimm5(uimm5),
        .x_rs1(x_rs1_to_vec), .x_rs2(x_rs2_to_vec),
        .vrf_vs1_addr(vrf_vs1_addr), .vrf_vs1_idx(vrf_vs1_idx), .vrf_vs1_data(vrf_vs1_data),
        .vrf_vs2_addr(vrf_vs2_addr), .vrf_vs2_idx(vrf_vs2_idx), .vrf_vs2_data(vrf_vs2_data),
        .vrf_vd_we(vrf_vd_we), .vrf_vd_addr(vrf_vd_addr), .vrf_vd_idx(vrf_vd_idx), .vrf_vd_data(vrf_vd_data),
        .vrf_vd_we_full(vrf_vd_we_full), .vrf_vd_full_addr(vrf_vd_full_addr), .vrf_vd_full_fill(vrf_vd_full_fill),
        .vrf_vd_rd_addr(vrf_vd_rd_addr), .vrf_vd_rd_idx(vrf_vd_rd_idx), .vrf_vd_rd_data(vrf_vd_rd_data),
        .valu_vs2_elem(valu_vs2_elem), .valu_vs1_elem(valu_vs1_elem), .valu_vd_elem_in(valu_vd_elem_in),
        .valu_mask_bit(valu_mask_bit), .valu_op(valu_op),
        .valu_result(valu_result), .valu_cmp_result(valu_cmp_result),
        .v0_we(v0_we), .v0_idx(v0_widx), .v0_wdata(v0_wdata), .v0_rbit(v0_rbit),
        .dmem_req(v_dmem_req), .dmem_addr(v_dmem_addr), .dmem_we(v_dmem_we),
        .dmem_wdata(v_dmem_wdata), .dmem_size(v_dmem_size), .dmem_rdata(dmem_rdata),
        .vl_reg(vl_reg), .vsew_reg(vsew_reg), .vlmul_reg(vlmul_reg),
        .vec_scalar_result(vec_scalar_result), .vec_scalar_result_valid(vec_scalar_result_valid),
        .vec_new_vl(vec_new_vl), .vec_new_vl_valid(vec_new_vl_valid)
    );

    assign v0_ridx = vrf_vs2_idx;

    //--------------------------------------------------------------------
    // Halt & result capture
    // Read x10 (a0) directly from regfile for result.
    // We add a dedicated read port request at rs1_addr=10 by muxing
    // the existing rs1 port when the CPU is halted.
    //--------------------------------------------------------------------
    // Direct readout of a0 (x10) via a separate regfile read
    // We can't add a port to regfile easily, so we latch a0 every cycle
    // when scalar_ctrl writes rd=10.
    reg [31:0] a0_snapshot;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            a0_snapshot <= 32'b0;
        else if (rf_we && rf_rd_addr == 5'd10)
            a0_snapshot <= rf_rd_data;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            core_halted <= 1'b0;
            result_reg  <= 32'b0;
        end else if (halted_wire && !core_halted) begin
            core_halted <= 1'b1;
            result_reg  <= a0_snapshot;
        end
    end

endmodule