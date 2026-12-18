module bus_decoder(
    input wire clk,
    input wire reset,
    input wire [31:0] address,
    input wire [31:0] ram_readback,
    input wire [31:0] io_readback,
    input wire [31:0] sdram_readback,
    input wire read_enable,
    input wire write_enable,

    output wire sel_ram,
    output wire sel_io,
    output wire sel_fb,
    output wire sel_sdram,
    output wire ram_we,
    output wire io_re,
    output wire io_we,
    output wire fb_we,
    output wire sdram_re,
    output wire [31:0] readback,
    output wire wait_request
);
wire prev_sel_ram;
wire prev_sel_io;
wire prev_sel_sdram;

address_decoder u1(.address(address),.sel_ram(sel_ram),.sel_io(sel_io),.sel_fb(sel_fb),.sel_sdram(sel_sdram));
assign ram_we=sel_ram&write_enable;
assign io_re=sel_io&read_enable;
assign io_we=sel_io&write_enable;
assign fb_we=sel_fb&write_enable;
assign sdram_re=sel_sdram&read_enable;
assign wait_request=1'b0;
selection_register u2(.clk(clk),.reset(reset),.read_enable(read_enable),.sel_ram(sel_ram),.sel_io(sel_io),.sel_sdram(sel_sdram),.prev_sel_ram(prev_sel_ram),.prev_sel_io(prev_sel_io),.prev_sel_sdram(prev_sel_sdram));
readback_mux u3(.ram_readback(ram_readback),.io_readback(io_readback),.sdram_readback(sdram_readback),.prev_sel_ram(prev_sel_ram),.prev_sel_io(prev_sel_io),.prev_sel_sdram(prev_sel_sdram),.readback(readback));
endmodule



module address_decoder(
    input wire [31:0] address,

    output reg sel_ram,
    output reg sel_io,
    output reg sel_fb,
    output reg sel_sdram
);

always@(*)
begin
	if (address[26]==1)
	begin 
		sel_ram=0;
		sel_io=0;
		sel_fb=0;
		sel_sdram=1;
	end
	else if (address[20]==1)
	begin 
		sel_ram=0;
		sel_io=0;
		sel_fb=1;
		sel_sdram=0;
	end
	else if (address[31:8]==24'h0000FF) 
	begin 
		sel_ram=0;
		sel_io=1;
		sel_fb=0;
		sel_sdram=0;
	end
	else begin 
		sel_ram=1;
		sel_io=0;
		sel_fb=0;
		sel_sdram=0;
	end
end
endmodule

module selection_register(
    input wire clk,
    input wire reset,
    input wire read_enable,
    input wire sel_ram,
    input wire sel_io,
    input wire sel_sdram,

    output reg prev_sel_ram,
    output reg prev_sel_io,
    output reg prev_sel_sdram
);
always@(posedge clk)
begin
	if (reset)
	begin
		prev_sel_ram<=0;
		prev_sel_io<=0;
		prev_sel_sdram<=0;
	end
	else if (read_enable)
	begin
		prev_sel_ram<=sel_ram;
		prev_sel_io<=sel_io;
		prev_sel_sdram<=sel_sdram;
	end
end
endmodule

module readback_mux(
    input wire [31:0] ram_readback,
    input wire [31:0] io_readback,
    input wire [31:0] sdram_readback,
    input wire prev_sel_ram,
    input wire prev_sel_io,
    input wire prev_sel_sdram,

    output reg [31:0] readback
);

always@(*)
begin
	if (prev_sel_ram) readback=ram_readback;
	else if (prev_sel_io) readback=io_readback;
	else if (prev_sel_sdram) readback=sdram_readback;
	else readback=32'd0;
end
endmodule
