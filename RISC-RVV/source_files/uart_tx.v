`timescale 1ns/1ps
//==========================================================================
// uart_tx.v  - 8N1 UART Transmitter
// 100 MHz clock, 115200 baud → divisor = 100_000_000/115200 ≈ 868
// Interface:
//   tx_data[7:0]  byte to send
//   tx_valid      pulse high for one cycle to start transmission
//   tx_busy       high while transmitting (ignore tx_valid during this)
//   tx            serial output line
//==========================================================================
module uart_tx #(
    parameter CLK_HZ  = 100_000_000,
    parameter BAUD    = 115_200,
    parameter DIVISOR = CLK_HZ / BAUD   // 868
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [7:0] tx_data,
    input  wire       tx_valid,
    output reg        tx_busy,
    output reg        tx          // idle high
);
    localparam IDLE  = 2'd0;
    localparam START = 2'd1;
    localparam DATA  = 2'd2;
    localparam STOP  = 2'd3;

    reg [1:0]  state;
    reg [15:0] baud_cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  shift_reg;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= IDLE;
            tx       <= 1'b1;
            tx_busy  <= 1'b0;
            baud_cnt <= 16'd0;
            bit_idx  <= 3'd0;
        end else begin
            case (state)
                IDLE: begin
                    tx      <= 1'b1;
                    tx_busy <= 1'b0;
                    if (tx_valid) begin
                        shift_reg <= tx_data;
                        baud_cnt  <= DIVISOR - 1;
                        tx_busy   <= 1'b1;
                        tx        <= 1'b0;   // START bit
                        state     <= START;
                    end
                end
                START: begin
                    if (baud_cnt == 0) begin
                        baud_cnt <= DIVISOR - 1;
                        tx       <= shift_reg[0];
                        bit_idx  <= 3'd0;
                        state    <= DATA;
                    end else
                        baud_cnt <= baud_cnt - 1;
                end
                DATA: begin
                    if (baud_cnt == 0) begin
                        baud_cnt  <= DIVISOR - 1;
                        if (bit_idx == 3'd7) begin
                            tx    <= 1'b1;   // STOP bit
                            state <= STOP;
                        end else begin
                            bit_idx   <= bit_idx + 1;
                            shift_reg <= shift_reg >> 1;
                            tx        <= shift_reg[1]; // next bit
                        end
                    end else
                        baud_cnt <= baud_cnt - 1;
                end
                STOP: begin
                    if (baud_cnt == 0) begin
                        tx_busy <= 1'b0;
                        state   <= IDLE;
                    end else
                        baud_cnt <= baud_cnt - 1;
                end
            endcase
        end
    end
endmodule