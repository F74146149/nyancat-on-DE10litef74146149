// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: comb — 組合電路：套用輸入 → 等 settle → 檢查
// CSV (sim/golden/pc_selector.csv) 欄位順序:
//   pc_select,goto_trap,goto_irq,pc,imm16,tos,r0,r2
//   epc,trap_entrypoint,e_new_pc,name
// 注意: sim/golden/pc_selector.csv header 名稱不同 (只是提醒): new_pc≠e_new_pc
`timescale 1ns/1ps

module tb_pc_selector;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg  [2:0]   pc_select;
  reg          goto_trap, goto_irq;
  reg  [31:0]  pc, tos, r0, r2, epc, trap_entrypoint;
  reg  [15:0]  imm16;
  reg  [2:0]   c_pc_select;
  reg          c_goto_trap, c_goto_irq;
  reg  [31:0]  c_pc, c_tos, c_r0, c_r2, c_epc, c_trap_entrypoint;
  reg  [15:0]  c_imm16;
  // DUT 輸出
  wire [31:0]  new_pc;
  // 期望值 (x = 不在乎)
  reg  [31:0]  e_new_pc;

  reg [8*64-1:0] name;
  reg [8*512-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  pc_selector u_pc_selector (
    .pc_select(pc_select),
    .goto_trap(goto_trap),
    .goto_irq(goto_irq),
    .pc(pc),
    .imm16(imm16),
    .tos(tos),
    .r0(r0),
    .r2(r2),
    .epc(epc),
    .trap_entrypoint(trap_entrypoint),
    .new_pc(new_pc)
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
      pc_select = c_pc_select;
      goto_trap = c_goto_trap;
      goto_irq = c_goto_irq;
      pc = c_pc;
      imm16 = c_imm16;
      tos = c_tos;
      r0 = c_r0;
      r2 = c_r2;
      epc = c_epc;
      trap_entrypoint = c_trap_entrypoint;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("new_pc", new_pc, e_new_pc);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  pc_select=%h goto_trap=%b goto_irq=%b pc=%h imm16=%h", pc_select, goto_trap, goto_irq, pc, imm16);
        $display("      tos=%h r0=%h r2=%h epc=%h trap_entrypoint=%h", tos, r0, r2, epc, trap_entrypoint);
      end
    end
  endtask

  initial begin
    pc_select = 0;
    goto_trap = 0;
    goto_irq = 0;
    pc = 0;
    imm16 = 0;
    tos = 0;
    r0 = 0;
    r2 = 0;
    epc = 0;
    trap_entrypoint = 0;

    fd = $fopen("sim/golden/pc_selector.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/pc_selector.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        c_pc_select, c_goto_trap, c_goto_irq, c_pc, c_imm16,
        c_tos, c_r0, c_r2, c_epc, c_trap_entrypoint,
        e_new_pc, name);

      if (n == 12) begin
        apply_inputs;
        #1;
        check_outputs;
        #9;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 12 fields", lineno, n);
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
