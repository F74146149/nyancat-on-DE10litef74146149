module bus_decoder(clk,reset,in,ram_readback,io_readback,sdram_readback,read_enable,write_enable,sel_ram,sel_io,sel_fb,sel_sdram,ram_we,io_re,io_we,fb_we,sdram_re,readback,wait_request);
input [31:0] in;
input [31:0] ram_readback;
input [31:0] io_readback;
input [31:0] sdram_readback;
input clk,reset,read_enable,write_enable;
output wire sel_ram,sel_io,sel_fb,sel_sdram,ram_we,io_re,io_we,fb_we,sdram_re,wait_request;
wire prev_sel_ram;
wire prev_sel_io;
wire prev_sel_sdram;
output [31:0] readback;
address_decoder u1(.in(in),.sel_ram(sel_ram),.sel_io(sel_io),.sel_fb(sel_fb),.sel_sdram(sel_sdram));
assign ram_we=sel_ram&write_enable;
assign io_re=sel_io&read_enable;
assign io_we=sel_io&write_enable;
assign fb_we=sel_fb&write_enable;
assign sdram_re=sel_sdram&read_enable;
assign wait_request=1'b0;
Selection_Register u2(.clk(clk),.reset(reset),.read_enable(read_enable),.sel_ram(sel_ram),.sel_io(sel_io),.sel_sdram(sel_sdram),.prev_sel_ram(prev_sel_ram),.prev_sel_io(prev_sel_io),.prev_sel_sdram(prev_sel_sdram));
Readback_MUX u3(.ram_readback(ram_readback),.io_readback(io_readback),.sdram_readback(sdram_readback),.prev_sel_ram(prev_sel_ram),.prev_sel_io(prev_sel_io),.prev_sel_sdram(prev_sel_sdram),.readback(readback));
endmodule



module address_decoder(in,sel_ram,sel_io,sel_fb,sel_sdram);

input [31:0] in;
output reg sel_ram,sel_io,sel_fb,sel_sdram;

always@(in)
begin
	if (in[26]==1)
	begin 
		sel_ram=0;
		sel_io=0;
		sel_fb=0;
		sel_sdram=1;
	end
	else if (in[20]==1)
	begin 
		sel_ram=0;
		sel_io=0;
		sel_fb=1;
		sel_sdram=0;
	end
	else if (in[31:8]==24'h0000FF) 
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

module Selection_Register(clk,reset,read_enable,sel_ram,sel_io,sel_sdram,prev_sel_ram,prev_sel_io,prev_sel_sdram);
input clk,reset,read_enable,sel_ram,sel_io,sel_sdram;
output reg prev_sel_ram,prev_sel_io,prev_sel_sdram;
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

module Readback_MUX(ram_readback,io_readback,sdram_readback,prev_sel_ram,prev_sel_io,prev_sel_sdram,readback);
input [31:0] ram_readback;
input [31:0] io_readback;
input [31:0] sdram_readback;
input prev_sel_ram,prev_sel_io,prev_sel_sdram;
output reg [31:0] readback;
always@(*)
begin
	if (prev_sel_ram) readback=ram_readback;
	else if (prev_sel_io) readback=io_readback;
	else if (prev_sel_sdram) readback=sdram_readback;
	else readback=32'd0;
end
endmodule
