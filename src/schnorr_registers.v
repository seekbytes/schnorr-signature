/*
 * Copyright (c) 2026 Nicolò Altamura
 * SPDX-License-Identifier: Apache-2.0
 *
 * four 32 bit ring registers
 * x  secret key, from the host
 * k  nonce, then s
 * m  message, then P(m)
 * R  working value, then e
 * every clock a ring shifts left by 8: the top byte is the head,
 * the new byte enters at the bottom. after 4 clocks it's back in place
 *
 * why rings: one 8 bit adder instead of a 32 bit datapath,
 * 4 clocks per operation, fits in a tile
 * ref: R. Hartley, K. Parhi, Digit-Serial Computation, Kluwer 1995, ch. 1
 * digit size 1 is bit-serial, digit size = word is bit-parallel; here 8 of 32
 */

`default_nettype none

module schnorr_registers (
    input wire clk,
    input wire rst_n,

    input wire host_writes_x,
    input wire host_writes_m,

    input wire [7:0] host_write_digit,

    input   wire    result_to_k,
    input   wire    result_to_m,
    input   wire    result_to_r,
    input   wire    [7:0] alu_result_digit,

    output wire [7:0] x_head,
    output wire [7:0] k_head,
    output wire [7:0] m_head,
    output wire [7:0] r_head
);

    reg [31:0] x_ring;
    reg [31:0] k_ring;
    reg [31:0] m_ring;
    reg [31:0] r_ring;

    // head = top byte
    assign x_head = x_ring[31:24];
    assign k_head = k_ring[31:24];
    assign m_head = m_ring[31:24];
    assign r_head = r_ring[31:24];

    // digit that enters at the bottom of each ring in this clock

    // x: host only
    wire [7:0] x_incoming = host_writes_x ? host_write_digit : x_head;

    // m: host or ALU
    wire [7:0]
        m_incoming = host_writes_m ? host_write_digit : result_to_m ? alu_result_digit : m_head;

    // k, R: ALU only
    wire [7:0] k_incoming = result_to_k ? alu_result_digit : k_head;
    wire [7:0] r_incoming = result_to_r ? alu_result_digit : r_head;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            x_ring <= 32'd0;
            k_ring <= 32'd0;
            m_ring <= 32'd0;
            r_ring <= 32'd0;
        end else begin
            x_ring <= {x_ring[23:0], x_incoming};
            k_ring <= {k_ring[23:0], k_incoming};
            m_ring <= {m_ring[23:0], m_incoming};
            r_ring <= {r_ring[23:0], r_incoming};
        end
    end

endmodule
