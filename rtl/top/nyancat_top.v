module nyancat_top (
    input  wire       CLOCK_50,
    input  wire [1:0] KEY,
    input  wire [9:0] SW,
    output wire [7:0] HEX0,
    output wire [7:0] HEX1,
    output wire [7:0] HEX2,
    output wire [7:0] HEX3,
    output wire [7:0] HEX4,
    output wire [7:0] HEX5,
    output wire [9:0] LEDR,
    output wire [3:0] VGA_R,
    output wire [3:0] VGA_G,
    output wire [3:0] VGA_B,
    output wire       VGA_HS,
    output wire       VGA_VS
);

    // ===== 時脈和 reset =====
    wire clk;
    wire locked;
    wire reset;

    // ===== 匯流排 =====
    wire [31:0] address;
    wire [31:0] write_data;
    wire        read_enable;
    wire        write_enable;
    wire        ram_we;
    wire        io_re;
    wire        io_we;
    wire [31:0] ram_readback;
    wire [31:0] io_readback;
    wire [31:0] cpu_readback;
    wire        wait_request;

    // ===== 中斷、停機、板上 I/O =====
    wire vblank_pending;
    wire irq_accepted;
    wire halted;
    wire vblank;

    // ===== 先接固定值的 =====
    // 之後接上 sdram_bridge、frame_buffer、VGA 時，把這些固定值換掉
    wire [31:0] sdram_readback = 32'd0;
    wire [3:0]  swap_pending   = 4'd0;

    assign VGA_R  = 4'd0;
    assign VGA_G  = 4'd0;
    assign VGA_B  = 4'd0;
    assign VGA_HS = 1'b1;
    assign VGA_VS = 1'b1;

    // ===== 先留空的輸出 =====
    // 在下面的例化裡以 .port() 留空：
    //   bus_decoder: sel_ram, sel_io, sel_fb, sel_sdram（不用接）
    //   bus_decoder: fb_we    -> 之後接 frame_buffer
    //   bus_decoder: sdram_re -> 之後接 sdram_bridge
    //   io_periph:   current_task, display_task, swap_req -> 之後接 frame_buffer

    // ===== 接線 =====
    clk_gen u_clk_gen (
        .CLOCK_50 (CLOCK_50),
        .clk      (clk),
        .locked   (locked)
    );

    reset_gen u_reset_gen (
        .clk     (clk),
        .locked  (locked),
        .rst_btn (KEY[0]),
        .reset   (reset)
    );

    cpu u_cpu (
        .clock        (clk),
        .reset        (reset),
        .address      (address),
        .write_data   (write_data),
        .read_enable  (read_enable),
        .write_enable (write_enable),
        .readback     (cpu_readback),
        .wait_request (wait_request),
        .vblank       (vblank_pending),
        .irq_accepted (irq_accepted),
        .halted       (halted)
    );

    bus_decoder u_bus_decoder (
        .clk            (clk),
        .reset          (reset),
        .address        (address),
        .read_enable    (read_enable),
        .write_enable   (write_enable),
        .ram_readback   (ram_readback),
        .io_readback    (io_readback),
        .sdram_readback (sdram_readback),
        .readback       (cpu_readback),
        .wait_request   (wait_request),
        .ram_we         (ram_we),
        .io_re          (io_re),
        .io_we          (io_we),
        .sel_ram        (),
        .sel_io         (),
        .sel_fb         (),
        .sel_sdram      (),
        .fb_we          (),
        .sdram_re       ()
    );

    main_ram u_main_ram (
        .clock        (clk),
        .address      (address),
        .write_data   (write_data),
        .write_enable (ram_we),
        .readback     (ram_readback)
    );

    io_periph u_io_periph (
        .clk            (clk),
        .reset          (reset),
        .address        (address),
        .write_data     (write_data),
        .io_re          (io_re),
        .io_we          (io_we),
        .io_readback    (io_readback),
        .vblank         (vblank),
        .vblank_pending (vblank_pending),
        .irq_accepted   (irq_accepted),
        .halted         (halted),
        .swap_pending   (swap_pending),
        .sw             (SW),
        .key1           (KEY[1]),
        .ledr           (LEDR),
        .hex0           (HEX0),
        .hex1           (HEX1),
        .hex2           (HEX2),
        .hex3           (HEX3),
        .hex4           (HEX4),
        .hex5           (HEX5),
        .current_task   (),
        .display_task   (),
        .swap_req       ()
    );

    vga_timing u_vga_timing (
        .clock   (clk),
        .reset   (reset),
        .x       (),
        .y       (),
        .active  (),
        .hsync   (),
        .vsync   (),
        .vblank  (vblank)
    );

endmodule
