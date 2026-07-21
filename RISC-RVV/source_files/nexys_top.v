`timescale 1ns/1ps
//==========================================================================
// nexys_top.v  -  Nexys A7-100T top-level
//
// Board resources used:
//   CLK100MHZ   → system clock (100 MHz)
//   CPU_RESETN  → active-low board reset (BTNC or dedicated reset)
//   BTNC        → START button  (debounced, starts CPU execution)
//   LED[0]      → DONE / running indicator
//   LED[1]      → Core halted
//   LED[15:8]   → lower 8 bits of result (quick visual check)
//   UART_TXD_IN → USB-UART TX to PC (prints result in PuTTY at 115200,8N1)
//
// Flow:
//   1. Board comes up → CPU held in reset (core_halted=0, LED[0]=0)
//   2. User presses BTNC (START) → reset releases, CPU begins executing
//      the program pre-loaded in BRAM at synthesis time
//   3. CPU executes until ecall → core_halted pulses high
//   4. uart_print fires, sends "Result: DDDDD\r\n" to PuTTY
//   5. LED[1] stays on, LED[15:8] shows result[7:0]
//   6. Press CPU_RESETN to re-run
//==========================================================================
module nexys_top #(
    parameter DEBOUNCE_BITS = 20  // 2^20 cycles @ 100MHz = ~10ms
) (
    input  wire        CLK100MHZ,
    input  wire        CPU_RESETN,    // board active-low reset
    input  wire        BTNC,          // START button

    output wire [15:0] LED,
    output wire        UART_TXD_IN   // to USB-UART chip (goes to PC)
);

    //--------------------------------------------------------------------
    // Clock & global reset
    //--------------------------------------------------------------------
    wire clk = CLK100MHZ;

    // ── Button synchroniser (3-stage) ─────────────────────────────────
    reg [2:0] btn_sync;
    always @(posedge clk or negedge CPU_RESETN) begin
        if (!CPU_RESETN) btn_sync <= 3'b0;
        else             btn_sync <= {btn_sync[1:0], BTNC};
    end

    // ── Debounce counter ────────────────────────────────────────────────
    // Counts how long btn_sync[2] has been stable. When it reaches all-1s
    // (2^DEBOUNCE_BITS cycles of stability) btn_db takes the new value.
    reg [DEBOUNCE_BITS-1:0] dbnc_cnt;
    reg btn_db, btn_db_prev;

    always @(posedge clk or negedge CPU_RESETN) begin
        if (!CPU_RESETN) begin
            dbnc_cnt  <= {DEBOUNCE_BITS{1'b0}};
            btn_db    <= 1'b0;
            btn_db_prev <= 1'b0;
        end else begin
            btn_db_prev <= btn_db;
            if (btn_sync[2] != btn_db) begin
                dbnc_cnt <= dbnc_cnt + 1'b1;
                if (&dbnc_cnt)          // all bits 1 → counter saturated
                    btn_db <= btn_sync[2];
            end else begin
                dbnc_cnt <= {DEBOUNCE_BITS{1'b0}};
            end
        end
    end

    // Rising edge of debounced button → start
    wire btn_rise = btn_db && !btn_db_prev;

    // cpu_rst_n: released by START, reasserted by board reset
    reg cpu_started;
    always @(posedge clk or negedge CPU_RESETN) begin
        if (!CPU_RESETN) cpu_started <= 1'b0;
        else if (btn_rise) cpu_started <= 1'b1;
    end
    wire rst_n = CPU_RESETN && cpu_started;

    //--------------------------------------------------------------------
    // CPU
    //--------------------------------------------------------------------
    wire        core_halted;
    wire [31:0] result_reg;

    cpu_top #(
        .IMEM_WORDS(1024),
        .DMEM_WORDS(2048),
        .VLEN(512),
        .NUMELEM(16),
        .IDXW(4)
        ) u_cpu (
        .clk(clk),
        .rst_n(rst_n),
        .core_halted(core_halted),
        .result_reg(result_reg)
    );

    //--------------------------------------------------------------------
    // UART print (fires once when core halts)
    //--------------------------------------------------------------------
    reg  halted_prev;
    wire halt_pulse;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) halted_prev <= 1'b0;
        else        halted_prev <= core_halted;
    assign halt_pulse = core_halted && !halted_prev;

    wire [7:0] tx_data;
    wire       tx_valid, tx_busy;
    wire       print_done;

    uart_print u_print (
        .clk(clk), .rst_n(rst_n),
        .print_req(halt_pulse),
        .value(result_reg),
        .print_done(print_done),
        .tx_data(tx_data),
        .tx_valid(tx_valid),
        .tx_busy(tx_busy)
    );

    uart_tx #(.CLK_HZ(100_000_000), .BAUD(115_200)) u_uart (
        .clk(clk), .rst_n(rst_n),
        .tx_data(tx_data),
        .tx_valid(tx_valid),
        .tx_busy(tx_busy),
        .tx(UART_TXD_IN)
    );

    //--------------------------------------------------------------------
    // LED indicators
    //--------------------------------------------------------------------
    // LED[0]  = CPU running (started, not yet halted)
    // LED[1]  = core halted / done
    // LED[15:8] = result[7:0] for quick sanity check on board
    assign LED[0]    = cpu_started && !core_halted;
    assign LED[1]    = core_halted;
    assign LED[7:2]  = 6'b0;
    assign LED[15:8] = result_reg[7:0];

endmodule