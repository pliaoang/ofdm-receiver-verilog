// demap_qpsk.v
`timescale 1ns / 1ps
module demap_qpsk #(
    parameter integer WL = 21,
    parameter integer FL = 17
) (
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 in_valid,
    input  wire signed [WL-1:0] in_re,
    input  wire signed [WL-1:0] in_im,
    output reg                  out_valid,
    output reg         [   1:0] out_bits
);

    // ---- Combinational QPSK demap (FIXED) ----
    // MATLAB Mapping: 0->Positive, 1->Negative
    // out_bits[1] corresponds to I (b1)
    // out_bits[0] corresponds to Q (b0)

    reg [1:0] bits_c;
    always @* begin
        // MSB (Sign bit) is 1 for Negative, 0 for Positive
        // This matches MATLAB: Pos->0, Neg->1
        bits_c[1] = in_re[WL-1];  // I sign
        bits_c[0] = in_im[WL-1];  // Q sign
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_valid <= 1'b0;
            out_bits  <= 2'b00;
        end else begin
            out_valid <= in_valid;
            if (in_valid) begin
                out_bits <= bits_c;
            end
        end
    end
endmodule
