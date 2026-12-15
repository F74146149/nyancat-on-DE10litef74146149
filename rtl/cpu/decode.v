module decode (
    input  wire [31:0] inst,
    input  wire [1:0]  inst_nth_rd,
    input  wire [1:0]  inst_nth_wr,

    output reg         inst_undefined,
    output reg         inst_halt,
    output reg         inst_trap,
    output reg  [7:0]  loop_init,
    output reg  [1:0]  required_stack_cache_count,
    output reg  [2:0]  inst_rd_per_loop,
    output reg  [2:0]  inst_wr_per_loop,
    output reg  [3:0]  stack_op,
    output reg  [4:0]  address_select,
    output reg  [3:0]  write_data_select,
    output reg  [4:0]  result_select,
    output reg  [31:0] result_const,
    output reg  [2:0]  pc_select,
    output reg  [3:0]  sysreg_op,
    output reg  [2:0]  run_check,
    output reg  [4:0]  exec_check,
    output reg         alu_two_args,
    output wire [7:0]  opcode,
    output wire [7:0]  byte2,
    output wire [15:0] imm16,
    output reg  [2:0]  new_sp_select,
    output reg  [1:0]  alloc_size_select
);

    assign opcode = inst [31:24];
    assign byte2  = inst [23:16]; 
    assign imm16  = inst [15:0];

    always @(*) begin
        inst_undefined = 0;
        inst_halt = 0;
        inst_trap = 0;
        loop_init = 0;
        pc_select = 0;
        required_stack_cache_count = 0;
        stack_op = 0;
        alu_two_args = 0;
        inst_rd_per_loop = 0 ;
        inst_wr_per_loop = 0 ;
        address_select = 0 ;
        write_data_select = 0 ;
        result_select = 0 ;
        result_const = 0 ;
        sysreg_op = 0 ;
        run_check = 0 ;
        exec_check = 0 ;
        new_sp_select = 0 ;
        alloc_size_select = 0 ;

        // [opt]
        if (opcode == 8'b00000110 || opcode == 8'b00000111 
           || opcode == 8'b10001100 || opcode == 8'b10001101 || opcode == 8'b10001110
           || opcode == 8'b01000111 || opcode == 8'b01001000 
           || opcode == 8'b01010000 || opcode == 8'b01010001 || opcode == 8'b01010011 || opcode == 8'b01010100
           || opcode == 8'b01100000 || opcode == 8'b01100001
           )  inst_undefined = 1; 
           
        // reserved
        if ((opcode >= 8'b00101100 && opcode <= 8'b00111111) 
           || (opcode == 8'b01001001)
           || (opcode >= 8'b01001010 && opcode <= 8'b01001111)
           || (opcode == 8'b01111111)
           || (opcode >= 8'b11000000 )
        )  inst_undefined = 1; 

        // hole
        if ((opcode >= 8'b00001000 && opcode <= 8'b00001111)
           || (opcode >= 8'b00011011 && opcode <= 8'b00011111)
           || (opcode >= 8'b01011000 && opcode <= 8'b01011111)
           || (opcode >= 8'b01101011 && opcode <= 8'b01101111)
           || (opcode >= 8'b10000010 && opcode <= 8'b10001000)
           || (opcode >= 8'b10010011 && opcode <= 8'b10100101)
           || (opcode >= 8'b10101010 && opcode <= 8'b10110010)
           || (opcode >= 8'b10110111 && opcode <= 8'b10111111)
           || (opcode == 8'b10001010)
        )  inst_undefined = 1; 


        case (opcode)
            // nop
            8'h00: ;
            // halt
            8'h01: inst_halt = 1;
            // wrreg
            8'h05: begin
                required_stack_cache_count = 1;
                run_check = 2;
                sysreg_op = byte2[7:4];

                if (byte2[7:4] == 0) begin
                    stack_op = 8;
                    new_sp_select = 2;
                end else begin
                    stack_op = 2;
                    new_sp_select = 0;
                end
            end
            // pushi
            8'h10: begin
                stack_op = 1;
                result_select = 5;
                result_const = {{16{imm16[15]}}, imm16} << 3;
            end
            // pushraw
            8'h11: begin
                stack_op = 1;
                result_select = 5;
                result_const = imm16;
            end
            // pushspecial
            8'h12: begin
                stack_op = 1;
                result_select = 5;
                result_const = {{21{1'b0}}, byte2, 3'b110};
            end
            // pushcode
            8'h13: begin
                stack_op = 1;
                result_select = 5;
                result_const = {{13{1'b0}}, imm16, 3'b101};
            end
            // dup
            8'h14: begin
                required_stack_cache_count = 1;
                stack_op = 1;
                result_select = 1;
            end
            // drop
            8'h15: begin
                stack_op = 2;
            end
            // swap
            8'h16: begin
                required_stack_cache_count = 2;
                stack_op = 6;
                result_select = 2;
            end
            // over
            8'h17: begin
                required_stack_cache_count = 2;
                stack_op = 1;
                result_select = 2;
            end
            // rot
            8'h18: begin
                required_stack_cache_count = 2;
                inst_rd_per_loop = 1;
                inst_wr_per_loop = 1;
                address_select = 0;
                write_data_select = 1;
                stack_op = 6;
                result_select = 3;
            end
            // pick 
            8'h19: begin
                inst_rd_per_loop = 1;
                address_select = 1;
                stack_op = 1;
                result_select = 3;
            end
            // pushptr
            8'h1a: begin
                stack_op = 1;
                result_select = 5;
                result_const = {{16{1'b0}}, imm16[15:3], inst[23:21]};
            end
            // radd rsub rand ror rxor rshl rshr rsar req rult rslt
            8'h20,8'h21,8'h22,8'h23,8'h24,8'h26,8'h27,8'h28,8'h29,8'h2a,8'h2b: begin
                required_stack_cache_count = 2;
                stack_op = 5;
                alu_two_args = 1;
            end
            // rnot
            8'h25: begin
                required_stack_cache_count = 1;
                stack_op = 4;
            end
            // jmp
            8'h40: pc_select = 1;
            // ldlocal
            8'h73: begin
                inst_rd_per_loop = 1;
                address_select = 11;
                stack_op = 1;
                result_select = 3;
            end
            // stlocal
            8'h74: begin
                required_stack_cache_count = 1;
                inst_wr_per_loop = 1;
                address_select = 11;
                write_data_select = 0;
                stack_op = 2;
            end
            
            
        endcase
    end

endmodule
