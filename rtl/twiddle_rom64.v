// twiddle_rom64.v
// Twiddle-factor ROM for N=64 (DIF FFT), k = 0..31.
// Values must be generated offline in Q(WL,FL) format.
module twiddle_rom64 #(
    parameter integer WL = 21,
    parameter integer FL = 17
) (
    input  wire       [   4:0] addr,  // 0..31
    output reg signed [WL-1:0] w_re,
    output reg signed [WL-1:0] w_im
);
    always @* begin
        case (addr)
            5'd00: begin
                w_re = 21'sd131072;  // 1.0000
                w_im = 21'sd0;  // -0.0000
            end
            5'd01: begin
                w_re = 21'sd130441;  // 0.9952
                w_im = -21'sd12847;  // -0.0980
            end
            5'd02: begin
                w_re = 21'sd128553;  // 0.9808
                w_im = -21'sd25571;  // -0.1951
            end
            5'd03: begin
                w_re = 21'sd125428;  // 0.9569
                w_im = -21'sd38048;  // -0.2903
            end
            5'd04: begin
                w_re = 21'sd121095;  // 0.9239
                w_im = -21'sd50159;  // -0.3827
            end
            5'd05: begin
                w_re = 21'sd115595;  // 0.8819
                w_im = -21'sd61787;  // -0.4714
            end
            5'd06: begin
                w_re = 21'sd108982;  // 0.8315
                w_im = -21'sd72820;  // -0.5556
            end
            5'd07: begin
                w_re = 21'sd101320;  // 0.7730
                w_im = -21'sd83151;  // -0.6344
            end
            5'd08: begin
                w_re = 21'sd92682;  // 0.7071
                w_im = -21'sd92682;  // -0.7071
            end
            5'd09: begin
                w_re = 21'sd83151;  // 0.6344
                w_im = -21'sd101320;  // -0.7730
            end
            5'd10: begin
                w_re = 21'sd72820;  // 0.5556
                w_im = -21'sd108982;  // -0.8315
            end
            5'd11: begin
                w_re = 21'sd61787;  // 0.4714
                w_im = -21'sd115595;  // -0.8819
            end
            5'd12: begin
                w_re = 21'sd50159;  // 0.3827
                w_im = -21'sd121095;  // -0.9239
            end
            5'd13: begin
                w_re = 21'sd38048;  // 0.2903
                w_im = -21'sd125428;  // -0.9569
            end
            5'd14: begin
                w_re = 21'sd25571;  // 0.1951
                w_im = -21'sd128553;  // -0.9808
            end
            5'd15: begin
                w_re = 21'sd12847;  // 0.0980
                w_im = -21'sd130441;  // -0.9952
            end
            5'd16: begin
                w_re = 21'sd0;  // 0.0000
                w_im = -21'sd131072;  // -1.0000
            end
            5'd17: begin
                w_re = -21'sd12847;  // -0.0980
                w_im = -21'sd130441;  // -0.9952
            end
            5'd18: begin
                w_re = -21'sd25571;  // -0.1951
                w_im = -21'sd128553;  // -0.9808
            end
            5'd19: begin
                w_re = -21'sd38048;  // -0.2903
                w_im = -21'sd125428;  // -0.9569
            end
            5'd20: begin
                w_re = -21'sd50159;  // -0.3827
                w_im = -21'sd121095;  // -0.9239
            end
            5'd21: begin
                w_re = -21'sd61787;  // -0.4714
                w_im = -21'sd115595;  // -0.8819
            end
            5'd22: begin
                w_re = -21'sd72820;  // -0.5556
                w_im = -21'sd108982;  // -0.8315
            end
            5'd23: begin
                w_re = -21'sd83151;  // -0.6344
                w_im = -21'sd101320;  // -0.7730
            end
            5'd24: begin
                w_re = -21'sd92682;  // -0.7071
                w_im = -21'sd92682;  // -0.7071
            end
            5'd25: begin
                w_re = -21'sd101320;  // -0.7730
                w_im = -21'sd83151;  // -0.6344
            end
            5'd26: begin
                w_re = -21'sd108982;  // -0.8315
                w_im = -21'sd72820;  // -0.5556
            end
            5'd27: begin
                w_re = -21'sd115595;  // -0.8819
                w_im = -21'sd61787;  // -0.4714
            end
            5'd28: begin
                w_re = -21'sd121095;  // -0.9239
                w_im = -21'sd50159;  // -0.3827
            end
            5'd29: begin
                w_re = -21'sd125428;  // -0.9569
                w_im = -21'sd38048;  // -0.2903
            end
            5'd30: begin
                w_re = -21'sd128553;  // -0.9808
                w_im = -21'sd25571;  // -0.1951
            end
            5'd31: begin
                w_re = -21'sd130441;  // -0.9952
                w_im = -21'sd12847;  // -0.0980
            end
            default: begin
                w_re = 21'sd0;
                w_im = 21'sd0;
            end
        endcase
    end
endmodule
