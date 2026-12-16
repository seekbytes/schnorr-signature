/*
 * Copyright (c) 2026 Nicolò Altamura
 * SPDX-License-Identifier: Apache-2.0
 *
 * 32 bit schnorr signer, one byte per clock
 * wires counter, rings, host port, control, ALU and hash
 */

`default_nettype none

module schnorr (
    input wire clk,
    input wire rst_n,
    input wire write_enable,
    input wire write_select,
    input wire [7:0] write_data,
    input wire start,
    input wire twist,
    input wire read_select,
    input wire [1:0] read_byte_index,
    output wire [7:0] read_byte,

    output wire busy,
    output wire done,
    output wire signed_with_twist
);

    wire [1:0] digit_index, byte_index;
    wire first_digit, last_digit;

    wire [7:0] x_head, k_head, m_head, r_head;
    wire host_writes_x, host_writes_m;
    wire [7:0] host_write_digit;

    // state machine
    wire signature_begins;
    wire alu_start_from_zero, alu_add_one, alu_double, alu_subtract, alu_modulo_q;
    wire operand_is_x, operand_is_k, operand_is_m, operand_is_trapdoor_y, operand_is_round_constant;
    wire multiplying, add_operand_whole_pass;
    wire result_to_r, result_to_m, result_to_k;
    wire [4:0] multiplier_bit_index, exponent_bit_index;
    wire exponent_from_x;
    wire hash_restart, hash_round_finished;

    // bit picker, hash, ALU
    wire multiplier_bit, exponent_bit;
    wire [7:0] hash_round_constant_digit;
    wire hash_last_round;
    wire [7:0] alu_result_digit;
    wire alu_overflow_left, alu_at_least_modulus;

    schnorr_digit_counter counter (
        .clk(clk),
        .rst_n(rst_n),
        .digit_index(digit_index),
        .first_digit(first_digit),
        .last_digit(last_digit),
        .byte_index(byte_index)
    );

    schnorr_registers registers (
        .clk(clk),
        .rst_n(rst_n),
        .host_writes_x(host_writes_x),
        .host_writes_m(host_writes_m),
        .host_write_digit(host_write_digit),
        .result_to_k(result_to_k),
        .result_to_m(result_to_m),
        .result_to_r(result_to_r),
        .alu_result_digit(alu_result_digit),
        .x_head(x_head),
        .k_head(k_head),
        .m_head(m_head),
        .r_head(r_head)
    );

    schnorr_host_port host (
        .clk(clk),
        .rst_n(rst_n),
        .byte_index(byte_index),
        .busy(busy),
        .done(done),
        .signature_begins(signature_begins),
        .write_enable(write_enable),
        .write_select(write_select),
        .write_data(write_data),
        .host_writes_x(host_writes_x),
        .host_writes_m(host_writes_m),
        .host_write_digit(host_write_digit),
        .read_select(read_select),
        .read_byte_index(read_byte_index),
        .k_head(k_head),
        .r_head(r_head),
        .read_byte(read_byte)
    );

    schnorr_control control (
        .clk(clk),
        .rst_n(rst_n),
        .last_digit(last_digit),
        .start(start),
        .twist(twist),
        .alu_overflow_left(alu_overflow_left),
        .alu_at_least_modulus(alu_at_least_modulus),
        .hash_last_round(hash_last_round),
        .exponent_bit(exponent_bit),
        .busy(busy),
        .done(done),
        .signed_with_twist(signed_with_twist),
        .signature_begins(signature_begins),
        .alu_start_from_zero(alu_start_from_zero),
        .alu_add_one(alu_add_one),
        .alu_double(alu_double),
        .alu_subtract(alu_subtract),
        .alu_modulo_q(alu_modulo_q),
        .operand_is_x(operand_is_x),
        .operand_is_m(operand_is_m),
        .operand_is_k(operand_is_k),
        .operand_is_trapdoor_y(operand_is_trapdoor_y),
        .operand_is_round_constant(operand_is_round_constant),
        .multiplying(multiplying),
        .add_operand_whole_pass(add_operand_whole_pass),
        .result_to_r(result_to_r),
        .result_to_k(result_to_k),
        .result_to_m(result_to_m),
        .multiplier_bit_index(multiplier_bit_index),
        .exponent_bit_index(exponent_bit_index),
        .exponent_from_x(exponent_from_x),
        .hash_restart(hash_restart),
        .hash_round_finished(hash_round_finished)
    );

    schnorr_bit_picker bits (
        .clk(clk),
        .rst_n(rst_n),
        .digit_index(digit_index),
        .last_digit(last_digit),
        .multiplying(multiplying),
        .multiplier_bit_index(multiplier_bit_index),
        .exponent_bit_index(exponent_bit_index),
        .result_to_r(result_to_r),
        .r_head(r_head),
        .k_head(k_head),
        .x_head(x_head),
        .exponent_from_x(exponent_from_x),
        .alu_result_digit(alu_result_digit),
        .multiplier_bit(multiplier_bit),
        .exponent_bit(exponent_bit)
    );

    schnorr_hash hash (
        .clk(clk),
        .rst_n(rst_n),
        .byte_index(byte_index),
        .restart(hash_restart),
        .round_finished(hash_round_finished),
        .round_constant_digit(hash_round_constant_digit),
        .last_round(hash_last_round)
    );

    // Y = 0x03C29021, only used with twist
    wire [7:0] trapdoor_y_digit = (byte_index == 2'd0) ?
        8'h21 : (byte_index == 2'd1) ? 8'h90 : (byte_index == 2'd2) ? 8'hC2 : 8'h03;

    // ALU operand: R unless control picks another one
    wire operand_is_r = !(operand_is_k || operand_is_x || operand_is_m || operand_is_trapdoor_y ||
                          operand_is_round_constant);

    wire [7:0] alu_operand_digit = ({8{operand_is_x}} & x_head) | ({8{operand_is_k}} & k_head) |
        ({8{operand_is_m}} & m_head) | ({8{operand_is_trapdoor_y}} & trapdoor_y_digit) |
        ({8{operand_is_round_constant}} & hash_round_constant_digit) | ({8{operand_is_r}} & r_head);

    // multiplying: add the operand only if the multiplier bit is 1
    wire alu_add_operand = multiplying ? multiplier_bit : add_operand_whole_pass;

    schnorr_alu alu (
        .clk(clk),
        .rst_n(rst_n),
        .first_digit(first_digit),
        .last_digit(last_digit),
        .byte_index(byte_index),
        .start_from_zero(alu_start_from_zero),
        .add_one(alu_add_one),
        .double_accumulator(alu_double),
        .add_operand(alu_add_operand),
        .operand_digit(alu_operand_digit),
        .subtract_modulus(alu_subtract),
        .work_modulo_q(alu_modulo_q),
        .result_digit(alu_result_digit),
        .overflow_left(alu_overflow_left),
        .result_at_least_modulus(alu_at_least_modulus)
    );

endmodule
