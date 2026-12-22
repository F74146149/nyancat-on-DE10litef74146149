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
