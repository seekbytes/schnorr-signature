/*
 * Copyright (c) 2026 Nicolò Altamura
 * SPDX-License-Identifier: Apache-2.0
 *
 * which byte of the rings is at the head, one pass = 4 clocks
 */

`default_nettype none

module schnorr_digit_counter (
    input wire clk,
    input wire rst_n,

    output reg  [1:0] digit_index,
    output wire       first_digit,
    output wire       last_digit,
    output wire [1:0] byte_index
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) digit_index <= 2'd0;
        else digit_index <= digit_index + 2'd1;
    end

    assign first_digit = (digit_index == 2'd0);
    assign last_digit  = (digit_index == 2'd3);
    assign byte_index  = digit_index;
endmodule
