// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: comb — 組合電路：套用輸入 → 等 settle → 檢查
// CSV (sim/golden/result_selector.csv) 欄位順序:
//   result_select,result_const,alu_out,tos,nos,r0,r1,sp
//   fp,hp,hl,env,gb,epc,cause,status
//   e_new_tos,name
// 注意: sim/golden/result_selector.csv header 名稱不同 (只是提醒): new_tos≠e_new_tos
`timescale 1ns/1ps

module tb_result_selector;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg  [4:0]   result_select;
  reg  [31:0]  result_const, alu_out, tos, nos, r0, r1;
  reg  [31:0]  sp, fp, hp, hl, env, gb;
  reg  [31:0]  epc, cause, status;
  reg  [4:0]   c_result_select;
  reg  [31:0]  c_result_const, c_alu_out, c_tos, c_nos, c_r0, c_r1;
  reg  [31:0]  c_sp, c_fp, c_hp, c_hl, c_env, c_gb;
  reg  [31:0]  c_epc, c_cause, c_status;
  // DUT 輸出
  wire [31:0]  new_tos;
  // 期望值 (x = 不在乎)
  reg  [31:0]  e_new_tos;

  reg [8*64-1:0] name;
  reg [8*512-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  result_selector u_result_selector (
    .result_select(result_select),
    .result_const(result_const),
    .alu_out(alu_out),
    .tos(tos),
    .nos(nos),
    .r0(r0),
    .r1(r1),
    .sp(sp),
    .fp(fp),
    .hp(hp),
    .hl(hl),
    .env(env),
    .gb(gb),
    .epc(epc),
    .cause(cause),
    .status(status),
    .new_tos(new_tos)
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
      result_select = c_result_select;
      result_const = c_result_const;
      alu_out = c_alu_out;
      tos = c_tos;
      nos = c_nos;
      r0 = c_r0;
      r1 = c_r1;
      sp = c_sp;
      fp = c_fp;
      hp = c_hp;
      hl = c_hl;
      env = c_env;
      gb = c_gb;
      epc = c_epc;
      cause = c_cause;
      status = c_status;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("new_tos", new_tos, e_new_tos);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  result_select=%h result_const=%h alu_out=%h tos=%h nos=%h", result_select, result_const, alu_out, tos, nos);
        $display("      r0=%h r1=%h sp=%h fp=%h hp=%h", r0, r1, sp, fp, hp);
        $display("      hl=%h env=%h gb=%h epc=%h cause=%h", hl, env, gb, epc, cause);
        $display("      status=%h", status);
      end
    end
  endtask

  initial begin
    result_select = 0;
    result_const = 0;
    alu_out = 0;
    tos = 0;
    nos = 0;
    r0 = 0;
    r1 = 0;
    sp = 0;
    fp = 0;
    hp = 0;
    hl = 0;
    env = 0;
    gb = 0;
    epc = 0;
    cause = 0;
    status = 0;

    fd = $fopen("sim/golden/result_selector.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/result_selector.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        c_result_select, c_result_const, c_alu_out, c_tos, c_nos,
        c_r0, c_r1, c_sp, c_fp, c_hp,
        c_hl, c_env, c_gb, c_epc, c_cause,
        c_status, e_new_tos, name);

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
