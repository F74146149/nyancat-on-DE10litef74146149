`timescale 1ns/1ps

module tb_frame_buffer;
    reg clock = 0;
    always #5 clock = ~clock;

    reg reset = 0;
    reg [11:0] write_addr = 0;
    reg [31:0] write_data = 0;
    reg write_request = 0;
    reg [1:0] current_task = 0;
    reg [1:0] display_task = 0;
    reg swap_req = 0;
    reg vblank = 0;
    reg [9:0] x = 0;
    reg [9:0] y = 0;
    wire [3:0] idx;
    wire [3:0] swap_pending;

    reg [31:0] e_buffer [8*2400-1:0];
    reg [3:0] e_swap_pending;
    reg [3:0] e_front;

    frame_buffer u_frame_buffer(
        .clock(clock),
        .reset(reset),
        .write_addr(write_addr),
        .write_data(write_data),
        .write_request(write_request),
        .current_task(current_task),
        .display_task(display_task),
        .swap_req(swap_req),
        .vblank(vblank),
        .x(x),
        .y(y),
        .idx(idx),
        .swap_pending(swap_pending)
    );

    task compare_4b;
        input [3:0] r;
        input [3:0] e;
        begin
            if (r !== e) begin
                $fatal(1, "FAIL: received %04b, expected %04b", r, e);
            end
        end
    endtask

    task compare_buffers;
        input [1:0] task_id;
        integer ex, ey;
        reg [31:0] e_word;
        reg [3:0] e_pixel;
        begin
            display_task = task_id;
            for (ey = 0; ey < 480; ey = ey + 4) begin
                for (ex = 0; ex < 640; ex = ex + 4) begin
                    x = ex;
                    y = ey;
                    @(posedge clock); #1;
                    e_word = e_buffer[{task_id, e_front[task_id]}*2400 + (ey/4)*20 + ex/32];
                    e_pixel = e_word[28 - 4 * ((ex / 4) % 8) +: 4];
                    if (idx !== e_pixel) begin
                        $fatal(1, "FAIL: frame pixel mismatch at %0d, %0d, received %0h, expected %0h", ex, ey, idx, e_pixel);
                    end
                end
            end
        end
    endtask

    task compare_buffers_by_pixel;
        input [1:0] task_id;
        integer ex, ey;
        reg [31:0] e_word;
        reg [3:0] e_pixel;
        begin
            display_task = task_id;
            for (ey = 0; ey < 480; ey = ey + 1) begin
                for (ex = 0; ex < 640; ex = ex + 1) begin
                    x = ex;
                    y = ey;
                    @(posedge clock); #1;
                    e_word = e_buffer[{task_id, e_front[task_id]}*2400 + (ey/4)*20 + ex/32];
                    e_pixel = e_word[28 - 4 * ((ex / 4) % 8) +: 4];
                    if (idx !== e_pixel) begin
                        $fatal(1, "FAIL: frame pixel mismatch at %0d, %0d, received %0h, expected %0h", ex, ey, idx, e_pixel);
                    end
                end
            end
        end
    endtask

    task swap;
        input [1:0] id;
        begin
            e_front[id] = ~e_front[id];
            current_task = id;
            swap_req = 1'b1;
            @(posedge clock); #1;
            swap_req = 1'b0;
            vblank = 1'b1;
            @(posedge clock); #1;
            vblank = 1'b0;
        end
    endtask

    task write_word;
        input [1:0] task_id;
        input [11:0] addr;
        input [31:0] data;
        begin
            e_buffer[2400*{task_id, ~e_front[task_id]} + addr] = data;
            current_task = task_id;
            write_addr = addr;
            write_data = data;
            write_request = 1'b1;
            @(posedge clock); #1;
            write_request = 1'b0;
        end
    endtask

    task init;
        integer i;
        begin
            for (i = 0; i < 8*2400; i = i + 1) begin
                e_buffer[i] = 32'd0;
            end
            e_front = 4'b0000;
            e_swap_pending = 4'b0000;
            reset = 1'b1;
            @(posedge clock); #1;
            reset = 1'b0;
        end
    endtask

    task test_swap;
        integer i;
        begin
            init;
            for(i = 0; i < 4; i = i + 1) begin
                swap_req = 1'b0;
                repeat(4) @(posedge clock); #1;
                current_task = i;
                swap_req = 1'b1;
                @(posedge clock); #1;
                e_swap_pending |= 1 << i;
                compare_4b(swap_pending, e_swap_pending);
                compare_4b(u_frame_buffer.front, e_front);
            end

            swap_req = 1'b0;
            repeat(12) @(posedge clock); #1;
            compare_4b(swap_pending, e_swap_pending);
            compare_4b(u_frame_buffer.front, e_front);

            vblank = 1'b1;
            @(posedge clock); #1;
            e_front = e_front ^ e_swap_pending;
            e_swap_pending = 4'b0000;
            vblank = 1'b0;
            compare_4b(swap_pending, e_swap_pending);
            compare_4b(u_frame_buffer.front, e_front);

            for (i = 0; i < 4; i = i + 1) begin
                swap_req = 1'b0;
                repeat(4) @(posedge clock); #1;
                current_task = i;
                swap_req = 1'b1;
                @(posedge clock); #1;
                swap_req = 1'b0;
                vblank = 1'b1;
                @(posedge clock); #1;
                e_front = e_front ^ (1 << i);
                e_swap_pending = 4'b0000;
                vblank = 1'b0;
                compare_4b(swap_pending, e_swap_pending);
                compare_4b(u_frame_buffer.front, e_front);
            end

            repeat(10) begin
                repeat(2) begin
                    i = {$random} % 4;
                    swap_req = 1'b0;
                    repeat(4) @(posedge clock); #1;
                    current_task = i;
                    swap_req = 1'b1;
                    @(posedge clock); #1;
                    e_swap_pending |= 1 << i;
                end
                swap_req = 1'b0;
                vblank = 1'b1;
                @(posedge clock); #1;
                e_front = e_front ^ e_swap_pending;
                e_swap_pending = 4'b0000;
                vblank = 1'b0;
                repeat(2) begin
                    i = {$random} % 4;
                    swap_req = 1'b0;
                    repeat(4) @(posedge clock); #1;
                    current_task = i;
                    swap_req = 1'b1;
                    @(posedge clock); #1;
                    e_swap_pending |= 1 << i;
                end
                swap_req = 1'b0;
                compare_4b(swap_pending, e_swap_pending);
                compare_4b(u_frame_buffer.front, e_front);

                reset = 1'b1;
                @(posedge clock); #1;
                reset = 1'b0;
                e_swap_pending = 4'b0000;
                e_front = 4'b0000;
                compare_4b(swap_pending, e_swap_pending);
                compare_4b(u_frame_buffer.front, e_front);
            end

            for (i = 0; i < 4; i = i + 1) begin
                current_task = i;
                vblank = 1'b1;
                swap_req = 1'b1;
                @(posedge clock); #1;
                e_front = e_front ^ e_swap_pending;
                e_swap_pending = 1 << i;
                compare_4b(swap_pending, e_swap_pending);
                compare_4b(u_frame_buffer.front, e_front);
                vblank = 1'b0;
                swap_req = 1'b0;
                @(posedge clock); #1;
            end
        end
    endtask

    task test_write;
        integer rnd_task;
        begin
            init;
            repeat(20) begin
                write_word({$random} % 4, {$random} % 2400, $random);
            end
            rnd_task = {$random} % 4;
            compare_buffers_by_pixel(rnd_task);
            swap(rnd_task);
            compare_4b(u_frame_buffer.front, e_front);
            compare_buffers_by_pixel(rnd_task);
            repeat (100) begin
                repeat(20) begin
                    write_word({$random} % 4, {$random} % 2400, $random);
                end
                rnd_task = {$random} % 4;
                compare_buffers(rnd_task);
                swap(rnd_task);
                compare_4b(u_frame_buffer.front, e_front);
                compare_buffers(rnd_task);
            end
        end
    endtask

    initial begin
        test_swap;
        test_write;
        $display("PASS");
        $finish;
    end

endmodule
