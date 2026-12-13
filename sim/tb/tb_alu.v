`timescale 1ns/1ps

module tb_alu;
  reg [7:0]       opcode;
  reg [31:0]      in1, in2, exp_out;
  reg             exp_trap;
  reg [7:0]       exp_cause;
  reg [8*16-1:0]  name;   
  reg [8*256-1:0] line;  
  wire [31:0] out;
  wire        trap;
  wire [7:0]  cause;

  integer fd, n, lineno, errors;

  alu u_dut (
    .opcode(opcode), .in1(in1), .in2(in2),
    .out(out), .trap(trap), .cause(cause)
  );

  initial begin
    fd = $fopen("sim/golden/alu.csv", "r");
    if (fd == 0) begin
      $display("cannot open CSV file");
      $finish;
    end

    n = $fgets(line, fd);          
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin 
      lineno = lineno + 1;
      n = $sscanf(line, "%h,%h,%h,%h,%d,%h,%s",
                  opcode, in1, in2, exp_out, exp_trap, exp_cause, name);

      if (n == 7) begin
        #1;                       
        if (exp_trap !== trap || cause !== exp_cause) begin
          errors = errors + 1;
          $display("FAIL line %0d (%0s): trap=%b cause=%h, expected %b %h",
                   lineno, name, trap, cause, exp_trap, exp_cause);
        end
        else if ( exp_trap == 0 && out !== exp_out  ) begin 
          errors = errors + 1;
          $display("FAIL line %0d (%0s): out=%h, expected %h",
                   lineno, name, out, exp_out);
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
