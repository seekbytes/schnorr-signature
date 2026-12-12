/*
 * Copyright (c) 2026 Nicolò Altamura
 * SPDX-License-Identifier: Apache-2.0
 *
 * tiny tapeout wrapper
 * ui_in        byte to write; [1:0] byte to read, [7] = 1 reads status
 * uio_in[0]    write strobe
 * uio_in[1]    start (rising edge)
 * uio_in[2]    twist
 * uio_in[3]    0: x / s, 1: m / e
 * uo_out       read byte or status {busy, done, twist, 5'b0}
 * uio_out[7:6] done, busy
 * write: 4 bytes of x, then 4 of m, msb first (one counter, reset at start)
 * status: poll done only, wait 4 clocks after start (busy lags done by one)
 * not synced: twist, uio_in[3], read index; keep them stable around strobe/start
 *
 * ref: C. Cummings, D. Mills, S. Golson, Asynchronous & Synchronous Reset Design Techniques - Part Deux, SNUG Boston 2003
 * reset asserted async, released on the clock edge
 */

`default_nettype none

module tt_um_seekbytes_schnorr (
    input wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input wire ena,
    input wire clk,
    input wire rst_n
);

    // 2-ff reset synchronizer
    reg [1:0] reset_synchronizer;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) reset_synchronizer <= 2'b00;
        else reset_synchronizer <= {reset_synchronizer[0], 1'b1};
    end
    wire reset_n_synchronized = reset_synchronizer[1];

    // pins are async: 2-ff sync, start is edge-detected
    reg [1:0] write_strobe_sync;
    reg [2:0] start_strobe_sync;

    always @(posedge clk or negedge reset_n_synchronized) begin
        if (!reset_n_synchronized) begin
            write_strobe_sync <= 2'b00;
            start_strobe_sync <= 3'b000;
        end else begin
            write_strobe_sync <= {write_strobe_sync[0], uio_in[0]};
            start_strobe_sync <= {start_strobe_sync[1:0], uio_in[1]};
        end
    end
    wire write_enable = write_strobe_sync[1];
    wire start_pulse = start_strobe_sync[1] & ~start_strobe_sync[2];

    wire [7:0] read_byte;
    wire busy;
    wire done;
    wire signed_with_twist;

    schnorr signer (
        .clk(clk),
        .rst_n(reset_n_synchronized),
        .write_enable(write_enable),
        .write_select(uio_in[3]),
        .write_data(ui_in),
        .start(start_pulse),
        .twist(uio_in[2]),
        .read_select(uio_in[3]),
        .read_byte_index(ui_in[1:0]),
        .read_byte(read_byte),
        .busy(busy),
        .done(done),
        .signed_with_twist(signed_with_twist)
    );

    // busy registered once more before going to the pins
    reg busy_registered;
    always @(posedge clk or negedge reset_n_synchronized) begin
        if (!reset_n_synchronized) busy_registered <= 1'b0;
        else busy_registered <= busy;
    end

    wire [7:0] status = {busy_registered, done, signed_with_twist, 5'b00000};
    assign uo_out  = ui_in[7] ? status : read_byte;
    assign uio_out = {done, busy_registered, 6'b000000};
    assign uio_oe  = 8'b1100_0000;
    wire unused_inputs = &{ena, uio_in[7:4], 1'b0};

endmodule
