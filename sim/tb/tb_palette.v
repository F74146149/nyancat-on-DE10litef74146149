// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: comb — 組合電路：套用輸入 → 等 settle → 檢查
// CSV (sim/golden/palette.csv) 欄位順序:
//   idx,active,e_r,e_g,e_b,name
// 注意: sim/golden/palette.csv header 名稱不同 (只是提醒): r≠e_r, g≠e_g, b≠e_b
`timescale 1ns/1ps

module tb_palette;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg  [3:0]   idx;
  reg          active;
  reg  [3:0]   c_idx;
  reg          c_active;
  // DUT 輸出
  wire [3:0]   r, g, b;
  // 期望值 (x = 不在乎)
  reg  [3:0]   e_r, e_g, e_b;

  reg [8*64-1:0] name;
  reg [8*256-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  palette u_palette (
    .idx(idx),
    .active(active),
    .r(r),
    .g(g),
    .b(b)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [3:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*1-1:0] sig;
    input [3:0] got, want;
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
      idx = c_idx;
      active = c_active;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("r", r, e_r);
      check("g", g, e_g);
      check("b", b, e_b);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  idx=%h active=%b", idx, active);
      end
    end
  endtask

  initial begin
    idx = 0;
    active = 0;

    fd = $fopen("sim/golden/palette.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/palette.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%s",
        c_idx, c_active, e_r, e_g, e_b,
        name);

      if (n == 6) begin
        apply_inputs;
        #1;
        check_outputs;
        #9;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 6 fields", lineno, n);
        errors = errors + 1;
      end
    end

    $fclose(fd);
    if (errors != 0)
      $fatal(1, "done, %0d errors", errors);
    $display("done, 0 errors");
    $finish;
  end
endmodule
