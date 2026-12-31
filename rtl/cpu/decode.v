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
           || opcode == 8'b10001101 || opcode == 8'b10001110
           || opcode == 8'b01000111 || opcode == 8'b01001000 
           || opcode == 8'b01010000 || opcode == 8'b01010001 || opcode == 8'b01010011 || opcode == 8'b01010100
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
            // trap
            8'h02: inst_trap = 1;
            // iret
            8'h03: begin sysreg_op = 14; pc_select = 7; end 
            // rdreg
            8'h04: begin
                stack_op = 1;
                run_check = 1;
                result_select = 16 + byte2[7:4];
            end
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
            // jmp_star
            8'h41: begin
                pc_select = 4;
                stack_op = 2;
                required_stack_cache_count = 1;
            end
            // brnil
            8'h42: begin
                pc_select = 2;
                stack_op = 2;
                required_stack_cache_count = 1;
            end
            // br_true
            8'h43: begin
                pc_select = 3;
                stack_op = 2;
                required_stack_cache_count = 1;
            end
            // call 
            8'h44: begin
                inst_wr_per_loop = 4;
                stack_op = 7;
                sysreg_op = 10;
                pc_select = 1;
                case (inst_nth_wr) 
                    0: begin address_select = 3; write_data_select = 2; end
                    1: begin address_select = 4; write_data_select = 3; end
                    2: begin address_select = 5; write_data_select = 4; end
                    3: begin address_select = 6; write_data_select = 5; end
                endcase
            end
            // callc 
            8'h45: begin
                required_stack_cache_count =1;
                inst_rd_per_loop =2;
                inst_wr_per_loop =4;
                stack_op =8;
                new_sp_select =1;
                pc_select =6;
                sysreg_op =11;
                exec_check =19;
                case (inst_nth_rd)
                    0: address_select =21;
                    1: address_select =22;
                    2: begin
                         address_select = 2 + inst_nth_wr;
                         write_data_select = 2 +inst_nth_wr;
                       end
                    default: ;
                endcase
            end
            // ret 
            8'h46: begin
                required_stack_cache_count = 1;
                inst_rd_per_loop = 4;
                run_check = 3;
                stack_op = 9;
                result_select = 1;
                new_sp_select = 4;
                sysreg_op = 12;
                pc_select = 5;
                case (inst_nth_rd)
                    0: address_select=7; 
                    1: address_select=8; 
                    2: address_select=9; 
                    3: address_select=10; 
                endcase
            end
            // load_32
            8'h52: begin
                required_stack_cache_count = 1;
                inst_rd_per_loop = 1;
                address_select = 17;
                stack_op = 4;
                result_select = 3;
                exec_check = 8;
            end
            // store_32
            8'h55: begin
                required_stack_cache_count = 2;
                inst_wr_per_loop = 1;
                address_select = 18;
                stack_op = 3;
                exec_check = 9;
            end
            // load_abs
            8'h56: begin
                inst_rd_per_loop = 1;
                address_select = 16;
                stack_op = 1;
                result_select = 3;
                run_check = 4;
            end
            // store_abs
            8'h57: begin
                required_stack_cache_count =1;
                inst_wr_per_loop = 1;
                address_select = 16;
                stack_op = 2;
                run_check = 4;
            end
            // cons 
            8'h60: begin
                required_stack_cache_count = 2;
                inst_wr_per_loop = 2;
                stack_op = 5;
                result_select =9;
                sysreg_op=13;
                run_check=5;
                address_select = inst_nth_wr?20:19;
                write_data_select = inst_nth_wr?0:1;
            end
            // car
            8'h61: begin
                address_select = 21;
                result_select = 3;
                exec_check = 12;
                required_stack_cache_count = 1;
                inst_rd_per_loop = 1;
                stack_op = 4;
            end
            // cdr
            8'h62: begin
                inst_rd_per_loop = 1;
                stack_op = 4;
                address_select = 22;
                result_select = 3;
                exec_check = 12;
                required_stack_cache_count = 1;
            end
            // rplaca
            8'h63: begin
                required_stack_cache_count = 2;
                inst_wr_per_loop = 1;
                stack_op = 2;
                address_select = 23;
                exec_check = 13;
            end
            // rplacd
            8'h64: begin
                required_stack_cache_count =2;
                inst_wr_per_loop =1 ;
                stack_op = 2;
                address_select = 24;
                exec_check = 13;
            end
            // alloc 
            8'h65: begin
                inst_wr_per_loop = 1;
                stack_op = 1;
                address_select = 19;
                write_data_select = 7;
                result_select = 10;
                sysreg_op = 13;
                run_check = 5;
                alloc_size_select = 1;
            end
            // allocv 
            8'h66: begin
                required_stack_cache_count = 1;
                inst_wr_per_loop = 1;
                stack_op = 4;
                address_select = 19;
                write_data_select = 8;
                result_select = 10;
                sysreg_op = 13;
                exec_check = 14;
                alloc_size_select =3;
            end
            // objref
            8'h67: begin
                required_stack_cache_count =2;
                inst_rd_per_loop =2;
                stack_op = 5;
                result_select =4;
                exec_check =15;
                address_select = inst_nth_rd?25:23;
            end
            // objset
            8'h68: begin
                required_stack_cache_count =2;
                inst_rd_per_loop=2;
                inst_wr_per_loop=1;
                stack_op=3;
                exec_check=16;
                address_select = inst_nth_rd == 2? 27: inst_nth_rd == 1? 26:0;
            end
            // objlen
            8'h69: begin
                inst_rd_per_loop = 1;
                stack_op = 4;
                required_stack_cache_count = 1;
                address_select = 21;
                result_select = 7;
                exec_check = 17;
            end
            // objtype
            8'h6a: begin
                inst_rd_per_loop = 1;
                stack_op = 4;
                required_stack_cache_count = 1;
                exec_check = 17;
                address_select = 21;
                result_select = 8;
            end
            // enter 
            8'h70: begin 
                stack_op = 7;
                new_sp_select = 3;
                write_data_select = 6;
                address_select = 12;
                if (byte2 != 0) begin
                    inst_wr_per_loop = 1;
                    loop_init = byte2 - 1;
                end
            end
            // ldarg
            8'h71: begin
                inst_rd_per_loop = 2;
                exec_check = 10;
                stack_op = 1;
                result_select = 4;
                if (inst_nth_rd == 0) address_select = 10;
                else if (inst_nth_rd == 1) address_select = 13;
            end
            // starg
            8'h72: begin
                required_stack_cache_count =1;
                inst_rd_per_loop = 1;
                inst_wr_per_loop = 1;
                stack_op = 2;
                exec_check = 10;
                if (inst_nth_rd == 0) address_select = 10;
                else if (inst_nth_rd == 1) address_select = 13;
            end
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
            // ldenv
            8'h75: begin
                inst_rd_per_loop = 1;
                stack_op = 1;
                address_select =28;
                result_select =3;
                run_check=6;
            end
            // stenv 
            8'h76: begin
                required_stack_cache_count = 1;
                inst_wr_per_loop = 1;
                stack_op = 2;
                address_select =28;
                run_check=6;
            end
            // makeenv
            8'h77: begin
                result_select = 10;
                sysreg_op =13;
                run_check =5;
                alloc_size_select =2;

                if (byte2==0) begin
                    address_select =19;
                    write_data_select =11;
                end else begin
                    if (inst_nth_rd==0) begin
                        address_select =29;
                    end else if (inst_nth_rd == 1) begin 
                        if (inst_nth_wr ==0) begin
                            address_select =30;write_data_select=10;
                        end else if (inst_nth_wr == 1) begin
                            address_select=19;write_data_select=11;
                        end
                    end
                end

                case (byte2)
                    0: begin 
                        inst_wr_per_loop =1;
                        stack_op =1;
                       end
                    1: begin
                        required_stack_cache_count =1;
                        inst_rd_per_loop=1;
                        inst_wr_per_loop=2;
                        stack_op=4;
                       end 
                    default: begin
                        loop_init = byte2 -1;
                        inst_rd_per_loop=1;
                        inst_wr_per_loop=2;
                        stack_op=9;
                        new_sp_select=5;
                    end
                endcase
            end
            // makeclosure
            8'h78: begin
                required_stack_cache_count = 1;
                inst_wr_per_loop = 2;
                stack_op =4;
                result_select =11;
                sysreg_op=13;
                exec_check=18;
                address_select = inst_nth_wr?20:19;
                write_data_select = inst_nth_wr?0:9;
            end
            // closureenv
            8'h79: begin
                inst_rd_per_loop = 1;
                stack_op = 4;
                required_stack_cache_count = 1;
                address_select = 22;
                result_select = 3;
                exec_check = 19;
            end
            // closurecode
            8'h7a: begin
                inst_rd_per_loop = 1;
                stack_op = 4;
                required_stack_cache_count = 1;
                address_select = 21;
                result_select =3;
                exec_check=19;
            end
            // ldglobal
            8'h7b: begin
                inst_rd_per_loop = 1;
                address_select = 15;
                stack_op = 1;
                result_select = 3;
            end
            // stglobal
            8'h7c: begin
                required_stack_cache_count =1;
                inst_wr_per_loop = 1;
                address_select = 15;
                stack_op = 2;
            end
            // argc
            8'h7d: begin
                inst_rd_per_loop = 1;
                address_select = 10;
                stack_op = 1;
                result_select = 6;
            end
            // argref
            8'h7e: begin
                required_stack_cache_count = 1;
                inst_rd_per_loop = 2;
                exec_check =11;
                stack_op =4;
                result_select =4;
                if(inst_nth_rd==0)address_select=10;
                else if(inst_nth_rd==1)address_select=14;
            end
            // fxadd, fxsub, fxmul
            8'h80, 8'h81, 8'h8c: begin
                stack_op = 5;
                required_stack_cache_count = 2;
                alu_two_args = 1;
                exec_check = 1;
            end
            
            // fxeq, fxlt, fxle, fxgt, fxge
            8'h89, 8'h8b, 8'h90, 8'h91, 8'h92: begin
                stack_op = 5;
                required_stack_cache_count = 2;
                alu_two_args = 1;
                exec_check = 2;
            end
            // eq
            8'ha9: begin
                required_stack_cache_count = 2;
                alu_two_args = 1;
                stack_op = 5;
            end
            

            // fxneg
            8'h8f:begin 
                exec_check=3;
                stack_op = 4;
                required_stack_cache_count = 1;
            end
            // rawfix
            8'ha6:begin
                exec_check=4;
                stack_op = 4;
                required_stack_cache_count = 1;
            end
            // fixraw
            8'ha8:begin
                exec_check=5;
                stack_op = 4;
                required_stack_cache_count = 1;
            end
            // codeaddr
            8'ha7:begin
                exec_check=6;
                stack_op = 4;
                required_stack_cache_count = 1;
            end
            // ptraddr
            8'hb4:begin 
                exec_check=7;
                stack_op = 4;
                required_stack_cache_count = 1;
            end
            // tagof, settag, tagp
            8'hb3, 8'hb5, 8'hb6:begin 	
                stack_op = 4;
                required_stack_cache_count = 1;
            end

        endcase
    end

endmodule
