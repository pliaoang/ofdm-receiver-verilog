`timescale 1ns / 1ps

// tb_channel_est_eq.v
// Unit test for channel_est_eq (LS channel estimation + ZF equalization).
// One LTF symbol is fed first (to estimate H), then one data symbol.
// Expected output per subcarrier: X[k] = Y[k] / H[k], where
// H[k] = Y_ltf[k] * Xp[k] and Xp[k] = +/-1 comes from rom_ltf_ref.

module tb_channel_est_eq;

    // --- Parameters ---
    localparam WL = 21;
    localparam FL = 17;
    localparam N  = 64;
    localparam integer TOL = 5;  // allowed error in LSBs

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

    // Reference copy of the LTF ROM to know the pilot sign Xp[k]
    reg  [5:0] ref_addr = 6'd0;
    wire signed [WL-1:0] ref_ltf;
    rom_ltf_ref #(.WL(WL)) u_ref_rom (.addr(ref_addr), .data(ref_ltf));

    // --- Clock ---
    initial clk = 0;
    always #5 clk = ~clk;

    integer i;
    integer err_cnt = 0;
    integer out_idx = 0;
    integer case_id = 1;
    integer exp_re, exp_im;

    // Expected output for the current case:
    //   case 1: H = 0.5*Xp,          Y = 0.5         -> X = Xp       (real)
    //   case 2: H = (0.5+0.5j)*Xp,   Y = 0.5-0.5j    -> X = -j * Xp
    // Outputs are checked on the falling edge, when they are stable.
    always @(negedge clk) begin
        if (out_valid) begin
            ref_addr = out_idx[5:0];
            #1;
            if (case_id == 1) begin
                exp_re = (ref_ltf > 0) ? ONE_VAL : -ONE_VAL;
                exp_im = 0;
            end else begin
                exp_re = 0;
                exp_im = (ref_ltf > 0) ? -ONE_VAL : ONE_VAL;
            end
            if ((out_re < exp_re - TOL) || (out_re > exp_re + TOL) ||
                (out_im < exp_im - TOL) || (out_im > exp_im + TOL)) begin
                $display("   [ERROR] case %0d, k=%0d: got (%0d, %0d), expected (%0d, %0d)",
                         case_id, out_idx, out_re, out_im, exp_re, exp_im);
                err_cnt = err_cnt + 1;
            end
            out_idx = out_idx + 1;
        end
    end

    task feed_symbol;
        input signed [WL-1:0] re;
        input signed [WL-1:0] im;
        begin
            for (i = 0; i < N; i = i + 1) begin
                in_valid <= 1;
                in_re    <= re;
                in_im    <= im;
                @(posedge clk);
            end
            in_valid <= 0;
        end
    endtask

    // --- Main Test ---
    initial begin
        // 1. Initialization
        rst_n    = 0;
        in_valid = 0;
        in_re    = 0;
        in_im    = 0;
        #100 rst_n = 1;

        $display("[TB] === channel_est_eq unit test (WL=%0d, FL=%0d) ===", WL, FL);

        // Case 1: real channel H = 0.5, data = 0.5 -> expect +/-1.0
        $display("[Case 1] H = 0.5 * Xp, Y = 0.5 -> expect Xp");
        @(posedge clk);
        feed_symbol(HALF_VAL, 0);           // LTF
        repeat (5) @(posedge clk);
        feed_symbol(HALF_VAL, 0);           // data
        wait (out_idx == N);
        repeat (5) @(posedge clk);

        // Reset to return to the LTF state
        rst_n = 0;
        #20 rst_n = 1;
        out_idx = 0;
        case_id = 2;

        // Case 2: complex channel H = 0.5 + 0.5j, data = 0.5 - 0.5j -> expect -j
        $display("[Case 2] H = (0.5+0.5j) * Xp, Y = 0.5-0.5j -> expect -j * Xp");
        @(posedge clk);
        feed_symbol(HALF_VAL, HALF_VAL);    // LTF
        repeat (5) @(posedge clk);
        feed_symbol(HALF_VAL, -HALF_VAL);   // data
        wait (out_idx == N);
        repeat (5) @(posedge clk);

        if (err_cnt == 0)
            $display("[PASS] channel_est_eq: all %0d outputs within +/-%0d LSB", 2 * N, TOL);
        else
            $display("[FAIL] channel_est_eq: %0d mismatching outputs", err_cnt);

        $finish;
    end

endmodule
