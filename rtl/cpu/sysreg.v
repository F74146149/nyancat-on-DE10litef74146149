module sysreg (
    input  wire        clock,
    input  wire        reset,
    input  wire [3:0]  sysreg_op,
    input  wire        commit,
    input  wire [31:0] fp_write_data,
    input  wire [31:0] env_write_data,
    input  wire [31:0] hp_write_data,
    input  wire [31:0] tos,

    output wire [31:0] fp,
    output wire [31:0] hp,
    output wire [31:0] hl,
    output wire [31:0] env,
    output wire [31:0] gb
);

endmodule
