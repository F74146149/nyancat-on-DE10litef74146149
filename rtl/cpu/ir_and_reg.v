module ir_and_reg (
    input  wire        clock,
    input  wire [31:0] readback,
    input  wire        ir_load,
    input  wire [31:0] forwarded_readback,
    input  wire        reg_load,
    input  wire [1:0]  inst_nth_rd,

    output reg [31:0] ir,
    output reg [31:0] r0,
    output reg [31:0] r1,
    output reg [31:0] r2,
    output reg [31:0] r3
);

    always @(posedge clock) begin
        if (ir_load) ir <= readback;

        if (reg_load) begin
            case (inst_nth_rd)
                2'd0: r0 <= forwarded_readback ;
                2'd1: r1 <= forwarded_readback ;
                2'd2: r2 <= forwarded_readback ;
                2'd3: r3 <= forwarded_readback ;
                default: begin end
            endcase
        end
    end

endmodule
