// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: comb — 組合電路：套用輸入 → 等 settle → 檢查
// CSV (sim/golden/new_sp_selector.csv) 欄位順序:
//   new_sp_select,sp,fp,tos,r3,byte2,e_new_sp,name
// 注意: sim/golden/new_sp_selector.csv header 名稱不同 (只是提醒): new_sp≠e_new_sp
`timescale 1ns/1ps

module tb_new_sp_selector;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg  [2:0]   new_sp_select;
  reg  [31:0]  sp, fp, tos, r3;
  reg  [7:0]   byte2;
  reg  [2:0]   c_new_sp_select;
  reg  [31:0]  c_sp, c_fp, c_tos, c_r3;
  reg  [7:0]   c_byte2;
  // DUT 輸出
  wire [31:0]  new_sp;
  // 期望值 (x = 不在乎)
  reg  [31:0]  e_new_sp;

  reg [8*64-1:0] name;
  reg [8*512-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  new_sp_selector u_new_sp_selector (
    .new_sp_select(new_sp_select),
    .sp(sp),
    .fp(fp),
    .tos(tos),
    .r3(r3),
    .byte2(byte2),
    .new_sp(new_sp)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [31:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*6-1:0] sig;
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
      new_sp_select = c_new_sp_select;
      sp = c_sp;
      fp = c_fp;
      tos = c_tos;
      r3 = c_r3;
      byte2 = c_byte2;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("new_sp", new_sp, e_new_sp);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  new_sp_select=%h sp=%h fp=%h tos=%h r3=%h", new_sp_select, sp, fp, tos, r3);
        $display("      byte2=%h", byte2);
      end
    end
  endtask

  initial begin
    new_sp_select = 0;
    sp = 0;
    fp = 0;
    tos = 0;
    r3 = 0;
    byte2 = 0;

    fd = $fopen("sim/golden/new_sp_selector.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/new_sp_selector.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%s",
        c_new_sp_select, c_sp, c_fp, c_tos, c_r3,
        c_byte2, e_new_sp, name);

      if (n == 8) begin
        apply_inputs;
        #1;
        check_outputs;
        #9;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 8 fields", lineno, n);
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
