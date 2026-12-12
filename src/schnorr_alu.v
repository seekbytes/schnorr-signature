/*
 * Copyright (c) 2026 Nicolò Altamura
 * SPDX-License-Identifier: Apache-2.0
 *
 * schnorr ALU: one operation per pass (4 clocks), one byte per clock
 * acc = (double ? 2*acc : acc) + (add ? operand : 0) + fold
 * p = 2^32 - 209, so 2^32 mod p = 209
 * q = 2^31 - 105, so 2^31 mod q = 105
 * p = 2q + 1, so g = 4 has order q
 *
 * ref: Menezes, van Oorschot, Vanstone, Handbook of Applied Cryptography, sec. 14.3.4
 * reduction for moduli of special form: 2^32 mod p = 209, so the overflow is folded back
 *
 * ref: G. Blakley, A computer algorithm for calculating the product AB modulo M, IEEE Trans. Computers, 1983
 * multiplier bits from the msb: double, add, reduce at every step
 */

`default_nettype none

module schnorr_alu (
    input wire clk,
    input wire rst_n,

    // where the pass is
    input wire first_digit,
    input wire last_digit,
    input wire [1:0] byte_index,

    // what to compute in this pass
    // use 0 instead of the accumulator
    input wire start_from_zero,
    // add 1
    input wire add_one,
    // use 2 * accumulator
    input wire double_accumulator,
    input wire add_operand,
    input wire [7:0] operand_digit,

    input wire subtract_modulus,
    input wire work_modulo_q,

    // results
    output wire [7:0] result_digit,
    output wire overflow_left,
    output wire result_at_least_modulus
);

    // accumulator: a ring like the others, one pass = 4 clocks
    reg [31:0] accumulator;
    wire [7:0] accumulator_digit = accumulator[31:24];

    // carry from the previous byte
    reg [1:0] carry;
    // top bit of the previous byte for doubling
    reg bit_shifted_out;
    // result >= modulus, looking at the bytes seen so far
    reg at_least_so_far;
    // overflow of the previous pass, still to be folded
    reg [2:0] lazy_overflow;


    // how many times the fold constant is added in this pass
    wire [3:0] fold_count = start_from_zero ? 4'd0 : subtract_modulus ? 4'd1 :
        double_accumulator ? {lazy_overflow, 1'b0} : {1'b0, lazy_overflow};

    // fold_count times the fold constant (209 for p, 105 for q):
    // at most 15 * 209 = 3135 so 12 bits are enough
    wire [11:0] fold_amount_p = {8'd0, fold_count} * 12'd209;
    wire [11:0] fold_amount_q = {8'd0, fold_count} * 12'd105;
    wire [11:0] fold_amount = work_modulo_q ? fold_amount_q : fold_amount_p;

    // fold_amount is 12 bits: byte 0 and half of byte 1
    wire [7:0] fold_digit = (byte_index == 2'd0) ?
        fold_amount[7:0] : (byte_index == 2'd1) ? {4'd0, fold_amount[11:8]} : 8'd0;

    // byte adder
    wire [7:0] accumulator_in = start_from_zero ? 8'd0 : accumulator_digit;

    // doubling: shift left by one, the top bit of the previous byte enters at the bottom
    wire [7:0] accumulator_doubled = {accumulator_in[6:0], (first_digit ? 1'b0 : bit_shifted_out)};
    wire [7:0] accumulator_term = double_accumulator ? accumulator_doubled : accumulator_in;
    wire [7:0] operand_term = add_operand ? operand_digit : 8'd0;

    // the carry into this byte
    wire [1:0] carry_in = first_digit ? {1'b0, add_one} : carry;

    // three bytes and a carry
    wire [9:0] digit_sum = {2'b00, accumulator_term} + {2'b00, operand_term} + {2'b00, fold_digit} +
        {8'd0, carry_in};

    // overflow: how many times the result went above 2^32
    wire [2:0] overflow_above_word = {1'b0, digit_sum[9:8]} +
        {2'b00, double_accumulator & accumulator_in[7]};

    // modulo q a word has only 31 bits
    assign result_digit = (last_digit && work_modulo_q) ? {1'b0, digit_sum[6:0]} : digit_sum[7:0];

    wire [2:0] overflow_of_this_pass = work_modulo_q ? {overflow_above_word[1:0], digit_sum[7]} :
        overflow_above_word;

    // another fold pass is needed
    assign overflow_left = (overflow_of_this_pass != 3'd0);

    // p = 2^32 - 209 = 0xFFFFFF2F, q = 2^31 - 105 = 0x7FFFFF97
    wire [7:0] modulus_digit = (byte_index == 2'd0) ? (work_modulo_q ? 8'h97 : 8'h2F) :
        (byte_index == 2'd3) ? (work_modulo_q ? 8'h7F : 8'hFF) : 8'hFF;

    // result >= modulus, decided byte by byte from the bottom
    assign result_at_least_modulus = (result_digit > modulus_digit) ||
        ((result_digit == modulus_digit) && (first_digit ? 1'b1 : at_least_so_far));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            accumulator <= 32'd0;
            carry <= 2'd0;
            bit_shifted_out <= 1'b0;
            at_least_so_far <= 1'b0;
            lazy_overflow <= 3'd0;
        end else begin
            accumulator <= {accumulator[23:0], result_digit};
            carry <= digit_sum[9:8];
            bit_shifted_out <= accumulator_in[7];
            at_least_so_far <= result_at_least_modulus;

            if (last_digit) lazy_overflow <= subtract_modulus ? 3'd0 : overflow_of_this_pass;
        end
    end

endmodule
