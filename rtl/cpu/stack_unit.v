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

    output reg  [31:0] sp,
    output reg  [31:0] tos,
    output reg  [31:0] nos,
    output wire [1:0]  stack_cache_refill_count,
    output reg  [1:0]  stack_cache_writeback_count,
    output reg         stack_cache_slot,
    output wire [31:0] forwarded_readback
);
    reg [1:0] cached;



    // 算「要補幾次」
    assign stack_cache_refill_count = required_stack_cache_count > cached ?
                                      required_stack_cache_count - cached : 0 ;


    // 寫回，如果需要
    always @(*) begin
        if (stack_cache_refill_count == 0)
            case (stack_op)
                1: stack_cache_slot = 1;
                7: stack_cache_slot = nth_writeback;
                8: stack_cache_slot = 1;
                default: stack_cache_slot = 0;
            endcase
        else begin
            stack_cache_slot = cached[0];
        end

        case (stack_op)
            1: stack_cache_writeback_count = cached == 2?1:0;
            8: stack_cache_writeback_count = cached == 2?1:0;
            7: stack_cache_writeback_count = cached;
            default: stack_cache_writeback_count = 0;
        endcase
    end


    // 比對位址
    wire matched_tos = cached >= 1 && address == sp - 4;
    wire matched_nos = cached == 2 && address == sp - 8;
    /// 讀
    assign forwarded_readback = matched_tos ? tos : matched_nos ? nos : readback;



    always @(posedge clock) begin
        // 重置
        if (reset) begin 
            sp <= 32'h00010000;
            cached <= 2'd0;
        end else if (stack_cache_load == 1) begin
            // 資料補回來
            if (cached == 1) nos <= readback;
            else if (cached == 0) tos <= readback;
            cached <= cached + 1;
        end else if (write_enable) begin
            // 比對位置：寫
            if (matched_tos) tos <= write_data;
            else if (matched_nos) nos <= write_data;
        end else if (commit) begin
            case (stack_op)
                0: ;
                1: begin 
                    sp <= sp +4; 
                    tos <= new_tos; 
                    if (cached >= 1) nos <= tos;
                    if (cached == 0) cached <= 1; else cached <= 2;
                end
                2: begin 
                    sp <= sp -4; 
                    if (cached == 2) tos <= nos; 
                    if (cached == 2) cached <= 1; else cached <= 0;
                end
                3: begin
                    sp <= sp -8;
                    cached <=0;
                end
                4: begin
                    tos <= new_tos;
                end
                5: begin
                    sp <= sp -4;
                    tos <= new_tos;
                    cached <= 1;
                end
                6: begin
                    tos <= new_tos;
                    nos <= tos;
                    cached <= 2;
                end
                7: begin
                    sp <= new_sp;
                    cached <= 0;
                end
                8: begin
                    sp <= new_sp;
                    cached <= 0;
                end
                9: begin
                    sp <= new_sp;
                    tos <= new_tos;
                    cached <= 1;
                end
                default: ;
            endcase
        end
    end




endmodule
