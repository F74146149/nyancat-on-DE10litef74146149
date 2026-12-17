module main_ram (
    input  wire        clock,
    input  wire [31:0] address,
    input  wire [31:0] write_data,
    input  wire        write_enable,
    output wire [31:0] readback
);

    reg [31:0] mem [0:24575];//32位元，24KB，略小於100KB
    initial begin
        $readmemh("program.hex", mem);
    end//初始化，問就是不知道要幹嘛

    always @(posedge clock)begin
        if (address<32'd98304)begin
            if (write_enable)begin
                mem[address[16:2]] <= write_data;//寫
            end

            readback <= mem[address[16:2]];//讀
        end
        else
        begin
            readback<=32'd0;//其實我不確定需不需要這個
        end
    end

endmodule
//同步RAM會自己晚1clk
//為什麼是16:2，因為98304<2^17，且32位元=4bytes，address最低的兩個bit用不到(右移2位元or除以4)