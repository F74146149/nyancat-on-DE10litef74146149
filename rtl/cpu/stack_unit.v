module stack_unit (
    input  wire        clock,
    input  wire        reset,
    input  wire [1:0]  required_stack_cache_count,
    input  wire [3:0]  stack_op,
    input  wire [31:0] new_tos,
    input  wire [31:0] new_sp,
    input  wire        stack_cache_load,
    input  wire        nth_writeback,
    input  wire        commit,
    input  wire [31:0] readback,
    input  wire [31:0] address,
    input  wire [31:0] write_data,
    input  wire        write_enable,

    output wire [31:0] sp,
    output wire [31:0] tos,
    output wire [31:0] nos,
    output wire [1:0]  stack_cache_refill_count,
    output wire [1:0]  stack_cache_writeback_count,
    output wire        stack_cache_slot,
    output wire [31:0] forwarded_readback
);

endmodule
