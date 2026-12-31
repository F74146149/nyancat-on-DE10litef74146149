// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: seq_pre — 負緣套用輸入 → 等 settle → 檢查 (正緣之前的組合輸出)；下一個正緣才寫入
// CSV (sim/golden/vga_sync_delay.csv) 欄位順序:
//   reset,active_in,hsync_in,vsync_in,e_active,e_hsync,e_vsync,name
// 注意: sim/golden/vga_sync_delay.csv header 名稱不同 (只是提醒): active≠e_active, hsync≠e_hsync, vsync≠e_vsync
`timescale 1ns/1ps

module tb_vga_sync_delay;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg          reset, active_in, hsync_in, vsync_in;
  reg          c_reset, c_active_in, c_hsync_in, c_vsync_in;
  // DUT 輸出
  wire         active, hsync, vsync;
  // 期望值 (x = 不在乎)
  reg          e_active, e_hsync, e_vsync;

  reg [8*64-1:0] name;
  reg [8*256-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  reg clock = 0;
  always #5 clock = ~clock;

  vga_sync_delay u_vga_sync_delay (
    .clock(clock),
    .reset(reset),
    .active_in(active_in),
    .hsync_in(hsync_in),
    .vsync_in(vsync_in),
    .active(active),
    .hsync(hsync),
    .vsync(vsync)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [0:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*6-1:0] sig;
    input [0:0] got, want;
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
      reset = c_reset;
      active_in = c_active_in;
      hsync_in = c_hsync_in;
      vsync_in = c_vsync_in;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("active", active, e_active);
      check("hsync", hsync, e_hsync);
      check("vsync", vsync, e_vsync);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  reset=%b active_in=%b hsync_in=%b vsync_in=%b", reset, active_in, hsync_in, vsync_in);
      end
    end
  endtask

  initial begin
    reset = 0;
    active_in = 0;
    hsync_in = 0;
    vsync_in = 0;

    fd = $fopen("sim/golden/vga_sync_delay.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/vga_sync_delay.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%s",
        c_reset, c_active_in, c_hsync_in, c_vsync_in, e_active,
        e_hsync, e_vsync, name);

      if (n == 8) begin
        @(negedge clock);
        apply_inputs;
        #1;          // 組合輸出穩定，下一個正緣才寫入
        check_outputs;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 8 fields", lineno, n);
        errors = errors + 1;
      end
    end

    @(posedge clock);   // 讓最後一列也寫進去
    #1;
    $fclose(fd);
    if (errors != 0)
      $fatal(1, "done, %0d errors", errors);
    $display("done, 0 errors");
    $finish;
  end
endmodule
