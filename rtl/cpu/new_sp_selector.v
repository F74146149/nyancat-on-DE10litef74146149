module new_sp_selector (
    input  wire [2:0]  new_sp_select,
    input  wire [31:0] sp,
    input  wire [31:0] fp,
    input  wire [31:0] tos,
    input  wire [31:0] r3,
    input  wire [7:0]  byte2,

    output wire [31:0] new_sp
);

endmodule
