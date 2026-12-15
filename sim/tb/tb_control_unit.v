// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: comb — 組合電路：套用輸入 → 等 settle → 檢查
// CSV (sim/golden/control_unit.csv) 欄位順序:
//   state,read_need_ram,write_need_ram,rd_data_load,inst_commit,inst_rd_per_loop,inst_wr_per_loop,stack_cache_refill_count
//   stack_cache_writeback_count,in_trap,e_rd_cnt_init,e_rd_cnt_loop,e_wr_cnt_init,e_wr_cnt_loop,e_inst_nth_rd,e_inst_nth_wr
//   e_bus_select,e_stack_cache_load,e_reg_load,e_commit,e_pc_write_enable,e_goto_trap,e_goto_irq,e_nth_writeback
//   name
// 注意: sim/golden/control_unit.csv header 名稱不同 (只是提醒): rd_cnt_init≠e_rd_cnt_init, rd_cnt_loop≠e_rd_cnt_loop, wr_cnt_init≠e_wr_cnt_init, wr_cnt_loop≠e_wr_cnt_loop, inst_nth_rd≠e_inst_nth_rd, inst_nth_wr≠e_inst_nth_wr
`timescale 1ns/1ps

module tb_control_unit;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg  [3:0]   state;
  reg  [2:0]   read_need_ram, write_need_ram, inst_rd_per_loop, inst_wr_per_loop;
  reg          rd_data_load, inst_commit, in_trap;
  reg  [1:0]   stack_cache_refill_count, stack_cache_writeback_count;
  reg  [3:0]   c_state;
  reg  [2:0]   c_read_need_ram, c_write_need_ram, c_inst_rd_per_loop, c_inst_wr_per_loop;
  reg          c_rd_data_load, c_inst_commit, c_in_trap;
  reg  [1:0]   c_stack_cache_refill_count, c_stack_cache_writeback_count;
  // DUT 輸出
  wire [2:0]   rd_cnt_init, rd_cnt_loop, wr_cnt_init, wr_cnt_loop;
  wire [1:0]   inst_nth_rd, inst_nth_wr, bus_select;
  wire         stack_cache_load, reg_load, commit, pc_write_enable, goto_trap, goto_irq;
  wire         nth_writeback;
  // 期望值 (x = 不在乎)
  reg  [2:0]   e_rd_cnt_init, e_rd_cnt_loop, e_wr_cnt_init, e_wr_cnt_loop;
  reg  [1:0]   e_inst_nth_rd, e_inst_nth_wr, e_bus_select;
  reg          e_stack_cache_load, e_reg_load, e_commit, e_pc_write_enable, e_goto_trap, e_goto_irq;
  reg          e_nth_writeback;

  reg [8*64-1:0] name;
  reg [8*512-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  control_unit u_control_unit (
    .state(state),
    .read_need_ram(read_need_ram),
    .write_need_ram(write_need_ram),
    .rd_data_load(rd_data_load),
    .inst_commit(inst_commit),
    .inst_rd_per_loop(inst_rd_per_loop),
    .inst_wr_per_loop(inst_wr_per_loop),
    .stack_cache_refill_count(stack_cache_refill_count),
    .stack_cache_writeback_count(stack_cache_writeback_count),
    .in_trap(in_trap),
    .rd_cnt_init(rd_cnt_init),
    .rd_cnt_loop(rd_cnt_loop),
    .wr_cnt_init(wr_cnt_init),
    .wr_cnt_loop(wr_cnt_loop),
    .inst_nth_rd(inst_nth_rd),
    .inst_nth_wr(inst_nth_wr),
    .bus_select(bus_select),
    .stack_cache_load(stack_cache_load),
    .reg_load(reg_load),
    .commit(commit),
    .pc_write_enable(pc_write_enable),
    .goto_trap(goto_trap),
    .goto_irq(goto_irq),
    .nth_writeback(nth_writeback)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [2:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*16-1:0] sig;
    input [2:0] got, want;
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
      state = c_state;
      read_need_ram = c_read_need_ram;
      write_need_ram = c_write_need_ram;
      rd_data_load = c_rd_data_load;
      inst_commit = c_inst_commit;
      inst_rd_per_loop = c_inst_rd_per_loop;
      inst_wr_per_loop = c_inst_wr_per_loop;
      stack_cache_refill_count = c_stack_cache_refill_count;
      stack_cache_writeback_count = c_stack_cache_writeback_count;
      in_trap = c_in_trap;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("rd_cnt_init", rd_cnt_init, e_rd_cnt_init);
      check("rd_cnt_loop", rd_cnt_loop, e_rd_cnt_loop);
      check("wr_cnt_init", wr_cnt_init, e_wr_cnt_init);
      check("wr_cnt_loop", wr_cnt_loop, e_wr_cnt_loop);
      check("inst_nth_rd", inst_nth_rd, e_inst_nth_rd);
      check("inst_nth_wr", inst_nth_wr, e_inst_nth_wr);
      check("bus_select", bus_select, e_bus_select);
      check("stack_cache_load", stack_cache_load, e_stack_cache_load);
      check("reg_load", reg_load, e_reg_load);
      check("commit", commit, e_commit);
      check("pc_write_enable", pc_write_enable, e_pc_write_enable);
      check("goto_trap", goto_trap, e_goto_trap);
      check("goto_irq", goto_irq, e_goto_irq);
      check("nth_writeback", nth_writeback, e_nth_writeback);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  state=%h read_need_ram=%h write_need_ram=%h rd_data_load=%b inst_commit=%b", state, read_need_ram, write_need_ram, rd_data_load, inst_commit);
        $display("      inst_rd_per_loop=%h inst_wr_per_loop=%h stack_cache_refill_count=%h stack_cache_writeback_count=%h in_trap=%b", inst_rd_per_loop, inst_wr_per_loop, stack_cache_refill_count, stack_cache_writeback_count, in_trap);
      end
    end
  endtask

  initial begin
    state = 0;
    read_need_ram = 0;
    write_need_ram = 0;
    rd_data_load = 0;
    inst_commit = 0;
    inst_rd_per_loop = 0;
    inst_wr_per_loop = 0;
    stack_cache_refill_count = 0;
    stack_cache_writeback_count = 0;
    in_trap = 0;

    fd = $fopen("sim/golden/control_unit.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/control_unit.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        c_state, c_read_need_ram, c_write_need_ram, c_rd_data_load, c_inst_commit,
        c_inst_rd_per_loop, c_inst_wr_per_loop, c_stack_cache_refill_count, c_stack_cache_writeback_count, c_in_trap,
        e_rd_cnt_init, e_rd_cnt_loop, e_wr_cnt_init, e_wr_cnt_loop, e_inst_nth_rd,
        e_inst_nth_wr, e_bus_select, e_stack_cache_load, e_reg_load, e_commit,
        e_pc_write_enable, e_goto_trap, e_goto_irq, e_nth_writeback, name);

      if (n == 25) begin
        apply_inputs;
        #1;
        check_outputs;
        #9;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 25 fields", lineno, n);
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
