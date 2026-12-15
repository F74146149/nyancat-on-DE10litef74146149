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

    output reg  [31:0] new_tos
);

    always @(*) begin
        case(result_select)
            0: new_tos = alu_out;
            1: new_tos = tos;
            2: new_tos = nos;
            3: new_tos = r0;
            4: new_tos = r1;
            5: new_tos = result_const;
            6: new_tos = r0 << 3;
            7: new_tos = r0[15:0]<<3;
            8: new_tos = r0[31:24]<<3;
            9: new_tos = hp | 3'b001;
            10: new_tos = hp | 3'b010;
            11: new_tos = hp | 3'b011;


            16: new_tos = sp;
            17: new_tos = fp;
            18: new_tos = hp;
            19: new_tos = hl;
            20: new_tos = env;
            21: new_tos = 0; // tvec
            22: new_tos = epc;
            23: new_tos = cause;
            24: new_tos = gb;
            25: new_tos = status[1:0];

            default: new_tos = 0;
        endcase
    end

endmodule
