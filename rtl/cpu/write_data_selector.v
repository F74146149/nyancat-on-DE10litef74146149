module write_data_selector (
    input  wire [3:0]  write_data_select,
    input  wire [1:0]  bus_select,
    input  wire        stack_cache_slot,
    input  wire [31:0] tos,
    input  wire [31:0] nos,
    input  wire [31:0] fp,
    input  wire [31:0] env,
    input  wire [31:0] pc,
    input  wire [7:0]  byte2,
    input  wire [15:0] imm16,

    output reg  [31:0] write_data
);

    always @(*) begin
        write_data = 0;
        case(bus_select)
            1: write_data = stack_cache_slot ? nos : tos;
            2: case(write_data_select)
                0: write_data = tos;
                1: write_data = nos;
                2: write_data = fp;
                3: write_data = env;
                4: write_data = pc + 4;
                5: write_data = byte2;
                6: write_data = 32'h6;
                7: write_data = {byte2, {8{1'b0}}, imm16};
                8: write_data = {byte2, {8{1'b0}}, tos[18:3]};
                9: write_data = imm16;
                default : ;
            endcase
            default: ;
        endcase
    end
endmodule
