// fft_stage64_stream_rom.v
//  - N=64 DIF FFT stage, streaming + ping-pong buffer
//  - Uses twiddle_rom64 to get W64^k (k=0..31)
//  - DIST : butterfly distance for this stage
//           Stage1: 32, Stage2: 16, 8, 4, 2, 1
//  - CNT_W: counter width (for 64 -> 6 bits)

`timescale 1ns / 1ps

module fft_stage64_stream_rom #(
    parameter integer WL    = 21,
    parameter integer FL    = 17,
    parameter integer DIST  = 32,  // butterfly distance
    parameter integer CNT_W = 6    // counter width for 64-point
) (
    input wire clk,
    input wire rst_n,

    input wire                 in_valid,
    input wire signed [WL-1:0] in_re,
    input wire signed [WL-1:0] in_im,

    output reg                 out_valid,
    output reg signed [WL-1:0] out_re,
    output reg signed [WL-1:0] out_im
);

    // Fixed N=64 for this module
    localparam integer N = 64;
    localparam integer TW_BASE = N / (2 * DIST);  // twiddle exponent step


    // ---- Input side control ----
    reg [CNT_W-1:0] in_cnt;  // 0..63
    reg             buf_sel_in;  // 0: bufA, 1: bufB

    reg             bufA_ready;
    reg             bufB_ready;


    // ---- Output side control ----
    reg             out_active;
    reg             out_buf_sel;  // 0: bufA, 1: bufB
    reg [CNT_W-1:0] out_cnt;  // 0..63


    // ---- Ping-pong buffers ----
    reg signed [WL-1:0] bufA_re[0:N-1], bufA_im[0:N-1];
    reg signed [WL-1:0] bufB_re[0:N-1], bufB_im[0:N-1];

    integer             i;


    // ---- Generic DIF stage index pattern ----
    //  do_bf when floor(in_cnt / DIST) is odd
    //  x0_idx = in_cnt - DIST
    //  tw_idx = (in_cnt % DIST) * TW_BASE   (0..31 for N=64)
    wire    [CNT_W-1:0] group = in_cnt / DIST;  // truncated division
    wire                do_bf = group[0];  // odd group -> second input

    wire    [CNT_W-1:0] x0_idx = in_cnt - DIST;  // valid when do_bf=1

    integer             tw_idx_int;
    always @(*) begin
        tw_idx_int = (in_cnt % DIST) * TW_BASE;  // 0..31
    end


    // ---- Twiddle ROM: W64^k, k=0..31 ----
    wire        [   4:0] tw_addr = tw_idx_int[4:0];  // lower 5 bits (0..31)

    wire signed [WL-1:0] wr_rom;
    wire signed [WL-1:0] wi_rom;

    twiddle_rom64 #(
        .WL(WL),
        .FL(FL)
    ) u_twrom (
        .addr(tw_addr),
        .w_re(wr_rom),
        .w_im(wi_rom)
    );

    wire signed [WL-1:0] wr = wr_rom;
    wire signed [WL-1:0] wi = wi_rom;


    // ---- Butterfly connections ----
    wire signed [WL-1:0] x0r, x0i, x1r, x1i;
    wire signed [WL-1:0] u0r, u0i, u1r, u1i;

    // current input is x1
    assign x1r = in_re;
    assign x1i = in_im;

    // x0 from buffer
    assign x0r = (buf_sel_in == 1'b0) ? bufA_re[x0_idx] : bufB_re[x0_idx];
    assign x0i = (buf_sel_in == 1'b0) ? bufA_im[x0_idx] : bufB_im[x0_idx];

    butterfly_dif #(
        .WL(WL),
        .FL(FL)
    ) u_bf (
        .x0r(x0r),
        .x0i(x0i),
        .x1r(x1r),
        .x1i(x1i),
        .wr (wr),
        .wi (wi),
        .u0r(u0r),
        .u0i(u0i),
        .u1r(u1r),
        .u1i(u1i)
    );


    // ---- Main sequential logic ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_cnt      <= {CNT_W{1'b0}};
            buf_sel_in  <= 1'b0;
            bufA_ready  <= 1'b0;
            bufB_ready  <= 1'b0;

            out_active  <= 1'b0;
            out_buf_sel <= 1'b0;
            out_cnt     <= {CNT_W{1'b0}};
            out_valid   <= 1'b0;
            out_re      <= {WL{1'b0}};
            out_im      <= {WL{1'b0}};

            for (i = 0; i < N; i = i + 1) begin
                bufA_re[i] <= 0;
                bufA_im[i] <= 0;
                bufB_re[i] <= 0;
                bufB_im[i] <= 0;
            end
        end else begin
            // 1. Input + butterfly
            if (in_valid) begin
                if (buf_sel_in == 1'b0) begin
                    if (do_bf) begin
                        bufA_re[x0_idx] <= u0r;
                        bufA_im[x0_idx] <= u0i;
                        bufA_re[in_cnt] <= u1r;
                        bufA_im[in_cnt] <= u1i;
                    end else begin
                        bufA_re[in_cnt] <= in_re;
                        bufA_im[in_cnt] <= in_im;
                    end
                end else begin
                    if (do_bf) begin
                        bufB_re[x0_idx] <= u0r;
                        bufB_im[x0_idx] <= u0i;
                        bufB_re[in_cnt] <= u1r;
                        bufB_im[in_cnt] <= u1i;
                    end else begin
                        bufB_re[in_cnt] <= in_re;
                        bufB_im[in_cnt] <= in_im;
                    end
                end

                if (in_cnt == N - 1) begin
                    in_cnt <= {CNT_W{1'b0}};

                    if (buf_sel_in == 1'b0) bufA_ready <= 1'b1;
                    else bufB_ready <= 1'b1;

                    buf_sel_in <= ~buf_sel_in;
                end else begin
                    in_cnt <= in_cnt + {{(CNT_W - 1) {1'b0}}, 1'b1};
                end
            end

            // 2. Output FSM
            if (out_active) begin
                out_valid <= 1'b1;

                if (out_buf_sel == 1'b0) begin
                    out_re <= bufA_re[out_cnt];
                    out_im <= bufA_im[out_cnt];
                end else begin
                    out_re <= bufB_re[out_cnt];
                    out_im <= bufB_im[out_cnt];
                end

                if (out_cnt == N - 1) begin
                    out_cnt    <= {CNT_W{1'b0}};
                    out_active <= 1'b0;
                end else begin
                    out_cnt <= out_cnt + {{(CNT_W - 1) {1'b0}}, 1'b1};
                end

            end else begin
                if (bufA_ready) begin
                    bufA_ready  <= 1'b0;
                    out_buf_sel <= 1'b0;
                    out_cnt     <= {CNT_W{1'b0}};
                    out_active  <= 1'b1;
                    out_valid   <= 1'b0;
                end else if (bufB_ready) begin
                    bufB_ready  <= 1'b0;
                    out_buf_sel <= 1'b1;
                    out_cnt     <= {CNT_W{1'b0}};
                    out_active  <= 1'b1;
                    out_valid   <= 1'b0;
                end else begin
                    out_valid <= 1'b0;
                end
            end
        end
    end

endmodule
