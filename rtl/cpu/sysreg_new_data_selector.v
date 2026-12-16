module sysreg_new_data_selector (
    input  wire [3:0]  sysreg_op,
    input  wire [31:0] tos,
    input  wire [31:0] sp,
    input  wire [31:0] r0,
    input  wire [31:0] r1,
    input  wire [31:0] new_hp,

    output reg  [31:0] fp_write_data,
    output reg  [31:0] env_write_data,
    output reg  [31:0] hp_write_data
);


    always @(*) begin

        case (sysreg_op)
            1: fp_write_data = tos;
            10: fp_write_data = sp;
            11: fp_write_data = sp - 4;
            12: fp_write_data = r0;
            default: fp_write_data = 0;
        endcase
        case (sysreg_op)
            4: env_write_data = tos;
            11, 12: env_write_data = r1;
            default: env_write_data = 0;
        endcase
        case (sysreg_op)
            2: hp_write_data = tos;
            13: hp_write_data = new_hp;
            default: hp_write_data = 0;
        endcase


    end

endmodule
