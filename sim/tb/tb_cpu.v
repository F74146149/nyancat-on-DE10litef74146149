`timescale 1ns/1ps

module tb_cpu;
  reg [31:0] memory [0:114514-1];
  reg [31:0] pc, ir;
  reg something_to_print = 0;


  // Input
  reg         clock ;         
  reg         reset ;         
  reg  [31:0] readback;      
  reg         wait_request ;  
  reg         vblank ;        
  // Output
  wire [31:0] address;       
  wire [31:0] write_data;    
  wire        read_enable;   
  wire        write_enable;  
  wire        irq_accepted;  
  wire        halted;         

  reg [8*256-1:0] hex_file;
  reg [8*256-1:0] trace_file;
  reg [31:0]      mem_wait_address;
  integer         probe, fd, vblank_clock, vblank_counter, max_steps, mem_wait, mem_wait_counter;
  integer         sp_bottom, sp_top;

  always #5 clock = ~clock;


  task print_state;
    input [31:0] _pc, _ir;
    begin
      $fwrite(fd, "%h %h %h ",_pc, _ir, u_cpu.u_stack_unit.sp );
      if (u_cpu.u_stack_unit.sp == 32'h10000) $fwrite(fd, "--------\n");
      else if (u_cpu.u_stack_unit.cached >= 1) $fwrite(fd, "%h\n", u_cpu.u_stack_unit.tos );
      else $fwrite(fd, "%h\n", memory[u_cpu.u_stack_unit.sp[31:2] - 1]);
    end
  endtask

  cpu u_cpu (
    .clock(clock), .reset(reset), .readback(readback), .wait_request(wait_request),
    .vblank(vblank), .address(address), .write_data(write_data), .read_enable(read_enable),
    .write_enable(write_enable), .irq_accepted(irq_accepted), .halted(halted)
  );

  // 在上升沿讀取/寫回記憶體
  always @(posedge clock) begin
    // 讀取（含延遲）
    if (mem_wait_counter != 0) begin
      // 等待中：不看 read_enable，只倒數
      mem_wait_counter <= mem_wait_counter - 1;
      if (mem_wait_counter == 1) begin
        // 這一拍減到 0：交出記下位址的資料
        wait_request <= 0;
        readback     <= memory[mem_wait_address[31:2]];
      end
    end else if (read_enable) begin
      // 送請求那一拍：記下位址，計數器設成 K
      mem_wait_address <= address;
      mem_wait_counter <= mem_wait;
      if (mem_wait == 0) begin
        // K = 0：和改之前一樣，直接給資料
        wait_request <= 0;
        readback     <= memory[address[31:2]];
      end else begin
        // K > 0：拉起 wait_request，readback 給 x
        wait_request <= 1;
        readback     <= 'bx;
      end
    end

    // 寫入
    if (!read_enable && write_enable) begin
      memory[address[31:2]] <= write_data;
    end
  end

  // 在上升沿記錄要印的值
  always @(posedge clock) begin
    something_to_print <= u_cpu.inst_commit || (u_cpu.goto_trap && !u_cpu.in_trap);
    if (u_cpu.inst_commit || (u_cpu.goto_trap && !u_cpu.in_trap)) begin 
      ir <= u_cpu.ir;
      pc <= u_cpu.pc;
    end
  end

  // 在下降沿把值印出來
  always @(negedge clock) begin
    if (something_to_print) begin
      print_state(pc, ir);
    end
  end
  
  always @(posedge clock) begin
    // 在 irq_accepted 時清0
    if (irq_accepted) begin vblank_counter <= 0; vblank <= 0; end
    else begin 
      // 模擬vblank，接受後再過vblank plusargs週期拉高vblank
      vblank_counter <= vblank_counter + 1;
      vblank <= (vblank_counter >= vblank_clock);
    end
  end




  // 主迴圈
  initial begin
    // 讀命令列參數，沒給就用預設值
    if (!$value$plusargs("MEM_WAIT=%d", mem_wait))
      mem_wait = 0;
    if (!$value$plusargs("MAX_STEPS=%d", max_steps))
      max_steps = 1919810;
    if (!$value$plusargs("VBLANK_CLOCK=%d", vblank_clock))
      vblank_clock = 84000;
    if (!$value$plusargs("HEX=%s", hex_file))
      hex_file = "build/hex/tests/cpu/bringup.hex";
    if (!$value$plusargs("TRACE=%s", trace_file))
      trace_file = "sim/out/tb_cpu/trace.txt";


    // $readmemh 找不到檔案時通常只會給 warning，所以先自己檢查
    probe = $fopen(hex_file, "r");
    if (probe == 0) begin
      $display("ERROR: cannot open hex file: %0s", hex_file);
      $fatal;
    end
    $fclose(probe);

    $readmemh(hex_file, memory);
    fd = $fopen(trace_file, "w");
    if (fd == 0) begin
      $display("ERROR: cannot open trace file: %0s", trace_file);
      $fatal;
    end
    $display("Loaded %0s", hex_file);
  
    // 初始狀態設定
    clock = 1;
    reset = 1;
    wait_request = 0;
    vblank = 0;
    vblank_counter = 0;
    mem_wait_counter = 0;

    // 在一定時間後關閉reset
    #14;
    reset = 0;

    // 等待停機
    wait (halted == 1);

    print_state(u_cpu.pc, u_cpu.ir);

    $display("PC=%h SP=%h tos=%h nos=%h cached=%h ",
     u_cpu.pc,
     u_cpu.u_stack_unit.sp, u_cpu.u_stack_unit.tos,
     u_cpu.u_stack_unit.nos, u_cpu.u_stack_unit.cached);
    $display("EPC=%h CAUSE=%h STATUS=%h",
     u_cpu.u_trap_unit.epc, u_cpu.u_trap_unit.cause, u_cpu.u_trap_unit.status);


    // print stack
    $display("stack", );
    sp_bottom = 32'h10000;
    sp_top = u_cpu.u_stack_unit.sp;
    if (sp_bottom == sp_top) $display(" (empty)", );
    else while (sp_bottom + 4 <= sp_top) begin 
      if (sp_bottom == u_cpu.u_stack_unit.sp - 4 && u_cpu.u_stack_unit.cached >= 1) 
        $display(" %h", u_cpu.u_stack_unit.tos );
      else if (sp_bottom == u_cpu.u_stack_unit.sp - 8 && u_cpu.u_stack_unit.cached == 2) 
        $display(" %h", u_cpu.u_stack_unit.nos );
      else
        $display(" %h", memory[sp_bottom[31:2]] );

      sp_bottom = sp_bottom + 4;
    end

    // 清理並退出
    $fclose(fd);
    $finish;
  end


  // 防止無窮迴圈
  initial begin
    #max_steps;
    $display("TIMEOUT: Is cpu in dead loop?");
    $fclose(fd);
    $fatal;
  end

endmodule
