/*
 * Copyright (c) 2026 Nicolò Altamura
 * SPDX-License-Identifier: Apache-2.0
 *
 * MiMC: for each round h = (h + c_i)^3 mod p
 * 21 rounds, counted by a 5 bit LFSR from 0x01 to 0x0D
 *
 * ref: M. Albrecht et al., MiMC, ASIACRYPT 2016
 * x^3 is a permutation of Z_p since gcd(3, p - 1) = 1
 * MiMC-Hash wraps it in a sponge; here only the permutation, no key: P is invertible
 *
 * ref: P. Alfke, Efficient Shift Registers, LFSR Counters, Xilinx XAPP052, 1996
 * taps on bits 4 and 2: period 31, maximal length
 */

`default_nettype none

module schnorr_hash (
    input wire clk,
    input wire rst_n,

    // where the pass is
    input wire [1:0] byte_index,

    input wire restart,
    input wire round_finished,

    output wire [7:0] round_constant_digit,
    output wire last_round
);
    localparam [4:0] FIRST_ROUND = 5'h01;
    localparam [4:0] LAST_ROUND  = 5'h0D;

    reg  [4:0] round;

    // shift left by one bit; the new bottom bit is bit 4 XOR bit 2
    wire [4:0] next_round = {round[3:0], round[4] ^ round[2]};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) round <= 5'd0;
        else if (restart) round <= FIRST_ROUND;
        else if (round_finished) round <= next_round;
    end

    assign last_round = (round == LAST_ROUND);

    // c_i = {round, 3'b111} ^ 0x5A, low byte only
    wire [7:0] round_constant = {round, 3'b111} ^ 8'h5A;
    assign round_constant_digit = (byte_index == 2'd0) ? round_constant : 8'd0;
endmodule
