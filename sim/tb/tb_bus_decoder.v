// 由 tbgen.py 產生，請改 spec 而不是改這個檔案
// mode: seq_pre — 負緣套用輸入 → 等 settle → 檢查 (正緣之前的組合輸出)；下一個正緣才寫入
// CSV (sim/golden/bus_decoder.csv) 欄位順序:
//   address,reset,ram_readback,io_readback,sdram_readback,read_enable,write_enable,e_sel_ram
//   e_sel_io,e_sel_fb,e_sel_sdram,e_ram_we,e_io_re,e_io_we,e_fb_we,e_sdram_re
//   e_readback,e_wait_request,name
`timescale 1ns/1ps

module tb_bus_decoder;
  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)
  reg  [31:0]  address, ram_readback, io_readback, sdram_readback;
  reg          reset, read_enable, write_enable;
  reg  [31:0]  c_address, c_ram_readback, c_io_readback, c_sdram_readback;
  reg          c_reset, c_read_enable, c_write_enable;
  // DUT 輸出
  wire         sel_ram, sel_io, sel_fb, sel_sdram, ram_we, io_re;
  wire         io_we, fb_we, sdram_re, wait_request;
  wire [31:0]  readback;
  // 期望值 (x = 不在乎)
  reg          e_sel_ram, e_sel_io, e_sel_fb, e_sel_sdram, e_ram_we, e_io_re;
  reg          e_io_we, e_fb_we, e_sdram_re, e_wait_request;
  reg  [31:0]  e_readback;

  reg [8*64-1:0] name;
  reg [8*512-1:0] line;
  integer fd, n, lineno, errors, line_bad;

  reg clk = 0;
  always #5 clk = ~clk;

  bus_decoder u_bus_decoder (
    .clk(clk),
    .address(address),
    .reset(reset),
    .ram_readback(ram_readback),
    .io_readback(io_readback),
    .sdram_readback(sdram_readback),
    .read_enable(read_enable),
    .write_enable(write_enable),
    .sel_ram(sel_ram),
    .sel_io(sel_io),
    .sel_fb(sel_fb),
    .sel_sdram(sel_sdram),
    .ram_we(ram_we),
    .io_re(io_re),
    .io_we(io_we),
    .fb_we(fb_we),
    .sdram_re(sdram_re),
    .readback(readback),
    .wait_request(wait_request)
  );

  // want 裡的 x/z bit 視為不在乎
  function match;
    input [31:0] got, want;
    begin
      match = ((got ^ want) === (want ^ want));
    end
  endfunction

  task check;
    input [8*12-1:0] sig;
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
      address = c_address;
      reset = c_reset;
      ram_readback = c_ram_readback;
      io_readback = c_io_readback;
      sdram_readback = c_sdram_readback;
      read_enable = c_read_enable;
      write_enable = c_write_enable;
    end
  endtask

  task check_outputs;
    begin
      line_bad = 0;
      check("sel_ram", sel_ram, e_sel_ram);
      check("sel_io", sel_io, e_sel_io);
      check("sel_fb", sel_fb, e_sel_fb);
      check("sel_sdram", sel_sdram, e_sel_sdram);
      check("ram_we", ram_we, e_ram_we);
      check("io_re", io_re, e_io_re);
      check("io_we", io_we, e_io_we);
      check("fb_we", fb_we, e_fb_we);
      check("sdram_re", sdram_re, e_sdram_re);
      check("readback", readback, e_readback);
      check("wait_request", wait_request, e_wait_request);
      if (line_bad) begin
        errors = errors + 1;
        $display("  in  address=%h reset=%b ram_readback=%h io_readback=%h sdram_readback=%h", address, reset, ram_readback, io_readback, sdram_readback);
        $display("      read_enable=%b write_enable=%b", read_enable, write_enable);
      end
    end
  endtask

  initial begin
    address = 0;
    reset = 0;
    ram_readback = 0;
    io_readback = 0;
    sdram_readback = 0;
    read_enable = 0;
    write_enable = 0;

    fd = $fopen("sim/golden/bus_decoder.csv", "r");
    if (fd == 0) begin
      $fatal(1, "cannot open sim/golden/bus_decoder.csv");
    end

    n = $fgets(line, fd);   // 跳過 header
    lineno = 1;
    errors = 0;

    while ($fgets(line, fd)) begin
      lineno = lineno + 1;
      n = $sscanf(line,
        "%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%h,%s",
        c_address, c_reset, c_ram_readback, c_io_readback, c_sdram_readback,
        c_read_enable, c_write_enable, e_sel_ram, e_sel_io, e_sel_fb,
        e_sel_sdram, e_ram_we, e_io_re, e_io_we, e_fb_we,
        e_sdram_re, e_readback, e_wait_request, name);

      if (n == 19) begin
        @(negedge clk);
        apply_inputs;
        #1;          // 組合輸出穩定，下一個正緣才寫入
        check_outputs;
      end else if (n > 0) begin
        $display("line %0d: parse error, got %0d of 19 fields", lineno, n);
        errors = errors + 1;
      end
    end

    @(posedge clk);   // 讓最後一列也寫進去
    #1;
    $fclose(fd);
    if (errors != 0)
      $fatal(1, "done, %0d errors", errors);
    $display("done, 0 errors");
    $finish;
  end
endmodule
