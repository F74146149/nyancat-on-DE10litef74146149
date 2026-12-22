module main_ram (
    input  wire        clock,
    input  wire [31:0] address,
    input  wire [31:0] write_data,
    input  wire        write_enable,
    output reg [31:0] readback
);

    reg [31:0] mem [0:24575];//32位元，24KB*4=96kb
    initial begin
        $readmemh("build/hex/main.hex", mem);
    end//初始化

    always @(posedge clock)begin
        if (write_enable)begin
            mem[address[16:2]] <= write_data;//寫
        end
        readback <= mem[address[16:2]];//讀
    end

endmodule
