module control_unit (
    input  wire [3:0]  state,
    input  wire [2:0]  read_need_ram,
    input  wire [2:0]  write_need_ram,
    input  wire        rd_data_load,
    input  wire        inst_commit,
    input  wire [2:0]  inst_rd_per_loop,
    input  wire [2:0]  inst_wr_per_loop,
    input  wire [1:0]  stack_cache_refill_count,
    input  wire [1:0]  stack_cache_writeback_count,
    input  wire        in_trap,

    output wire [2:0]  rd_cnt_init,
    output wire [2:0]  rd_cnt_loop,
    output wire [2:0]  wr_cnt_init,
    output wire [2:0]  wr_cnt_loop,
    output wire [1:0]  inst_nth_rd,
    output wire [1:0]  inst_nth_wr,
    output wire [1:0]  bus_select,
    output wire        stack_cache_load,
    output wire        reg_load,
    output wire        commit,
    output wire        pc_write_enable,
    output wire        goto_trap,
    output wire        goto_irq,
    output wire        nth_writeback
);

endmodule
