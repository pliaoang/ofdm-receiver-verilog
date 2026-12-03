`timescale 1ns / 1ps

module tb_channel_est_eq;

    // --- Parameters ---
    localparam WL = 21;
    localparam FL = 17;
    localparam N  = 64;
    
    // Scale 1.0 = 2^17 = 131072
    localparam signed [WL-1:0] ONE_VAL  = 131072;
    localparam signed [WL-1:0] HALF_VAL = 65536;

    // --- Signals ---
    reg clk;
    reg rst_n;
    reg in_valid;
    reg signed [WL-1:0] in_re, in_im;
    wire in_ready;
    
    wire out_valid;
    wire signed [WL-1:0] out_re, out_im;

    // --- DUT Instantiation ---
    channel_est_eq #(
        .WL(WL), .FL(FL), .N(N)
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .in_valid(in_valid), .in_re(in_re), .in_im(in_im),
        .in_ready(in_ready),
        .out_valid(out_valid), .out_re(out_re), .out_im(out_im)
    );

    // --- Clock ---
    initial clk = 0;
    always #5 clk = ~clk;

    integer i;
    integer fd;
    integer err_cnt = 0;

    // --- Main Test ---
    initial begin
        // 1. Use fake LTF Reference File (all positive)
        fd = $fopen("ltf_dummy_re.hex", "w");
        for (i = 0; i < N; i = i + 1) begin
            $fdisplay(fd, "%x", 1);
        end
        $fclose(fd);
        
        // 2. Initialization
        rst_n = 0;
        in_valid = 0;
        in_re = 0; in_im = 0;
        #100 rst_n = 1;
        
        $display("\n[TB] === Start Channel Est EQ Test ===");
        $display("[TB] WL=%d, FL=%d, 1.0=%d", WL, FL, ONE_VAL);

        // -------------------------------------------------------
        // Case 1: Flat Channel Real Only
        // Channel H = 0.5 (Real)
        // LTF Input = 0.5
        // Data Input = 0.5
        // Expected Output = 0.5 / 0.5 = 1.0
        // -------------------------------------------------------
        $display("\n[Case 1] Simple Real: H=0.5, Data=0.5 -> Expect 1.0");
        
        wait(in_ready);
        @(posedge clk);
        
        // (A) Feed LTF (64 cycles)
        $display("   -> Feeding LTF (H est)...");
        for (i = 0; i < N; i = i + 1) begin
            in_valid <= 1;
            in_re <= HALF_VAL; // 0.5
            in_im <= 0;
            @(posedge clk);
        end
        in_valid <= 0;
        
        // (B) Feed Data (64 cycles)
        // Wait for state machine to switch to S_WAIT_DATA (should be immediate or few cycles)
        repeat(5) @(posedge clk); 
        wait(in_ready);
        
        $display("   -> Feeding Data...");
        for (i = 0; i < N; i = i + 1) begin
            in_valid <= 1;
            in_re <= HALF_VAL; // 0.5
            in_im <= 0;
            @(posedge clk);
        end
        in_valid <= 0;

        // (C) Check Output
        $display("   -> Waiting for Output...");
        wait(out_valid);
        
        // Check first few outputs
        for (i = 0; i < 5; i = i + 1) begin
            if (out_valid) begin
                $display("      Out[%0d]: Re=%d (Exp %d), Im=%d (Exp 0)", i, out_re, ONE_VAL, out_im);
                
                // Allow small error (+/- 5)
                if ((out_re < ONE_VAL - 5) || (out_re > ONE_VAL + 5)) begin
                    $display("      [ERROR] Real part mismatch!");
                    err_cnt = err_cnt + 1;
                end
            end
            @(posedge clk);
        end
        wait(!out_valid); // Wait for burst to end

        //Back to S_WAIT_LTF 
        // ==========================================
        $display("\n[TB] Resetting DUT before Case 2...");
        rst_n = 0;
        #20 rst_n = 1;
        
        // -------------------------------------------------------
        // Case 2: Complex Channel
        // Channel H = 0.5 + 0.5j
        // Data = 0.5 - 0.5j
        // Expected Output = (0.5-0.5j) / (0.5+0.5j) = -j = (0, -1.0)
        // -------------------------------------------------------
        $display("\n[Case 2] Complex: H=0.5+0.5j, Data=0.5-0.5j -> Expect -j (0, -131072)");
        
        wait(in_ready);
        @(posedge clk);
        
        // (A) Feed LTF (H = 0.5 + 0.5j)
        for (i = 0; i < N; i = i + 1) begin
            in_valid <= 1;
            in_re <= HALF_VAL; 
            in_im <= HALF_VAL;
            @(posedge clk);
        end
        in_valid <= 0;
        
        repeat(5) @(posedge clk);
        wait(in_ready);
        
        // (B) Feed Data (0.5 - 0.5j)
        for (i = 0; i < N; i = i + 1) begin
            in_valid <= 1;
            in_re <= HALF_VAL; 
            in_im <= -HALF_VAL;
            @(posedge clk);
        end
        in_valid <= 0;
        
        // (C) Check Output
        wait(out_valid);
        for (i = 0; i < 5; i = i + 1) begin
            if (out_valid) begin
                $display("      Out[%0d]: Re=%d (Exp 0), Im=%d (Exp -%d)", i, out_re, out_im, ONE_VAL);
                
                if ((out_re < -5) || (out_re > 5)) err_cnt = err_cnt + 1;
                if ((out_im < -ONE_VAL - 5) || (out_im > -ONE_VAL + 5)) err_cnt = err_cnt + 1;
            end
            @(posedge clk);
        end
        
        if (err_cnt == 0) 
            $display("\n[PASS] Channel Est EQ Module works correctly!");
        else
            $display("\n[FAIL] Found %d errors.", err_cnt);
            
        $stop;
    end

endmodule