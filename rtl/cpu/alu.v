`define NIL 32'h6
`define T 32'hE


// It is caller's responsibility to not to send invalid opcode
module alu(
    input  wire [7:0] opcode,
    input  wire [31:0] in1,
    input  wire [31:0] in2,

    output reg [31:0] out,
    output reg overflow
);

    wire [2:0] kind = opcode[7:5];
    wire [4:0] code = opcode[4:0];
    wire [31:0] a = in1;
    wire [31:0] b = code == 5'b00110 || code == 5'b00111 || code == 5'b01000  ? 
                     kind == 3'b101 ? 3 :{27'b0, in2[4:0]}
                     : in2;

    reg [31:0] r;
    reg signed [63:0] fxmul_temp;


    always @(*) begin
        overflow = 0;
        out = 114514;
        r = 0;
        fxmul_temp = 0;
        overflow = 0;

        case(code)
            5'b00000: begin 
                if (kind == 3'b100) begin
                    r = $signed(a) + $signed(b);
                    overflow = ((a[31] ^ r[31]) & (b[31] ^ r[31])) ;
                    out = r;
                end else begin
                    out = a + b;
                end
            end
            5'b00001: begin 
                if (kind == 3'b100) begin
                    r = $signed(a) - $signed(b);
                    overflow = ((a[31] ^ b[31]) & (a[31] ^ r[31])) ;
                    out = r;
                end else begin
                    out = a - b;
                end
            end
            5'b00010: out = a & b;
            5'b00011: out = a | b;
            5'b00100: out = a ^ b;
            5'b00101: out = ~a;
            5'b00110: begin
                if (kind == 3'b101 && !(a[31] == a[30] && a[30] == a[29] && a[29] == a[28] )) begin
                    overflow = 1;
                end else begin
                    out = a << b;
                end
            end
            5'b00111: out = a >> b;
            5'b01000: out = $signed(a) >>> $signed(b);
            5'b01001: out = a == b ? `T : `NIL;
            5'b01010: out = a < b ? `T : `NIL;
            5'b01011: out = $signed(a) < $signed(b) ? `T : `NIL;
            // [opt] fxmul, fxdiv, fxmod
            5'b01100: begin 
                fxmul_temp = $signed(a) * ($signed(b) >>> 3);
                overflow = fxmul_temp[63:31] != {33{1'b0}} && fxmul_temp[63:31] != {33{1'b1}};
                out = fxmul_temp;
            end 
            // 5'b01101: begin  end 
            // 5'b01110: begin  end 
            5'b01111: begin
                if (kind == 3'b100 && a == {1'b1, 31'b0}) begin
                    overflow = 1;
                end else begin
                    out = ~a + 1;
                end
            end
            5'b10000: out = $signed(a) <= $signed(b) ? `T : `NIL;
            5'b10001: out = $signed(a) >  $signed(b) ? `T : `NIL;
            5'b10010: out = $signed(a) >= $signed(b) ? `T : `NIL;
            5'b10011: out = {26'b0, a[2:0], 3'b0} ;
            5'b10100: out = a & 32'hFFFFFFF8;
            5'b10101: out = (a & 32'hFFFFFFF8) | {29'b0, b[2:0]};
            5'b10110: out =  (a[2:0] == b[2:0]) ? `T : `NIL;
            default: begin end
        endcase

    end


endmodule
