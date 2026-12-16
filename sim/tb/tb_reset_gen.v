
`timescale 1ns / 1ps

module tb_reset_gen;
    reg clk;
    reg rst_btn;
    reg locked;

    wire reset;

    integer err = 0;

    reset_gen dut (
        .clk(clk),
        .rst_btn(rst_btn),
        .locked(locked),
        .reset(reset)
    );

    always begin
        #20 clk = ~clk;
    end

    task check_reset;
        input expected;
        input [8*40-1:0] test_name;
        begin
            if (reset !== expected)begin
                $display(
                    "FAIL at %0t [%0s]: expected %b, got %b",
                    $time, test_name, expected, reset
                );
                err = err + 1;
            end
        end
    endtask

    initial begin

        $dumpfile("sim/out/tb_reset_gen/tb_reset_gen.vcd");
        $dumpvars(0, tb_reset_gen);

        clk = 0;
        rst_btn = 1;
        locked = 0;

        #1;
        check_reset(1'b1, "S1: Initial reset");

        repeat (3)begin
            @(posedge clk);
            #1;
            check_reset(1'b1, "S1: Waiting for lock");
        end

        @(negedge clk);
        locked = 1;

        #1;
        check_reset(1'b1, "S2: Before first clock");

        @(posedge clk);
        #1;
        check_reset(1'b1, "S2: First clock");

        @(posedge clk);
        #1;
        check_reset(1'b0, "S2: Second clock");

        @(negedge clk);
        #3;
        rst_btn = 0;

        #1;
        check_reset(1'b1, "S3: Async reset assertion");

        repeat (2)begin
            @(posedge clk);
            #1;
            check_reset(1'b1, "S4: Button held");
        end

        @(negedge clk);
        rst_btn = 1;

        #1;
        check_reset(1'b1, "S4: Button released");

        @(posedge clk);
        #1;
        check_reset(1'b1, "S4: First clock");

        @(posedge clk);
        #1;
        check_reset(1'b0, "S4: Second clock");

        @(negedge clk);
        #3;
        locked = 0;

        #1;
        check_reset(1'b1, "S5: Async lock loss");

        @(negedge clk);
        locked = 1;

        #1;
        check_reset(1'b1, "S5: Lock restored");

        @(posedge clk);
        #1;
        check_reset(1'b1, "S5: First clock");

        @(posedge clk);
        #1;
        check_reset(1'b0, "S5: Second clock");

        if (err == 0)begin
            $display("========================");
            $display("       TEST PASS        ");
            $display("========================");
        end
        else begin
            $fatal(1, "TEST FAIL: %0d errors", err);
        end

        $finish;
    end

endmodule

//這玩意寫起來怎麼可以這麼噁心