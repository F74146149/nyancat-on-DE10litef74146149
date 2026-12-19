
`timescale 1ns/1ps

module tb_main_ram;

    
    //宣告
    reg clock;                 
    reg [31:0] address;       
    reg [31:0] write_data;   
    reg write_enable;

    wire [31:0] readback;
 
    //建立被測試的 RAM 模組
    main_ram uut (
        .clock(clock),
        .address(address),
        .write_data(write_data),
        .write_enable(write_enable),
        .readback(readback)
    );

    //產生clk
    always #5 clock = ~clock;

    initial begin

        // 初始化所有輸入訊號
        clock = 0;
        address = 0;
        write_data = 0;
        write_enable = 0;

        
        // Test 1：基本寫入與讀回
        

        // 等待 clock 下降緣，再設定寫入資料
        @(negedge clock);

        // 將 0x11111111 寫入位址 0x00000000
        address = 32'h00000000;
        write_data = 32'h11111111;
        write_enable = 1;

        @(negedge clock);

        address = 32'h00000004;
        write_data = 32'h22222222;

        @(negedge clock);

        address = 32'h00000100;
        write_data = 32'h33333333;

        @(negedge clock);
        write_enable = 0;

        address = 32'h00000000;

        // 等待 RAM 在下一個上升緣更新 readback
        @(posedge clock);
        #1; // 等待非阻塞賦值完成

        // 比較實際讀取值與預期值
        if (readback !== 32'h11111111)
            $fatal(1, "Test 1 failed: address 0");

        // 讀取位址 0x00000004
        @(negedge clock);
        address = 32'h00000004;

        @(posedge clock);
        #1;

        if (readback !== 32'h22222222)
            $fatal(1, "Test 1 failed: address 4");

        // 讀取位址 0x00000100
        @(negedge clock);
        address = 32'h00000100;

        @(posedge clock);
        #1;

        if (readback !== 32'h33333333)
            $fatal(1, "Test 1 failed: address 100");


        
        //2：覆寫同一位址，確認讀取舊值
        

        @(negedge clock);

        // 原本位址 0x00000000 的資料是 0x11111111
        // 現在準備將它覆寫成 0xAAAAAAAA
        address = 32'h00000000;
        write_data = 32'hAAAAAAAA;
        write_enable = 1;

        // 下一個上升緣同時發生讀取與寫入
        @(posedge clock);
        #1;

        // 因為 RAM 使用非阻塞賦值 <=
        // 所以同一個 clock edge 讀取到的是舊資料
        // 預期 readback = 0x11111111
        if (readback !== 32'h11111111)
            $fatal(1, "Test 2 failed: old data");

        // 停止寫入
        @(negedge clock);
        write_enable = 0;

        // 再次讀取同一個位址
        @(posedge clock);
        #1;

        // 這次應該讀取到剛才寫入的新資料
        // 預期 readback = 0xAAAAAAAA
        if (readback !== 32'hAAAAAAAA)
            $fatal(1, "Test 2 failed: new data");

        //3：測試 RAM 最後一個合法位址

        @(negedge clock);

        // 最後一個合法 word 的起始位址
        // 0x00017FFC 對應 mem[24575]
        address = 32'h00017FFC;
        write_data = 32'h55555555;
        write_enable = 1;

        // 等待寫入完成
        @(negedge clock);
        write_enable = 0;

        // 讀取剛才寫入的資料
        @(posedge clock);
        #1;

        if (readback !== 32'h55555555)
            $fatal(1, "Test 3 failed: last address");

        //write_enable=0 時不應該寫入
        @(negedge clock);

        // 使用相同位址，但將 write_data 改成其他資料
        address = 32'h00017FFC;
        write_data = 32'hFFFFFFFF;

        // 關閉寫入功能
        write_enable = 0;

        // 讀取該位址
        @(posedge clock);
        #1;

        // 因為 write_enable = 0
        // 所以原本的 0x55555555 不應該被覆蓋
        if (readback !== 32'h55555555)
            $fatal(1, "Test 4 failed");

        //test 5：測試位元組對齊

        @(negedge clock);

        // 位址 0x00000004 對應 mem[1]
        // 寫入新的資料 0xBBBBBBBB
        address = 32'h00000004;
        write_data = 32'hBBBBBBBB;
        write_enable = 1;

        // 等待寫入完成
        @(negedge clock);
        write_enable = 0;

        // 讀取同一個位址
        @(posedge clock);
        #1;

        // 確認資料是否正確
        if (readback !== 32'hBBBBBBBB)
            $fatal(1, "Test 5 failed");

        $display("ALL TESTS PASSED!");
        $finish;

    end

endmodule
