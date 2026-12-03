`timescale 1ns / 1ps
module ofdm_rx_ctrl_frame #(
    parameter integer WL         = 21,
    parameter integer FL         = 17,
    parameter integer N          = 64,
    parameter integer N_CP       = 16,
    parameter integer SYNC_SYM   = 7,
    parameter integer D_MAX      = 320,
    parameter integer MOD_SCHEME = 0,
    parameter integer TH2_QAM16  = 82907  // round(2 * (1/sqrt(10)) * 2^17)
) (
    input wire                 clk,
    input wire                 rst_n,
    input wire                 rx_in_valid,
    input wire signed [WL-1:0] rx_in_re,
    input wire signed [WL-1:0] rx_in_im,

    // Output flow control
    output wire rx_in_ready,

    output wire       rx_out_valid,
    output wire [3:0] rx_out_bits,

    output wire        sync_done,
    output wire [15:0] sync_d0_idx,
    output wire        gamma_valid,
    output wire [15:0] gamma_idx,
    output wire [31:0] gamma_val
);


    // 1. (Bypass Synchronization)
    assign sync_done   = 1'b1;
    assign sync_d0_idx = 16'd0;
    assign gamma_valid = 1'b0;
    assign gamma_idx   = 16'd0;
    assign gamma_val   = 32'd0;


    // 2. (Main Receiver Path)

    wire top_ready;

    ofdm_rx_top #(
        .WL(WL),
        .FL(FL),
        .N(N),
        .N_CP(N_CP),
        .MOD_SCHEME(MOD_SCHEME),
        .TH2_QAM16(TH2_QAM16)
    ) u_rx_top (
        .clk(clk),
        .rst_n(rst_n),
        // directly pass rx_in_valid
        .in_valid(rx_in_valid),
        .in_re(rx_in_re),
        .in_im(rx_in_im),
        .in_ready(top_ready),
        .out_valid(rx_out_valid),
        .out_bits(rx_out_bits)
    );

    assign rx_in_ready = top_ready;

endmodule
