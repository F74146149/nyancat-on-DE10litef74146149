// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: seq_pre — 負緣套用輸入 → 等 settle → 檢查 (正緣之前的組合輸出)；下一個正緣才寫入
// CSV (sim/golden/stack_unit.csv) 欄位順序:
//   reset,required_stack_cache_count,stack_op,new_tos,new_sp,stack_cache_load,nth_writeback,commit
//   readback,address,write_data,write_enable,count,e_sp,e_tos,e_nos
//   e_stack_cache_refill_count,e_stack_cache_writeback_count,e_stack_cache_slot,e_forwarded_readback,name
// 注意: sim/golden/stack_unit.csv header 名稱不同 (只是提醒): sp≠e_sp, tos≠e_tos, nos≠e_nos, stack_cache_refill_count≠e_stack_cache_refill_count, stack_cache_writeback_count≠e_stack_cache_writeback_count, stack_cache_slot≠e_stack_cache_slot
`timescale 1ns/1ps

module tb_stack_unit;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg          reset, stack_cache_load, nth_writeback, commit, write_enable;
  reg  [1:0]   required_stack_cache_count;
  reg  [3:0]   stack_op;
  reg  [31:0]  new_tos, new_sp, readback, address, write_data;
  reg          c_reset, c_stack_cache_load, c_nth_writeback, c_commit, c_write_enable;
  reg  [1:0]   c_required_stack_cache_count;
  reg  [3:0]   c_stack_op;
  reg  [31:0]  c_new_tos, c_new_sp, c_readback, c_address, c_write_data;
  // DUT 輸出
  wire [31:0]  sp, tos, nos, forwarded_readback;
  wire [1:0]   stack_cache_refill_count, stack_cache_writeback_count;
  wire         stack_cache_slot;
  // 期望值 (x = 不在乎)
  reg  [31:0]  e_sp, e_tos, e_nos, e_forwarded_readback;
  reg  [1:0]   e_stack_cache_refill_count, e_stack_cache_writeback_count;
  reg          e_stack_cache_slot;
  // 只用來印出的欄位
  reg  [1:0]   i_count;

  reg [8*64-1:0] name;
  reg [8*512-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  reg clock = 0;
  always #5 clock = ~clock;

  stack_unit u_stack_unit (
    .clock(clock),
    .reset(reset),
    .required_stack_cache_count(required_stack_cache_count),
    .stack_op(stack_op),
    .new_tos(new_tos),
    .new_sp(new_sp),
    .stack_cache_load(stack_cache_load),
    .nth_writeback(nth_writeback),
    .commit(commit),
    .readback(readback),
    .address(address),
    .write_data(write_data),
    .write_enable(write_enable),
    .sp(sp),
    .tos(tos),
    .nos(nos),
    .stack_cache_refill_count(stack_cache_refill_count),
    .stack_cache_writeback_count(stack_cache_writeback_count),
    .stack_cache_slot(stack_cache_slot),
    .forwarded_readback(forwarded_readback)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [31:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*27-1:0] sig;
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
      required_stack_cache_count = c_required_stack_cache_count;
      stack_op = c_stack_op;
      new_tos = c_new_tos;
      new_sp = c_new_sp;
      stack_cache_load = c_stack_cache_load;
      nth_writeback = c_nth_writeback;
      commit = c_commit;
      readback = c_readback;
      address = c_address;
      write_data = c_write_data;
      write_enable = c_write_enable;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("sp", sp, e_sp);
      check("tos", tos, e_tos);
      check("nos", nos, e_nos);
      check("stack_cache_refill_count", stack_cache_refill_count, e_stack_cache_refill_count);
      check("stack_cache_writeback_count", stack_cache_writeback_count, e_stack_cache_writeback_count);
      check("stack_cache_slot", stack_cache_slot, e_stack_cache_slot);
      check("forwarded_readback", forwarded_readback, e_forwarded_readback);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  reset=%b required_stack_cache_count=%h stack_op=%h new_tos=%h new_sp=%h", reset, required_stack_cache_count, stack_op, new_tos, new_sp);
        $display("      stack_cache_load=%b nth_writeback=%b commit=%b readback=%h address=%h", stack_cache_load, nth_writeback, commit, readback, address);
        $display("      write_data=%h write_enable=%b", write_data, write_enable);
        $display("  info count=%h", i_count);
      end
    end
  endtask

  initial begin
    reset = 0;
    required_stack_cache_count = 0;
    stack_op = 0;
    new_tos = 0;
    new_sp = 0;
    stack_cache_load = 0;
    nth_writeback = 0;
    commit = 0;
    readback = 0;
    address = 0;
    write_data = 0;
    write_enable = 0;

    fd = $fopen("sim/golden/stack_unit.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/stack_unit.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        c_reset, c_required_stack_cache_count, c_stack_op, c_new_tos, c_new_sp,
        c_stack_cache_load, c_nth_writeback, c_commit, c_readback, c_address,
        c_write_data, c_write_enable, i_count, e_sp, e_tos,
        e_nos, e_stack_cache_refill_count, e_stack_cache_writeback_count, e_stack_cache_slot, e_forwarded_readback,
        name);

      if (n == 21) begin
        @(negedge clock);
        apply_inputs;
        #1;          // 組合輸出穩定，下一個正緣才寫入
        check_outputs;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 21 fields", lineno, n);
        errors = errors + 1;
      end
    end

    @(posedge clock);   // 讓最後一列也寫進去
    #1;
    $fclose(fd);
    if (errors != 0)
      $fatal(1, "done, %0d errors", errors);
    $display("done, 0 errors");
    $finish;
  end
endmodule
