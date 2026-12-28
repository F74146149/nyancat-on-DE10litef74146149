// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: seq — 負緣套用輸入 → 正緣 DUT 取樣 → 等 settle → 檢查暫存器結果
// CSV (sim/golden/sdram_bridge.csv) 欄位順序:
//   reset,address,sdram_re,avm_readdata,avm_readdatavalid,avm_waitrequest,e_sdram_readback,e_sdram_wait_request
//   e_avm_address,e_avm_read,name
// 注意: sim/golden/sdram_bridge.csv header 名稱不同 (只是提醒): sdram_readback≠e_sdram_readback, sdram_wait_request≠e_sdram_wait_request, avm_address≠e_avm_address, avm_read≠e_avm_read
`timescale 1ns/1ps

module tb_sdram_bridge;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg          reset, sdram_re, avm_readdatavalid, avm_waitrequest;
  reg  [31:0]  address;
  reg  [15:0]  avm_readdata;
  reg          c_reset, c_sdram_re, c_avm_readdatavalid, c_avm_waitrequest;
  reg  [31:0]  c_address;
  reg  [15:0]  c_avm_readdata;
  // DUT 輸出
  wire [31:0]  sdram_readback;
  wire         sdram_wait_request, avm_read;
  wire [24:0]  avm_address;
  // 期望值 (x = 不在乎)
  reg  [31:0]  e_sdram_readback;
  reg          e_sdram_wait_request, e_avm_read;
  reg  [24:0]  e_avm_address;

  reg [8*64-1:0] name;
  reg [8*256-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  reg clk = 0;
  always #5 clk = ~clk;

  sdram_bridge u_sdram_bridge (
    .clk(clk),
    .reset(reset),
    .address(address),
    .sdram_re(sdram_re),
    .avm_readdata(avm_readdata),
    .avm_readdatavalid(avm_readdatavalid),
    .avm_waitrequest(avm_waitrequest),
    .sdram_readback(sdram_readback),
    .sdram_wait_request(sdram_wait_request),
    .avm_address(avm_address),
    .avm_read(avm_read)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [31:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*18-1:0] sig;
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
      address = c_address;
      sdram_re = c_sdram_re;
      avm_readdata = c_avm_readdata;
      avm_readdatavalid = c_avm_readdatavalid;
      avm_waitrequest = c_avm_waitrequest;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("sdram_readback", sdram_readback, e_sdram_readback);
      check("sdram_wait_request", sdram_wait_request, e_sdram_wait_request);
      check("avm_address", avm_address, e_avm_address);
      check("avm_read", avm_read, e_avm_read);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  reset=%b address=%h sdram_re=%b avm_readdata=%h avm_readdatavalid=%b", reset, address, sdram_re, avm_readdata, avm_readdatavalid);
        $display("      avm_waitrequest=%b", avm_waitrequest);
      end
    end
  endtask

  initial begin
    reset = 0;
    address = 0;
    sdram_re = 0;
    avm_readdata = 0;
    avm_readdatavalid = 0;
    avm_waitrequest = 0;

    fd = $fopen("sim/golden/sdram_bridge.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/sdram_bridge.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        c_reset, c_address, c_sdram_re, c_avm_readdata, c_avm_readdatavalid,
        c_avm_waitrequest, e_sdram_readback, e_sdram_wait_request, e_avm_address, e_avm_read,
        name);

      if (n == 11) begin
        @(negedge clk);   // 負緣改輸入，避開正緣的 race
        apply_inputs;
        @(posedge clk);   // DUT 在這個正緣取樣
        #1;          // 等 non-blocking assignment 更新完
        check_outputs;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 11 fields", lineno, n);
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
