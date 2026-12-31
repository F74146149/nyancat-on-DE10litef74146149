`timescale 1ns/1ps

module tb_sdram_sys;

    reg clk, reset, sdram_re;
    reg [31:0] address;

    wire [31:0] sdram_readback;
    wire sdram_wait_request;

    wire [24:0] avm_address;
    wire avm_read;
    wire [15:0] avm_readdata;
    wire avm_readdatavalid;
    wire avm_waitrequest;

    sdram_bridge bridge (
        .clk(clk),
        .reset(reset),
        .address(address),
        .sdram_re(sdram_re),
        .sdram_readback(sdram_readback),
        .sdram_wait_request(sdram_wait_request),
        .avm_address(avm_address),
        .avm_read(avm_read),
        .avm_readdata(avm_readdata),
        .avm_readdatavalid(avm_readdatavalid),
        .avm_waitrequest(avm_waitrequest)
    );

    sdram_ctrl_mock mock (
        .clk(clk),
        .reset(reset),
        .avm_address(avm_address),
        .avm_read(avm_read),
        .avm_readdata(avm_readdata),
        .avm_readdatavalid(avm_readdatavalid),
        .avm_waitrequest(avm_waitrequest)
    );

    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    task cpu_read;
        input [31:0] addr;
        input [31:0] expected;
        begin
            @(negedge clk);
            address = addr;
            sdram_re = 1'b1;

            @(posedge clk);
            #1;

            @(negedge clk);
            sdram_re = 1'b0;

            while (sdram_wait_request === 1'b1) begin
                @(posedge clk);
                #1;
            end

            if (sdram_readback !== expected)
                $fatal(1, "READ ERROR: addr=%h expected=%h actual=%h",
                    addr, expected, sdram_readback);

            $display("READ PASS: addr=%h data=%h", addr, sdram_readback);
        end
    endtask

    initial begin
        reset = 1'b1;
        sdram_re = 1'b0;
        address = 32'b0;

        repeat (2) @(posedge clk);

        @(negedge clk);
        reset = 1'b0;

        cpu_read(32'h0400_0000, 32'hA001_A000);
        cpu_read(32'h0400_0004, 32'hA003_A002);
        cpu_read(32'h0400_0100, 32'hA081_A080);
        cpu_read(32'h0400_07FC, 32'hA3FF_A3FE);

        $display("ALL TESTS PASSED!");
        $finish;
    end

endmodule