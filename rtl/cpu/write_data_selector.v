module write_data_selector (
    input  wire [3:0]  write_data_select,
    input  wire [1:0]  bus_select,
    input  wire        stack_cache_slot,
    input  wire [31:0] tos,
    input  wire [31:0] nos,
    input  wire [31:0] fp,
    input  wire [31:0] env,
    input  wire [31:0] pc,
    input  wire [7:0]  byte2,
    input  wire [15:0] imm16,

    output wire [31:0] write_data
);

endmodule
