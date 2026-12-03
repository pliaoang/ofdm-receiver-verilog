// fft64_bitrev_pingpong.v
// 64-point bit-reversal with ping-pong buffers for streaming FFT output

`timescale 1ns / 1ps

module fft64_bitrev_pingpong #(
    parameter integer WL = 21,
    parameter integer N  = 64
) (
    input wire clk,
    input wire rst_n,

    // input from FFT core (in bit-reversed order, 1 sample/clk when valid)
    input wire                 in_valid,
    input wire signed [WL-1:0] in_re,
    input wire signed [WL-1:0] in_im,

    // output in natural order (k = 0..63), 1 sample/clk when valid
    output reg                 out_valid,
    output reg signed [WL-1:0] out_re,
    output reg signed [WL-1:0] out_im
);

    localparam integer LOGN = 6;  // log2(64)


    // ---- Ping-pong buffers: buf0 and buf1 ----
    // One is used for writing, the other for reading
    reg signed [  WL-1:0] buf0_re                                          [0:N-1];
    reg signed [  WL-1:0] buf0_im                                          [0:N-1];
    reg signed [  WL-1:0] buf1_re                                          [0:N-1];
    reg signed [  WL-1:0] buf1_im                                          [0:N-1];

    reg        [LOGN-1:0] write_cnt;  // write index 0..63
    reg        [LOGN-1:0] read_cnt;  // read index 0..63

    reg                   write_sel;  // 0: write buf0, 1: write buf1
    reg                   read_sel;  // 0: read buf0,  1: read buf1

    reg                   frame_ready0;  // buf0 has a complete frame
    reg                   frame_ready1;  // buf1 has a complete frame

    reg                   reading;  // 1 when currently outputting a frame

    integer               i;


    // ---- 6-bit bit-reversal function ----
    function [LOGN-1:0] bit_reverse_6;
        input [LOGN-1:0] x;
        integer k;
        begin
            for (k = 0; k < LOGN; k = k + 1) begin
                bit_reverse_6[k] = x[LOGN-1-k];
            end
        end
    endfunction


    // ---- Sequential logic ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // reset write/read control
            write_cnt    <= 0;
            read_cnt     <= 0;
            write_sel    <= 1'b0;
            read_sel     <= 1'b0;
            frame_ready0 <= 1'b0;
            frame_ready1 <= 1'b0;
            reading      <= 1'b0;
            out_valid    <= 1'b0;
            out_re       <= {WL{1'b0}};
            out_im       <= {WL{1'b0}};
            // optional: clear buffers (not strictly required for functionality)
            for (i = 0; i < N; i = i + 1) begin
                buf0_re[i] <= {WL{1'b0}};
                buf0_im[i] <= {WL{1'b0}};
                buf1_re[i] <= {WL{1'b0}};
                buf1_im[i] <= {WL{1'b0}};
            end
        end else begin
            out_valid <= 1'b0;  // default
            // ---- Write path (from FFT core) ----
            if (in_valid) begin
                // Write current sample into the selected buffer
                if (write_sel == 1'b0) begin
                    buf0_re[write_cnt] <= in_re;
                    buf0_im[write_cnt] <= in_im;
                end else begin
                    buf1_re[write_cnt] <= in_re;
                    buf1_im[write_cnt] <= in_im;
                end

                // Increment write counter and mark frame ready when full
                if (write_cnt == N - 1) begin
                    write_cnt <= 0;
                    if (write_sel == 1'b0) begin
                        frame_ready0 <= 1'b1;  // buf0 finished one frame
                    end else begin
                        frame_ready1 <= 1'b1;  // buf1 finished one frame
                    end
                    // Switch write buffer for next incoming frame
                    write_sel <= ~write_sel;
                end else begin
                    write_cnt <= write_cnt + 1;
                end
            end

            // ---- Read path (to outside, natural order) ----
            if (!reading) begin
                // Not currently reading a frame
                // Check if any buffer has a completed frame
                if (frame_ready0) begin
                    reading  <= 1'b1;
                    read_sel <= 1'b0;  // read from buf0
                    read_cnt <= 0;
                end else if (frame_ready1) begin
                    reading  <= 1'b1;
                    read_sel <= 1'b1;  // read from buf1
                    read_cnt <= 0;
                end
            end else begin
                // Currently reading a frame, output one sample per clock
                out_valid <= 1'b1;
                if (read_sel == 1'b0) begin
                    // Read from buf0 with bit-reversed address
                    out_re <= buf0_re[bit_reverse_6(read_cnt)];
                    out_im <= buf0_im[bit_reverse_6(read_cnt)];
                end else begin
                    // Read from buf1 with bit-reversed address
                    out_re <= buf1_re[bit_reverse_6(read_cnt)];
                    out_im <= buf1_im[bit_reverse_6(read_cnt)];
                end

                // Increment read counter and finish frame when done
                if (read_cnt == N - 1) begin
                    read_cnt <= 0;
                    reading  <= 1'b0;
                    if (read_sel == 1'b0) begin
                        frame_ready0 <= 1'b0;  // frame consumed
                    end else begin
                        frame_ready1 <= 1'b0;
                    end
                end else begin
                    read_cnt <= read_cnt + 1;
                end
            end
        end
    end

endmodule
