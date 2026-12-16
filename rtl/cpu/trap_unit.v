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

    output reg  [31:0] epc,
    output reg  [31:0] cause,
    output wire [31:0] status,
    output reg         ie,
    output reg         in_trap,
    output wire [31:0] trap_entrypoint
);

    reg [7:0] new_cause;
    always @(*) begin
        new_cause=0;
        if (goto_irq) new_cause =16;
        else if (trap_src == 0) new_cause =9;
        else if (trap_src == 1) new_cause =run_cause;
        else if (trap_src == 2) new_cause =byte2;
        else if (trap_src == 3) new_cause =exec_cause;
    end


    assign trap_entrypoint = new_cause * 4;

    always @(posedge clock) begin
        if (reset) begin
            in_trap <= 0;
            ie <= 0;
        end else if (goto_irq) begin
            epc <= pc;
            in_trap <= 1;
            cause <= 16;
        end else if (goto_trap && !in_trap && trap_src != 2) begin
            in_trap <= 1;
            cause <= new_cause;
            epc <= pc;
        end else if (goto_trap && !in_trap && trap_src == 2) begin
            in_trap <= 1;
            epc <= pc + 4;
            cause <= byte2;
        end else if (goto_trap && in_trap) begin
            cause <= new_cause;
        end else if (commit && sysreg_op == 6) begin
            epc <= tos;
        end else if (commit && sysreg_op == 7) begin
            cause <= tos;
        end else if (commit && sysreg_op == 9) begin
            ie <= tos[0];
        end else if (commit && sysreg_op == 14) begin
            in_trap <= 0;
        end
    end

    assign status = {{30{1'b0}}, in_trap, ie};


endmodule
