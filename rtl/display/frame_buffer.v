module frame_buffer (
    input  wire        clock,
    input  wire        reset,
    input  wire [11:0] write_addr,
    input  wire [31:0] write_data,
    input  wire        write_request,
    input  wire [1:0]  current_task,
    input  wire [1:0]  display_task,
    input  wire        swap_req,
    input  wire        vblank,
    input  wire [9:0]  x,
    input  wire [9:0]  y,
    output wire [3:0]  idx,
    output reg  [3:0]  swap_pending
);

reg [3:0] front;
wire [2:0] write_target = {current_task, ~front[current_task]};
wire [2:0] read_target = {display_task, front[display_task]};
wire [11:0] read_addr = (y >> 2) * 20 + (x >> 5);

reg [2:0] idx_target;
reg [2:0] idx_subword;

wire [255:0] read_data;
genvar i;
generate
    for (i = 0; i < 8; i = i + 1) begin : mem
        buffer_ram u_buffer_ram(
            .clock(clock),
            .write_addr(write_addr),
            .write_data(write_data),
            .write_request(write_request && write_target == i),
            .read_addr(read_addr),
            .read_data(read_data[i*32 +: 32])
        );
    end
endgenerate

always @(posedge clock) begin
    if (reset) begin
        front <= 4'd0;
        swap_pending <= 4'd0;
    end
    else begin
        if (vblank) begin
            front <= swap_pending ^ front;
            if (swap_req) begin
                swap_pending <= (4'b1 << current_task);
            end
            else begin
                swap_pending <= 4'b0;
            end
        end
        else if (swap_req) begin
            swap_pending[current_task] <= 1'b1;
        end
    end
    idx_target <= read_target;
    idx_subword <= ~x[4:2];
end

assign idx = read_data[idx_target * 32 + idx_subword * 4 +: 4];

endmodule
