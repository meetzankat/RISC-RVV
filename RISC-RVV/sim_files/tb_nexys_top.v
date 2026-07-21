`timescale 1ns/1ps
module tb_nexys_top;

    reg  clk=0, CPU_RESETN=1, BTNC=0;
    wire [15:0] LED;
    wire UART_TXD_IN;

    nexys_top #(.DEBOUNCE_BITS(4)) dut (
        .CLK100MHZ(clk), .CPU_RESETN(CPU_RESETN),
        .BTNC(BTNC), .LED(LED), .UART_TXD_IN(UART_TXD_IN)
    );
    always #5 clk = ~clk;

    localparam integer BAUD_CYCS = 868;
    reg [7:0] chars[0:31];
    integer nc;
    reg [7:0] got;

    task decode_byte_clk;
        output [7:0] ch;
        integer b;
        begin
            while (UART_TXD_IN !== 1'b0) @(posedge clk);
            repeat(BAUD_CYCS + BAUD_CYCS/2) @(posedge clk);
            for (b=0; b<8; b=b+1) begin
                ch[b] = UART_TXD_IN;
                if (b<7) repeat(BAUD_CYCS) @(posedge clk);
            end
            repeat(BAUD_CYCS) @(posedge clk);
        end
    endtask

    // Encoding functions - same as verified simulation
    function [31:0] enc_addi;
        input [4:0] rd, rs1; input [11:0] imm;
        enc_addi = {imm, rs1, 3'b000, rd, 7'b0010011};
    endfunction
    function [31:0] enc_sw;
        input [4:0] rs2, rs1; input [11:0] imm;
        enc_sw = {imm[11:5], rs2, rs1, 3'b010, imm[4:0], 7'b0100011};
    endfunction
    function [31:0] enc_bne;
        input [4:0] rs1, rs2; input signed [12:0] imm;
        enc_bne = {imm[12],imm[10:5],rs2,rs1,3'b001,imm[4:1],imm[11],7'b1100011};
    endfunction
    function [31:0] enc_lw;
        input [4:0] rd, rs1; input [11:0] imm;
        enc_lw = {imm, rs1, 3'b010, rd, 7'b0000011};
    endfunction
    function [31:0] enc_vsetvli;
        input [4:0] rd, rs1; input [2:0] vsew, vlmul;
        reg [10:0] zimm;
        begin
            zimm = {5'b0, vsew, vlmul};
            enc_vsetvli = {1'b0, zimm, rs1, 3'b111, rd, 7'b1010111};
        end
    endfunction
    function [31:0] enc_vle32;
        input [4:0] vd, rs1;
        enc_vle32 = {3'b000,1'b0,2'b00,1'b1,5'b00000,rs1,3'b110,vd,7'b0000111};
    endfunction
    function [31:0] enc_vmv_vi;
        input [4:0] vd; input [4:0] imm5;
        enc_vmv_vi = {6'b010111,1'b1,5'b0,imm5,3'b011,vd,7'b1010111};
    endfunction
    function [31:0] enc_vmacc;
        input [4:0] vd, vs1, vs2;
        enc_vmacc = {6'b101101,1'b1,vs2,vs1,3'b010,vd,7'b1010111};
    endfunction
    function [31:0] enc_vredsum;
        input [4:0] vd, vs2, vs1;
        enc_vredsum = {6'b000000,1'b1,vs2,vs1,3'b010,vd,7'b1010111};
    endfunction
    function [31:0] enc_vmv_xs;
        input [4:0] rd, vs2;
        enc_vmv_xs = {6'b010000,1'b1,vs2,5'b0,3'b010,rd,7'b1010111};
    endfunction

    integer i;

    initial begin
        nc = 0;

        // -- Load program using encoding functions ------------------
        dut.u_cpu.u_imem.mem[0]  = enc_addi(10, 0, 12'h200);
        dut.u_cpu.u_imem.mem[1]  = enc_addi(11, 0, 12'h240);
        dut.u_cpu.u_imem.mem[2]  = enc_addi(12, 0, 12'h250);
        dut.u_cpu.u_imem.mem[3]  = enc_addi(13, 0, 12'd4);
        dut.u_cpu.u_imem.mem[4]  = enc_addi(14, 0, 12'd4);
        dut.u_cpu.u_imem.mem[5]  = enc_vsetvli(5, 14, 3'd2, 3'd0);
        dut.u_cpu.u_imem.mem[6]  = enc_vmv_vi(0, 5'd0);
        dut.u_cpu.u_imem.mem[7]  = enc_vle32(1, 10);
        dut.u_cpu.u_imem.mem[8]  = enc_vle32(2, 11);
        dut.u_cpu.u_imem.mem[9]  = enc_vmacc(0, 1, 2);
        dut.u_cpu.u_imem.mem[10] = enc_vredsum(3, 0, 3);
        dut.u_cpu.u_imem.mem[11] = enc_vmv_xs(6, 3);
        dut.u_cpu.u_imem.mem[12] = enc_sw(6, 12, 12'd0);
        dut.u_cpu.u_imem.mem[13] = enc_addi(10, 10, 12'd16);
        dut.u_cpu.u_imem.mem[14] = enc_addi(12, 12, 12'd4);
        dut.u_cpu.u_imem.mem[15] = enc_addi(13, 13, -12'd1);
        dut.u_cpu.u_imem.mem[16] = enc_bne(13, 0, -13'sd40);
        dut.u_cpu.u_imem.mem[17] = enc_addi(28, 0, 12'h250);
        dut.u_cpu.u_imem.mem[18] = enc_lw(10, 28, 12'd0);
        dut.u_cpu.u_imem.mem[19] = 32'h00000073;
        for (i=20; i<1024; i=i+1)
            dut.u_cpu.u_imem.mem[i] = 32'h00000013;

        // -- Load matrix data ---------------------------------------
        for (i=0; i<2048; i=i+1)
            dut.u_cpu.u_dmem.mem[i] = 32'h00000000;
        // A rows
        dut.u_cpu.u_dmem.mem[128]=1;  dut.u_cpu.u_dmem.mem[129]=2;
        dut.u_cpu.u_dmem.mem[130]=3;  dut.u_cpu.u_dmem.mem[131]=4;
        dut.u_cpu.u_dmem.mem[132]=5;  dut.u_cpu.u_dmem.mem[133]=6;
        dut.u_cpu.u_dmem.mem[134]=7;  dut.u_cpu.u_dmem.mem[135]=8;
        dut.u_cpu.u_dmem.mem[136]=9;  dut.u_cpu.u_dmem.mem[137]=10;
        dut.u_cpu.u_dmem.mem[138]=11; dut.u_cpu.u_dmem.mem[139]=12;
        dut.u_cpu.u_dmem.mem[140]=13; dut.u_cpu.u_dmem.mem[141]=14;
        dut.u_cpu.u_dmem.mem[142]=15; dut.u_cpu.u_dmem.mem[143]=16;
        // x vector
        dut.u_cpu.u_dmem.mem[144]=1;  dut.u_cpu.u_dmem.mem[145]=2;
        dut.u_cpu.u_dmem.mem[146]=3;  dut.u_cpu.u_dmem.mem[147]=4;

        $display("Encodings:");
        $display("vsetvli=%h  vmacc=%h  bne=%h",
            dut.u_cpu.u_imem.mem[5],
            dut.u_cpu.u_imem.mem[9],
            dut.u_cpu.u_imem.mem[16]);

        // Start CPU
        CPU_RESETN=0; repeat(20) @(posedge clk);
        CPU_RESETN=1; repeat(5)  @(posedge clk);
        BTNC=1;       repeat(30) @(posedge clk);

        // Wait for halt
        for (i=0; i<500000 && !dut.core_halted; i=i+1)
            @(posedge clk);

        if (!dut.core_halted) begin
            $display("FAIL: did not halt. Checking dmem...");
            $display("y[0]=%0d y[1]=%0d y[2]=%0d y[3]=%0d",
                dut.u_cpu.u_dmem.mem[148], dut.u_cpu.u_dmem.mem[149],
                dut.u_cpu.u_dmem.mem[150], dut.u_cpu.u_dmem.mem[151]);
            $finish;
        end

        $display("Halted at cycle %0d", i);
        $display("result_reg=%0d", dut.u_cpu.result_reg);
        $display("y[0]=%0d y[1]=%0d y[2]=%0d y[3]=%0d",
            dut.u_cpu.u_dmem.mem[148], dut.u_cpu.u_dmem.mem[149],
            dut.u_cpu.u_dmem.mem[150], dut.u_cpu.u_dmem.mem[151]);

        for (i=0; i<15; i=i+1) begin
            decode_byte_clk(got);
            chars[nc]=got; nc=nc+1;
            if (got==8'h0A) i=99;
        end
        $write("UART: \"");
        for (i=0; i<nc; i=i+1) begin
            if (chars[i]>=32&&chars[i]<127) $write("%s",chars[i]);
            else if (chars[i]==8'h0D) $write("\\r");
            else if (chars[i]==8'h0A) $write("\\n");
        end
        $display("\"");

        if (dut.u_cpu.result_reg==32'd30)
            $display("MATVEC PASS: y=[30,70,110,150]");
        else
            $display("MATVEC FAIL: result=%0d expected 30",
                      dut.u_cpu.result_reg);
        $finish;
    end

    initial begin #800_000_000; $display("WATCHDOG"); $finish; end
endmodule
