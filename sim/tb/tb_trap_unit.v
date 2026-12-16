// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: seq — 負緣套用輸入 → 正緣 DUT 取樣 → 等 settle → 檢查暫存器結果
// CSV (sim/golden/trap_unit.csv) 欄位順序:
//   reset,sysreg_op,commit,goto_trap,goto_irq,trap_src,pc,tos
//   byte2,run_cause,exec_cause,e_epc,e_cause,e_status,e_ie,e_in_trap
//   e_trap_entrypoint,name
// 注意: sim/golden/trap_unit.csv header 名稱不同 (只是提醒): epc≠e_epc, cause≠e_cause, status≠e_status, ie≠e_ie, in_trap≠e_in_trap, trap_entrypoint≠e_trap_entrypoint
`timescale 1ns/1ps

module tb_trap_unit;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg          reset, commit, goto_trap, goto_irq;
  reg  [3:0]   sysreg_op;
  reg  [1:0]   trap_src;
  reg  [31:0]  pc, tos;
  reg  [7:0]   byte2, run_cause, exec_cause;
  reg          c_reset, c_commit, c_goto_trap, c_goto_irq;
  reg  [3:0]   c_sysreg_op;
  reg  [1:0]   c_trap_src;
  reg  [31:0]  c_pc, c_tos;
  reg  [7:0]   c_byte2, c_run_cause, c_exec_cause;
  // DUT 輸出
  wire [31:0]  epc, cause, status, trap_entrypoint;
  wire         ie, in_trap;
  // 期望值 (x = 不在乎)
  reg  [31:0]  e_epc, e_cause, e_status, e_trap_entrypoint;
  reg          e_ie, e_in_trap;

  reg [8*64-1:0] name;
  reg [8*512-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  reg clock = 0;
  always #5 clock = ~clock;

  trap_unit u_trap_unit (
    .clock(clock),
    .reset(reset),
    .sysreg_op(sysreg_op),
    .commit(commit),
    .goto_trap(goto_trap),
    .goto_irq(goto_irq),
    .trap_src(trap_src),
    .pc(pc),
    .tos(tos),
    .byte2(byte2),
    .run_cause(run_cause),
    .exec_cause(exec_cause),
    .epc(epc),
    .cause(cause),
    .status(status),
    .ie(ie),
    .in_trap(in_trap),
    .trap_entrypoint(trap_entrypoint)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [31:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*15-1:0] sig;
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
      goto_trap = c_goto_trap;
      goto_irq = c_goto_irq;
      trap_src = c_trap_src;
      pc = c_pc;
      tos = c_tos;
      byte2 = c_byte2;
      run_cause = c_run_cause;
      exec_cause = c_exec_cause;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("epc", epc, e_epc);
      check("cause", cause, e_cause);
      check("status", status, e_status);
      check("ie", ie, e_ie);
      check("in_trap", in_trap, e_in_trap);
      check("trap_entrypoint", trap_entrypoint, e_trap_entrypoint);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  reset=%b sysreg_op=%h commit=%b goto_trap=%b goto_irq=%b", reset, sysreg_op, commit, goto_trap, goto_irq);
        $display("      trap_src=%h pc=%h tos=%h byte2=%h run_cause=%h", trap_src, pc, tos, byte2, run_cause);
        $display("      exec_cause=%h", exec_cause);
      end
    end
  endtask

  initial begin
    reset = 0;
    sysreg_op = 0;
    commit = 0;
    goto_trap = 0;
    goto_irq = 0;
    trap_src = 0;
    pc = 0;
    tos = 0;
    byte2 = 0;
    run_cause = 0;
    exec_cause = 0;

    fd = $fopen("sim/golden/trap_unit.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/trap_unit.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        c_reset, c_sysreg_op, c_commit, c_goto_trap, c_goto_irq,
        c_trap_src, c_pc, c_tos, c_byte2, c_run_cause,
        c_exec_cause, e_epc, e_cause, e_status, e_ie,
        e_in_trap, e_trap_entrypoint, name);

      if (n == 18) begin
        @(negedge clock);   // 負緣改輸入，避開正緣的 race
        apply_inputs;
        @(posedge clock);   // DUT 在這個正緣取樣
        #1;          // 等 non-blocking assignment 更新完
        check_outputs;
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
