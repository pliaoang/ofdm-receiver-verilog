// butterfly_dif.v
// Radix-2 DIF butterfly:
//   u = x0 + x1
//   v = (x0 - x1) * W
// W is twiddle factor

`timescale 1ns / 1ps

module butterfly_dif #(
    parameter integer WL = 21,
    parameter integer FL = 17
) (
    input  wire signed [WL-1:0] x0r,
    input  wire signed [WL-1:0] x0i,
    input  wire signed [WL-1:0] x1r,
    input  wire signed [WL-1:0] x1i,
    input  wire signed [WL-1:0] wr,
    input  wire signed [WL-1:0] wi,
    output wire signed [WL-1:0] u0r,
    output wire signed [WL-1:0] u0i,
    output wire signed [WL-1:0] u1r,
    output wire signed [WL-1:0] u1i
);
    // Sum and difference (no twiddle yet)
    wire signed [  WL:0] sum_r = x0r + x1r;  // one extra bit
    wire signed [  WL:0] sum_i = x0i + x1i;
    wire signed [  WL:0] dif_r = x0r - x1r;
    wire signed [  WL:0] dif_i = x0i - x1i;

    // Cast back to WL bits (simple truncation)
    wire signed [WL-1:0] sum_r_s = sum_r[WL-1:0];
    wire signed [WL-1:0] sum_i_s = sum_i[WL-1:0];
    wire signed [WL-1:0] dif_r_s = dif_r[WL-1:0];
    wire signed [WL-1:0] dif_i_s = dif_i[WL-1:0];

    // Twiddle multiplication for the "v" output
    wire signed [WL-1:0] v_r;
    wire signed [WL-1:0] v_i;

    cplx_mul #(
        .WL(WL),
        .FL(FL)
    ) u_mult (
        .a_re(dif_r_s),
        .a_im(dif_i_s),
        .b_re(wr),
        .b_im(wi),
        .y_re(v_r),
        .y_im(v_i)
    );

    assign u0r = sum_r_s;
    assign u0i = sum_i_s;
    assign u1r = v_r;
    assign u1i = v_i;

endmodule
