
module pll_main (
    input wire inclk0,//50MHz
    output reg c0,//25MHz
    output reg locked
);

    reg [3:0] cnt;

    initial begin//初始化
        c0 = 1'b0;
        locked = 1'b0;
        cnt    = 4'd0;
    end

    always @(posedge inclk0)begin
        c0 <= ~c0;//減半

        if(!locked) begin
            cnt <= cnt + 1'b1;

            if (cnt == 4'd7) begin
                locked <= 1'b1;
            end
        end
    end
endmodule
