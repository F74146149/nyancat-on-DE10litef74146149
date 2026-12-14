module pc (
    input  wire        clock,
    input  wire        reset,         
    input  wire        write_enable,
    input  wire [31:0] write_data,
    output reg  [31:0] out
);

    always @(posedge clock) begin
        if (reset)
            out <= 32'd0;
        else if (write_enable)
            out <= write_data;
    end

endmodule
