module main_ram #(
    parameter MEM_FILE = "build/hex/main.hex"//設定記憶體初始化檔案路徑，可在實例化模組時覆寫，以適應不同工具的工作目錄
)(
    input  wire        clock,
    input  wire [31:0] address,
    input  wire [31:0] write_data,
    input  wire        write_enable,
    output reg  [31:0] readback
);

    reg [31:0] mem [0:24575]; // 32位元，24KB*4=96KB

    initial begin
        $readmemh(MEM_FILE, mem);
    end // 初始化，用 $readmemh 載入開機程式

    always @(posedge clock) begin
        if (address[16:2] <= 15'd24575) begin
            if (write_enable) begin
                mem[address[16:2]] <= write_data;
            end
            readback <= mem[address[16:2]];
        end
        else begin
            readback <= 32'b0;
        end
    end

endmodule
