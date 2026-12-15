// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: comb — 組合電路：套用輸入 → 等 settle → 檢查
// CSV (sim/golden/write_data_selector.csv) 欄位順序:
//   write_data_select,bus_select,stack_cache_slot,tos,nos,fp,env,pc
//   byte2,imm16,e_write_data,name
// 注意: sim/golden/write_data_selector.csv header 名稱不同 (只是提醒): write_data≠e_write_data
`timescale 1ns/1ps

module tb_write_data_selector;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg  [3:0]   write_data_select;
  reg  [1:0]   bus_select;
  reg          stack_cache_slot;
  reg  [31:0]  tos, nos, fp, env, pc;
  reg  [7:0]   byte2;
  reg  [15:0]  imm16;
  reg  [3:0]   c_write_data_select;
  reg  [1:0]   c_bus_select;
  reg          c_stack_cache_slot;
  reg  [31:0]  c_tos, c_nos, c_fp, c_env, c_pc;
  reg  [7:0]   c_byte2;
  reg  [15:0]  c_imm16;
  // DUT 輸出
  wire [31:0]  write_data;
  // 期望值 (x = 不在乎)
  reg  [31:0]  e_write_data;

  reg [8*64-1:0] name;
  reg [8*512-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  write_data_selector u_write_data_selector (
    .write_data_select(write_data_select),
    .bus_select(bus_select),
    .stack_cache_slot(stack_cache_slot),
    .tos(tos),
    .nos(nos),
    .fp(fp),
    .env(env),
    .pc(pc),
    .byte2(byte2),
    .imm16(imm16),
    .write_data(write_data)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [31:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*10-1:0] sig;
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
      write_data_select = c_write_data_select;
      bus_select = c_bus_select;
      stack_cache_slot = c_stack_cache_slot;
      tos = c_tos;
      nos = c_nos;
      fp = c_fp;
      env = c_env;
      pc = c_pc;
      byte2 = c_byte2;
      imm16 = c_imm16;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("write_data", write_data, e_write_data);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  write_data_select=%h bus_select=%h stack_cache_slot=%b tos=%h nos=%h", write_data_select, bus_select, stack_cache_slot, tos, nos);
        $display("      fp=%h env=%h pc=%h byte2=%h imm16=%h", fp, env, pc, byte2, imm16);
      end
    end
  endtask

  initial begin
    write_data_select = 0;
    bus_select = 0;
    stack_cache_slot = 0;
    tos = 0;
    nos = 0;
    fp = 0;
    env = 0;
    pc = 0;
    byte2 = 0;
    imm16 = 0;

    fd = $fopen("sim/golden/write_data_selector.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/write_data_selector.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        c_write_data_select, c_bus_select, c_stack_cache_slot, c_tos, c_nos,
        c_fp, c_env, c_pc, c_byte2, c_imm16,
        e_write_data, name);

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
