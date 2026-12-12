/*
 * Copyright (c) 2026 Nicolò Altamura
 * SPDX-License-Identifier: Apache-2.0
 *
 * picks single bits out of the rotating rings:
 * multiplier bit from R, exponent bit from k (or x with twist)
 */

`default_nettype none

module schnorr_bit_picker (
    input wire clk,
    input wire rst_n,

    input wire [1:0] digit_index,
    input wire last_digit,

    input wire multiplying,
    input wire [4:0] multiplier_bit_index,
    input wire [4:0] exponent_bit_index,
    input wire result_to_r,

    input wire [7:0] r_head,
    input wire [7:0] k_head,
    input wire [7:0] x_head,
    input wire exponent_from_x,
    input wire [7:0] alu_result_digit,

    output reg multiplier_bit,
    output reg exponent_bit
);

    reg multiplier_bit_captured;

    // caught one pass early, the next pass needs it on its first clock
    wire [4:0]
        multiplier_bit_index_for_next_pass = multiplying ? multiplier_bit_index - 5'd1 : 5'd31;

    // R being rewritten in this pass: take the byte from the ALU
    wire [7:0] multiplier_source_byte = result_to_r ? alu_result_digit : r_head;

    wire multiplier_byte_at_head = (digit_index == multiplier_bit_index_for_next_pass[4:3]);
    wire multiplier_bit_for_next_pass = multiplier_byte_at_head ?
        multiplier_source_byte[multiplier_bit_index_for_next_pass[2:0]] : multiplier_bit_captured;

    wire exponent_byte_at_head = (digit_index == exponent_bit_index[4:3]);
    wire [7:0] exponent_source_byte = exponent_from_x ? x_head : k_head;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            multiplier_bit_captured <= 1'b0;
            multiplier_bit <= 1'b0;
            exponent_bit <= 1'b0;
        end else begin
            multiplier_bit_captured <= multiplier_bit_for_next_pass;
            if (last_digit) multiplier_bit <= multiplier_bit_for_next_pass;
            if (exponent_byte_at_head)
                exponent_bit <= exponent_source_byte[exponent_bit_index[2:0]];
        end
    end

endmodule
