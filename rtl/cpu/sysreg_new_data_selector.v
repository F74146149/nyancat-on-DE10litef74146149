module sysreg_new_data_selector (
    input  wire [3:0]  sysreg_op,
    input  wire [31:0] tos,
    input  wire [31:0] sp,
    input  wire [31:0] r0,
    input  wire [31:0] r1,
    input  wire [31:0] new_hp,

    output wire [31:0] fp_write_data,
    output wire [31:0] env_write_data,
    output wire [31:0] hp_write_data
);

endmodule
