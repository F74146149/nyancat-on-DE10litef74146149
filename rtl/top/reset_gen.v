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
//rst_btn 是人手按的、locked 是 PLL 自己拉高的，兩者都不會跟 clk 對齊。如果它們剛好在 posedge clk 那一瞬間改變（違反 setup / hold time），第一顆正反器可能會進入亞穩態（metastability）——輸出卡在 0 和 1 之間震盪，過一陣子才倒向其中一邊。
//所以才要搞二級正反器，QAQ

//(nix:nix-shell-env) cbd5f@LAPTOP-GUKMQ7R2:/mnt/c/gggg/github/nyancat-on-DE10litef74146149$ just lint
//lint ok