`timescale 1ns / 1ps

module tb_ofdm_rx_ctrl_frame;
    // ==========================================
    //       --- Simulation Configuration ---
    // ==========================================
    localparam integer MOD_SCHEME = 0; // 0: QPSK, 1: QAM16
    localparam integer Ns_DATA    = 100; // Expected number of data symbols
    
    localparam integer WL = 21;
    localparam integer FL = 17;
    localparam integer N  = 64;
    localparam integer N_CP = 16;
    
    localparam integer BITS_PER_SYM = N * ((MOD_SCHEME==0)? 2 : 4);
    localparam integer TOTAL_DATA_BITS = Ns_DATA * BITS_PER_SYM;

    // File Path Configuration (Original paths preserved)
    localparam integer string_MAXLEN = 256;
    localparam [8*string_MAXLEN-1:0] FILE_RE = "G:/My Drive/syfs/DCIC/Final_Project/MATLAB_simulation/tx_matlab_quick/ofdm_in_re_QPSK_Ns100_SNR15.hex";
    localparam [8*string_MAXLEN-1:0] FILE_IM = "G:/My Drive/syfs/DCIC/Final_Project/MATLAB_simulation/tx_matlab_quick/ofdm_in_im_QPSK_Ns100_SNR15.hex";
    localparam [8*string_MAXLEN-1:0] FILE_GOLD = "G:/My Drive/syfs/DCIC/Final_Project/MATLAB_simulation/tx_matlab_quick/ofdm_gold_bits_QPSK_Ns100_SNR15.hex";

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

    // Clock Generation (100MHz)
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end
    
    integer fd_re, fd_im, fd_gold;
    integer tmp_re, tmp_im, tmp_gold;
    integer scan_res, sample_idx;
    integer total_bits_received = 0;
    integer data_bits_checked = 0;
    integer err_cnt = 0;
    
    // Forced Alignment Offset: Skip Delay(50) + STF(64)
    integer MAGIC_OFFSET = 114; 

    // ==========================================
    //       --- Main Simulation Process ---
    // ==========================================
    initial begin
        // Reset sequence
        rst_n = 0;
        rx_in_valid = 0;
        #100 rst_n = 1;
        
        $display("[TB] --- Starting Direct Demodulation Test (Sync Bypassed) ---");
        
        // Open Files
        fd_re   = $fopen(FILE_RE, "r");
        fd_im   = $fopen(FILE_IM, "r");
        fd_gold = $fopen(FILE_GOLD, "r");

        if (fd_re == 0 || fd_im == 0 || fd_gold == 0) begin
            $display("[TB] Error: Could not open one or more hex files.");
            $finish;
        end

        // 1. Forced Alignment: Skip non-data/non-LTF segments
        $display("[TB] Applying Offset: Skipping first %d samples (Delay + STF)...", MAGIC_OFFSET);
        for(sample_idx=0; sample_idx < MAGIC_OFFSET; sample_idx=sample_idx+1) begin
            scan_res = $fscanf(fd_re, "%x\n", tmp_re);
            scan_res = $fscanf(fd_im, "%x\n", tmp_im);
        end
        
        // 2. Data Injection: Start feeding from the beginning of LTF
        while (!$feof(fd_re)) begin
            // Respect backpressure from DUT
            while (rx_in_ready == 0) @(posedge clk); 

            scan_res = $fscanf(fd_re, "%x\n", tmp_re);
            scan_res = $fscanf(fd_im, "%x\n", tmp_im);

            if (scan_res != 0) begin
                @(posedge clk);
                rx_in_valid <= 1;
                rx_in_re <= tmp_re;
                rx_in_im <= tmp_im;
            end
        end
        
        @(posedge clk);
        rx_in_valid <= 0;
        $display("[TB] File reading complete. Waiting for circuit outputs...");

        // 3. Monitor and Verification
        fork : wait_block
            begin
                wait(data_bits_checked >= TOTAL_DATA_BITS);
                $display("[TB] Success: Received all expected data bits.");
                disable wait_block;
            end
            begin
                #1000000; // Simulation timeout
                $display("[TB] Timeout! Bits checked: %d / %d", data_bits_checked, TOTAL_DATA_BITS);
                disable wait_block;
            end
        join

        // Final Report
        $display("\n========================================");
        $display(" Simulation Report (Bypassed Sync Path)"); 
        $display(" Total Bits Checked : %d", data_bits_checked);
        $display(" Total Error Bits   : %d", err_cnt);
        if (data_bits_checked > 0)
            $display(" Bit Error Rate (BER): %e", err_cnt * 1.0 / data_bits_checked);
        else
            $display(" Bit Error Rate (BER): N/A");
        $display("========================================");
        
        $fclose(fd_re); $fclose(fd_im); $fclose(fd_gold);
        $finish;
    end
    
    // ==========================================
    //       --- Verification Logic ---
    // ==========================================
    always @(posedge clk) begin
        if (rx_out_valid) begin
            // Read corresponding Golden Data for comparison
            scan_res = $fscanf(fd_gold, "%x\n", tmp_gold);
            
            if (scan_res != 0) begin
                if (MOD_SCHEME == 0) begin // QPSK
                    if (rx_out_bits[1:0] !== tmp_gold[1:0]) err_cnt = err_cnt + 1;
                    data_bits_checked = data_bits_checked + 2;
                end else begin // QAM16
                    if (rx_out_bits[3:0] !== tmp_gold[3:0]) err_cnt = err_cnt + 1;
                    data_bits_checked = data_bits_checked + 4;
                end
            end
        end
    end

endmodule