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
    output reg  [7:0]  run_cause,
    output reg  [7:0]  exec_cause
);
    wire tos_is_fixnum  = tos[2:0] == 3'b000;
    wire tos_is_code    = tos[2:0] == 3'b101;
    wire tos_is_cons    = tos[2:0] == 3'b001;
    wire tos_is_object  = tos[2:0] == 3'b010;
    wire tos_is_closure = tos[2:0] == 3'b011;
    wire nos_is_fixnum  = nos[2:0] == 3'b000;

    always @(*) begin
        run_cause = 0;
        exec_cause = 0;
        // Run check
        case (run_check)
            1: if (byte2[7:4] >= 4'b1010) run_cause = 6;
            2: if (byte2[7:4] >= 4'b1010 || byte2[7:4] == 4'b0101) run_cause = 6;
            3: if (fp == 0) run_cause = 8;
            4: if (imm16[1:0] != 0) run_cause = 7;
            5: if (new_hp > hl) run_cause = 5;
            6: if (env[2:0] != 3'b010) run_cause = 1;
            default: ;
        endcase


        // Execute check
        case (exec_check)
            1: if (!tos_is_fixnum || !nos_is_fixnum) exec_cause = 1;
               else if (alu_overflow) exec_cause = 2;
            2: if (!tos_is_fixnum || !nos_is_fixnum) exec_cause = 1;
            3: if (!tos_is_fixnum) exec_cause = 1;
               else if (alu_overflow) exec_cause = 2;
            4: if (alu_overflow) exec_cause = 2;
            5: if (!tos_is_fixnum) exec_cause = 1;
            6: if (!tos_is_code) exec_cause = 1;
            7: if (!tos_is_cons 
                   && !tos_is_closure 
                   && !tos_is_object) exec_cause = 1;
            8: if (tos[1:0] != 0) exec_cause = 7;
            9: if (nos[1:0] != 0) exec_cause = 7;
            10: if (byte2 >= r0) exec_cause = 4;
            11: if (!tos_is_fixnum) exec_cause = 1;
                else if (tos >> 3 >= r0) exec_cause = 4;

            default: ;
        endcase
    end

    assign run_fault = run_cause != 0;
    assign exec_fault = exec_cause != 0;


endmodule
