`timescale 1ns / 1ps

module ofdm_rx_top #(
    parameter integer WL         = 21,
    parameter integer FL         = 17,
    parameter integer N          = 64,
    parameter integer N_CP       = 16,
    parameter integer MOD_SCHEME = 0,
    parameter integer TH2_QAM16  = 82907
) (
    input wire clk,
    input wire rst_n,
    input  wire                 in_valid,
    input  wire signed [WL-1:0] in_re,
    input  wire signed [WL-1:0] in_im,
    output wire                 in_ready, 
    output wire       out_valid,
    output wire [3:0] out_bits
);

    wire cp_valid;
    wire signed [WL-1:0] cp_re, cp_im;

    cp_remove #(.WL(WL), .N(N), .N_CP(N_CP)) u_cp (
        .clk(clk), .rst_n(rst_n),
        .in_valid(in_valid), .in_re(in_re), .in_im(in_im),
        .out_valid(cp_valid), .out_re(cp_re), .out_im(cp_im)
    );

    wire fft_valid;
    wire signed [WL-1:0] fft_re, fft_im;

    fft64_stream_top #(.WL(WL), .FL(FL)) u_fft (
        .clk(clk), .rst_n(rst_n),
        .in_valid(cp_valid), .in_re(cp_re), .in_im(cp_im),
        .out_valid(fft_valid), .out_re(fft_re), .out_im(fft_im)
    );

    wire eq_valid;
    wire signed [WL-1:0] eq_re, eq_im;
    wire eq_ready;

    channel_est_eq #(.WL(WL), .FL(FL), .N(N)) u_eq (
        .clk(clk), .rst_n(rst_n),
        .in_valid(fft_valid), .in_re(fft_re), .in_im(fft_im),
        .in_ready(eq_ready),
        .out_valid(eq_valid), .out_re(eq_re), .out_im(eq_im)
    );

    assign in_ready = eq_ready;

    wire       demap_qpsk_valid;
    wire [1:0] demap_qpsk_bits;
    wire       demap_qam_valid;
    wire [3:0] demap_qam_bits;

    demap_qpsk #(.WL(WL), .FL(FL)) u_demap_qpsk (
        .clk(clk), .rst_n(rst_n),
        .in_valid(eq_valid), .in_re(eq_re), .in_im(eq_im),
        .out_valid(demap_qpsk_valid), .out_bits(demap_qpsk_bits)
    );

    demap_qam #(.WL(WL), .FL(FL), .TH2(TH2_QAM16)) u_demap_qam (
        .clk(clk), .rst_n(rst_n),
        .in_valid(eq_valid), .in_re(eq_re), .in_im(eq_im),
        .out_valid(demap_qam_valid), .out_bits(demap_qam_bits)
    );

    assign out_valid = (MOD_SCHEME == 0) ? demap_qpsk_valid : demap_qam_valid;
    assign out_bits  = (MOD_SCHEME == 0) ? {2'b00, demap_qpsk_bits} : demap_qam_bits;

endmodule