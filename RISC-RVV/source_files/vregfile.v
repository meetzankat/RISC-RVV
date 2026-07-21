`timescale 1ns/1ps
module vregfile #(
    parameter VLEN    = 512,
    parameter ELEMW   = 32,
    parameter NUMELEM = 16,
    parameter IDXW    = 4
) (
    input  wire        clk,

    input  wire [4:0]  vs1_addr,
    input  wire [IDXW-1:0] vs1_idx,
    output reg  [ELEMW-1:0] vs1_data,

    input  wire [4:0]  vs2_addr,
    input  wire [IDXW-1:0] vs2_idx,
    output reg  [ELEMW-1:0] vs2_data,

    input  wire [4:0]  vd_rd_addr,
    input  wire [IDXW-1:0] vd_rd_idx,
    output reg  [ELEMW-1:0] vd_rd_data,

    input  wire        vd_we,
    input  wire [4:0]  vd_addr,
    input  wire [IDXW-1:0] vd_idx,
    input  wire [ELEMW-1:0] vd_data,

    input  wire        vd_we_full,
    input  wire [4:0]  vd_full_addr,
    input  wire [ELEMW-1:0] vd_full_fill
);
    // 32 regs x 16 elements = 512 words of 32 bits
    // Flat array - Vivado infers BRAM with single write port
    (* ram_style = "block" *)
    reg [ELEMW-1:0] vregs [0:511];

    // Flatten address: {reg[4:0], elem[3:0]} = 9-bit address
    wire [8:0] addr_vs1   = {vs1_addr,   vs1_idx};
    wire [8:0] addr_vs2   = {vs2_addr,   vs2_idx};
    wire [8:0] addr_vd_rd = {vd_rd_addr, vd_rd_idx};
    wire [8:0] addr_wr    = {vd_addr,    vd_idx};
    wire [8:0] addr_full  = {vd_full_addr, {IDXW{1'b0}}};

    // Three registered read ports (BRAM style)
    always @(posedge clk) begin
        vs1_data   <= vregs[addr_vs1];
        vs2_data   <= vregs[addr_vs2];
        vd_rd_data <= vregs[addr_vd_rd];
    end

    // Single write port - either element write or broadcast (full reg zeroing)
    // vd_we_full is only used for vmv.v.i which broadcasts same value to all elements.
    // We handle broadcast by doing one element per cycle from vector_ctrl's loop.
    // So vd_we_full is removed here - vector_ctrl uses vd_we with vd_idx cycling.
    always @(posedge clk) begin
        if (vd_we)
            vregs[addr_wr] <= vd_data;
    end
endmodule
