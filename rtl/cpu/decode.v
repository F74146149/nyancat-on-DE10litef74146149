module decode (
    input  wire [31:0] inst,
    input  wire [1:0]  inst_nth_rd,
    input  wire [1:0]  inst_nth_wr,

    output wire        inst_undefined,
    output wire        inst_halt,
    output wire        inst_trap,
    output wire [7:0]  loop_init,
    output wire [1:0]  required_stack_cache_count,
    output wire [2:0]  inst_rd_per_loop,
    output wire [2:0]  inst_wr_per_loop,
    output wire [3:0]  stack_op,
    output wire [4:0]  address_select,
    output wire [3:0]  write_data_select,
    output wire [4:0]  result_select,
    output wire [31:0] result_const,
    output wire [2:0]  pc_select,
    output wire [3:0]  sysreg_op,
    output wire [2:0]  run_check,
    output wire [4:0]  exec_check,
    output wire        alu_two_args,
    output wire [7:0]  opcode,
    output wire [7:0]  byte2,
    output wire [15:0] imm16,
    output wire [2:0]  new_sp_select,
    output wire [1:0]  alloc_size_select
);

endmodule
