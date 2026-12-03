`timescale 1ns / 1ps

module rom_ltf_ref #(
    parameter integer WL = 21
) (
    input wire [5:0] addr,  // 0~63
    output reg signed [WL-1:0] data
);

    always @* begin
        case (addr)
            6'd0: data = 21'h020000;
            6'd1: data = 21'h020000;
            6'd2: data = 21'h1E0000;
            6'd3: data = 21'h020000;
            6'd4: data = 21'h1E0000;
            6'd5: data = 21'h1E0000;
            6'd6: data = 21'h1E0000;
            6'd7: data = 21'h020000;
            6'd8: data = 21'h020000;
            6'd9: data = 21'h020000;
            6'd10: data = 21'h020000;
            6'd11: data = 21'h1E0000;
            6'd12: data = 21'h1E0000;
            6'd13: data = 21'h1E0000;
            6'd14: data = 21'h020000;
            6'd15: data = 21'h1E0000;
            6'd16: data = 21'h020000;
            6'd17: data = 21'h1E0000;
            6'd18: data = 21'h020000;
            6'd19: data = 21'h1E0000;
            6'd20: data = 21'h1E0000;
            6'd21: data = 21'h020000;
            6'd22: data = 21'h1E0000;
            6'd23: data = 21'h1E0000;
            6'd24: data = 21'h1E0000;
            6'd25: data = 21'h1E0000;
            6'd26: data = 21'h020000;
            6'd27: data = 21'h1E0000;
            6'd28: data = 21'h020000;
            6'd29: data = 21'h020000;
            6'd30: data = 21'h1E0000;
            6'd31: data = 21'h020000;
            6'd32: data = 21'h1E0000;
            6'd33: data = 21'h020000;
            6'd34: data = 21'h1E0000;
            6'd35: data = 21'h1E0000;
            6'd36: data = 21'h020000;
            6'd37: data = 21'h1E0000;
            6'd38: data = 21'h020000;
            6'd39: data = 21'h020000;
            6'd40: data = 21'h020000;
            6'd41: data = 21'h020000;
            6'd42: data = 21'h020000;
            6'd43: data = 21'h1E0000;
            6'd44: data = 21'h1E0000;
            6'd45: data = 21'h1E0000;
            6'd46: data = 21'h020000;
            6'd47: data = 21'h020000;
            6'd48: data = 21'h020000;
            6'd49: data = 21'h1E0000;
            6'd50: data = 21'h020000;
            6'd51: data = 21'h020000;
            6'd52: data = 21'h020000;
            6'd53: data = 21'h020000;
            6'd54: data = 21'h1E0000;
            6'd55: data = 21'h1E0000;
            6'd56: data = 21'h020000;
            6'd57: data = 21'h020000;
            6'd58: data = 21'h020000;
            6'd59: data = 21'h1E0000;
            6'd60: data = 21'h020000;
            6'd61: data = 21'h020000;
            6'd62: data = 21'h1E0000;
            6'd63: data = 21'h020000;
            default: data = 21'd0;
        endcase
    end

endmodule
