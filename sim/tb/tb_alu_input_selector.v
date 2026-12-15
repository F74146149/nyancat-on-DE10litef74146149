// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: comb — 組合電路：套用輸入 → 等 settle → 檢查
// CSV (sim/golden/alu_input_selector.csv) 欄位順序:
//   alu_two_args,tos,nos,byte2,e_alu_in1,e_alu_in2,name
// 注意: sim/golden/alu_input_selector.csv header 名稱不同 (只是提醒): alu_in1≠e_alu_in1, alu_in2≠e_alu_in2
`timescale 1ns/1ps

module tb_alu_input_selector;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg          alu_two_args;
  reg  [31:0]  tos, nos;
  reg  [7:0]   byte2;
  reg          c_alu_two_args;
  reg  [31:0]  c_tos, c_nos;
  reg  [7:0]   c_byte2;
  // DUT 輸出
  wire [31:0]  alu_in1, alu_in2;
  // 期望值 (x = 不在乎)
  reg  [31:0]  e_alu_in1, e_alu_in2;

  reg [8*64-1:0] name;
  reg [8*256-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  alu_input_selector u_alu_input_selector (
    .alu_two_args(alu_two_args),
    .tos(tos),
    .nos(nos),
    .byte2(byte2),
    .alu_in1(alu_in1),
    .alu_in2(alu_in2)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [31:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*7-1:0] sig;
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
      alu_two_args = c_alu_two_args;
      tos = c_tos;
      nos = c_nos;
      byte2 = c_byte2;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("alu_in1", alu_in1, e_alu_in1);
      check("alu_in2", alu_in2, e_alu_in2);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  alu_two_args=%b tos=%h nos=%h byte2=%h", alu_two_args, tos, nos, byte2);
      end
    end
  endtask

  initial begin
    alu_two_args = 0;
    tos = 0;
    nos = 0;
    byte2 = 0;

    fd = $fopen("sim/golden/alu_input_selector.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/alu_input_selector.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%s",
        c_alu_two_args, c_tos, c_nos, c_byte2, e_alu_in1,
        e_alu_in2, name);

      if (n == 7) begin
        apply_inputs;
        #1;
        check_outputs;
        #9;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 7 fields", lineno, n);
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
