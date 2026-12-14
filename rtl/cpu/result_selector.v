module result_selector (
    input  wire [4:0]  result_select,
    input  wire [31:0] result_const,
    input  wire [31:0] alu_out,
    input  wire [31:0] tos,
    input  wire [31:0] nos,
    input  wire [31:0] r0,
    input  wire [31:0] r1,
    input  wire [31:0] sp,
    input  wire [31:0] fp,
    input  wire [31:0] hp,
    input  wire [31:0] hl,
    input  wire [31:0] env,
    input  wire [31:0] gb,
    input  wire [31:0] epc,
    input  wire [31:0] cause,
    input  wire [31:0] status,

    output wire [31:0] new_tos
);

endmodule
