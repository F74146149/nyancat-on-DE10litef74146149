`timescale 1ns/1ps

module tb_stack_unit;
  reg        reset;
  reg [1:0]  required_stack_cache_count;
  reg [3:0]  stack_op;
  reg [31:0] new_tos, new_sp;
  reg        stack_cache_load, nth_writeback, commit;
  reg [31:0] readback, address, write_data;
  reg        write_enable;

  wire [31:0] sp, tos, nos;
  wire [1:0]  stack_cache_refill_count;
  wire [1:0]  stack_cache_writeback_count;
  wire        stack_cache_slot;
  wire [31:0] forwarded_readback;

  reg [1:0]  e_count;              
  reg [31:0] e_sp, e_tos, e_nos;
  reg [1:0]  e_refill_count, e_writeback_count;
  reg        e_slot;
  reg [31:0] e_forwarded_readback;

  reg [8*64-1:0]  name;
  reg [8*256-1:0] line;

  integer fd, n, lineno, errors;

  reg clock = 0;
  always #5 clock = ~clock;

  stack_unit u_stack_unit (
    .clock(clock), .reset(reset),
    .required_stack_cache_count(required_stack_cache_count),
    .stack_op(stack_op), .new_tos(new_tos), .new_sp(new_sp),
    .stack_cache_load(stack_cache_load), .nth_writeback(nth_writeback),
    .commit(commit), .readback(readback), .address(address),
    .write_data(write_data), .write_enable(write_enable),
    .sp(sp), .tos(tos), .nos(nos),
    .stack_cache_refill_count(stack_cache_refill_count),
    .stack_cache_writeback_count(stack_cache_writeback_count),
    .stack_cache_slot(stack_cache_slot),
    .forwarded_readback(forwarded_readback)
  );

  function match;
    input [31:0] got;
    input [31:0] want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  initial begin
    reset = 0; required_stack_cache_count = 0; stack_op = 0;
    new_tos = 0; new_sp = 0;
    stack_cache_load = 0; nth_writeback = 0; commit = 0;
    readback = 0; address = 0; write_data = 0; write_enable = 0;

    fd = $fopen("sim/golden/stack_unit.csv", "r");
    if (fd == 0) begin
      $display("cannot open CSV file");
      $finish;
    end

    n = $fgets(line, fd);          
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      @(negedge clock);
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        reset, required_stack_cache_count, stack_op, new_tos, new_sp,
        stack_cache_load, nth_writeback, commit,
        readback, address, write_data, write_enable,
        e_count, e_sp, e_tos, e_nos, e_refill_count, e_writeback_count,
        e_slot, e_forwarded_readback, name);

      if (n == 21) begin
        #1;
        if (!match(sp,  e_sp)  ||
            !match(tos, e_tos) ||
            !match(nos, e_nos) ||
            !match(stack_cache_refill_count,    e_refill_count)    ||
            !match(stack_cache_writeback_count, e_writeback_count) ||
            !match(stack_cache_slot,            e_slot)            ||
            !match(forwarded_readback,          e_forwarded_readback)
           ) begin
          errors = errors + 1;
          $display("FAIL line %0d (%0s): model count=%h", lineno, name, e_count);
          $display("  out      sp=%h tos=%h nos=%h refill=%h wb=%h slot=%b fwd=%h",
                   sp, tos, nos, stack_cache_refill_count,
                   stack_cache_writeback_count, stack_cache_slot, forwarded_readback);
          $display("  expected sp=%h tos=%h nos=%h refill=%h wb=%h slot=%b fwd=%h",
                   e_sp, e_tos, e_nos, e_refill_count,
                   e_writeback_count, e_slot, e_forwarded_readback);
        end
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d fields", lineno, n);
      end
    end

    @(posedge clock);
    #1;
    $fclose(fd);
    $display("done, %0d errors", errors);
    $finish;
  end
endmodule
