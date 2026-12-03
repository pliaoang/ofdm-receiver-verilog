`timescale 1ns / 1ps

// tb_ofdm_rx_ctrl_frame.v
// Self-checking frame-level testbench for the OFDM receiver.
//   - Streams MATLAB-generated, quantized Q4.17 baseband samples (vectors/*.hex)
//     into ofdm_rx_ctrl_frame, starting at the LTF (timing sync is bypassed).
//   - Compares every demapped symbol against the MATLAB golden bits and reports
//     bit errors, symbol errors and BER.
//
// Configuration:
//   Parameters (override with iverilog -P / xelab -generic_top):
//     MOD_SCHEME : 0 = QPSK, 1 = 16-QAM
//     SNR_DB     : SNR of the vector set (0, 3, 6, 9, 12, 15)
//     Ns_DATA    : number of OFDM data symbols in the vector set
//   Plusarg:
//     +VEC_DIR=<path>  directory holding the .hex vectors (default: ../vectors)

module tb_ofdm_rx_ctrl_frame;
    // ==========================================
    //       --- Simulation Configuration ---
    // ==========================================
    parameter integer MOD_SCHEME = 0;    // 0: QPSK, 1: QAM16
    parameter integer SNR_DB     = 15;   // vector-set SNR in dB
    parameter integer Ns_DATA    = 100;  // expected number of data symbols

    localparam integer WL   = 21;
    localparam integer FL   = 17;
    localparam integer N    = 64;
    localparam integer N_CP = 16;

    localparam integer BPS             = (MOD_SCHEME == 0) ? 2 : 4;
    localparam integer TOTAL_DATA_BITS = Ns_DATA * N * BPS;

    // Forced alignment: skip zero-padding delay (50) + STF (64) so that the
    // first sample fed to the DUT is the first CP sample of the LTF symbol.
    localparam integer SKIP_SAMPLES = 50 + 64;

    // File names (built at run time from VEC_DIR and the parameters above)
    reg [8*256-1:0] vec_dir;
    reg [8*256-1:0] file_re, file_im, file_gold;
    reg [8*8-1:0] scheme_str;

    // Signal Declaration
    reg clk, rst_n;
    reg rx_in_valid;
    reg signed [WL-1:0] rx_in_re, rx_in_im;
    wire rx_in_ready;

    wire rx_out_valid;
    wire [3:0] rx_out_bits;
    wire sync_done;
    wire [15:0] d0;

    // DUT Instantiation
    ofdm_rx_ctrl_frame #(
        .WL(WL), .FL(FL), .MOD_SCHEME(MOD_SCHEME)
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .rx_in_valid(rx_in_valid), .rx_in_re(rx_in_re), .rx_in_im(rx_in_im),
        .rx_in_ready(rx_in_ready),
        .rx_out_valid(rx_out_valid), .rx_out_bits(rx_out_bits),
        .sync_done(sync_done), .sync_d0_idx(d0),
        .gamma_valid(), .gamma_idx(), .gamma_val()
    );

    // Clock Generation (100 MHz in simulation)
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    integer fd_re, fd_im, fd_gold;
    integer tmp_re, tmp_im, tmp_gold;
    integer scan_re, scan_im, scan_gold, sample_idx;
    integer data_bits_checked = 0;
    integer bit_err_cnt = 0;
    integer sym_err_cnt = 0;
    integer sym_checked = 0;
    reg [3:0] diff_bits;

    function integer popcount4;
        input [3:0] v;
        begin
            popcount4 = v[0] + v[1] + v[2] + v[3];
        end
    endfunction

    // ==========================================
    //       --- Main Simulation Process ---
    // ==========================================
    initial begin
        // Reset sequence
        rst_n = 0;
        rx_in_valid = 0;
        rx_in_re = 0;
        rx_in_im = 0;
        #100 rst_n = 1;

        if (!$value$plusargs("VEC_DIR=%s", vec_dir)) vec_dir = "../vectors";
        scheme_str = (MOD_SCHEME == 0) ? "QPSK" : "QAM16";
        $sformat(file_re,   "%0s/ofdm_in_re_%0s_Ns%0d_SNR%02d.hex",     vec_dir, scheme_str, Ns_DATA, SNR_DB);
        $sformat(file_im,   "%0s/ofdm_in_im_%0s_Ns%0d_SNR%02d.hex",     vec_dir, scheme_str, Ns_DATA, SNR_DB);
        $sformat(file_gold, "%0s/ofdm_gold_bits_%0s_Ns%0d_SNR%02d.hex", vec_dir, scheme_str, Ns_DATA, SNR_DB);

        $display("[TB] --- OFDM RX frame test: %0s, SNR = %0d dB, %0d data symbols (sync bypassed) ---",
                 scheme_str, SNR_DB, Ns_DATA);

        // Open Files
        fd_re   = $fopen(file_re, "r");
        fd_im   = $fopen(file_im, "r");
        fd_gold = $fopen(file_gold, "r");

        if (fd_re == 0 || fd_im == 0 || fd_gold == 0) begin
            $display("[TB] Error: could not open vector files, e.g. %0s", file_re);
            $finish;
        end

        // 1. Forced alignment: skip delay + STF samples
        for (sample_idx = 0; sample_idx < SKIP_SAMPLES; sample_idx = sample_idx + 1) begin
            scan_re = $fscanf(fd_re, "%x\n", tmp_re);
            scan_im = $fscanf(fd_im, "%x\n", tmp_im);
        end

        // 2. Data injection: stream from the beginning of the LTF
        while (!$feof(fd_re)) begin
            // Respect backpressure from DUT
            while (rx_in_ready == 0) @(posedge clk);

            scan_re = $fscanf(fd_re, "%x\n", tmp_re);
            scan_im = $fscanf(fd_im, "%x\n", tmp_im);

            if (scan_re == 1 && scan_im == 1) begin
                @(posedge clk);
                rx_in_valid <= 1;
                rx_in_re    <= tmp_re;
                rx_in_im    <= tmp_im;
            end
        end

        @(posedge clk);
        rx_in_valid <= 0;

        // 3. Wait for all outputs (or time out)
        fork : wait_block
            begin
                wait (data_bits_checked >= TOTAL_DATA_BITS);
                disable wait_block;
            end
            begin
                #1000000;
                $display("[TB] Timeout! Bits checked: %0d / %0d", data_bits_checked, TOTAL_DATA_BITS);
                disable wait_block;
            end
        join

        // Final Report
        $display("========================================");
        $display(" Scheme / SNR        : %0s / %0d dB", scheme_str, SNR_DB);
        $display(" Symbols checked     : %0d", sym_checked);
        $display(" Symbol errors       : %0d", sym_err_cnt);
        $display(" Bits checked        : %0d", data_bits_checked);
        $display(" Bit errors          : %0d", bit_err_cnt);
        if (data_bits_checked > 0)
            $display(" Bit Error Rate (BER): %e", bit_err_cnt * 1.0 / data_bits_checked);
        $display("========================================");
        // Machine-readable summary line (parsed by sim/run_iverilog.sh)
        $display("RESULT %0s %0d %0d %0d %0d %0d", scheme_str, SNR_DB,
                 data_bits_checked, bit_err_cnt, sym_checked, sym_err_cnt);

        $fclose(fd_re);
        $fclose(fd_im);
        $fclose(fd_gold);
        $finish;
    end

    // ==========================================
    //       --- Verification Logic ---
    // ==========================================
    // Golden file: one hex digit per subcarrier symbol,
    // QPSK  -> {b1, b0}         (b1: I sign, b0: Q sign)
    // QAM16 -> {b3, b2, b1, b0} (I sign, I inner, Q sign, Q inner)
    always @(posedge clk) begin
        if (rx_out_valid && data_bits_checked < TOTAL_DATA_BITS) begin
            scan_gold = $fscanf(fd_gold, "%x\n", tmp_gold);
            if (scan_gold == 1) begin
                if (MOD_SCHEME == 0) diff_bits = {2'b00, rx_out_bits[1:0] ^ tmp_gold[1:0]};
                else diff_bits = rx_out_bits[3:0] ^ tmp_gold[3:0];

                bit_err_cnt       = bit_err_cnt + popcount4(diff_bits);
                sym_err_cnt       = sym_err_cnt + (diff_bits != 4'b0000);
                sym_checked       = sym_checked + 1;
                data_bits_checked = data_bits_checked + BPS;
            end
        end
    end

endmodule
