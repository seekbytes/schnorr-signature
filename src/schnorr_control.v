/*
 * Copyright (c) 2026 Nicolò Altamura
 * SPDX-License-Identifier: Apache-2.0
 *
 * control FSM, P = MiMC (schnorr_hash), g = 4
 * 1. M = P(m)
 * 2. k = P(x + M) mod p mod q    -> K
 * 3. r = g^k mod p               -> R
 * 4. e = P(r + M) mod p mod q    -> R
 * 5. s = x * e + k mod q         -> K
 * twist (SETUP below): x in step 2 becomes Y^x mod p mod q
 *
 * ref: C. P. Schnorr, Efficient signature generation by smart cards, J. Cryptology, 1991
 * k is derived from x and m, not random (same idea as RFC 6979)
 *
 * ref: Menezes, van Oorschot, Vanstone, Handbook of Applied Cryptography, ch. 14
 * g^k and Y^x: left-to-right square-and-multiply
 */

`default_nettype none

module schnorr_control (
    input wire clk,
    input wire rst_n,

    input wire last_digit,

    input wire start,
    input wire twist,

    input wire alu_overflow_left,
    input wire alu_at_least_modulus,
    input wire hash_last_round,
    input wire exponent_bit,

    output wire busy,
    output reg  done,
    output reg  signed_with_twist,
    output wire signature_begins,

    output wire alu_start_from_zero,
    output wire alu_add_one,
    output wire alu_double,
    output wire alu_subtract,
    output wire alu_modulo_q,

    output wire operand_is_x,
    output wire operand_is_k,
    output wire operand_is_m,
    output wire operand_is_trapdoor_y,
    output wire operand_is_round_constant,
    output wire multiplying,
    output wire add_operand_whole_pass,

    output wire result_to_r,
    output wire result_to_m,
    output wire result_to_k,

    output reg [4:0] multiplier_bit_index,
    output reg [4:0] exponent_bit_index,
    output wire exponent_from_x,

    output wire hash_restart,
    output wire hash_round_finished
);

    `include "schnorr_params.vh"

    reg  [4:0] state;
    // TARGET_*
    reg  [1:0] reduction_target;
    // 1: MiMC, 0: g^k
    reg        hashing;
    // P(r + M)
    reg        second_hash;
    // P(x + M)
    reg        hashing_nonce;
    // twist: Y^x
    reg        setup_deriving_nonce;
    // twist: times Y after the square
    reg        setup_multiply_pending;
    reg        nonce_reducing_mod_q;
    reg        start_pending;

    wire       nonce_being_made = hashing_nonce || setup_deriving_nonce;

    assign exponent_from_x = setup_deriving_nonce;

    schnorr_control_outputs outputs (
        .last_digit               (last_digit),
        .state                    (state),
        .reduction_target         (reduction_target),
        .multiplier_bit_index     (multiplier_bit_index),
        .start_pending            (start_pending),
        .hashing_nonce            (hashing_nonce),
        .nonce_being_made         (nonce_being_made),
        .nonce_reducing_mod_q     (nonce_reducing_mod_q),
        .setup_mode               (signed_with_twist),
        .busy                     (busy),
        .signature_begins         (signature_begins),
        .alu_start_from_zero      (alu_start_from_zero),
        .alu_add_one              (alu_add_one),
        .alu_double               (alu_double),
        .alu_subtract             (alu_subtract),
        .alu_modulo_q             (alu_modulo_q),
        .operand_is_x             (operand_is_x),
        .operand_is_k             (operand_is_k),
        .operand_is_m             (operand_is_m),
        .operand_is_trapdoor_y    (operand_is_trapdoor_y),
        .operand_is_round_constant(operand_is_round_constant),
        .multiplying              (multiplying),
        .add_operand_whole_pass   (add_operand_whole_pass),
        .result_to_r              (result_to_r),
        .result_to_m              (result_to_m),
        .result_to_k              (result_to_k),
        .hash_restart             (hash_restart),
        .hash_round_finished      (hash_round_finished)
    );

    wire start_accepted = start && !busy;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) signed_with_twist <= 1'b0;
        else if (start_accepted) signed_with_twist <= twist;
    end

    task after_full_reduction;
        begin
            if (nonce_being_made) begin
                if (nonce_reducing_mod_q) begin
                    state <= STATE_STORE_NONCE;
                end else begin
                    nonce_reducing_mod_q <= 1'b1;
                    state                <= STATE_COMPARE;
                end
            end else begin
                case (reduction_target)
                    TARGET_R: begin
                        hashing     <= 1'b1;
                        second_hash <= 1'b1;
                        state       <= STATE_HASH_ADD_R;
                    end
                    TARGET_H: begin
                        reduction_target <= TARGET_E;
                        state            <= STATE_COMPARE;
                    end
                    default: begin
                        state <= STATE_STORE;
                    end
                endcase
            end
        end
    endtask

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state                  <= STATE_IDLE;
            reduction_target       <= TARGET_R;
            exponent_bit_index     <= 5'd0;
            multiplier_bit_index   <= 5'd0;
            hashing                <= 1'b0;
            second_hash            <= 1'b0;
            hashing_nonce          <= 1'b0;
            setup_deriving_nonce   <= 1'b0;
            setup_multiply_pending <= 1'b0;
            nonce_reducing_mod_q   <= 1'b0;
            start_pending          <= 1'b0;
            done                   <= 1'b0;
        end else begin
            if (start_accepted) begin
                start_pending <= 1'b1;
                done          <= 1'b0;
            end

            if (last_digit) begin
                case (state)

                    STATE_IDLE:
                    if (start_pending) begin
                        start_pending <= 1'b0;
                        if (signed_with_twist) begin
                            setup_deriving_nonce   <= 1'b1;
                            nonce_reducing_mod_q   <= 1'b0;
                            setup_multiply_pending <= 1'b0;
                            hashing                <= 1'b0;
                            state                  <= STATE_SET_ONE;
                        end else begin
                            hashing     <= 1'b1;
                            second_hash <= 1'b0;
                            state       <= STATE_LOAD_MESSAGE;
                        end
                    end

                    // acc = m
                    STATE_LOAD_MESSAGE: state <= STATE_ADD_ROUND_CONSTANT;
                    // acc = r + M
                    STATE_HASH_ADD_R:   state <= STATE_ADD_ROUND_CONSTANT;

                    // R = acc + c_i
                    STATE_ADD_ROUND_CONSTANT: begin
                        multiplier_bit_index <= TOP_BIT_INDEX;
                        state                <= alu_overflow_left ? STATE_FOLD : STATE_SQUARE;
                    end

                    // SQUARE and FOLD are shared by MiMC and g^k

                    // M (or K) = t^2
                    STATE_FOLD_INTO_M:
                    if (!alu_overflow_left) begin
                        multiplier_bit_index <= TOP_BIT_INDEX;
                        if (hashing) state <= STATE_CUBE_MULTIPLY;
                        else state <= STATE_NONCE_ADD_X;
                    end

                    // acc = M + x
                    STATE_NONCE_ADD_X: begin
                        hashing              <= 1'b1;
                        hashing_nonce        <= 1'b1;
                        nonce_reducing_mod_q <= 1'b0;
                        state                <= STATE_ADD_ROUND_CONSTANT;
                    end

                    // acc = t^2 * t
                    STATE_CUBE_MULTIPLY: begin
                        multiplier_bit_index <= multiplier_bit_index - 1'b1;
                        if (multiplier_bit_index == 0) begin
                            if (!hash_last_round) begin
                                state <= STATE_ADD_ROUND_CONSTANT;
                            end else if (second_hash) begin
                                reduction_target <= TARGET_H;
                                state            <= STATE_COMPARE;
                            end else if (hashing_nonce) begin
                                state <= STATE_COMPARE;
                            end else begin
                                hashing <= 1'b0;
                                state   <= STATE_FOLD_INTO_M;
                            end
                        end
                    end

                    // R = 1
                    STATE_SET_ONE: begin
                        exponent_bit_index   <= TOP_BIT_INDEX;
                        multiplier_bit_index <= TOP_BIT_INDEX;
                        state                <= STATE_SQUARE;
                    end

                    // acc = R * R
                    STATE_SQUARE: begin
                        multiplier_bit_index <= multiplier_bit_index - 1'b1;
                        if (multiplier_bit_index == 0) begin
                            if (setup_deriving_nonce) begin
                                setup_multiply_pending <= exponent_bit;
                                state                  <= STATE_FOLD;
                            end else if (hashing) begin
                                state <= STATE_FOLD_INTO_M;
                            end else if (exponent_bit) begin
                                multiplier_bit_index <= 1;
                                state                <= STATE_TIMES_G;
                            end else begin
                                state <= STATE_FOLD;
                            end
                        end
                    end

                    // acc = g * acc: two doublings
                    STATE_TIMES_G: begin
                        multiplier_bit_index <= multiplier_bit_index - 1'b1;
                        if (multiplier_bit_index == 0) state <= STATE_FOLD;
                    end

                    // acc = R * Y
                    STATE_SETUP_MULTIPLY_Y: begin
                        multiplier_bit_index <= multiplier_bit_index - 1'b1;
                        if (multiplier_bit_index == 0) state <= STATE_FOLD;
                    end

                    // R = acc, folded
                    STATE_FOLD:
                    if (!alu_overflow_left) begin
                        multiplier_bit_index <= TOP_BIT_INDEX;
                        if (setup_deriving_nonce) begin
                            if (setup_multiply_pending) begin
                                setup_multiply_pending <= 1'b0;
                                state                  <= STATE_SETUP_MULTIPLY_Y;
                            end else if (exponent_bit_index == 0) begin
                                state <= STATE_COMPARE;
                            end else begin
                                exponent_bit_index <= exponent_bit_index - 1'b1;
                                state              <= STATE_SQUARE;
                            end
                        end else if (hashing) begin
                            state <= STATE_SQUARE;
                        end else if (exponent_bit_index == 0) begin
                            reduction_target <= TARGET_R;
                            state            <= STATE_COMPARE;
                        end else begin
                            exponent_bit_index <= exponent_bit_index - 1'b1;
                            state              <= STATE_SQUARE;
                        end
                    end

                    // acc >= modulus: subtract once
                    STATE_COMPARE:
                    if (!alu_overflow_left) begin
                        if (alu_at_least_modulus) state <= STATE_SUBTRACT;
                        else after_full_reduction;
                    end

                    STATE_SUBTRACT: after_full_reduction;

                    // e -> R, s -> K
                    STATE_STORE: begin
                        multiplier_bit_index <= TOP_BIT_INDEX;
                        if (reduction_target == TARGET_E) begin
                            state <= STATE_X_TIMES_E;
                        end else begin
                            done  <= 1'b1;
                            state <= STATE_IDLE;
                        end
                    end

                    // acc = x * e
                    STATE_X_TIMES_E: begin
                        multiplier_bit_index <= multiplier_bit_index - 1'b1;
                        if (multiplier_bit_index == 0) state <= STATE_ADD_K;
                    end

                    // acc = x * e + k
                    STATE_ADD_K: begin
                        reduction_target <= TARGET_S;
                        state            <= STATE_COMPARE;
                    end

                    STATE_STORE_NONCE: begin
                        setup_deriving_nonce <= 1'b0;
                        hashing_nonce        <= 1'b0;
                        if (setup_deriving_nonce) begin
                            hashing     <= 1'b1;
                            second_hash <= 1'b0;
                            state       <= STATE_LOAD_MESSAGE;
                        end else begin
                            hashing <= 1'b0;
                            state   <= STATE_SET_ONE;
                        end
                    end

                    default: state <= STATE_IDLE;
                endcase
            end
        end
    end

endmodule
