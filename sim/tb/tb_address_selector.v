// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: comb — 組合電路：套用輸入 → 等 settle → 檢查
// CSV (sim/golden/address_selector.csv) 欄位順序:
//   address_select,bus_select,stack_cache_slot,pc,sp,fp,hp,gb
//   env,tos,nos,r0,loop_n,byte2,imm16,e_address
//   name
// 注意: sim/golden/address_selector.csv header 名稱不同 (只是提醒): address≠e_address
`timescale 1ns/1ps

module tb_address_selector;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg  [4:0]   address_select;
  reg  [1:0]   bus_select;
  reg          stack_cache_slot;
  reg  [31:0]  pc, sp, fp, hp, gb, env;
  reg  [31:0]  tos, nos, r0;
  reg  [7:0]   loop_n, byte2;
  reg  [15:0]  imm16;
  reg  [4:0]   c_address_select;
  reg  [1:0]   c_bus_select;
  reg          c_stack_cache_slot;
  reg  [31:0]  c_pc, c_sp, c_fp, c_hp, c_gb, c_env;
  reg  [31:0]  c_tos, c_nos, c_r0;
  reg  [7:0]   c_loop_n, c_byte2;
  reg  [15:0]  c_imm16;
  // DUT 輸出
  wire [31:0]  address;
  // 期望值 (x = 不在乎)
  reg  [31:0]  e_address;

  reg [8*64-1:0] name;
  reg [8*512-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  address_selector u_address_selector (
    .address_select(address_select),
    .bus_select(bus_select),
    .stack_cache_slot(stack_cache_slot),
    .pc(pc),
    .sp(sp),
    .fp(fp),
    .hp(hp),
    .gb(gb),
    .env(env),
    .tos(tos),
    .nos(nos),
    .r0(r0),
    .loop_n(loop_n),
    .byte2(byte2),
    .imm16(imm16),
    .address(address)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [31:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*7-1:0] sig;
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
      address_select = c_address_select;
      bus_select = c_bus_select;
      stack_cache_slot = c_stack_cache_slot;
      pc = c_pc;
      sp = c_sp;
      fp = c_fp;
      hp = c_hp;
      gb = c_gb;
      env = c_env;
      tos = c_tos;
      nos = c_nos;
      r0 = c_r0;
      loop_n = c_loop_n;
      byte2 = c_byte2;
      imm16 = c_imm16;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("address", address, e_address);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  address_select=%h bus_select=%h stack_cache_slot=%b pc=%h sp=%h", address_select, bus_select, stack_cache_slot, pc, sp);
        $display("      fp=%h hp=%h gb=%h env=%h tos=%h", fp, hp, gb, env, tos);
        $display("      nos=%h r0=%h loop_n=%h byte2=%h imm16=%h", nos, r0, loop_n, byte2, imm16);
      end
    end
  endtask

  initial begin
    address_select = 0;
    bus_select = 0;
    stack_cache_slot = 0;
    pc = 0;
    sp = 0;
    fp = 0;
    hp = 0;
    gb = 0;
    env = 0;
    tos = 0;
    nos = 0;
    r0 = 0;
    loop_n = 0;
    byte2 = 0;
    imm16 = 0;

    fd = $fopen("sim/golden/address_selector.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/address_selector.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        c_address_select, c_bus_select, c_stack_cache_slot, c_pc, c_sp,
        c_fp, c_hp, c_gb, c_env, c_tos,
        c_nos, c_r0, c_loop_n, c_byte2, c_imm16,
        e_address, name);

      if (n == 17) begin
        apply_inputs;
        #1;
        check_outputs;
        #9;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 17 fields", lineno, n);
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
