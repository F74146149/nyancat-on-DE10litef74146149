module new_sp_selector (
    input  wire [2:0]  new_sp_select,
    input  wire [31:0] sp,
    input  wire [31:0] fp,
    input  wire [31:0] tos,
    input  wire [31:0] r3,
    input  wire [7:0]  byte2,

    output reg  [31:0] new_sp
);
    always @(*) begin
        case (new_sp_select)
            0: new_sp = sp+16; 
            1: new_sp = sp + 12;
            2: new_sp = tos;
            3: new_sp = fp + 16 + 4 * byte2;
            4: new_sp = fp - 4 * r3 + 4;
            default: new_sp = 0;
        endcase
    end
endmodule
