`timescale 1ns/1ps

module tb_ir_and_reg;
  reg ir_load, reg_load;
  reg [31:0] readback, forwarded_readback;
  reg [1:0] inst_nth_rd;
  wire [31:0] ir,r0,r1,r2,r3;
  reg [31:0] e_ir,e_r0,e_r1,e_r2,e_r3;
  reg [8*24-1:0]  name;   

  
  reg [8*256-1:0] line;  

  integer fd, n, lineno, errors;

  reg clock = 0;
  always #5 clock = ~clock;   

  ir_and_reg u_ir_and_reg (
    .clock(clock), .readback(readback), .ir_load(ir_load), .forwarded_readback(forwarded_readback),
    .reg_load(reg_load), .inst_nth_rd(inst_nth_rd),
    .ir(ir), .r0(r0), .r1(r1), .r2(r2), .r3(r3)
  );

  initial begin
    fd = $fopen("sim/golden/ir_and_reg.csv", "r");
    if (fd == 0) begin
      $display("cannot open CSV file");
      $finish;
    end

    n = $fgets(line, fd);          
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      @(negedge clock);            // 負緣改輸入,避開正緣的 race
      n = $sscanf(line, "%h,%h,%h,%d,%h,%h,%h,%h,%h,%h,%s",
                  ir_load, readback, reg_load, inst_nth_rd, forwarded_readback,
                  e_ir, e_r0, e_r1, e_r2, e_r3, name);

      if (n == 11) begin
        @(posedge clock);          // DUT 在這個正緣取樣
        #1;                        // 等 non-blocking assignment 更新完
        if (ir !== e_ir || r0 !== e_r0 || r1 !== e_r1 || r2 !== e_r2 || r3 !== e_r3) begin
          errors = errors + 1;
          $display("FAIL line %0d (%0s): out=%h %h %h %h %h, expected %h %h %h %h %h",
                   lineno, name, ir, r0, r1, r2, r3, e_ir, e_r0, e_r1, e_r2, e_r3);
        end
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d fields", lineno, n);
      end
    end

    $fclose(fd);
    $display("done, %0d errors", errors);
    $finish;
  end
endmodule
