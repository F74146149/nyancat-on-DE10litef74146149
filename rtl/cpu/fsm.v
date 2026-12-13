module fsm (
    input  wire       clock,
    input  wire       reset,             // 同步、高態有效

    // 中斷與系統暫存器 
    input  wire       irq_pending,     // vblank 待處理
    input  wire       ie,
    input  wire       in_trap,

    // 匯流排 
    input  wire       wait_request,    // 核心階段接 0
    output wire       mem_rd,          // 讀取請求（取指令和讀取迴圈共用）
    output wire       mem_wr,          // 寫入請求
    output wire       mem_ready,       // 這一拍讀回資料有效

    // 解碼器 只看 IR 的組合邏輯
    input  wire       inst_undefined,  // 不認得的 opcode、沒實作的 [opt]
    input  wire       inst_halt,
    input  wire       inst_trap,
    input  wire [2:0] rd_cnt_init,     // 第一圈讀幾次
    input  wire [2:0] rd_cnt_loop,     // 第二圈以後每圈讀幾次
    input  wire [2:0] wr_cnt_init,     // 第一圈寫幾次
    input  wire [2:0] wr_cnt_loop,     // 第二圈以後每圈寫幾次
    input  wire [7:0] loop_init,       // 第一圈之後還要幾圈；非迴圈指令給 0

    // datapath 的錯誤判斷 
    input  wire       type_error,      // RUN：只看 TOS 或暫存器就知道的
    input  wire       heap_full,       // RUN：HP + 大小 > HL
    input  wire       runtime_fault,   // EXECUTE：要讀完或算完才知道的

    // 給 datapath 
    output reg  [3:0] state,
    output reg  [2:0] read_need_ram,   // 這一圈還要讀幾次
    output reg  [2:0] write_need_ram,  // 這一圈還要寫幾次
    output reg  [7:0] loop_n,          // 還剩幾圈
    output reg        iter_first,      // 這條指令的第一圈
    output reg        first_visit,     // 這一圈第一次進 RUN／EXECUTE
    output wire       ir_load,         // 這一拍把讀回資料存進 IR
    output wire       rd_data_load,    // 這一拍把讀回資料存起來
    output wire       iter_commit,     // 這一圈讀寫都做完（每圈剛好一拍）
    output wire       inst_commit,     // 整條指令做完（每條指令剛好一拍）
    output reg  [1:0] trap_src,        // 從哪裡進 TRAP，見 TS_*
    output wire       irq_ack,         // 已接受中斷（I3）
    output wire       halted           // 已停機（I4）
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

    localparam [1:0]
        TS_UNIMPL     = 2'd0,   // DECODE
        TS_RUN_FAULT  = 2'd1,   // RUN：type_error、HEAP_FULL
        TS_TRAP_INST  = 2'd2,   // RUN：trap 指令（EPC = PC + 4，CAUSE = %a）
        TS_EXEC_FAULT = 2'd3;   // EXECUTE

    reg [3:0] state_n;

    wire rd_nz   = (read_need_ram  != 3'd0);
    wire wr_nz   = (write_need_ram != 3'd0);
    wire loop_nz = (loop_n != 8'd0);

    wire irq_take = irq_pending & ie & ~in_trap;

    // 錯誤只在「第一圈、第一次進這個 state」時檢查。
    // 第二次進來時已經讀寫過，makeenv 第二圈以後更是已經寫進記憶體。
    wire chk_en = iter_first & first_visit;

    // 只有送過讀取請求才會進 WAIT state，而且一直留到 mem_ready，
    // 所以「在 WAIT state」就等於「前面送過讀取請求、還沒拿到資料」。
    wire in_rd_wait = (state == S_FETCH_WAIT) | (state == S_MEM_WAIT_R);
    assign mem_ready = in_rd_wait & ~wait_request;

    // 下一個 state 
    always @(*) begin
        state_n = state;
        case (state)
            S_RESET:      state_n = S_START;

            S_START:      state_n = irq_take ? S_IRQ : S_FETCH;

            S_IRQ:        state_n = S_JUMP;

            S_FETCH:      state_n = S_FETCH_WAIT;

            S_FETCH_WAIT: if (mem_ready) state_n = S_DECODE;

            S_DECODE:     state_n = inst_undefined ? S_TRAP : S_RUN;

            S_RUN: begin
                if (chk_en & inst_halt)
                    state_n = S_HALT;
                else if (chk_en & (type_error | heap_full | inst_trap))
                    state_n = S_TRAP;
                else if (rd_nz)
                    state_n = S_MEM_REQ_R;
                else
                    state_n = S_EXECUTE;
            end

            S_MEM_REQ_R:  state_n = rd_nz ? S_MEM_WAIT_R : S_RUN;

            S_MEM_WAIT_R: if (mem_ready) state_n = S_MEM_REQ_R;

            S_EXECUTE: begin
                if (chk_en & runtime_fault)
                    state_n = S_TRAP;
                else if (wr_nz)
                    state_n = S_MEM_REQ_W;
                else if (loop_nz)
                    state_n = S_RUN;
                else
                    state_n = S_JUMP;
            end

            S_MEM_REQ_W:  state_n = wr_nz ? S_MEM_REQ_W : S_EXECUTE;

            S_TRAP:       state_n = in_trap ? S_HALT : S_JUMP;

            S_JUMP:       state_n = S_START;

            S_HALT:       state_n = S_HALT;

            default:      state_n = S_HALT;   
        endcase
    end

    // 會改到計數器和旗標的幾條轉移 
    wire in_decode  = (state == S_DECODE);
    wire run_to_rd  = (state == S_RUN)     & (state_n == S_MEM_REQ_R);
    wire run_to_ex  = (state == S_RUN)     & (state_n == S_EXECUTE);
    wire ex_to_wr   = (state == S_EXECUTE) & (state_n == S_MEM_REQ_W);
    wire ex_to_run  = (state == S_EXECUTE) & (state_n == S_RUN);
    wire ex_to_jump = (state == S_EXECUTE) & (state_n == S_JUMP);

    // 匯流排請求線：次數是 0 的那一拍不送 
    assign mem_rd = (state == S_FETCH) | ((state == S_MEM_REQ_R) & rd_nz);
    assign mem_wr = (state == S_MEM_REQ_W) & wr_nz;

    // 給 datapath 的 strobe 
    assign ir_load      = (state == S_FETCH_WAIT) & mem_ready;
    assign rd_data_load = (state == S_MEM_WAIT_R) & mem_ready;
    assign iter_commit  = ex_to_run | ex_to_jump;
    assign inst_commit  = ex_to_jump;
    assign irq_ack      = (state == S_IRQ);
    assign halted       = (state == S_HALT);

    // state 暫存器 
    always @(posedge clock) begin
        if (reset) state <= S_RESET;
        else     state <= state_n;
    end

    // 讀取次數：DECODE 載入第一圈，回 RUN 跑下一圈時重新載入，
    // 等到 mem_ready 的那一拍減 1 
    always @(posedge clock) begin
        if (reset)               read_need_ram <= 3'd0;
        else if (in_decode)    read_need_ram <= rd_cnt_init;
        else if (ex_to_run)    read_need_ram <= rd_cnt_loop;
        else if (rd_data_load) read_need_ram <= read_need_ram - 3'd1;
    end

    // 寫入次數：這一圈讀完、RUN 要去 EXECUTE 時載入，
    // 送出寫入的那一拍減 1 
    always @(posedge clock) begin
        if (reset)            write_need_ram <= 3'd0;
        else if (run_to_ex) write_need_ram <= iter_first ? wr_cnt_init : wr_cnt_loop;
        else if (mem_wr)    write_need_ram <= write_need_ram - 3'd1;
    end

    // 圈數：每條指令在 DECODE 都重新載入，EXECUTE 回 RUN 時減 1 
    always @(posedge clock) begin
        if (reset)            loop_n <= 8'd0;
        else if (in_decode) loop_n <= loop_init;
        else if (ex_to_run) loop_n <= loop_n - 8'd1;
    end

    // 第一圈旗標 
    always @(posedge clock) begin
        if (reset)            iter_first <= 1'b0;
        else if (in_decode) iter_first <= 1'b1;
        else if (ex_to_run) iter_first <= 1'b0;
    end

    // 第一次進 RUN／EXECUTE 的旗標 
    always @(posedge clock) begin
        if (reset)
            first_visit <= 1'b0;
        else if (in_decode | run_to_ex | ex_to_run)
            first_visit <= 1'b1;
        else if (run_to_rd | ex_to_wr)
            first_visit <= 1'b0;
    end

    // 記住從哪裡進 TRAP 
    always @(posedge clock) begin
        if (reset)
            trap_src <= TS_UNIMPL;
        else if (state_n == S_TRAP) begin
            case (state)
                S_DECODE:  trap_src <= TS_UNIMPL;
                S_RUN:     trap_src <= (type_error | heap_full) ? TS_RUN_FAULT
                                                                : TS_TRAP_INST;
                S_EXECUTE: trap_src <= TS_EXEC_FAULT;
                default:   trap_src <= trap_src;
            endcase
        end
    end

endmodule

