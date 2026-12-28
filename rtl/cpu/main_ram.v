module main_ram #(
    parameter MEM_FILE = "build/hex/main.hex"//設定記憶體初始化檔案路徑，可在實例化模組時覆寫，以適應不同工具的工作目錄
)(
    input  wire        clock,
    input  wire [31:0] address,
    input  wire [31:0] write_data,
    input  wire        write_enable,
    output wire  [31:0] readback
);

    reg [31:0] mem [0:24575]; // 32位元，24KB*4=96KB
    
    reg [31:0] ram_q; // RAM synchronous read output
    reg prev_in_range;// Record whether the previous address was valid

    
    wire in_range = (address < 32'd98304);

    initial begin
        $readmemh(MEM_FILE, mem);
    end // 初始化，用 $readmemh 載入開機程式

    always @(posedge clock) begin
        if (write_enable && in_range) begin
            mem[address[16:2]] <= write_data;
        end
        // Keep RAM read unconditional for M9K inference
        ram_q <= mem[address[16:2]];
        prev_in_range <= in_range;
    end

    assign readback = prev_in_range ? ram_q : 32'd0;

endmodule
