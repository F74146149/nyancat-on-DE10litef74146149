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
    localparam [3:0]
        S_RESET      = 4'd0,
        S_START      = 4'd1,
        S_IRQ        = 4'd2,
        S_FETCH      = 4'd3,
        S_FETCH_WAIT = 4'd4,
        S_DECODE     = 4'd5,
        S_RUN        = 4'd6,
        S_MEM_REQ_R  = 4'd7,
        S_MEM_WAIT_R = 4'd8,
        S_EXECUTE    = 4'd9,
        S_MEM_REQ_W  = 4'd10,
        S_TRAP       = 4'd11,
        S_JUMP       = 4'd12,
        S_HALT       = 4'd13;



    assign rd_cnt_init = stack_cache_refill_count + inst_rd_per_loop;
    assign rd_cnt_loop = inst_rd_per_loop;
    assign wr_cnt_init = stack_cache_writeback_count + inst_wr_per_loop;
    assign wr_cnt_loop = inst_wr_per_loop;


    assign commit = inst_commit;
    assign goto_trap = state == S_TRAP;
    assign goto_irq = state == S_IRQ;
    assign pc_write_enable = inst_commit || (state == S_TRAP && !in_trap) || state == S_IRQ;

    wire read_stack_unit = (state == S_MEM_REQ_R || state == S_MEM_WAIT_R) ? read_need_ram > inst_rd_per_loop : 0;
    wire write_stack_unit = (state == S_MEM_REQ_W) ? write_need_ram > inst_wr_per_loop : 0;

    assign inst_nth_rd = inst_rd_per_loop - read_need_ram;
    assign inst_nth_wr = inst_wr_per_loop - write_need_ram;
    wire [2:0] nth_writeback_result = write_need_ram - inst_wr_per_loop ;
    assign nth_writeback = nth_writeback_result[1];


    assign stack_cache_load = rd_data_load && read_stack_unit;
    assign reg_load = rd_data_load && !read_stack_unit;
    assign bus_select = (state == S_FETCH || state == S_FETCH_WAIT) ? 0 :
                        (state == S_MEM_REQ_R || state == S_MEM_WAIT_R) ? (read_stack_unit ? 1 : 2) :
                        (state == S_MEM_REQ_W) ? write_stack_unit ? 1 : 2 :
                        0;
endmodule
