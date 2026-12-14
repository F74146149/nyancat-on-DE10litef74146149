// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: comb — 組合電路：套用輸入 → 等 settle → 檢查
// CSV (sim/golden/decode.csv) 欄位順序:
//   inst,inst_nth_rd,inst_nth_wr,e_inst_undefined,e_inst_halt,e_inst_trap,e_loop_init,e_required_stack_cache_count
//   e_inst_rd_per_loop,e_inst_wr_per_loop,e_stack_op,e_address_select,e_write_data_select,e_result_select,e_result_const,e_pc_select
//   e_sysreg_op,e_run_check,e_exec_check,e_alu_two_args,e_opcode,e_byte2,e_imm16,e_new_sp_select
//   e_alloc_size_select,name
// 注意: sim/golden/decode.csv header 名稱不同 (只是提醒): inst_undefined≠e_inst_undefined, inst_halt≠e_inst_halt, inst_trap≠e_inst_trap, loop_init≠e_loop_init, required_stack_cache_count≠e_required_stack_cache_count, inst_rd_per_loop≠e_inst_rd_per_loop
`timescale 1ns/1ps

module tb_decode;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg  [31:0]  inst;
  reg  [1:0]   inst_nth_rd, inst_nth_wr;
  reg  [31:0]  c_inst;
  reg  [1:0]   c_inst_nth_rd, c_inst_nth_wr;
  // DUT 輸出
  wire         inst_undefined, inst_halt, inst_trap, alu_two_args;
  wire [7:0]   loop_init, opcode, byte2;
  wire [1:0]   required_stack_cache_count, alloc_size_select;
  wire [2:0]   inst_rd_per_loop, inst_wr_per_loop, pc_select, run_check, new_sp_select;
  wire [3:0]   stack_op, write_data_select, sysreg_op;
  wire [4:0]   address_select, result_select, exec_check;
  wire [31:0]  result_const;
  wire [15:0]  imm16;
  // 期望值 (x = 不在乎)
  reg          e_inst_undefined, e_inst_halt, e_inst_trap, e_alu_two_args;
  reg  [7:0]   e_loop_init, e_opcode, e_byte2;
  reg  [1:0]   e_required_stack_cache_count, e_alloc_size_select;
  reg  [2:0]   e_inst_rd_per_loop, e_inst_wr_per_loop, e_pc_select, e_run_check, e_new_sp_select;
  reg  [3:0]   e_stack_op, e_write_data_select, e_sysreg_op;
  reg  [4:0]   e_address_select, e_result_select, e_exec_check;
  reg  [31:0]  e_result_const;
  reg  [15:0]  e_imm16;

  reg [8*64-1:0] name;
  reg [8*512-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  decode u_decode (
    .inst(inst),
    .inst_nth_rd(inst_nth_rd),
    .inst_nth_wr(inst_nth_wr),
    .inst_undefined(inst_undefined),
    .inst_halt(inst_halt),
    .inst_trap(inst_trap),
    .loop_init(loop_init),
    .required_stack_cache_count(required_stack_cache_count),
    .inst_rd_per_loop(inst_rd_per_loop),
    .inst_wr_per_loop(inst_wr_per_loop),
    .stack_op(stack_op),
    .address_select(address_select),
    .write_data_select(write_data_select),
    .result_select(result_select),
    .result_const(result_const),
    .pc_select(pc_select),
    .sysreg_op(sysreg_op),
    .run_check(run_check),
    .exec_check(exec_check),
    .alu_two_args(alu_two_args),
    .opcode(opcode),
    .byte2(byte2),
    .imm16(imm16),
    .new_sp_select(new_sp_select),
    .alloc_size_select(alloc_size_select)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [31:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*26-1:0] sig;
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
      inst = c_inst;
      inst_nth_rd = c_inst_nth_rd;
      inst_nth_wr = c_inst_nth_wr;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("inst_undefined", inst_undefined, e_inst_undefined);
      check("inst_halt", inst_halt, e_inst_halt);
      check("inst_trap", inst_trap, e_inst_trap);
      check("loop_init", loop_init, e_loop_init);
      check("required_stack_cache_count", required_stack_cache_count, e_required_stack_cache_count);
      check("inst_rd_per_loop", inst_rd_per_loop, e_inst_rd_per_loop);
      check("inst_wr_per_loop", inst_wr_per_loop, e_inst_wr_per_loop);
      check("stack_op", stack_op, e_stack_op);
      check("address_select", address_select, e_address_select);
      check("write_data_select", write_data_select, e_write_data_select);
      check("result_select", result_select, e_result_select);
      check("result_const", result_const, e_result_const);
      check("pc_select", pc_select, e_pc_select);
      check("sysreg_op", sysreg_op, e_sysreg_op);
      check("run_check", run_check, e_run_check);
      check("exec_check", exec_check, e_exec_check);
      check("alu_two_args", alu_two_args, e_alu_two_args);
      check("opcode", opcode, e_opcode);
      check("byte2", byte2, e_byte2);
      check("imm16", imm16, e_imm16);
      check("new_sp_select", new_sp_select, e_new_sp_select);
      check("alloc_size_select", alloc_size_select, e_alloc_size_select);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  inst=%h inst_nth_rd=%h inst_nth_wr=%h", inst, inst_nth_rd, inst_nth_wr);
      end
    end
  endtask

  initial begin
    inst = 0;
    inst_nth_rd = 0;
    inst_nth_wr = 0;

    fd = $fopen("sim/golden/decode.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/decode.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        c_inst, c_inst_nth_rd, c_inst_nth_wr, e_inst_undefined, e_inst_halt,
        e_inst_trap, e_loop_init, e_required_stack_cache_count, e_inst_rd_per_loop, e_inst_wr_per_loop,
        e_stack_op, e_address_select, e_write_data_select, e_result_select, e_result_const,
        e_pc_select, e_sysreg_op, e_run_check, e_exec_check, e_alu_two_args,
        e_opcode, e_byte2, e_imm16, e_new_sp_select, e_alloc_size_select,
        name);

      if (n == 26) begin
        apply_inputs;
        #1;
        check_outputs;
        #9;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 26 fields", lineno, n);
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
