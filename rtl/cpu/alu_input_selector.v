module alu_input_selector (
    input  wire        alu_two_args,
    input  wire [31:0] tos,
    input  wire [31:0] nos,
    input  wire [7:0]  byte2,

    output wire [31:0] alu_in1,
    output wire [31:0] alu_in2
);

    assign alu_in1 = alu_two_args ? nos : tos;
    assign alu_in2 = alu_two_args ? tos : byte2[7:5];

endmodule
