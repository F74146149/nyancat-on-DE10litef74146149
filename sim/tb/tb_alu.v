// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: comb — 組合電路：套用輸入 → 等 settle → 檢查
// CSV (sim/golden/alu.csv) 欄位順序:
//   opcode,in1,in2,e_out,e_overflow,name
// 注意: sim/golden/alu.csv header 名稱不同 (只是提醒): out≠e_out, overflow≠e_overflow
`timescale 1ns/1ps

module tb_alu;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg  [7:0]   opcode;
  reg  [31:0]  in1, in2;
  reg  [7:0]   c_opcode;
  reg  [31:0]  c_in1, c_in2;
  // DUT 輸出
  wire [31:0]  out;
  wire         overflow;
  // 期望值 (x = 不在乎)
  reg  [31:0]  e_out;
  reg          e_overflow;

  reg [8*64-1:0] name;
  reg [8*256-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  alu u_alu (
    .opcode(opcode),
    .in1(in1),
    .in2(in2),
    .out(out),
    .overflow(overflow)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [31:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*8-1:0] sig;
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
      opcode = c_opcode;
      in1 = c_in1;
      in2 = c_in2;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("out", out, e_out);
      check("overflow", overflow, e_overflow);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  opcode=%h in1=%h in2=%h", opcode, in1, in2);
      end
    end
  endtask

  initial begin
    opcode = 0;
    in1 = 0;
    in2 = 0;

    fd = $fopen("sim/golden/alu.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/alu.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%s",
        c_opcode, c_in1, c_in2, e_out, e_overflow,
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
