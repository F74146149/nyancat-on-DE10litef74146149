`timescale 1ns/1ps

module tb_main_ram;

    reg clock;
    reg [31:0] address;
    reg [31:0] write_data;
    reg write_enable;

    wire [31:0] readback;

    main_ram uut (
        .clock(clock),
        .address(address),
        .write_data(write_data),
        .write_enable(write_enable),
        .readback(readback)
    );

    always #5 clock = ~clock;

    initial begin

        clock = 0;
        address = 0;
        write_data = 0;
        write_enable = 0;

        @(negedge clock);

        address = 32'h00000000;
        write_data = 32'h11111111;
        write_enable = 1;

        @(negedge clock);

        address = 32'h00000004;
        write_data = 32'h22222222;

        @(negedge clock);

        address = 32'h00000100;
        write_data = 32'h33333333;

        @(negedge clock);

        write_enable = 0;
        address = 32'h00000000;

        @(posedge clock);
        #1;

        if (readback !== 32'h11111111)
            $fatal(1, "Test 1 failed: address 0");

        @(negedge clock);
        address = 32'h00000004;

        @(posedge clock);
        #1;

        if (readback !== 32'h22222222)
            $fatal(1, "Test 1 failed: address 4");

        @(negedge clock);
        address = 32'h00000100;

        @(posedge clock);
        #1;

        if (readback !== 32'h33333333)
            $fatal(1, "Test 1 failed: address 100");

        @(negedge clock);

        address = 32'h00000000;
        write_data = 32'hAAAAAAAA;
        write_enable = 1;

        @(posedge clock);
        #1;

        if (readback !== 32'h11111111)
            $fatal(1, "Test 2 failed: old data");

        @(negedge clock);

        write_enable = 0;

        @(posedge clock);
        #1;

        if (readback !== 32'hAAAAAAAA)
            $fatal(1, "Test 2 failed: new data");

        @(negedge clock);

        address = 32'h00017FFC;
        write_data = 32'h55555555;
        write_enable = 1;

        @(negedge clock);

        write_enable = 0;

        @(posedge clock);
        #1;

        if (readback !== 32'h55555555)
            $fatal(1, "Test 3 failed: last valid address");

        @(negedge clock);

        address = 32'h00017FFC;
        write_data = 32'hFFFFFFFF;
        write_enable = 0;

        @(posedge clock);
        #1;

        if (readback !== 32'h55555555)
            $fatal(1, "Test 4 failed: write disabled");

        @(negedge clock);

        address = 32'h00000004;
        write_data = 32'hBBBBBBBB;
        write_enable = 1;

        @(negedge clock);

        write_enable = 0;

        @(posedge clock);
        #1;

        if (readback !== 32'hBBBBBBBB)
            $fatal(1, "Test 5 failed: aligned address");

        @(negedge clock);

        address = 32'h00000001;

        @(posedge clock);
        #1;

        if (readback !== 32'hAAAAAAAA)
            $fatal(1, "Test 6 failed: unaligned address");

        @(negedge clock);

        address = 32'h00018000;
        write_enable = 0;

        @(posedge clock);
        #1;

        if (readback !== 32'h00000000)
            $fatal(1, "Test 7 failed: out of range read");

        @(negedge clock);

        address = 32'h00018000;
        write_data = 32'hDEADBEEF;
        write_enable = 1;

        @(posedge clock);
        #1;

        if (readback !== 32'h00000000)
            $fatal(1, "Test 8 failed: out of range write");

        @(negedge clock);

        address = 32'h00017FFC;
        write_enable = 0;

        @(posedge clock);
        #1;

        if (readback !== 32'h55555555)
            $fatal(1, "Test 8 failed: valid RAM corrupted");

        @(negedge clock);

        address = 32'hFFFFFFFF;

        @(posedge clock);
        #1;

        if (readback !== 32'h00000000)
            $fatal(1, "Test 9 failed: maximum address");

        @(negedge clock);

        address = 32'h00000000;

        @(posedge clock);
        #1;

        if (readback !== 32'hAAAAAAAA)
            $fatal(1, "Test 10 failed: return to valid address");


                @(negedge clock);

        address = 32'h00020000;
        write_enable = 0;

        @(posedge clock);
        #1;

        if (readback !== 32'h00000000)
            $fatal(1, "Test 11 failed: out of range read 20000");
            
        $display("ALL TESTS PASSED!");

        $finish;

    end

endmodule
