`timescale 1ns/1ps
//==========================================================================
// uart_print.v  -  Prints "Result: NNNNN\r\n" over UART
//
// Clean sequential design - no for loops, no division operators.
// Uses a subtraction-based decimal conversion (shift-subtract BCD),
// which is fully synthesizable and avoids the modulo/divide operators
// that caused the previous version's bugs.
//
// The algorithm:
//   1. Walk ten powers-of-10 thresholds from 1,000,000,000 down to 1
//   2. For each threshold, count how many times it fits (digit 0-9)
//   3. Emit digits left-to-right, suppressing leading zeros
//   4. Always emit at least one digit (the units place)
//==========================================================================
module uart_print (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        print_req,
    input  wire [31:0] value,
    output reg         print_done,
    output reg  [7:0]  tx_data,
    output reg         tx_valid,
    input  wire        tx_busy
);

    // States
    localparam S_IDLE    = 4'd0;
    localparam S_PREFIX  = 4'd1;   // send "Result: " (8 chars)
    localparam S_DIGIT   = 4'd2;   // extract & send one decimal digit
    localparam S_SEND    = 4'd3;   // wait for uart_tx to go not-busy
    localparam S_CR      = 4'd4;   // send \r
    localparam S_LF      = 4'd5;   // send \n
    localparam S_DONE    = 4'd6;
    localparam S_GAP     = 4'd7;   // 1-cycle gap after tx_valid: let tx_busy assert

    reg [3:0]  state;
    reg [3:0]  gap_ret;    // state to return to after S_GAP
    reg [31:0] remainder;          // value being divided
    reg [31:0] threshold;          // current power of 10
    reg [3:0]  thr_idx;            // which power of 10 (0=billions..9=units)
    reg [3:0]  digit;              // current digit value 0-9
    reg [3:0]  char_idx;           // position in prefix string
    reg        leading_zero;       // suppress leading zeros
    reg  [7:0] next_byte;          // byte queued to send

    // Prefix "Result: " - 8 chars
    function [7:0] prefix_char;
        input [3:0] i;
        case (i)
            4'd0: prefix_char = 8'd82;  // R
            4'd1: prefix_char = 8'd101; // e
            4'd2: prefix_char = 8'd115; // s
            4'd3: prefix_char = 8'd117; // u
            4'd4: prefix_char = 8'd108; // l
            4'd5: prefix_char = 8'd116; // t
            4'd6: prefix_char = 8'd58;  // :
            4'd7: prefix_char = 8'd32;  // space
            default: prefix_char = 8'd32;
        endcase
    endfunction

    // Powers of 10 table (fits 32-bit unsigned max = 4,294,967,295)
    function [31:0] pow10;
        input [3:0] i;
        case (i)
            4'd0: pow10 = 32'd1_000_000_000;
            4'd1: pow10 = 32'd100_000_000;
            4'd2: pow10 = 32'd10_000_000;
            4'd3: pow10 = 32'd1_000_000;
            4'd4: pow10 = 32'd100_000;
            4'd5: pow10 = 32'd10_000;
            4'd6: pow10 = 32'd1_000;
            4'd7: pow10 = 32'd100;
            4'd8: pow10 = 32'd10;
            4'd9: pow10 = 32'd1;
            default: pow10 = 32'd1;
        endcase
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= S_IDLE;
            print_done   <= 1'b0;
            tx_valid     <= 1'b0;
            remainder    <= 32'd0;
            threshold    <= 32'd0;
            thr_idx      <= 4'd0;
            digit        <= 4'd0;
            char_idx     <= 4'd0;
            leading_zero <= 1'b1;
            next_byte    <= 8'd0;
        end else begin
            tx_valid   <= 1'b0;    // default: no pulse
            print_done <= 1'b0;

            case (state)
                //----------------------------------------------------
                S_IDLE: begin
                    if (print_req) begin
                        remainder    <= value;
                        thr_idx      <= 4'd0;
                        threshold    <= pow10(4'd0);
                        digit        <= 4'd0;
                        char_idx     <= 4'd0;
                        leading_zero <= 1'b1;
                        state        <= S_PREFIX;
                    end
                end

                //----------------------------------------------------
                // Send prefix "Result: " one character per trip
                //----------------------------------------------------
                S_PREFIX: begin
                    if (!tx_busy) begin
                        tx_data  <= prefix_char(char_idx);
                        tx_valid <= 1'b1;
                        if (char_idx == 4'd7) begin
                            thr_idx   <= 4'd0;
                            threshold <= pow10(4'd0);
                            digit     <= 4'd0;
                            gap_ret   <= S_DIGIT;
                        end else begin
                            char_idx <= char_idx + 4'd1;
                            gap_ret  <= S_PREFIX;
                        end
                        state <= S_GAP;
                    end
                end

                //----------------------------------------------------
                // Extract digit for current threshold by repeated subtraction
                // Each cycle: if remainder >= threshold, subtract and inc digit
                //             else: emit digit (if non-zero or last pos), advance
                //----------------------------------------------------
                S_DIGIT: begin
                    if (remainder >= threshold) begin
                        remainder <= remainder - threshold;
                        digit     <= digit + 4'd1;
                    end else begin
                        // Digit extraction done for this position
                        // Emit if non-zero OR if it's the last (units) position
                        if (digit != 4'd0 || thr_idx == 4'd9 || !leading_zero) begin
                            tx_data      <= 8'd48 + {4'b0, digit};
                            tx_valid     <= 1'b1;
                            leading_zero <= 1'b0;
                        end
                        digit <= 4'd0;
                        if (thr_idx == 4'd9) begin
                            // Last digit (units): after emitting, go to CR
                            gap_ret <= S_CR;
                            state   <= S_GAP;  // always emit at units place
                        end else begin
                            // Non-final digit: advance threshold counter
                            thr_idx   <= thr_idx + 4'd1;
                            threshold <= pow10(thr_idx + 4'd1);
                            if (digit != 4'd0 || !leading_zero) begin
                                // Emitted a digit: wait for TX then continue digits
                                gap_ret <= S_DIGIT;
                                state   <= S_GAP;
                            end
                            // else leading zero: stay in S_DIGIT immediately
                        end
                    end
                end

                //----------------------------------------------------
                // Wait for uart_tx to go not-busy, then return to S_DIGIT
                //----------------------------------------------------
                S_SEND: begin
                    if (!tx_busy)
                        state <= gap_ret;
                end

                //----------------------------------------------------
                S_CR: begin
                    if (!tx_busy) begin
                        tx_data  <= 8'h0D;
                        tx_valid <= 1'b1;
                        gap_ret  <= S_LF;
                        state    <= S_GAP;
                    end
                end

                S_LF: begin
                    if (!tx_busy) begin
                        tx_data  <= 8'h0A;
                        tx_valid <= 1'b1;
                        gap_ret  <= S_DONE;
                        state    <= S_GAP;
                    end
                end

                S_DONE: begin
                    if (!tx_busy) begin
                        print_done <= 1'b1;
                        state      <= S_IDLE;
                    end
                end

                // One cycle gap after tx_valid: let uart_tx assert tx_busy
                S_GAP: begin
                    // tx_busy will be 1 next cycle; go wait for it to clear
                    state <= S_SEND;
                end

                // Wait for uart_tx to finish, then continue with gap_ret state
                // (S_SEND already exists but with fixed gap_ret)
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule