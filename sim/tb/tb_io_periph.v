// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: seq_pre — 負緣套用輸入 → 等 settle → 檢查 (正緣之前的組合輸出)；下一個正緣才寫入
// CSV (sim/golden/io_periph.csv) 欄位順序:
//   address,reset,sw,key1,write_data,io_we,swap_pending,irq_accepted
//   io_re,vblank,halted,e_vblank_pending,e_io_readback,e_ledr,e_hex0,e_hex1
//   e_hex2,e_hex3,e_hex4,e_hex5,e_current_task,e_display_task,e_swap_req,name
`timescale 1ns/1ps

module tb_io_periph;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg  [31:0]  address, write_data;
  reg          reset, key1, io_we, irq_accepted, io_re, vblank;
  reg          halted;
  reg  [9:0]   sw;
  reg  [3:0]   swap_pending;
  reg  [31:0]  c_address, c_write_data;
  reg          c_reset, c_key1, c_io_we, c_irq_accepted, c_io_re, c_vblank;
  reg          c_halted;
  reg  [9:0]   c_sw;
  reg  [3:0]   c_swap_pending;
  // DUT 輸出
  wire         vblank_pending, swap_req;
  wire [31:0]  io_readback;
  wire [9:0]   ledr;
  wire [7:0]   hex0, hex1, hex2, hex3, hex4, hex5;
  wire [1:0]   current_task, display_task;
  // 期望值 (x = 不在乎)
  reg          e_vblank_pending, e_swap_req;
  reg  [31:0]  e_io_readback;
  reg  [9:0]   e_ledr;
  reg  [7:0]   e_hex0, e_hex1, e_hex2, e_hex3, e_hex4, e_hex5;
  reg  [1:0]   e_current_task, e_display_task;

  reg [8*64-1:0] name;
  reg [8*512-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  reg clk = 0;
  always #5 clk = ~clk;

  io_periph u_io_periph (
    .clk(clk),
    .address(address),
    .reset(reset),
    .sw(sw),
    .key1(key1),
    .write_data(write_data),
    .io_we(io_we),
    .swap_pending(swap_pending),
    .irq_accepted(irq_accepted),
    .io_re(io_re),
    .vblank(vblank),
    .halted(halted),
    .vblank_pending(vblank_pending),
    .io_readback(io_readback),
    .ledr(ledr),
    .hex0(hex0),
    .hex1(hex1),
    .hex2(hex2),
    .hex3(hex3),
    .hex4(hex4),
    .hex5(hex5),
    .current_task(current_task),
    .display_task(display_task),
    .swap_req(swap_req)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [31:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*14-1:0] sig;
    input [31:0] got, want;
    begin
      if (!match(got, want)) begin
        if (!line_bad)
          $display("FAIL line %0d (%0s)", lineno, name);
        line_bad = 1;
        $display("  %0s: got=%0h expected=%0h", sig, got, want);
      end
    end
  endtask

  task apply_inputs;
    begin
      address = c_address;
      reset = c_reset;
      sw = c_sw;
      key1 = c_key1;
      write_data = c_write_data;
      io_we = c_io_we;
      swap_pending = c_swap_pending;
      irq_accepted = c_irq_accepted;
      io_re = c_io_re;
      vblank = c_vblank;
      halted = c_halted;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("vblank_pending", vblank_pending, e_vblank_pending);
      check("io_readback", io_readback, e_io_readback);
      check("ledr", ledr, e_ledr);
      check("hex0", hex0, e_hex0);
      check("hex1", hex1, e_hex1);
      check("hex2", hex2, e_hex2);
      check("hex3", hex3, e_hex3);
      check("hex4", hex4, e_hex4);
      check("hex5", hex5, e_hex5);
      check("current_task", current_task, e_current_task);
      check("display_task", display_task, e_display_task);
      check("swap_req", swap_req, e_swap_req);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  address=%h reset=%b sw=%h key1=%b write_data=%h", address, reset, sw, key1, write_data);
        $display("      io_we=%b swap_pending=%h irq_accepted=%b io_re=%b vblank=%b", io_we, swap_pending, irq_accepted, io_re, vblank);
        $display("      halted=%b", halted);
      end
    end
  endtask

  initial begin
    address = 0;
    reset = 0;
    sw = 0;
    key1 = 0;
    write_data = 0;
    io_we = 0;
    swap_pending = 0;
    irq_accepted = 0;
    io_re = 0;
    vblank = 0;
    halted = 0;

    fd = $fopen("sim/golden/io_periph.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/io_periph.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        c_address, c_reset, c_sw, c_key1, c_write_data,
        c_io_we, c_swap_pending, c_irq_accepted, c_io_re, c_vblank,
        c_halted, e_vblank_pending, e_io_readback, e_ledr, e_hex0,
        e_hex1, e_hex2, e_hex3, e_hex4, e_hex5,
        e_current_task, e_display_task, e_swap_req, name);

      if (n == 24) begin
        @(negedge clk);
        apply_inputs;
        #1;          // 組合輸出穩定，下一個正緣才寫入
        check_outputs;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 24 fields", lineno, n);
        errors = errors + 1;
      end
    end

    @(posedge clk);   // 讓最後一列也寫進去
    #1;
    $fclose(fd);
    if (errors != 0)
      $fatal(1, "done, %0d errors", errors);
    $display("done, 0 errors");
    $finish;
  end
endmodule
