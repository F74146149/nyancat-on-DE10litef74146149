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

    output reg [31:0] new_pc
);

    always @(*) begin
        if (goto_irq || goto_trap) new_pc = trap_entrypoint;
        else case(pc_select)
            0: new_pc = pc + 4;
            1: new_pc = imm16;
            2: new_pc = (tos == 32'h6) ? imm16 : pc + 4;
            3: new_pc = (tos != 32'h6) ? imm16 : pc + 4;
            4: new_pc = tos;
            5: new_pc = r2;
            6: new_pc = r0;
            7: new_pc = epc;
            default: ;
        endcase
    end

endmodule
