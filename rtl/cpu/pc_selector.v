module pc_selector (
    input  wire [2:0]  pc_select,
    input  wire        goto_trap,
    input  wire        goto_irq,
    input  wire [31:0] pc,
    input  wire [15:0] imm16,
    input  wire [31:0] tos,
    input  wire [31:0] r0,
    input  wire [31:0] r2,
    input  wire [31:0] epc,
    input  wire [31:0] trap_entrypoint,

    output wire [31:0] new_pc
);

endmodule
