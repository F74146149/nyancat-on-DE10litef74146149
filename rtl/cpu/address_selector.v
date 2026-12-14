module address_selector (
    input  wire [4:0]  address_select,
    input  wire [1:0]  bus_select,
    input  wire        stack_cache_slot,
    input  wire [31:0] pc,
    input  wire [31:0] sp,
    input  wire [31:0] fp,
    input  wire [31:0] hp,
    input  wire [31:0] gb,
    input  wire [31:0] env,
    input  wire [31:0] tos,
    input  wire [31:0] nos,
    input  wire [31:0] r0,
    input  wire [7:0]  loop_n,
    input  wire [7:0]  byte2,
    input  wire [15:0] imm16,

    output wire [31:0] address
);

endmodule
