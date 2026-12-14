`timescale 1ns/1ps

module tb_control_unit;
  reg [3:0]  state;
  reg [2:0]  read_need_ram, write_need_ram;
  reg        rd_data_load, inst_commit;
  reg [2:0]  inst_rd_per_loop, inst_wr_per_loop;
  reg [1:0]  stack_cache_refill_count, stack_cache_writeback_count;
  reg        in_trap;

  wire [2:0] rd_cnt_init, rd_cnt_loop, wr_cnt_init, wr_cnt_loop;
  wire [1:0] inst_nth_rd, inst_nth_wr, bus_select;
  wire       stack_cache_load, reg_load, commit, pc_write_enable;
  wire       goto_trap, goto_irq, nth_writeback;

  reg [2:0]  e_rd_cnt_init, e_rd_cnt_loop, e_wr_cnt_init, e_wr_cnt_loop;
  reg [1:0]  e_inst_nth_rd, e_inst_nth_wr, e_bus_select;
  reg        e_stack_cache_load, e_reg_load, e_commit, e_pc_write_enable;
  reg        e_goto_trap, e_goto_irq, e_nth_writeback;

  reg [8*64-1:0]  name;
  reg [8*512-1:0] line;   

  integer fd, n, lineno, errors, line_bad;

  control_unit u_control_unit (
    .state(state),
    .read_need_ram(read_need_ram), .write_need_ram(write_need_ram),
    .rd_data_load(rd_data_load), .inst_commit(inst_commit),
    .inst_rd_per_loop(inst_rd_per_loop), .inst_wr_per_loop(inst_wr_per_loop),
    .stack_cache_refill_count(stack_cache_refill_count),
    .stack_cache_writeback_count(stack_cache_writeback_count),
    .in_trap(in_trap),

    .rd_cnt_init(rd_cnt_init), .rd_cnt_loop(rd_cnt_loop),
    .wr_cnt_init(wr_cnt_init), .wr_cnt_loop(wr_cnt_loop),
    .inst_nth_rd(inst_nth_rd), .inst_nth_wr(inst_nth_wr),
    .bus_select(bus_select),
    .stack_cache_load(stack_cache_load), .reg_load(reg_load),
    .commit(commit), .pc_write_enable(pc_write_enable),
    .goto_trap(goto_trap), .goto_irq(goto_irq),
    .nth_writeback(nth_writeback)
  );

  function match;
    input [31:0] got;
    input [31:0] want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*32-1:0] sig;
    input [31:0]     got;
    input [31:0]     want;
    begin
      if (!match(got, want)) begin
        if (!line_bad)
          $display("FAIL line %0d (%0s)", lineno, name);
        line_bad = 1;
        $display("  %0s: got=%0h expected=%0h", sig, got, want);
      end
    end
  endtask

  initial begin
    state = 0; read_need_ram = 0; write_need_ram = 0;
    rd_data_load = 0; inst_commit = 0;
    inst_rd_per_loop = 0; inst_wr_per_loop = 0;
    stack_cache_refill_count = 0; stack_cache_writeback_count = 0;
    in_trap = 0;

    fd = $fopen("sim/golden/control_unit.csv", "r");
    if (fd == 0) begin
      $display("cannot open CSV file");
      $finish;
    end

    n = $fgets(line, fd);   // skip header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        state, read_need_ram, write_need_ram, rd_data_load, inst_commit,
        inst_rd_per_loop, inst_wr_per_loop,
        stack_cache_refill_count, stack_cache_writeback_count, in_trap,
        e_rd_cnt_init, e_rd_cnt_loop, e_wr_cnt_init, e_wr_cnt_loop,
        e_inst_nth_rd, e_inst_nth_wr, e_bus_select,
        e_stack_cache_load, e_reg_load, e_commit, e_pc_write_enable,
        e_goto_trap, e_goto_irq, e_nth_writeback,
        name);

      if (n == 25) begin
        #1;  // combinational settle
        line_bad = 0;
        check("rd_cnt_init",      rd_cnt_init,      e_rd_cnt_init);
        check("rd_cnt_loop",      rd_cnt_loop,      e_rd_cnt_loop);
        check("wr_cnt_init",      wr_cnt_init,      e_wr_cnt_init);
        check("wr_cnt_loop",      wr_cnt_loop,      e_wr_cnt_loop);
        check("inst_nth_rd",      inst_nth_rd,      e_inst_nth_rd);
        check("inst_nth_wr",      inst_nth_wr,      e_inst_nth_wr);
        check("bus_select",       bus_select,       e_bus_select);
        check("stack_cache_load", stack_cache_load, e_stack_cache_load);
        check("reg_load",         reg_load,         e_reg_load);
        check("commit",           commit,           e_commit);
        check("pc_write_enable",  pc_write_enable,  e_pc_write_enable);
        check("goto_trap",        goto_trap,        e_goto_trap);
        check("goto_irq",         goto_irq,         e_goto_irq);
        check("nth_writeback",    nth_writeback,    e_nth_writeback);

        if (line_bad) begin
          errors = errors + 1;
          $display("  in  state=%h rd_need=%h wr_need=%h rd_data_load=%b inst_commit=%b",
                   state, read_need_ram, write_need_ram, rd_data_load, inst_commit);
          $display("      rd_per_loop=%h wr_per_loop=%h refill=%h wb=%h in_trap=%b",
                   inst_rd_per_loop, inst_wr_per_loop,
                   stack_cache_refill_count, stack_cache_writeback_count, in_trap);
        end
        #9;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d fields", lineno, n);
      end
    end

    $fclose(fd);
    $display("done, %0d errors", errors);
    $finish;
  end
endmodule
