// div_gen_0_model.v
// Behavioral simulation model of the Xilinx Divider Generator IP (div_gen_0)
// used by rtl/channel_est_eq.v. It lets the design run in simulators that do
// not have the Vivado IP library (e.g. Icarus Verilog).
//
// IP configuration assumed (inferred from the port widths in channel_est_eq.v):
//   - Unsigned operands, integer division with remainder
//   - Dividend/quotient width 60 bits (tdata padded to 64)
//   - Divisor width 44 bits (tdata padded to 48)
//   - m_axis_dout_tdata = {4'b0, quotient[59:0], 4'b0, remainder[43:0]}
//     (112 bits: like the real IP, the quotient and remainder fields are each
//     padded to a byte boundary, so the quotient sits in bits [107:48])
//   - 1-bit dividend TUSER passed through to m_axis_dout_tuser
//   - Non-blocking AXI-Stream (no tready), fixed latency
//
// Note: channel_est_eq.v updates the divider operands with blocking
// assignments inside its clocked block, so sampling them on the same rising
// edge would be a simulation race. In hardware those operands are registers,
// so this model samples them on the falling edge (when they are stable),
// which is equivalent to the next rising edge in hardware.

`timescale 1ns / 1ps

module div_gen_0 #(
    parameter integer LATENCY = 4
) (
    input  wire         aclk,
    input  wire         s_axis_divisor_tvalid,
    input  wire [ 47:0] s_axis_divisor_tdata,
    input  wire         s_axis_dividend_tvalid,
    input  wire [ 63:0] s_axis_dividend_tdata,
    input  wire [  0:0] s_axis_dividend_tuser,
    output wire         m_axis_dout_tvalid,
    output wire [111:0] m_axis_dout_tdata,
    output wire [  0:0] m_axis_dout_tuser
);

    reg  [ 59:0] dividend;
    reg  [ 43:0] divisor;
    reg  [ 59:0] quo;
    reg  [ 43:0] rem;

    reg          cap_valid = 1'b0;
    reg  [111:0] cap_data = 112'd0;
    reg          cap_user = 1'b0;

    always @(negedge aclk) begin
        dividend = s_axis_dividend_tdata[59:0];
        divisor  = s_axis_divisor_tdata[43:0];
        if (divisor == 0) begin
            quo = {60{1'b1}};
            rem = 44'd0;
        end else begin
            quo = dividend / divisor;
            rem = dividend % divisor;
        end
        cap_valid <= s_axis_divisor_tvalid & s_axis_dividend_tvalid;
        cap_data  <= {4'd0, quo, 4'd0, rem};
        cap_user  <= s_axis_dividend_tuser[0];
    end

    // Output pipeline (LATENCY rising edges)
    reg [LATENCY-1:0] v_pipe = {LATENCY{1'b0}};
    reg [      111:0] d_pipe  [0:LATENCY-1];
    reg [LATENCY-1:0] u_pipe = {LATENCY{1'b0}};
    integer k;

    always @(posedge aclk) begin
        v_pipe[0] <= cap_valid;
        d_pipe[0] <= cap_data;
        u_pipe[0] <= cap_user;
        for (k = 1; k < LATENCY; k = k + 1) begin
            v_pipe[k] <= v_pipe[k-1];
            d_pipe[k] <= d_pipe[k-1];
            u_pipe[k] <= u_pipe[k-1];
        end
    end

    assign m_axis_dout_tvalid = v_pipe[LATENCY-1];
    assign m_axis_dout_tdata  = d_pipe[LATENCY-1];
    assign m_axis_dout_tuser  = u_pipe[LATENCY-1];

endmodule
