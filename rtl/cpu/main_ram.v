module main_ram (
    input  wire        clock,
    input  wire [31:0] address,
    input  wire [31:0] write_data,
    input  wire        write_enable,
    output reg [31:0] readback
);

    reg [31:0] mem [0:24575];//32位元，24KB，略小於100KB
    initial begin
        $readmemh("build/hex/main.hex", mem);
    end//初始化，問就是不知道要幹嘛

    always @(posedge clock)begin
        // if (address<32'd98304)begin
        if (write_enable)begin
            mem[address[16:2]] <= write_data;//寫
        end

        readback <= mem[address[16:2]];//讀
        // end
        // else
        // begin
        //     readback<=32'd0;//其實我不確定需不需要這個
        // end
    end

endmodule
//同步RAM會自己晚1clk
//為什麼是16:2，因為98304<2^17，且32位元=4bytes，address最低的兩個bit用不到(右移2位元or除以4)

// just sim tb_main_ram
// warning: Some modules have no timescale. This may cause
//        : confusing timing results.      Affected modules are:
//        :   -- module address_selector declared here: rtl/cpu/address_selector.v:1
//        :   -- module alu declared here: rtl/cpu/alu.v:6
//        :   -- module alu_input_selector declared here: rtl/cpu/alu_input_selector.v:1
//        :   -- module control_unit declared here: rtl/cpu/control_unit.v:1
//        :   -- module cpu declared here: rtl/cpu/cpu.v:1
//        :   -- module decode declared here: rtl/cpu/decode.v:1
//        :   -- module fsm declared here: rtl/cpu/fsm.v:1
//        :   -- module ir_and_reg declared here: rtl/cpu/ir_and_reg.v:1
//        :   -- module main_ram declared here: rtl/cpu/main_ram.v:1
//        :   -- module new_hp_calculator declared here: rtl/cpu/new_hp_calculator.v:1
//        :   -- module new_sp_selector declared here: rtl/cpu/new_sp_selector.v:1
//        :   -- module nyancat_top declared here: rtl/top/nyancat_top.v:1
//        :   -- module pc declared here: rtl/cpu/pc.v:1
//        :   -- module pc_selector declared here: rtl/cpu/pc_selector.v:1
//        :   -- module reset_gen declared here: rtl/top/reset_gen.v:1
//        :   -- module result_selector declared here: rtl/cpu/result_selector.v:1
//        :   -- module runtime_check declared here: rtl/cpu/runtime_check.v:1
//        :   -- module stack_unit declared here: rtl/cpu/stack_unit.v:1
//        :   -- module sysreg declared here: rtl/cpu/sysreg.v:1
//        :   -- module sysreg_new_data_selector declared here: rtl/cpu/sysreg_new_data_selector.v:1
//        :   -- module trap_unit declared here: rtl/cpu/trap_unit.v:1
//        :   -- module write_data_selector declared here: rtl/cpu/write_data_selector.v:1
// ERROR: rtl/cpu/main_ram.v:11: $readmemh: Unable to open build/hex/main.hex for reading.
// ALL TESTS PASSED!
// sim/tb/tb_main_ram.v:189: $finish called at 136000 (1ps)