module ir_and_reg (
    input  wire        clock,
    input  wire [31:0] readback,
    input  wire        ir_load,
    input  wire [31:0] forwarded_readback,
    input  wire        reg_load,
    input  wire [1:0]  inst_nth_rd,

    output wire [31:0] ir,
    output wire [31:0] r0,
    output wire [31:0] r1,
    output wire [31:0] r2,
    output wire [31:0] r3
);

endmodule
