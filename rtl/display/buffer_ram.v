module buffer_ram (
    input  wire        clock,
    input  wire [11:0] write_addr,
    input  wire [31:0] write_data,
    input  wire        write_request,
    input  wire [11:0] read_addr,
    output reg  [31:0] read_data
);

reg [31:0] ram [2399:0];

integer i;
initial begin
    for (i = 0; i < 2400; i = i + 1) begin
        ram[i] = 32'd0;
    end
end

always @(posedge clock) begin
    if (write_request) begin
        ram[write_addr] <= write_data;
    end
    read_data <= ram[read_addr];
end

endmodule
