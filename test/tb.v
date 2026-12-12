/*
 * Copyright (c) 2026 Nicolò Altamura
 * SPDX-License-Identifier: Apache-2.0
 *
 * wires the design up for cocotb (test.py)
 */

`default_nettype none
`timescale 1ns / 1ps

module tb ();

    // view with gtkwave or surfer
    initial begin
        $dumpfile("tb.fst");
        $dumpvars(0, tb);
        #1;
    end

    reg        clk;
    reg        rst_n;
    reg        ena;
    reg  [7:0] ui_in;
    reg  [7:0] uio_in;
    wire [7:0] uo_out;
    wire [7:0] uio_out;
    wire [7:0] uio_oe;

    // status pins, so the test can wait on an edge
    wire       done = uio_out[7];
    wire       busy = uio_out[6];

    tt_um_seekbytes_schnorr user_project (
        .ui_in  (ui_in),
        .uo_out (uo_out),
        .uio_in (uio_in),
        .uio_out(uio_out),
        .uio_oe (uio_oe),
        .ena    (ena),
        .clk    (clk),
        .rst_n  (rst_n)
    );

endmodule
