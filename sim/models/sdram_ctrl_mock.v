module sdram_ctrl_mock(
    input wire clk,
    input wire reset,
    input wire [24:0] avm_address,
    input wire avm_read,
    output reg [15:0] avm_readdata,
    output reg avm_readdatavalid,
    output wire avm_waitrequest
);

    reg [15:0] mem [0:1023];
    integer i;

    initial begin
        for (i = 0; i < 1024; i = i + 1)
            mem[i] = 16'hA000 + i;
    end

    reg [2:0] init_cnt;
    reg busy;
    reg [1:0] lat_cnt;
    reg [9:0] latched_addr;

    assign avm_waitrequest = (init_cnt != 3'd0) || busy;

    always @(posedge clk) begin
        if (reset) begin
            init_cnt <= 3'd4;
            busy <= 1'b0;
            lat_cnt <= 2'd0;
            latched_addr <= 10'd0;
            avm_readdata <= 16'd0;
            avm_readdatavalid <= 1'b0;
        end
        else begin
            avm_readdatavalid <= 1'b0;

            if (init_cnt != 3'd0)
                init_cnt <= init_cnt - 3'd1;
            else if (!busy && avm_read) begin
                busy <= 1'b1;
                latched_addr <= avm_address[9:0];
                lat_cnt <= 2'd2;
            end
            else if (busy) begin
                if (lat_cnt != 2'd0)
                    lat_cnt <= lat_cnt - 2'd1;
                else begin
                    avm_readdata <= mem[latched_addr];
                    avm_readdatavalid <= 1'b1;
                    busy <= 1'b0;
                end
            end
        end
    end

endmodule
