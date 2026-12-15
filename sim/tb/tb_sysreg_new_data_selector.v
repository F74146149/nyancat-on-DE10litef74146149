// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: comb — 組合電路：套用輸入 → 等 settle → 檢查
// CSV (sim/golden/sysreg_new_data_selector.csv) 欄位順序:
//   sysreg_op,tos,sp,r0,r1,new_hp,e_fp_write_data,e_env_write_data
//   e_hp_write_data,name
// 注意: sim/golden/sysreg_new_data_selector.csv header 名稱不同 (只是提醒): fp_write_data≠e_fp_write_data, env_write_data≠e_env_write_data, hp_write_data≠e_hp_write_data
`timescale 1ns/1ps

module tb_sysreg_new_data_selector;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg  [3:0]   sysreg_op;
  reg  [31:0]  tos, sp, r0, r1, new_hp;
  reg  [3:0]   c_sysreg_op;
  reg  [31:0]  c_tos, c_sp, c_r0, c_r1, c_new_hp;
  // DUT 輸出
  wire [31:0]  fp_write_data, env_write_data, hp_write_data;
  // 期望值 (x = 不在乎)
  reg  [31:0]  e_fp_write_data, e_env_write_data, e_hp_write_data;

  reg [8*64-1:0] name;
  reg [8*512-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  sysreg_new_data_selector u_sysreg_new_data_selector (
    .sysreg_op(sysreg_op),
    .tos(tos),
    .sp(sp),
    .r0(r0),
    .r1(r1),
    .new_hp(new_hp),
    .fp_write_data(fp_write_data),
    .env_write_data(env_write_data),
    .hp_write_data(hp_write_data)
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
      sysreg_op = c_sysreg_op;
      tos = c_tos;
      sp = c_sp;
      r0 = c_r0;
      r1 = c_r1;
      new_hp = c_new_hp;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("fp_write_data", fp_write_data, e_fp_write_data);
      check("env_write_data", env_write_data, e_env_write_data);
      check("hp_write_data", hp_write_data, e_hp_write_data);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  sysreg_op=%h tos=%h sp=%h r0=%h r1=%h", sysreg_op, tos, sp, r0, r1);
        $display("      new_hp=%h", new_hp);
      end
    end
  endtask

  initial begin
    sysreg_op = 0;
    tos = 0;
    sp = 0;
    r0 = 0;
    r1 = 0;
    new_hp = 0;

    fd = $fopen("sim/golden/sysreg_new_data_selector.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/sysreg_new_data_selector.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        c_sysreg_op, c_tos, c_sp, c_r0, c_r1,
        c_new_hp, e_fp_write_data, e_env_write_data, e_hp_write_data, name);

      if (n == 10) begin
        apply_inputs;
        #1;
        check_outputs;
        #9;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 10 fields", lineno, n);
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
