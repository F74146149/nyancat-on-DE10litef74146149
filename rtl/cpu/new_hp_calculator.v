module new_hp_calculator (
    input  wire [1:0]  alloc_size_select,
    input  wire [31:0] hp,
    input  wire [31:0] tos,
    input  wire [7:0]  byte2,
    input  wire [15:0] imm16,

    output wire [31:0] new_hp
);

endmodule
