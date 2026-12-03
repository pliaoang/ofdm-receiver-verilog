// cplx_mul.v
// Complex multiplier: (a_re + j*a_im) * (b_re + j*b_im)
// Inputs/outputs in Q(WL, FL)
module cplx_mul #(
    parameter integer WL = 21,
    parameter integer FL = 17
) (
    input  wire signed [WL-1:0] a_re,
    input  wire signed [WL-1:0] a_im,
    input  wire signed [WL-1:0] b_re,
    input  wire signed [WL-1:0] b_im,
    output wire signed [WL-1:0] y_re,
    output wire signed [WL-1:0] y_im
);
    // Full precision intermediate results (2*WL bits)
    wire signed [2*WL-1:0] ar_br = a_re * b_re;  // a_re * b_re
    wire signed [2*WL-1:0] ai_bi = a_im * b_im;  // a_im * b_im
    wire signed [2*WL-1:0] ar_bi = a_re * b_im;  // a_re * b_im
    wire signed [2*WL-1:0] ai_br = a_im * b_re;  // a_im * b_re

    // Combine partial products
    wire signed [  2*WL:0] re_full = ar_br - ai_bi;  // real part with 2*FL frac bits
    wire signed [  2*WL:0] im_full = ar_bi + ai_br;  // imag part with 2*FL frac bits

    // Take middle bits to go from Q(?, 2*FL) -> Q(WL, FL)
    assign y_re = re_full[FL+WL-1 : FL];
    assign y_im = im_full[FL+WL-1 : FL];

endmodule
