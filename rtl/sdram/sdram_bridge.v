module sdram_bridge (
    input  wire        clk,
    input  wire        reset,

    input  wire [31:0] address,
    input  wire        sdram_re,
    output reg  [31:0] sdram_readback,
    output wire        sdram_wait_request,

    output reg  [24:0] avm_address,
    output reg         avm_read,
    input  wire [15:0] avm_readdata,
    input  wire        avm_readdatavalid,
    input  wire        avm_waitrequest
);

    localparam IDLE    = 3'd0,
               REQ_LO  = 3'd1,
               WAIT_LO = 3'd2,
               REQ_HI  = 3'd3,
               WAIT_HI = 3'd4;

    reg [2:0]  state;
    reg [23:0] word_addr;
    reg [15:0] lo_half;

    //等待CPU的信號
    assign sdram_wait_request = (state != IDLE);

    always @(*) begin
        avm_read    = 1'b0;
        avm_address = 25'd0;

        case (state)
            REQ_LO: begin
                avm_read    = 1'b1;
                avm_address = {word_addr, 1'b0};
            end

            REQ_HI: begin
                avm_read    = 1'b1;
                avm_address = {word_addr, 1'b1};
            end

            default: begin
                avm_read    = 1'b0;
                avm_address = 25'd0;
            end
        endcase
    end

    //FSM and registers
    always @(posedge clk) begin
        if (reset) begin
            state          <= IDLE;
            word_addr      <= 24'd0;
            lo_half        <= 16'd0;
            sdram_readback <= 32'd0;
        end
        else begin
            case (state)
                IDLE: begin
                    if (sdram_re) begin
                        word_addr <= address[25:2];
                        state     <= REQ_LO;
                    end
                end

                REQ_LO: begin
                    if (!avm_waitrequest)
                        state <= WAIT_LO;
                end

                WAIT_LO: begin
                    if (avm_readdatavalid) begin
                        lo_half <= avm_readdata;
                        state   <= REQ_HI;
                    end
                end

                REQ_HI: begin
                    if (!avm_waitrequest)
                        state <= WAIT_HI;
                end

                WAIT_HI: begin
                    if (avm_readdatavalid) begin
                        sdram_readback <=
                            {avm_readdata, lo_half};
                        state <= IDLE;
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
