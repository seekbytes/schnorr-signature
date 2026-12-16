/*
 * Copyright (c) 2026 Nicolò Altamura
 * SPDX-License-Identifier: Apache-2.0
 *
 * host port: write x and m, read s and e, msb first
 */

`default_nettype none

module schnorr_host_port (
    input wire clk,
    input wire rst_n,

    input wire [1:0] byte_index,

    input wire busy,
    input wire done,
    input wire signature_begins,

    input   wire    write_enable,
    input   wire    write_select,
    input   wire [7:0]  write_data,

    output  wire    host_writes_x,
    output  wire    host_writes_m,
    output  wire [7:0] host_write_digit,

    // read 0: s (the k ring), 1: e (the R ring)
    input  wire       read_select,
    input  wire [1:0] read_byte_index,
    input  wire [7:0] k_head,
    input  wire [7:0] r_head,
    output reg  [7:0] read_byte
);

    reg write_byte_done;
    reg [1:0] bytes_written;

    // msb first: slot 3 - bytes_written
    wire [1:0] byte_to_write = ~bytes_written;

    // one byte per strobe, when its slot is at the head
    wire host_writes = write_enable && !write_byte_done && (byte_index == byte_to_write) && !busy;

    // select 0: x
    assign host_writes_x = host_writes && !write_select;
    // select 1: m
    assign host_writes_m = host_writes && write_select;
    assign host_write_digit = write_data;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            write_byte_done <= 1'b0;
            bytes_written   <= 2'd0;
        end else begin
            if (!write_enable) write_byte_done <= 1'b0;
            else if (host_writes) write_byte_done <= 1'b1;

            if (host_writes) bytes_written <= bytes_written + 2'd1;
            else if (signature_begins) bytes_written <= 2'd0;
        end
    end

    wire [7:0] head_to_read = read_select ? r_head : k_head;

    wire capture_read_byte = done && (byte_index == read_byte_index);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) read_byte <= 8'd0;
        else if (capture_read_byte) read_byte <= head_to_read;
    end

endmodule
