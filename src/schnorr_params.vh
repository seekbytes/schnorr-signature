/*
 * Copyright (c) 2026 Nicolò Altamura
 * SPDX-License-Identifier: Apache-2.0
 *
 * states and reduction targets, shared by control and control_outputs
 */

localparam [4:0] TOP_BIT_INDEX = 5'd31;

// verilog_format: off
localparam [4:0] STATE_IDLE               = 5'd0,
                 STATE_SET_ONE            = 5'd1,
                 STATE_SQUARE             = 5'd2,
                 STATE_TIMES_G            = 5'd3,
                 STATE_HASH_ADD_R         = 5'd4,
                 STATE_FOLD               = 5'd5,
                 STATE_COMPARE            = 5'd6,
                 STATE_SUBTRACT           = 5'd7,
                 STATE_STORE              = 5'd8,
                 STATE_X_TIMES_E          = 5'd9,
                 STATE_ADD_K              = 5'd10,
                 STATE_LOAD_MESSAGE       = 5'd11,
                 STATE_ADD_ROUND_CONSTANT = 5'd12,
                 STATE_FOLD_INTO_M        = 5'd13,
                 STATE_CUBE_MULTIPLY      = 5'd14,
                 STATE_SETUP_MULTIPLY_Y   = 5'd15,
                 STATE_STORE_NONCE        = 5'd16,
                 STATE_NONCE_ADD_X        = 5'd17;
// verilog_format: on

// e and s are reduced mod q: they are the targets with the top bit set
// verilog_format: off
localparam [1:0] TARGET_R = 2'd0,
                 TARGET_H = 2'd1,
                 TARGET_E = 2'd2,
                 TARGET_S = 2'd3;
// verilog_format: on
