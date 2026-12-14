module decode (
    input  wire [31:0] inst,
    input  wire [1:0]  inst_nth_rd,
    input  wire [1:0]  inst_nth_wr,

    output reg         inst_undefined,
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

    assign opcode = inst [31:24];
    assign byte2  = inst [23:16]; 
    assign imm16  = inst [15:0];

    always @(*) begin
        inst_undefined = 0;

        // [opt]
        if (opcode == 8'b00000110 || opcode == 8'b00000111 
           || opcode == 8'b10001100 || opcode == 8'b10001101 || opcode == 8'b10001110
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


    end

endmodule
