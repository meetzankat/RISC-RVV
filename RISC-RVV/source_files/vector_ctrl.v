`timescale 1ns/1ps
//==========================================================================
// vector_ctrl.v
// RVV vector control unit.
//
// Handles, per the instruction tables provided:
//   Config : vsetvli, vsetivli, vsetvl                (vl/vtype state)
//   Load   : vle8/16/32/64.v   (unit-stride)
//   Store  : vse8/16/32/64.v   (unit-stride)
//   Arith  : vadd/vsub/vrsub/vand/vor/vxor.vv/vx/vi
//   MinMax : vmin/vmax/vminu/vmaxu.vv
//   Shift  : vsll/vsrl/vsra.vv/vx/vi
//   Mul/MAC: vmul.vv/vx, vmacc/vmadd/vnmsac.vv/vx, vwmul/vwmulu/vwmacc.vv
//   Compare: vmseq/vmsne/vmslt/vmsltu/vmsle/vmsgt/vmsgtu.vv/vx  -> mask reg v0
//   Reduce : vredsum/vredmax/vredmin/vredand/vredor/vredxor.vs
//   Move   : vmv.v.v/vmv.v.x/vmv.v.i, vmv.x.s (scalar<-vector, encoded as
//            a vmv variant with vs1==0 in the OPMVV family, decoded as
//            is_vmv_xs below)
//   Merge  : vmerge.vvm/vxm
//   Slide  : vslideup/vslidedown.vx/vi
//   Gather : vrgather.vv/vx
//
// Execution model: this is a strip-mined element-sequencer. On dispatch
// it latches vl/operands, then walks i = 0..vl-1 driving vregfile reads,
// valu compute, and vregfile writeback one element per cycle (plus extra
// cycles for the memory access in load/store). This is the natural,
// synthesizable way to express "do the same op vl times" in a control
// unit without committing to a fixed lane count; widen to process more
// than one element/cycle if real throughput is required.
//==========================================================================
`include "rv32i_rvv_defines.vh"

module vector_ctrl #(
    parameter VLEN    = 512,
    parameter ELEMW   = 32,
    parameter NUMELEM = 16,
    parameter IDXW    = 4          // log2(64) - fixed width, NUMELEM=64 assumed
) (
    input  wire        clk,
    input  wire        rst_n,

    // dispatch handshake from scalar_ctrl
    input  wire        vec_dispatch,
    output reg          vec_done,

    // instruction fields needed (decoder outputs, still valid while latched
    // instruction is held by top level during the vector op)
    input  wire [4:0]  vd_f, vs1_f, vs2_f,
    input  wire        vm_f,
    input  wire [2:0]  funct3,
    input  wire [5:0]  funct6,        // instr[31:26]
    input  wire [2:0]  v_width,       // instr[14:12] for vload/vstore
    input  wire        is_vload, is_vstore,
    input  wire        is_vsetvli, is_vsetivli, is_vsetvl,
    input  wire        is_vop_ivv, is_vop_ivx, is_vop_ivi,
    input  wire        is_vop_mvv, is_vop_mvx,
    input  wire [10:0] zimm11,
    input  wire [9:0]  zimm10,
    input  wire [4:0]  uimm5,

    // scalar register values forwarded by scalar_ctrl
    input  wire [31:0] x_rs1,
    input  wire [31:0] x_rs2,

    // ---- vector register file port ----
    output reg  [4:0]  vrf_vs1_addr,
    output reg  [IDXW-1:0] vrf_vs1_idx,
    input  wire [ELEMW-1:0] vrf_vs1_data,

    output reg  [4:0]  vrf_vs2_addr,
    output reg  [IDXW-1:0] vrf_vs2_idx,
    input  wire [ELEMW-1:0] vrf_vs2_data,

    output reg          vrf_vd_we,
    output reg  [4:0]   vrf_vd_addr,
    output reg  [IDXW-1:0] vrf_vd_idx,
    output reg  [ELEMW-1:0] vrf_vd_data,

    output reg          vrf_vd_we_full,
    output reg  [4:0]   vrf_vd_full_addr,
    output reg  [ELEMW-1:0] vrf_vd_full_fill,

    // dedicated 3rd read port for MAC accumulator readback
    output reg  [4:0]   vrf_vd_rd_addr,
    output reg  [IDXW-1:0] vrf_vd_rd_idx,
    input  wire [ELEMW-1:0] vrf_vd_rd_data,

    // ---- vector ALU port ----
    output reg  [31:0] valu_vs2_elem,
    output reg  [31:0] valu_vs1_elem,
    output reg  [31:0] valu_vd_elem_in,
    output reg          valu_mask_bit,
    output reg  [4:0]   valu_op,
    input  wire [31:0]  valu_result,
    input  wire          valu_cmp_result,

    // ---- mask register v0 (modeled as a flat NUMELEM-bit vector) ----
    output reg          v0_we,
    output reg  [IDXW-1:0] v0_idx,
    output reg          v0_wdata,
    input  wire          v0_rbit,

    // ---- data memory port (shared with scalar side via top-level arbitration) ----
    output reg          dmem_req,
    output reg  [31:0]  dmem_addr,
    output reg          dmem_we,
    output reg  [31:0]  dmem_wdata,
    output reg  [1:0]   dmem_size,
    input  wire [31:0]  dmem_rdata,

    // ---- vtype/vl architectural state ----
    output reg  [31:0] vl_reg,
    output reg  [2:0]  vsew_reg,     // 0=e8 1=e16 2=e32 3=e64
    output reg  [3:0]  vlmul_reg,    // encoded LMUL field

    // ---- results returned to scalar_ctrl ----
    output reg  [31:0] vec_scalar_result,     // for vmv.x.s
    output reg          vec_scalar_result_valid,
    output reg  [31:0] vec_new_vl,            // for vsetvli/vsetivli/vsetvl writeback to rd
    output reg          vec_new_vl_valid
);

    localparam [31:0] VLMAX = 16;

    // ---------------------------------------------------------------
    // FSM states
    // ---------------------------------------------------------------
    localparam S_IDLE        = 4'd0;
    localparam S_CFG         = 4'd1;
    localparam S_LOOP_FETCH  = 4'd2;
    localparam S_LOOP_MEM    = 4'd3;
    localparam S_LOOP_EXEC   = 4'd4;
    localparam S_LOOP_WB     = 4'd5;
    localparam S_DONE_RD     = 4'd7;
    localparam S_DONE        = 4'd8;

    reg [3:0] state, next_state;

    reg [31:0] i_cnt;
    reg [31:0] vl_latched;
    reg [4:0]  vd_l, vs1_l, vs2_l;
    reg        vm_l;
    reg [31:0] base_addr_l;
    reg [1:0]  mem_sz_l;
    reg        is_load_l, is_store_l;
    reg [4:0]  valu_op_l;
    reg        is_reduce_l, is_merge_l, is_move_l, is_slide_l, is_gather_l;
    reg        is_slideup_l;
    reg        is_cmp_l;
    reg        is_mac_l;   // vmacc/vmadd/vnmsac/wmacc: vd[i] feeds the accumulator
    reg        is_vmv_xs_l;
    reg        is_xs_form_l;
    reg        is_imm_form_l;
    reg [31:0] imm_operand_l;
    reg [31:0] scalar_operand_l;
    reg [31:0] reduce_acc;
    reg [31:0] slide_amt_l;
    reg [31:0] tmp_load_data;
    reg [31:0] avl_l;

    // ---------------------------------------------------------------
    // decode helper: map funct3 family + funct6 -> valu_op / class
    // ---------------------------------------------------------------
    reg [4:0] dec_valu_op;
    reg       dec_is_reduce, dec_is_merge, dec_is_move, dec_is_slide,
              dec_is_slideup, dec_is_gather, dec_is_cmp;

    localparam VF6_VWXUNARY0 = 6'b010000;
    wire is_vmv_xs_dec = is_vop_mvv && (funct6 == VF6_VWXUNARY0) && (vs1_f == 5'd0);

    always @(*) begin
        dec_valu_op    = `VALU_ADD;
        dec_is_reduce  = 1'b0;
        dec_is_merge   = 1'b0;
        dec_is_move    = 1'b0;
        dec_is_slide   = 1'b0;
        dec_is_slideup = 1'b0;
        dec_is_gather  = 1'b0;
        dec_is_cmp     = 1'b0;

        if (is_vop_mvv && (funct6 == `VF6_VREDSUM))       begin dec_is_reduce = 1'b1; dec_valu_op = `VALU_ADD;  end
        else if (is_vop_mvv && (funct6 == `VF6_VREDAND))  begin dec_is_reduce = 1'b1; dec_valu_op = `VALU_AND;  end
        else if (is_vop_mvv && (funct6 == `VF6_VREDOR))   begin dec_is_reduce = 1'b1; dec_valu_op = `VALU_OR;   end
        else if (is_vop_mvv && (funct6 == `VF6_VREDXOR))  begin dec_is_reduce = 1'b1; dec_valu_op = `VALU_XOR;  end
        else if (is_vop_mvv && (funct6 == `VF6_VREDMINU)) begin dec_is_reduce = 1'b1; dec_valu_op = `VALU_MINU; end
        else if (is_vop_mvv && (funct6 == `VF6_VREDMIN))  begin dec_is_reduce = 1'b1; dec_valu_op = `VALU_MIN;  end
        else if (is_vop_mvv && (funct6 == `VF6_VREDMAXU)) begin dec_is_reduce = 1'b1; dec_valu_op = `VALU_MAXU; end
        else if (is_vop_mvv && (funct6 == `VF6_VREDMAX))  begin dec_is_reduce = 1'b1; dec_valu_op = `VALU_MAX;  end
        else if (funct6 == `VF6_VADD)    dec_valu_op = `VALU_ADD;
        else if (funct6 == `VF6_VSUB)    dec_valu_op = `VALU_SUB;
        else if (funct6 == `VF6_VRSUB)   dec_valu_op = `VALU_RSUB;
        else if (funct6 == `VF6_VAND)    dec_valu_op = `VALU_AND;
        else if (funct6 == `VF6_VOR)     dec_valu_op = `VALU_OR;
        else if (funct6 == `VF6_VXOR)    dec_valu_op = `VALU_XOR;
        else if (funct6 == `VF6_VMIN)    dec_valu_op = `VALU_MIN;
        else if (funct6 == `VF6_VMAX)    dec_valu_op = `VALU_MAX;
        else if (funct6 == `VF6_VMINU)   dec_valu_op = `VALU_MINU;
        else if (funct6 == `VF6_VMAXU)   dec_valu_op = `VALU_MAXU;
        else if (funct6 == `VF6_VSLL)    dec_valu_op = `VALU_SLL;
        else if (funct6 == `VF6_VSRL)    dec_valu_op = `VALU_SRL;
        else if (funct6 == `VF6_VSRA)    dec_valu_op = `VALU_SRA;
        else if ((is_vop_mvv || is_vop_mvx) && (funct6 == `VF6_VMUL)) dec_valu_op = `VALU_MUL;
        else if (funct6 == `VF6_VMACC)   dec_valu_op = `VALU_MACC;
        else if (funct6 == `VF6_VMADD)   dec_valu_op = `VALU_MADD;
        else if (funct6 == `VF6_VNMSAC)  dec_valu_op = `VALU_NMSAC;
        else if (funct6 == `VF6_VWMUL)   dec_valu_op = `VALU_WMUL;
        else if (funct6 == `VF6_VWMULU)  dec_valu_op = `VALU_WMULU;
        else if (funct6 == `VF6_VWMACC)  dec_valu_op = `VALU_WMACC;
        else if (funct6 == `VF6_VMSEQ)   begin dec_is_cmp=1'b1; dec_valu_op = `VALU_SEQ;  end
        else if (funct6 == `VF6_VMSNE)   begin dec_is_cmp=1'b1; dec_valu_op = `VALU_SNE;  end
        else if (funct6 == `VF6_VMSLT)   begin dec_is_cmp=1'b1; dec_valu_op = `VALU_SLT;  end
        else if (funct6 == `VF6_VMSLTU)  begin dec_is_cmp=1'b1; dec_valu_op = `VALU_SLTU; end
        else if (funct6 == `VF6_VMSLE)   begin dec_is_cmp=1'b1; dec_valu_op = `VALU_SLE;  end
        else if (funct6 == `VF6_VMSLEU)  begin dec_is_cmp=1'b1; dec_valu_op = `VALU_SLTU; end
        else if (funct6 == `VF6_VMSGT)   begin dec_is_cmp=1'b1; dec_valu_op = `VALU_SGT;  end
        else if (funct6 == `VF6_VMSGTU)  begin dec_is_cmp=1'b1; dec_valu_op = `VALU_SGTU; end
        else if (is_vmv_xs_dec)          begin dec_is_move = 1'b1; dec_valu_op = `VALU_MV; end
        else if (funct6 == `VF6_VMERGE_MV) begin
            if (vm_f) begin
                dec_is_move = 1'b1;
                dec_valu_op = `VALU_MV;
            end else begin
                dec_is_merge = 1'b1;
                dec_valu_op  = `VALU_MERGE;
            end
        end
        else if (funct6 == `VF6_VSLIDEUP)   begin dec_is_slide=1'b1; dec_is_slideup=1'b1; dec_valu_op=`VALU_SLIDEUP; end
        else if (funct6 == `VF6_VSLIDEDOWN) begin dec_is_slide=1'b1; dec_valu_op=`VALU_SLIDEDN; end
        else if (funct6 == `VF6_VRGATHER)   begin dec_is_gather=1'b1; dec_valu_op=`VALU_GATHER; end
    end

    wire [31:0] avl_comb = is_vsetivli ? {27'b0, uimm5} : x_rs1;
    wire [31:0] vl_comb  = (avl_comb > VLMAX) ? VLMAX : avl_comb;

    // ---------------------------------------------------------------
    // sequential FSM
    // ---------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= S_IDLE;
            vl_reg     <= 32'b0;
            vsew_reg   <= 3'd2;
            vlmul_reg  <= 4'd0;
            i_cnt      <= 32'b0;
            reduce_acc <= 32'b0;
            vl_latched <= 32'b0;
        end else begin
            state <= next_state;

            case (state)
                S_IDLE: begin
                    if (vec_dispatch) begin
                        vd_l   <= vd_f;
                        vs1_l  <= vs1_f;
                        vs2_l  <= vs2_f;
                        vm_l   <= vm_f;
                        is_load_l   <= is_vload;
                        is_store_l  <= is_vstore;
                        mem_sz_l    <= (v_width == `VWIDTH_8)  ? 2'd0 :
                                       (v_width == `VWIDTH_16) ? 2'd1 : 2'd2;
                        base_addr_l <= x_rs1;
                        valu_op_l        <= dec_valu_op;
                        is_reduce_l      <= dec_is_reduce;
                        is_merge_l       <= dec_is_merge;
                        is_move_l        <= dec_is_move;
                        is_slide_l       <= dec_is_slide;
                        is_slideup_l     <= dec_is_slideup;
                        is_gather_l      <= dec_is_gather;
                        is_cmp_l         <= dec_is_cmp;
                        is_vmv_xs_l      <= is_vmv_xs_dec;
                        is_mac_l         <= (dec_valu_op == `VALU_MACC) ||
                                            (dec_valu_op == `VALU_MADD) ||
                                            (dec_valu_op == `VALU_NMSAC) ||
                                            (dec_valu_op == `VALU_WMACC);
                        is_xs_form_l     <= is_vop_ivx || is_vop_mvx;
                        is_imm_form_l    <= is_vop_ivi;
                        scalar_operand_l <= x_rs1;
                        imm_operand_l    <= {{27{uimm5[4]}}, uimm5};
                        slide_amt_l      <= (is_vop_ivx || is_vop_mvx) ? x_rs1
                                             : {{27{uimm5[4]}}, uimm5};
                        i_cnt      <= 32'b0;
                        reduce_acc <= 32'b0;
                        avl_l      <= avl_comb;

                        if (is_vsetvli || is_vsetivli || is_vsetvl) begin
                            vsew_reg  <= is_vsetvli  ? zimm11[5:3] :
                                          is_vsetivli ? zimm10[4:2] : x_rs2[5:3];
                            vlmul_reg <= is_vsetvli  ? zimm11[2:0] :
                                          is_vsetivli ? zimm10[1:0] : x_rs2[2:0];
                        end
                    end
                end

                S_CFG: begin
                    vl_reg     <= vl_comb;
                    vl_latched <= vl_comb;
                end

                S_LOOP_FETCH: ; // combinational only

                S_LOOP_MEM: begin
                    if (is_load_l) tmp_load_data <= dmem_rdata;
                end

                S_LOOP_EXEC: begin
                    if (is_reduce_l)
                        reduce_acc <= valu_result;
                end

                S_LOOP_WB: begin
                    if (i_cnt != vl_latched - 1)
                        i_cnt <= i_cnt + 1;
                end

                S_DONE: begin
                    i_cnt <= 32'b0;
                end

                default: ;
            endcase
        end
    end

    // ---------------------------------------------------------------
    // next-state combinational logic
    // ---------------------------------------------------------------
    wire is_cfg_instr  = is_vsetvli || is_vsetivli || is_vsetvl;
    // vmv.x.s is OPMVV-family but is NOT a loop op - it extracts vs2[0] in S_DONE.
    wire is_loop_instr = is_vload || is_vstore || is_vop_ivv || is_vop_ivx ||
                          is_vop_ivi ||
                          (is_vop_mvv && !is_vmv_xs_dec) ||
                          is_vop_mvx;
    wire loop_done_now = (vl_latched == 0) || (i_cnt == vl_latched - 1);

    always @(*) begin
        next_state = state;
        case (state)
            S_IDLE: begin
                if (vec_dispatch) begin
                    if (is_cfg_instr)       next_state = S_CFG;
                    else if (is_loop_instr) next_state = (vl_reg == 0) ? S_DONE_RD : S_LOOP_FETCH;
                    else                    next_state = S_DONE_RD;
                end
            end
            S_CFG:          next_state = S_DONE_RD;
            S_LOOP_FETCH: next_state = (is_load_l || is_store_l) ? S_LOOP_MEM : S_LOOP_EXEC;
            S_LOOP_MEM:   next_state = is_store_l ? S_LOOP_WB : S_LOOP_EXEC;
            S_LOOP_EXEC:  next_state = S_LOOP_WB;
            S_LOOP_WB:    next_state = loop_done_now ? S_DONE_RD : S_LOOP_FETCH;
            S_DONE_RD:      next_state = S_DONE;
            S_DONE:       next_state = S_IDLE;
            default:      next_state = S_IDLE;
        endcase
    end

    // ---------------------------------------------------------------
    // combinational datapath drive (vregfile / valu / dmem / outputs)
    // ---------------------------------------------------------------
    wire [IDXW-1:0] idx_now = i_cnt[IDXW-1:0];
    wire [IDXW-1:0] slide_idx_up = idx_now - slide_amt_l[IDXW-1:0];
    wire [IDXW-1:0] slide_idx_dn = idx_now + slide_amt_l[IDXW-1:0];

    always @(*) begin
        // defaults
        vrf_vs1_addr = vs1_l;  vrf_vs1_idx = idx_now;
        vrf_vs2_addr = vs2_l;  vrf_vs2_idx = idx_now;
        vrf_vd_we = 1'b0;      vrf_vd_addr = vd_l;  vrf_vd_idx = idx_now; vrf_vd_data = 32'b0;
        vrf_vd_rd_addr = vd_l; vrf_vd_rd_idx = idx_now; // MAC accumulator readback
        vrf_vd_we_full = 1'b0; vrf_vd_full_addr = vd_l; vrf_vd_full_fill = 32'b0;

        if (is_slide_l) begin
            vrf_vs2_idx = is_slideup_l ? slide_idx_up : slide_idx_dn;
        end else if (is_gather_l) begin
            vrf_vs2_idx = is_xs_form_l ? scalar_operand_l[IDXW-1:0] : vrf_vs1_data[IDXW-1:0];
        end

        valu_vs2_elem = vrf_vs2_data;
        valu_vs1_elem = is_reduce_l     ? reduce_acc        :
                         is_xs_form_l   ? scalar_operand_l  :
                         is_imm_form_l  ? imm_operand_l     :
                         vrf_vs1_data;
        valu_vd_elem_in = is_reduce_l ? reduce_acc :
                           is_mac_l    ? vrf_vd_rd_data :  // vd[i] via dedicated vd_rd port
                           vrf_vs2_data;
        valu_mask_bit = v0_rbit;
        valu_op       = valu_op_l;

        v0_we    = 1'b0;
        v0_idx   = idx_now;
        v0_wdata = 1'b0;

        dmem_req   = 1'b0;
        dmem_addr  = base_addr_l + (i_cnt << mem_sz_l);
        dmem_we    = 1'b0;
        dmem_wdata = vrf_vs2_data;
        dmem_size  = mem_sz_l;

        vec_done                = 1'b0;
        vec_scalar_result       = 32'b0;
        vec_scalar_result_valid = 1'b0;
        vec_new_vl              = vl_reg;
        vec_new_vl_valid        = 1'b0;

        case (state)
            S_CFG: begin
                vec_new_vl       = vl_comb;
                vec_new_vl_valid = 1'b1;
            end

            S_LOOP_MEM: begin
                dmem_req  = 1'b1;
                dmem_addr = base_addr_l + (i_cnt << mem_sz_l);
                dmem_we   = is_store_l;
                // RVV encodes store src in vd-field bits[11:7] → vd_l.
                dmem_wdata = vrf_vd_rd_data; // dedicated vd_rd port reads vd_l[i]
            end

            S_LOOP_WB: begin
                if (is_load_l) begin
                    vrf_vd_we   = 1'b1;
                    vrf_vd_addr = vd_l;
                    vrf_vd_idx  = idx_now;
                    vrf_vd_data = tmp_load_data;
                end else if (is_store_l) begin
                    // nothing to write back
                end else if (is_cmp_l) begin
                    v0_we    = 1'b1;
                    v0_idx   = idx_now;
                    v0_wdata = valu_cmp_result;
                end else if (is_reduce_l) begin
                    // accumulator updates sequentially; committed at S_DONE
                end else if (is_vmv_xs_l) begin
                    // handled at S_DONE
                end else begin
                    vrf_vd_we   = 1'b1;
                    vrf_vd_addr = vd_l;
                    vrf_vd_idx  = idx_now;
                    vrf_vd_data = valu_result;
                end
            end

            S_DONE: begin
                vec_done = 1'b1;
                if (is_reduce_l) begin
                    vrf_vd_we   = 1'b1;
                    vrf_vd_addr = vd_l;
                    vrf_vd_idx  = {IDXW{1'b0}};
                    vrf_vd_data = reduce_acc;
                end else if (is_vmv_xs_l) begin
                    vrf_vs2_addr = vs2_l;
                    vrf_vs2_idx  = {IDXW{1'b0}};
                    vec_scalar_result       = vrf_vs2_data;
                    vec_scalar_result_valid = 1'b1;
                end
            end
            default: ;
        endcase
    end

endmodule