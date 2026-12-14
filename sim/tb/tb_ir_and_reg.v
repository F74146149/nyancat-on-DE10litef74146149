// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: seq — 負緣套用輸入 → 正緣 DUT 取樣 → 等 settle → 檢查暫存器結果
// CSV (sim/golden/ir_and_reg.csv) 欄位順序:
//   ir_load,readback,reg_load,inst_nth_rd,forwarded_readback,e_ir,e_r0,e_r1
//   e_r2,e_r3,name
// 注意: sim/golden/ir_and_reg.csv header 名稱不同 (只是提醒): ir≠e_ir, r0≠e_r0, r1≠e_r1, r2≠e_r2, r3≠e_r3
`timescale 1ns/1ps

module tb_ir_and_reg;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg          ir_load, reg_load;
  reg  [31:0]  readback, forwarded_readback;
  reg  [1:0]   inst_nth_rd;
  reg          c_ir_load, c_reg_load;
  reg  [31:0]  c_readback, c_forwarded_readback;
  reg  [1:0]   c_inst_nth_rd;
  // DUT 輸出
  wire [31:0]  ir, r0, r1, r2, r3;
  // 期望值 (x = 不在乎)
  reg  [31:0]  e_ir, e_r0, e_r1, e_r2, e_r3;

  reg [8*64-1:0] name;
  reg [8*512-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  reg clock = 0;
  always #5 clock = ~clock;

  ir_and_reg u_ir_and_reg (
    .clock(clock),
    .ir_load(ir_load),
    .readback(readback),
    .reg_load(reg_load),
    .inst_nth_rd(inst_nth_rd),
    .forwarded_readback(forwarded_readback),
    .ir(ir),
    .r0(r0),
    .r1(r1),
    .r2(r2),
    .r3(r3)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [31:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*2-1:0] sig;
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
      ir_load = c_ir_load;
      readback = c_readback;
      reg_load = c_reg_load;
      inst_nth_rd = c_inst_nth_rd;
      forwarded_readback = c_forwarded_readback;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("ir", ir, e_ir);
      check("r0", r0, e_r0);
      check("r1", r1, e_r1);
      check("r2", r2, e_r2);
      check("r3", r3, e_r3);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  ir_load=%b readback=%h reg_load=%b inst_nth_rd=%h forwarded_readback=%h", ir_load, readback, reg_load, inst_nth_rd, forwarded_readback);
      end
    end
  endtask

  initial begin
    ir_load = 0;
    readback = 0;
    reg_load = 0;
    inst_nth_rd = 0;
    forwarded_readback = 0;

    fd = $fopen("sim/golden/ir_and_reg.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/ir_and_reg.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%d,%h,%h,%h,%h,%h,%h,%s",
        c_ir_load, c_readback, c_reg_load, c_inst_nth_rd, c_forwarded_readback,
        e_ir, e_r0, e_r1, e_r2, e_r3,
        name);

      if (n == 11) begin
        @(negedge clock);   // 負緣改輸入，避開正緣的 race
        apply_inputs;
        @(posedge clock);   // DUT 在這個正緣取樣
        #1;          // 等 non-blocking assignment 更新完
        check_outputs;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 11 fields", lineno, n);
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
