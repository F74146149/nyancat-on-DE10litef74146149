// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: seq — 負緣套用輸入 → 正緣 DUT 取樣 → 等 settle → 檢查暫存器結果
// CSV (sim/golden/sysreg.csv) 欄位順序:
//   reset,sysreg_op,commit,fp_write_data,env_write_data,hp_write_data,tos,e_fp
//   e_hp,e_hl,e_env,e_gb,name
// 注意: sim/golden/sysreg.csv header 名稱不同 (只是提醒): fp≠e_fp, hp≠e_hp, hl≠e_hl, env≠e_env, gb≠e_gb
`timescale 1ns/1ps

module tb_sysreg;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg          reset, commit;
  reg  [3:0]   sysreg_op;
  reg  [31:0]  fp_write_data, env_write_data, hp_write_data, tos;
  reg          c_reset, c_commit;
  reg  [3:0]   c_sysreg_op;
  reg  [31:0]  c_fp_write_data, c_env_write_data, c_hp_write_data, c_tos;
  // DUT 輸出
  wire [31:0]  fp, hp, hl, env, gb;
  // 期望值 (x = 不在乎)
  reg  [31:0]  e_fp, e_hp, e_hl, e_env, e_gb;

  reg [8*64-1:0] name;
  reg [8*512-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  reg clock = 0;
  always #5 clock = ~clock;

  sysreg u_sysreg (
    .clock(clock),
    .reset(reset),
    .sysreg_op(sysreg_op),
    .commit(commit),
    .fp_write_data(fp_write_data),
    .env_write_data(env_write_data),
    .hp_write_data(hp_write_data),
    .tos(tos),
    .fp(fp),
    .hp(hp),
    .hl(hl),
    .env(env),
    .gb(gb)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [31:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*3-1:0] sig;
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
      reset = c_reset;
      sysreg_op = c_sysreg_op;
      commit = c_commit;
      fp_write_data = c_fp_write_data;
      env_write_data = c_env_write_data;
      hp_write_data = c_hp_write_data;
      tos = c_tos;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("fp", fp, e_fp);
      check("hp", hp, e_hp);
      check("hl", hl, e_hl);
      check("env", env, e_env);
      check("gb", gb, e_gb);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  reset=%b sysreg_op=%h commit=%b fp_write_data=%h env_write_data=%h", reset, sysreg_op, commit, fp_write_data, env_write_data);
        $display("      hp_write_data=%h tos=%h", hp_write_data, tos);
      end
    end
  endtask

  initial begin
    reset = 0;
    sysreg_op = 0;
    commit = 0;
    fp_write_data = 0;
    env_write_data = 0;
    hp_write_data = 0;
    tos = 0;

    fd = $fopen("sim/golden/sysreg.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/sysreg.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        c_reset, c_sysreg_op, c_commit, c_fp_write_data, c_env_write_data,
        c_hp_write_data, c_tos, e_fp, e_hp, e_hl,
        e_env, e_gb, name);

      if (n == 13) begin
        @(negedge clock);   // 負緣改輸入，避開正緣的 race
        apply_inputs;
        @(posedge clock);   // DUT 在這個正緣取樣
        #1;          // 等 non-blocking assignment 更新完
        check_outputs;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 13 fields", lineno, n);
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
