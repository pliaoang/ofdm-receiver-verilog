// cp_remove.v
`timescale 1ns / 1ps
module cp_remove #(
    parameter integer WL   = 21,  // input/output word length
    parameter integer N    = 64,  // FFT size
    parameter integer N_CP = 16   // CP length
) (
    input wire clk,
    input wire rst_n,

    // input stream: already aligned to symbol start
    input wire                 in_valid,
    input wire signed [WL-1:0] in_re,
    input wire signed [WL-1:0] in_im,

    // output stream: CP removed
    output reg                 out_valid,
    output reg signed [WL-1:0] out_re,
    output reg signed [WL-1:0] out_im
);

    // ---- Local parameters ----
    localparam integer SYMBOL_LEN = N + N_CP;  // 64 + 16 = 80
    // For N=64, N_CP=16, SYMBOL_LEN=80 -> needs 7 bits (0~79)
    localparam integer CNT_W = 7;

    // Counter for position inside one OFDM symbol (0 .. SYMBOL_LEN-1)
    reg [CNT_W-1:0] sample_cnt;

    // Sequential logic: counter + output registers
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sample_cnt <= {CNT_W{1'b0}};
            out_valid  <= 1'b0;
            out_re     <= {WL{1'b0}};
            out_im     <= {WL{1'b0}};
        end else begin
            // ----- Default: no output valid -----
            out_valid <= 1'b0;

            if (in_valid) begin
                // ---- Decide whether to pass this sample ----
                // If sample_cnt in [N_CP, SYMBOL_LEN-1], it's data (not CP)
                if (sample_cnt >= N_CP) begin
                    out_valid <= 1'b1;
                    out_re    <= in_re;
                    out_im    <= in_im;
                end
                // If sample_cnt < N_CP, we silently drop CP (out_valid=0)

                // ---- Advance position inside symbol ----
                if (sample_cnt == SYMBOL_LEN - 1) begin
                    // Wrap around at end of symbol
                    sample_cnt <= {CNT_W{1'b0}};
                end else begin
                    sample_cnt <= sample_cnt + 1'b1;
                end
            end
            // If in_valid=0: hold sample_cnt (no new sample), out_valid=0
        end
    end

endmodule
