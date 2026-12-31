`timescale 1ns/1ps

module tb_vga_timing;
    reg clock = 0;
    always #5 clock = ~clock;
    reg reset;

    wire [9:0] x;
    wire [9:0] y;
    wire active;
    wire hsync;
    wire vsync;
    wire vblank;

    vga_timing u_vga_timing(
        .clock(clock),
        .reset(reset),
        .x(x),
        .y(y),
        .active(active),
        .hsync(hsync),
        .vsync(vsync),
        .vblank(vblank)
    );

    task init;
        begin
            reset = 1'b1;
            #20 reset = 1'b0;
        end
    endtask

    task check_xy;
        input [9:0] ex;
        input [9:0] ey;
        integer e_active, e_hsync, e_vsync, e_vblank;
        begin
            if (x !== ex || y !== ey) begin
                $fatal(1, "FAIL: (x, y) = (%0d, %0d), expected (%0d, %0d)", x, y, ex, ey);
            end
            else begin 
                e_active = ex < 640 && ey < 480;
                e_hsync = !(ex >= 656 && ex < 752);
                e_vsync = !(ey >= 490 && ey < 492);
                e_vblank = ex === 0 && ey === 480;
                if (active !== e_active) begin
                    $fatal(1, "FAIL at (%0d, %0d): active = %0d, expected %0d", ex, ey, active, e_active);
                end
                if (hsync !== e_hsync) begin
                    $fatal(1, "FAIL at (%0d, %0d): hsync = %0d, expected %0d", ex, ey, hsync, e_hsync);
                end
                if (vsync !== e_vsync) begin
                    $fatal(1, "FAIL at (%0d, %0d): vsync = %0d, expected %0d", ex, ey, vsync, e_vsync);
                end
                if (vblank !== e_vblank) begin
                    $fatal(1, "FAIL at (%0d, %0d): vblank = %0d, expected %0d", ex, ey, vblank, e_vblank);
                end
            end
        end
    endtask

    task test_normal;
        integer i, j, active_count, hsync_count, vsync_count, vblank_count;
        begin
            active_count = 0;
            hsync_count = 0;
            vsync_count = 0;
            vblank_count = 0;
            for (i = 0; i < 525; i = i + 1) begin
                for (j = 0; j < 800; j = j + 1) begin
                    check_xy(j, i);
                    active_count = active_count + active;
                    hsync_count = hsync_count + 1 - hsync;
                    vsync_count = vsync_count + 1 - vsync;
                    vblank_count = vblank_count + vblank;
                    #10;
                end
            end
            if (active_count !== 640 * 480) begin
                $fatal(1, "FAIL: active_count = %0d, expected %0d", active_count, 640 * 480);
            end
            if (hsync_count !== 96 * 525) begin
                $fatal(1, "FAIL: hsync_count = %0d, expected %0d", hsync_count, 96 * 525);
            end
            if (vsync_count !== 2 * 800) begin
                $fatal(1, "FAIL: vsync_count = %0d, expected %0d", vsync_count, 2 * 800);
            end
            if (vblank_count !== 1) begin
                $fatal(1, "FAIL: vblank_count = %0d, expected 1", vblank_count);
            end
        end
    endtask

    task test_reset_held;
        begin
            repeat(40) @(posedge clock); #1;
            reset = 1'b1;
            repeat(2) @(posedge clock); #1;
            repeat (100) begin
                #(1 + {$random} % 50);
                check_xy(0, 0);
            end
        end
    endtask

    initial begin
        init;
        test_normal;
        test_normal;
        test_reset_held;
        $display("PASS");
        $finish;
    end
    
endmodule
