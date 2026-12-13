module fsm (
    input  wire clock,
    input  wire reset,
    input  wire irq_pending,
    input  wire ie,
    input  wire in_trap,
    input  wire mem_ready,
    input  wire inst_invalid,
    input  wire need_mem,

    output reg  halted
);


    localparam [3:0]
        S_RESET      = 4'd0,
        S_START      = 4'd1,                  
        S_IRQ        = 4'd2,                    
        S_FETCH      = 4'd3,
        S_FETCH_WAIT = 4'd4,             
        S_DECODE     = 4'd5,                 
        S_RUN        = 4'd6,                    
        S_EXECUTE    = 4'd7,               
        S_MEM_REQ    = 4'd8,
        S_MEM_WAIT   = 4'd9,
        S_WRITEBACK  = 4'd10,              
        S_TRAP       = 4'd11,                 
        S_JUMP       = 4'd12,                   
        S_HALT       = 4'd13;         

    reg [3:0] state, next_state;
    reg [3:0] mem_n, mem_n_next;  



    // Reset
    always @(posedge clock) begin
        if (reset) begin
            state <= S_RESET;
            mem_n <= 4'd0;
        end else begin
            state <= next_state;
            mem_n <= mem_n_next;
        end
    end


    // FSM
    always @(*) begin
        next_state = state;
        mem_n_next = mem_n;

        case (state)
            S_RESET:      next_state = S_START;

            S_START:      next_state = (irq_pending && ie && !in_trap)
                                       ? S_IRQ : S_FETCH;

            S_IRQ:        next_state = S_JUMP;

            S_FETCH:      next_state = S_FETCH_WAIT;

            S_FETCH_WAIT: if (mem_ready) next_state = S_DECODE;

            S_DECODE:     next_state = S_RUN;

            S_RUN:        next_state = inst_invalid ? S_TRAP : S_EXECUTE;

            S_EXECUTE: begin
                if (need_mem) begin
                    next_state = S_MEM_REQ;
                    mem_n_next = 4'd1;   // TODO: Arg count depends on inst
                end else begin
                    next_state = S_WRITEBACK;
                end
            end

            S_MEM_REQ:    next_state = S_MEM_WAIT;

            S_MEM_WAIT: if (mem_ready) begin
                if (mem_n == 4'd1) begin
                    next_state = S_WRITEBACK;
                end else begin
                    next_state = S_MEM_REQ;
                    mem_n_next = mem_n - 4'd1;
                end
            end

            S_WRITEBACK:  next_state = S_JUMP;

            S_TRAP:       next_state = in_trap ? S_HALT : S_JUMP;

            S_JUMP:       next_state = S_START;

            S_HALT:       next_state = S_HALT;

            default:      next_state = S_HALT;   
        endcase
    end

    // Output
    always @(*) begin
        halted = (state == S_HALT);
    end
 
 
endmodule          
