module cpu (
    input  wire        clock,
    input  wire        reset,
    input  wire [31:0] readback,
    input  wire        wait_request,
    input  wire        vblank,

    output wire [31:0] address,
    output wire [31:0] write_data,
    output wire        read_enable,
    output wire        write_enable,
    output wire        irq_accepted,
    output wire        halted
);





endmodule
