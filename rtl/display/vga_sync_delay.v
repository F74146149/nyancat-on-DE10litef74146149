module vga_sync_delay (
    input  wire clock,
    input  wire reset,
    input  wire active_in,
    input  wire hsync_in,
    input  wire vsync_in,
    output reg  active,
    output reg  hsync,
    output reg  vsync
);

always @(posedge clock) begin
    if (reset) begin
        active <= 1'b0;
        hsync <= 1'b1;
        vsync <= 1'b1;
    end
    else begin
        active <= active_in;
        hsync <= hsync_in;
        vsync <= vsync_in;
    end
end

endmodule
