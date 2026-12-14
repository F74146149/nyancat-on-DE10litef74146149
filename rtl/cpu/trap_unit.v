module trap_unit (
    input  wire        clock,
    input  wire        reset,
    input  wire [3:0]  sysreg_op,
    input  wire        commit,
    input  wire        goto_trap,
    input  wire        goto_irq,
    input  wire [1:0]  trap_src,
    input  wire [31:0] pc,
    input  wire [31:0] tos,
    input  wire [7:0]  byte2,
    input  wire [7:0]  run_cause,
    input  wire [7:0]  exec_cause,

    output wire [31:0] epc,
    output wire [31:0] cause,
    output wire [31:0] status,
    output wire        ie,
    output wire        in_trap,
    output wire [31:0] trap_entrypoint
);

endmodule
