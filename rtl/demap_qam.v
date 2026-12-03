// demap_qam.v
// Compatible with MATLAB 'generate_transmit_signal.m'
// Scheme: QAM16, Normalized Power (1/sqrt(10))
// Mapping: 
//   I/Q High Bit (Sign): 1->Pos, 0->Neg  (Requires ~MSB)
//   I/Q Low Bit  (Mag) : 1->Inner, 0->Outer

`timescale 1ns / 1ps

module demap_qam #(
    parameter integer WL  = 21,
    parameter integer FL  = 17,
    // Threshold Calculation:
    // Boundary between Inner (+/-1) and Outer (+/-3) levels
    // Normalized Boundary = 2/sqrt(10) approx 0.632455
    // Fixed Point value = 0.632455 * 2^17 = 82906.6
    parameter integer TH2 = 82907
) (
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 in_valid,
    input  wire signed [WL-1:0] in_re,
    input  wire signed [WL-1:0] in_im,
    output reg                  out_valid,
    output reg         [   3:0] out_bits
);

    // Threshold constant
    localparam signed [WL-1:0] TH_VAL = TH2;

    // Internal combinatorial signals
    reg [3:0] bits_c;
    reg [WL-1:0] absI, absQ;

    // Combinational Demapping Logic
    always @* begin
        // 1. Calculate Absolute Values (Magnitude)
        // Check MSB (Sign bit) to determine absolute value
        if (in_re[WL-1]) begin
            absI = (~in_re) + 1'b1;  // Negative: 2's complement to positive
        end else begin
            absI = in_re;  // Positive
        end

        if (in_im[WL-1]) begin
            absQ = (~in_im) + 1'b1;  // Negative: 2's complement to positive
        end else begin
            absQ = in_im;  // Positive
        end


        // 2. Demapping Logic (Matches MATLAB qam_gray_map)

        // MATLAB Mapping Table:
        //   Dec | Bin (High, Low) | Voltage Level
        //   -3  | 0 0             | Negative, Outer
        //   -1  | 0 1             | Negative, Inner
        //   +1  | 1 1             | Positive, Inner
        //   +3  | 1 0             | Positive, Outer
        //
        // Output Order: [Bit3, Bit2, Bit1, Bit0] = [I_High, I_Low, Q_High, Q_Low]

        // --- I Channel (Real Part) ---

        // Bit 3: High Bit (Sign related)
        // From table: Pos(+1,+3) -> 1, Neg(-1,-3) -> 0
        // in_re[WL-1] is 0 for Pos, 1 for Neg.
        // Therefore, we must INVERT the sign bit.
        bits_c[3] = ~in_re[WL-1];

        // Bit 2: Low Bit (Magnitude related)
        // From table: Inner(-1,+1) -> 1, Outer(-3,+3) -> 0
        if (absI <= TH_VAL) bits_c[2] = 1'b1;  // Inner (Small Magnitude)
        else bits_c[2] = 1'b0;  // Outer (Large Magnitude)

        // --- Q Channel (Imaginary Part) ---

        // Bit 1: High Bit (Sign related)
        // Same logic as I channel: Pos -> 1, Neg -> 0
        bits_c[1] = ~in_im[WL-1];

        // Bit 0: Low Bit (Magnitude related)
        // Same logic as I channel: Inner -> 1, Outer -> 0
        if (absQ <= TH_VAL) bits_c[0] = 1'b1;
        else bits_c[0] = 1'b0;
    end

    // 3. Output Registration
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_valid <= 1'b0;
            out_bits  <= 4'b0000;
        end else begin
            out_valid <= in_valid;
            if (in_valid) begin
                out_bits <= bits_c;
            end
        end
    end

endmodule
