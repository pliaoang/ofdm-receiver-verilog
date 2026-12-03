`timescale 1ns / 1ps

module channel_est_eq #(
    parameter integer WL = 21,
    parameter integer FL = 17,
    parameter integer N  = 64
) (
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 in_valid,
    input  wire signed [WL-1:0] in_re,
    input  wire signed [WL-1:0] in_im,
    output wire                 in_ready,
    output reg                  out_valid,
    output reg signed  [WL-1:0] out_re,
    output reg signed  [WL-1:0] out_im
);

    // 1. Channel Estimation & Pre-calculation
    reg signed [WL-1:0] H_re[0:N-1];
    reg signed [WL-1:0] H_im[0:N-1];

    localparam S_WAIT_LTF = 0, S_WAIT_DATA = 1;
    reg state;
    reg [6:0] cnt;

    wire signed [WL-1:0] ltf_val_re;
    // Ensure rom_ltf_ref is compatible with WL
    rom_ltf_ref #(
        .WL(WL)
    ) u_ltf_rom (
        .addr(cnt[5:0]),
        .data(ltf_val_re)
    );

    // Calculate Channel H. 
    // Note: If ltf_val_re is 0 (guard band), H is invalid. 
    // Assuming Data subcarriers correspond to non-zero LTF locations.
    wire signed [WL-1:0] h_calc_re = (ltf_val_re > 0) ? in_re : -in_re;
    wire signed [WL-1:0] h_calc_im = (ltf_val_re > 0) ? in_im : -in_im;

    reg signed [WL-1:0] yr, yi, hr, hi;
    reg signed [2*WL:0] num_r, num_i;
    reg signed [2*WL:0] den_sq_signed;

    reg [2*WL:0] abs_num_r, abs_num_i, abs_den;
    reg sign_re, sign_im;
    reg valid_pre_div;

    assign in_ready = 1'b1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_WAIT_LTF;
            cnt <= 0;
            valid_pre_div <= 0;
        end else begin
            valid_pre_div <= 0;

            if (in_valid) begin
                case (state)
                    S_WAIT_LTF: begin
                        H_re[cnt] <= h_calc_re;
                        H_im[cnt] <= h_calc_im;
                        if (cnt == N - 1) begin
                            cnt   <= 0;
                            state <= S_WAIT_DATA;
                        end else begin
                            cnt <= cnt + 1;
                        end
                    end

                    S_WAIT_DATA: begin
                        yr = in_re;
                        yi = in_im;
                        hr = H_re[cnt];
                        hi = H_im[cnt];

                        // Complex Multiplication for Numerator: Y * conj(H)
                        num_r = $signed({{WL{yr[WL-1]}}, yr}) * $signed({{WL{hr[WL-1]}}, hr}) +
                            $signed({{WL{yi[WL-1]}}, yi}) * $signed({{WL{hi[WL-1]}}, hi});
                        num_i = $signed({{WL{yi[WL-1]}}, yi}) * $signed({{WL{hr[WL-1]}}, hr}) -
                            $signed({{WL{yr[WL-1]}}, yr}) * $signed({{WL{hi[WL-1]}}, hi});

                        // Denominator: |H|^2
                        den_sq_signed = $signed({{WL{hr[WL-1]}}, hr}) * $signed({{WL{hr[WL-1]}}, hr}
                            ) + $signed({{WL{hi[WL-1]}}, hi}) * $signed({{WL{hi[WL-1]}}, hi});

                        // Abs and Sign extraction
                        if (num_r < 0) begin
                            abs_num_r = -num_r;
                            sign_re   = 1;
                        end else begin
                            abs_num_r = num_r;
                            sign_re   = 0;
                        end

                        if (num_i < 0) begin
                            abs_num_i = -num_i;
                            sign_im   = 1;
                        end else begin
                            abs_num_i = num_i;
                            sign_im   = 0;
                        end

                        // Prevent divide by zero
                        if (den_sq_signed <= 0) abs_den = 1;
                        else abs_den = den_sq_signed;

                        valid_pre_div <= 1;

                        if (cnt == N - 1) cnt <= 0;
                        else cnt <= cnt + 1;
                    end
                endcase
            end
        end
    end


    // 2. Divider IP Instantiation
    // Dividend Width: 60 bits
    // Divisor Width : 44 bits
    wire [59:0] num_div_re_in = {abs_num_r, {FL{1'b0}}};
    wire [59:0] num_div_im_in = {abs_num_i, {FL{1'b0}}};
    wire [43:0] den_div_in = {1'b0, abs_den};

    wire [111:0] dout_re_tdata, dout_im_tdata;
    wire dout_re_valid, dout_im_valid;
    wire [0:0] sign_re_out_tuser;
    wire [0:0] sign_im_out_tuser;

    div_gen_0 u_div_re (
        .aclk                  (clk),
        .s_axis_divisor_tvalid (valid_pre_div),
        .s_axis_divisor_tdata  (den_div_in),
        .s_axis_dividend_tvalid(valid_pre_div),
        .s_axis_dividend_tdata (num_div_re_in),
        .s_axis_dividend_tuser (sign_re),
        .m_axis_dout_tvalid    (dout_re_valid),
        .m_axis_dout_tdata     (dout_re_tdata),
        .m_axis_dout_tuser     (sign_re_out_tuser)
    );

    div_gen_0 u_div_im (
        .aclk(clk),
        .s_axis_divisor_tvalid(valid_pre_div),
        .s_axis_divisor_tdata(den_div_in),
        .s_axis_dividend_tvalid(valid_pre_div),
        .s_axis_dividend_tdata(num_div_im_in),
        .s_axis_dividend_tuser(sign_im),
        .m_axis_dout_tvalid(dout_im_valid),
        .m_axis_dout_tdata(dout_im_tdata),
        .m_axis_dout_tuser(sign_im_out_tuser)
    );


    // 3. Final Output with Saturation
    // div_gen output layout: {pad[3:0], quotient[59:0], pad[3:0], remainder[43:0]}
    // (each field is padded to a byte boundary), so the quotient is [107:48].
    wire [59:0] quo_re = dout_re_tdata[107:48];
    wire [59:0] quo_im = dout_im_tdata[107:48];

    // Saturation Logic
    // Max positive value for signed WL-bit integer: 011...1
    localparam signed [WL-1:0] MAX_POS = {1'b0, {(WL - 1) {1'b1}}};
    // Min negative value for signed WL-bit integer: 100...0
    localparam signed [WL-1:0] MAX_NEG = {1'b1, {(WL - 1) {1'b0}}};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_valid <= 0;
            out_re <= 0;
            out_im <= 0;
        end else begin
            if (dout_re_valid) begin
                out_valid <= 1;

                // Real Part Saturation
                // Check if magnitude exceeds the capacity of (WL-1) bits
                // quo_re is unsigned magnitude. We need it to fit in WL-1 bits (sign takes 1 bit).
                if (|quo_re[59:WL-1]) begin
                    // Overflow detected: Saturate
                    out_re <= sign_re_out_tuser[0] ? MAX_NEG : MAX_POS;
                end else begin
                    // No overflow: Apply sign normally
                    out_re <= sign_re_out_tuser[0] ? -$signed(
                        quo_re[WL-1:0]
                    ) : $signed(
                        quo_re[WL-1:0]
                    );
                end

                // --- Imaginary Part Saturation ---
                if (|quo_im[59:WL-1]) begin
                    out_im <= sign_im_out_tuser[0] ? MAX_NEG : MAX_POS;
                end else begin
                    out_im <= sign_im_out_tuser[0] ? -$signed(quo_im[WL-1:0]) :
                        $signed(quo_im[WL-1:0]);
                end

            end else begin
                out_valid <= 0;
            end
        end
    end

endmodule
