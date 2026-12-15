// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: comb — 組合電路：套用輸入 → 等 settle → 檢查
// CSV (sim/golden/runtime_check.csv) 欄位順序:
//   run_check,exec_check,byte2,imm16,tos,nos,r0,r1
//   fp,hl,env,new_hp,alu_overflow,e_run_fault,e_exec_fault,e_run_cause
//   e_exec_cause,name
// 注意: sim/golden/runtime_check.csv header 名稱不同 (只是提醒): run_fault≠e_run_fault, exec_fault≠e_exec_fault, run_cause≠e_run_cause, exec_cause≠e_exec_cause
`timescale 1ns/1ps

module tb_runtime_check;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg  [2:0]   run_check;
  reg  [4:0]   exec_check;
  reg  [7:0]   byte2;
  reg  [15:0]  imm16;
  reg  [31:0]  tos, nos, r0, r1, fp, hl;
  reg  [31:0]  env, new_hp;
  reg          alu_overflow;
  reg  [2:0]   c_run_check;
  reg  [4:0]   c_exec_check;
  reg  [7:0]   c_byte2;
  reg  [15:0]  c_imm16;
  reg  [31:0]  c_tos, c_nos, c_r0, c_r1, c_fp, c_hl;
  reg  [31:0]  c_env, c_new_hp;
  reg          c_alu_overflow;
  // DUT 輸出
  wire         run_fault, exec_fault;
  wire [7:0]   run_cause, exec_cause;
  // 期望值 (x = 不在乎)
  reg          e_run_fault, e_exec_fault;
  reg  [7:0]   e_run_cause, e_exec_cause;

  reg [8*64-1:0] name;
  reg [8*512-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  runtime_check u_runtime_check (
    .run_check(run_check),
    .exec_check(exec_check),
    .byte2(byte2),
    .imm16(imm16),
    .tos(tos),
    .nos(nos),
    .r0(r0),
    .r1(r1),
    .fp(fp),
    .hl(hl),
    .env(env),
    .new_hp(new_hp),
    .alu_overflow(alu_overflow),
    .run_fault(run_fault),
    .exec_fault(exec_fault),
    .run_cause(run_cause),
    .exec_cause(exec_cause)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [7:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*10-1:0] sig;
    input [7:0] got, want;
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
      run_check = c_run_check;
      exec_check = c_exec_check;
      byte2 = c_byte2;
      imm16 = c_imm16;
      tos = c_tos;
      nos = c_nos;
      r0 = c_r0;
      r1 = c_r1;
      fp = c_fp;
      hl = c_hl;
      env = c_env;
      new_hp = c_new_hp;
      alu_overflow = c_alu_overflow;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("run_fault", run_fault, e_run_fault);
      check("exec_fault", exec_fault, e_exec_fault);
      check("run_cause", run_cause, e_run_cause);
      check("exec_cause", exec_cause, e_exec_cause);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  run_check=%h exec_check=%h byte2=%h imm16=%h tos=%h", run_check, exec_check, byte2, imm16, tos);
        $display("      nos=%h r0=%h r1=%h fp=%h hl=%h", nos, r0, r1, fp, hl);
        $display("      env=%h new_hp=%h alu_overflow=%b", env, new_hp, alu_overflow);
      end
    end
  endtask

  initial begin
    run_check = 0;
    exec_check = 0;
    byte2 = 0;
    imm16 = 0;
    tos = 0;
    nos = 0;
    r0 = 0;
    r1 = 0;
    fp = 0;
    hl = 0;
    env = 0;
    new_hp = 0;
    alu_overflow = 0;

    fd = $fopen("sim/golden/runtime_check.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/runtime_check.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        c_run_check, c_exec_check, c_byte2, c_imm16, c_tos,
        c_nos, c_r0, c_r1, c_fp, c_hl,
        c_env, c_new_hp, c_alu_overflow, e_run_fault, e_exec_fault,
        e_run_cause, e_exec_cause, name);

      if (n == 18) begin
        apply_inputs;
        #1;
        check_outputs;
        #9;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 18 fields", lineno, n);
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
