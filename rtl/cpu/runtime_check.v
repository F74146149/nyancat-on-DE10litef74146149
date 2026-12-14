module runtime_check (
    input  wire [2:0]  run_check,
    input  wire [4:0]  exec_check,
    input  wire [7:0]  byte2,
    input  wire [15:0] imm16,
    input  wire [31:0] tos,
    input  wire [31:0] nos,
    input  wire [31:0] r0,
    input  wire [31:0] r1,
    input  wire [31:0] fp,
    input  wire [31:0] hl,
    input  wire [31:0] env,
    input  wire [31:0] new_hp,
    input  wire        alu_overflow,

    output wire        run_fault,
    output wire        exec_fault,
    output wire [7:0]  run_cause,
    output wire [7:0]  exec_cause
);

endmodule
