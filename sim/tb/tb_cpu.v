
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

  integer fd;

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
    if (read_enable) begin
      readback <= memory[address[31:2]];
    end else if (write_enable) begin
      memory[address[31:2]] <= write_data;
    end
  end

  // 在上升沿記錄要印的值
  always @(posedge clock) begin
    something_to_print <= u_cpu.inst_commit;
    if (u_cpu.inst_commit) begin 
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
  


  // 防止無窮迴圈
  initial begin
    #1919810;
    $display("TIMEOUT: Is cpu in dead loop?");
    $fclose(fd);
    $fatal;
  end

  // 主迴圈
  initial begin
    // 檔案IO
    $readmemh("build/hex/tests/cpu/bringup.hex", memory);
    fd = $fopen("sim/out/tb_cpu/trace.txt", "w");
  
    // 初始狀態設定
    clock = 1;
    reset = 1;
    wait_request = 0;
    vblank = 0;

    // 在一定時間後關閉reset
    #14;
    reset = 0;

    // 等待停機
    wait (halted == 1);

    print_state(u_cpu.pc, u_cpu.ir);

    $display("PC=%h SP=%h tos=%h nos=%h cached=%h ",
     u_cpu.pc,
     u_cpu.u_stack_unit.sp, u_cpu.u_stack_unit.tos,
     u_cpu.u_stack_unit.nos, u_cpu.u_stack_unit.cached );

    // 清理並退出
    $fclose(fd);
    $finish;
  end

endmodule
