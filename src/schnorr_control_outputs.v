/*
 * Copyright (c) 2026 Nicolò Altamura
 * SPDX-License-Identifier: Apache-2.0
 *
 * control outputs, decoded from the state:
 * ALU op, operand, destination ring, MiMC round counter
 */

`default_nettype none

module schnorr_control_outputs (
    input wire last_digit,

    input wire [4:0] state,
    // TARGET_*
    input wire [1:0] reduction_target,
    input wire [4:0] multiplier_bit_index,
    input wire       start_pending,
    // P(x + M)
    input wire       hashing_nonce,
    // nonce, normal or twist
    input wire       nonce_being_made,
    input wire       nonce_reducing_mod_q,
    input wire       setup_mode,

    output wire busy,
    output wire signature_begins,

    // ALU op
    output wire alu_start_from_zero,
    output wire alu_add_one,
    output wire alu_double,
    output wire alu_subtract,
    output wire alu_modulo_q,

    // ALU operand, R by default
    output wire operand_is_x,
    output wire operand_is_k,
    output wire operand_is_m,
    output wire operand_is_trapdoor_y,
    output wire operand_is_round_constant,
    // add the operand only if the multiplier bit is 1
    output wire multiplying,
    // add the operand, whatever the multiplier bit
    output wire add_operand_whole_pass,

    // destination ring
    output wire result_to_r,
    output wire result_to_m,
    output wire result_to_k,

    output wire hash_restart,
    output wire hash_round_finished
);

    `include "schnorr_params.vh"

    assign busy = (state != STATE_IDLE) || start_pending;
    assign signature_begins = last_digit && (state == STATE_IDLE) && start_pending;

    assign multiplying = (state == STATE_SQUARE) || (state == STATE_X_TIMES_E) ||
        (state == STATE_CUBE_MULTIPLY) || (state == STATE_SETUP_MULTIPLY_Y);

    // loads and the first multiply pass start from acc = 0
    assign alu_start_from_zero = (state == STATE_SET_ONE) || (state == STATE_LOAD_MESSAGE) ||
        (multiplying && (multiplier_bit_index == TOP_BIT_INDEX));
    assign alu_add_one = (state == STATE_SET_ONE);
    assign alu_double = multiplying || (state == STATE_TIMES_G);
    assign alu_subtract = (state == STATE_SUBTRACT);

    // mod q: x * e + k, e and s. the nonce goes mod p first, then mod q
    // TARGET_E or TARGET_S
    wire target_is_mod_q = reduction_target[1];
    wire reducing = (state == STATE_COMPARE) || (state == STATE_SUBTRACT);
    assign alu_modulo_q = (state == STATE_X_TIMES_E) || (state == STATE_ADD_K) ||
        (!nonce_being_made && target_is_mod_q && (reducing || (state == STATE_STORE))) ||
        (nonce_being_made && nonce_reducing_mod_q && reducing);

    // cube scratch is M, or K while hashing the nonce (M holds P(m))
    wire cube_scratch_is_k = hashing_nonce;

    // multiplications: R*R, X*R, M*R (K*R), Y*R. additions: K, M, X, c_i
    assign
        operand_is_x = (state == STATE_X_TIMES_E) || ((state == STATE_NONCE_ADD_X) && !setup_mode);
    assign operand_is_k = (state == STATE_ADD_K) || ((state == STATE_NONCE_ADD_X) && setup_mode) ||
        ((state == STATE_CUBE_MULTIPLY) && cube_scratch_is_k);
    assign operand_is_m = ((state == STATE_CUBE_MULTIPLY) && !cube_scratch_is_k) ||
        (state == STATE_LOAD_MESSAGE) || (state == STATE_HASH_ADD_R);
    assign operand_is_trapdoor_y = (state == STATE_SETUP_MULTIPLY_Y);
    assign operand_is_round_constant = (state == STATE_ADD_ROUND_CONSTANT);
    assign add_operand_whole_pass = (state == STATE_ADD_K) || (state == STATE_LOAD_MESSAGE) ||
        (state == STATE_HASH_ADD_R) || (state == STATE_NONCE_ADD_X) ||
        (state == STATE_ADD_ROUND_CONSTANT);

    assign result_to_r = (state == STATE_SET_ONE) || (state == STATE_FOLD) ||
        (state == STATE_LOAD_MESSAGE) || (state == STATE_ADD_ROUND_CONSTANT) ||
        ((state == STATE_STORE) && (reduction_target != TARGET_S));
    assign result_to_m = (state == STATE_FOLD_INTO_M) && !cube_scratch_is_k;
    assign result_to_k = ((state == STATE_STORE) && (reduction_target == TARGET_S)) ||
        (state == STATE_STORE_NONCE) || ((state == STATE_FOLD_INTO_M) && cube_scratch_is_k);

    // round counter restarts on load, steps at the end of each cube
    assign hash_restart = (state == STATE_LOAD_MESSAGE) || (state == STATE_HASH_ADD_R) ||
        (state == STATE_NONCE_ADD_X);
    assign hash_round_finished = last_digit && (state == STATE_CUBE_MULTIPLY) &&
        (multiplier_bit_index == 0);

endmodule
