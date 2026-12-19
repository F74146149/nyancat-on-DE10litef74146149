module clk_gen(
    input wire CLOCK_50,
    output wire clk,
    output wire locked
);

    pll_main u_pll (
        .inclk0 (CLOCK_50),
        .c0     (clk),
        .locked (locked)
    );

endmodule

// 為什麼 clk_gen 看起來「啥都沒有」？
// 這其實是 FPGA 開發很標準的 Wrapper(包裝層)寫法
// 隔離模擬與合成： 電腦上跑 Icarus 模擬時，clk_gen 裡的 pll_main 會連到你寫的 sim/models/pll_main.v；拿到 Quartus 合成上板時，會改連到 ip/pll_main/ 裡真正的 Intel ALTPLL 硬體 IP。這樣頂層 nyancat_top 完全不用因為模擬或上板而改程式碼。
// 方便之後擴充： 之後延伸功能 X2 要加 SDRAM 時脈和 DRAM_CLK 時，也統一從 clk_gen 裡面接出來就好。