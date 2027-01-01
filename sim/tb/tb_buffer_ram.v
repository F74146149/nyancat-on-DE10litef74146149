`timescale 1ns/1ps

module tb_buffer_ram;
    reg clock = 0;
    always #5 clock = ~clock;

    reg [11:0] write_addr;
    reg [31:0] write_data;
    reg write_request;
    reg [11:0] read_addr;
    wire [31:0] read_data;

    integer errors = 0;
    reg [31:0] e_ram [2399:0];

    buffer_ram u_buffer_ram(
        .clock(clock),
        .write_addr(write_addr),
        .write_data(write_data),
        .write_request(write_request),
        .read_addr(read_addr),
        .read_data(read_data)
    );

    task test_initial;
        integer i;
        begin
            for (i = 0; i < 2400; i = i + 1) begin
                read_addr = i;
                @(posedge clock) #1;
                if (read_data !== 32'd0) begin
                    $display("FAIL at %0d: initial value isn't 0", i);
                    errors = errors + 1;
                end
            end
        end
    endtask

    task test_read;
        integer i;
        begin
            write_request = 1'b0;
            for (i = 0; i < 2400; i = i + 1) begin
                read_addr = i;
                @(posedge clock) #1;
                if (read_data !== e_ram[i]) begin
                    $display("FAIL at %0d: read value isn't what's expected", i);
                    errors = errors + 1;
                end
            end
        end
    endtask

    task test_write;
        integer i, rnd;
        begin
            write_request = 1'b1;
            for (i = 0; i < 2400; i = i + 1) begin
                rnd = $random;
                e_ram[i] = rnd;
                write_addr = i;
                write_data = rnd;
                @(posedge clock) #1;
            end
            test_read;
        end
    endtask


    task test_simu_read_write;
        integer i, rnd;
        reg [31:0] e_ram_prev [2399:0];
        begin
            for (i = 0; i < 2400; i = i + 1) begin
                e_ram_prev[i] = e_ram[i];
            end
            write_request = 1'b1;
            for (i = 0; i < 2400; i = i + 1) begin
                rnd = $random;
                e_ram[i] = rnd;
                write_addr = i;
                write_data = rnd;
                read_addr = i;
                @(posedge clock) #1;
                if (read_data !== e_ram_prev[i]) begin
                    $display("FAIL at %0d: read value isn't value before write", i);
                    errors = errors + 1;
                end
            end
            test_read;
        end
    endtask

    task test_diff_addr;
        integer i, rnd_data, rnd_addr;
        begin
            write_request = 1'b1;
            for (i = 0; i < 100; i = i + 1) begin
                rnd_data = $random;
                rnd_addr = {$random} % 2400;
                e_ram[rnd_addr] = rnd_data;
                write_addr = rnd_addr;
                write_data = rnd_data;
                read_addr = (rnd_addr + 1 + ({$random} % 2399)) % 2400;
                @(posedge clock) #1;
                if (read_data !== e_ram[read_addr]) begin
                    $display("FAIL at %0d: read value isn't what's expected", read_addr);
                    errors = errors + 1;
                end
            end
            test_read;
        end
    endtask

    task test_no_write;
        integer i;
        begin
            write_request = 1'b0;
            for (i = 0; i < 100; i = i + 1) begin
                write_addr = {$random} % 2400;
                write_data = $random;
                @(posedge clock) #1;
            end
            test_read;
        end
    endtask

    initial begin
        write_request = 1'b0;
        test_initial;
        test_write;
        test_no_write;
        test_simu_read_write;
        test_diff_addr;
        if (errors == 0) begin
            $display("PASS");
        end
        else begin
            $display("FAIL: %0d total errors.", errors);
        end
        $finish;
    end
endmodule
