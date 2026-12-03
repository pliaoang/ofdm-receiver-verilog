// fft64_stream_top.v
// 64-point DIF FFT, streaming, 6 stages in series
// Output is frequency-domain, bit-reversed order

`timescale 1ns / 1ps

module fft64_stream_top #(
    parameter integer WL = 21,
    parameter integer FL = 17
) (
    input wire clk,
    input wire rst_n,

    input wire                 in_valid,
    input wire signed [WL-1:0] in_re,
    input wire signed [WL-1:0] in_im,

    output wire                 out_valid,
    output wire signed [WL-1:0] out_re,
    output wire signed [WL-1:0] out_im
);

    // Stage wires
    wire v1, v2, v3, v4, v5, v6;
    wire signed [WL-1:0] r1, i1;
    wire signed [WL-1:0] r2, i2;
    wire signed [WL-1:0] r3, i3;
    wire signed [WL-1:0] r4, i4;
    wire signed [WL-1:0] r5, i5;
    wire signed [WL-1:0] r6, i6;

    // ---- Stage-1: DIST = 32 ----
    fft_stage64_stream_rom #(
        .WL   (WL),
        .FL   (FL),
        .DIST (32),
        .CNT_W(6)
    ) u_stage1 (
        .clk      (clk),
        .rst_n    (rst_n),
        .in_valid (in_valid),
        .in_re    (in_re),
        .in_im    (in_im),
        .out_valid(v1),
        .out_re   (r1),
        .out_im   (i1)
    );

    // ---- Stage-2: DIST = 16 ----
    fft_stage64_stream_rom #(
        .WL   (WL),
        .FL   (FL),
        .DIST (16),
        .CNT_W(6)
    ) u_stage2 (
        .clk      (clk),
        .rst_n    (rst_n),
        .in_valid (v1),
        .in_re    (r1),
        .in_im    (i1),
        .out_valid(v2),
        .out_re   (r2),
        .out_im   (i2)
    );

    // ---- Stage-3: DIST = 8 ----
    fft_stage64_stream_rom #(
        .WL   (WL),
        .FL   (FL),
        .DIST (8),
        .CNT_W(6)
    ) u_stage3 (
        .clk      (clk),
        .rst_n    (rst_n),
        .in_valid (v2),
        .in_re    (r2),
        .in_im    (i2),
        .out_valid(v3),
        .out_re   (r3),
        .out_im   (i3)
    );

    // ---- Stage-4: DIST = 4 ----
    fft_stage64_stream_rom #(
        .WL   (WL),
        .FL   (FL),
        .DIST (4),
        .CNT_W(6)
    ) u_stage4 (
        .clk      (clk),
        .rst_n    (rst_n),
        .in_valid (v3),
        .in_re    (r3),
        .in_im    (i3),
        .out_valid(v4),
        .out_re   (r4),
        .out_im   (i4)
    );

    // ---- Stage-5: DIST = 2 ----
    fft_stage64_stream_rom #(
        .WL   (WL),
        .FL   (FL),
        .DIST (2),
        .CNT_W(6)
    ) u_stage5 (
        .clk      (clk),
        .rst_n    (rst_n),
        .in_valid (v4),
        .in_re    (r4),
        .in_im    (i4),
        .out_valid(v5),
        .out_re   (r5),
        .out_im   (i5)
    );

    // ---- Stage-6: DIST = 1 ----
    fft_stage64_stream_rom #(
        .WL   (WL),
        .FL   (FL),
        .DIST (1),
        .CNT_W(6)
    ) u_stage6 (
        .clk      (clk),
        .rst_n    (rst_n),
        .in_valid (v5),
        .in_re    (r5),
        .in_im    (i5),
        .out_valid(v6),
        .out_re   (r6),
        .out_im   (i6)
    );

    // Final bit rev
    fft64_bitrev_pingpong #(
        .WL(WL),
        .N (64)
    ) u_bitrev (
        .clk      (clk),
        .rst_n    (rst_n),
        .in_valid (v6),
        .in_re    (r6),
        .in_im    (i6),
        .out_valid(out_valid),
        .out_re   (out_re),
        .out_im   (out_im)
    );

endmodule
