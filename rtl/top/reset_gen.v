module reset_gen(
    input wire clk,
    input wire rst_btn,
    input wire locked,
    output wire reset
);

    wire check_rst;
    assign check_rst =(!rst_btn || !locked);

    reg fir;
    reg sec;

    always@(posedge clk or posedge check_rst)begin
        if(check_rst)begin
            fir <= 1'b1;
            sec <= 1'b1;
        end
        else 
        begin
            fir <= 1'b0;
            sec <=fir;
        end
    end

    assign reset = sec;

endmodule
