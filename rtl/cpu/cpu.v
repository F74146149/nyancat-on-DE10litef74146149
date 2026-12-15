module cpu (
    input  wire        clock,         // E1
    input  wire        reset,         // E2
    input  wire [31:0] readback,      // E3
    input  wire        wait_request,  // E4
    input  wire        vblank,        // E5
    output wire [31:0] address,       // E6
    output wire [31:0] write_data,    // E7
    output wire        read_enable,   // E8
    output wire        write_enable,  // E9
    output wire        irq_accepted,  // E10
    output wire        halted         // E11
);

    // ------------------------------------------------------------
    // F：fsm 的輸出
    // ------------------------------------------------------------
    wire [3:0]  state;                        // F1
    wire [2:0]  read_need_ram;                // F2
    wire [2:0]  write_need_ram;               // F2
    wire [7:0]  loop_n;                       // F3
    wire        ir_load;                      // F4
    wire        rd_data_load;                 // F5
    wire        inst_commit;                  // F6
    wire [1:0]  trap_src;                     // F7

    // ------------------------------------------------------------
    // K：decode 的輸出
    // ------------------------------------------------------------
    wire        inst_undefined;               // K1
    wire        inst_halt;                    // K1
    wire        inst_trap;                    // K1
    wire [7:0]  loop_init;                    // K2
    wire [1:0]  required_stack_cache_count;   // K3
    wire [2:0]  inst_rd_per_loop;             // K4
    wire [2:0]  inst_wr_per_loop;             // K4
    wire [3:0]  stack_op;                     // K5
    wire [4:0]  address_select;               // K6
    wire [3:0]  write_data_select;            // K7
    wire [4:0]  result_select;                // K8
    wire [31:0] result_const;                 // K8
    wire [2:0]  pc_select;                    // K9
    wire [3:0]  sysreg_op;                    // K10
    wire [2:0]  run_check;                    // K11
    wire [4:0]  exec_check;                   // K11
    wire        alu_two_args;                 // K12
    wire [7:0]  opcode;                       // K13
    wire [7:0]  byte2;                        // K13
    wire [15:0] imm16;                        // K13
    wire [2:0]  new_sp_select;                // K14
    wire [1:0]  alloc_size_select;            // K15

    // ------------------------------------------------------------
    // C：control unit 的輸出
    // ------------------------------------------------------------
    wire [2:0]  rd_cnt_init;                  // C1
    wire [2:0]  rd_cnt_loop;                  // C1
    wire [2:0]  wr_cnt_init;                  // C1
    wire [2:0]  wr_cnt_loop;                  // C1
    wire [1:0]  inst_nth_rd;                  // C2
    wire [1:0]  inst_nth_wr;                  // C2
    wire [1:0]  bus_select;                   // C3
    wire        stack_cache_load;             // C4
    wire        reg_load;                     // C5
    wire        commit;                       // C7
    wire        pc_write_enable;              // C8
    wire        goto_trap;                    // C9
    wire        goto_irq;                     // C9
    wire        nth_writeback;                // C10

    // ------------------------------------------------------------
    // V：資料路徑上的值
    // ------------------------------------------------------------
    wire [31:0] pc;                           // V1
    wire [31:0] new_pc;                       // V2
    wire [31:0] ir;                           // V3
    wire [31:0] r0;                           // V4
    wire [31:0] r1;                           // V4
    wire [31:0] r2;                           // V4
    wire [31:0] r3;                           // V4
    wire [31:0] sp;                           // V5
    wire [31:0] tos;                          // V6
    wire [31:0] nos;                          // V6
    wire [1:0]  stack_cache_refill_count;     // V7
    wire [1:0]  stack_cache_writeback_count;  // V7
    wire        stack_cache_slot;             // V8
    wire [31:0] forwarded_readback;           // V9
    wire [31:0] fp;                           // V10
    wire [31:0] hp;                           // V10
    wire [31:0] hl;                           // V10
    wire [31:0] env;                          // V10
    wire [31:0] gb;                           // V10
    wire [31:0] epc;                          // V11
    wire [31:0] cause;                        // V11
    wire [31:0] status;                       // V11
    wire [31:0] trap_entrypoint;              // V12
    wire [31:0] alu_in1;                      // V13
    wire [31:0] alu_in2;                      // V13
    wire [31:0] alu_out;                      // V14
    wire [31:0] new_tos;                      // V15
    wire [31:0] new_sp;                       // V16
    wire [31:0] new_hp;                       // V17
    wire [31:0] fp_write_data;                // V18
    wire [31:0] env_write_data;               // V18
    wire [31:0] hp_write_data;                // V18

    // ------------------------------------------------------------
    // H：檢查和 trap
    // ------------------------------------------------------------
    wire        run_fault;                    // H1
    wire        exec_fault;                   // H1
    wire [7:0]  run_cause;                    // H2
    wire [7:0]  exec_cause;                   // H2
    wire        alu_overflow;                 // H3
    wire        ie;                           // H4
    wire        in_trap;                      // H4

    // ============================================================
    // fsm（有暫存器）
    // ============================================================
    fsm u_fsm (
        // 輸入
        .clock          (clock),
        .reset          (reset),
        .irq_pending    (vblank),         
        .ie             (ie),
        .in_trap        (in_trap),
        .wait_request   (wait_request),
        .inst_undefined (inst_undefined),
        .inst_halt      (inst_halt),
        .inst_trap      (inst_trap),
        .rd_cnt_init    (rd_cnt_init),
        .rd_cnt_loop    (rd_cnt_loop),
        .wr_cnt_init    (wr_cnt_init),
        .wr_cnt_loop    (wr_cnt_loop),
        .loop_init      (loop_init),
        .run_fault      (run_fault),
        .exec_fault     (exec_fault),
        // 輸出
        .mem_rd         (read_enable),    
        .mem_wr         (write_enable),   
        .mem_ready      (),               
        .state          (state),
        .read_need_ram  (read_need_ram),
        .write_need_ram (write_need_ram),
        .loop_n         (loop_n),
        .iter_first     (),               
        .first_visit    (),               
        .ir_load        (ir_load),
        .rd_data_load   (rd_data_load),
        .iter_commit    (),               
        .inst_commit    (inst_commit),
        .trap_src       (trap_src),
        .irq_ack        (irq_accepted),   
        .halted         (halted)
    );

    // ============================================================
    // control_unit（純組合邏輯）
    // ============================================================
    control_unit u_control_unit (
        // 輸入
        .state                       (state),
        .read_need_ram               (read_need_ram),
        .write_need_ram              (write_need_ram),
        .rd_data_load                (rd_data_load),
        .inst_commit                 (inst_commit),
        .inst_rd_per_loop            (inst_rd_per_loop),
        .inst_wr_per_loop            (inst_wr_per_loop),
        .stack_cache_refill_count    (stack_cache_refill_count),
        .stack_cache_writeback_count (stack_cache_writeback_count),
        .in_trap                     (in_trap),
        // 輸出
        .rd_cnt_init                 (rd_cnt_init),
        .rd_cnt_loop                 (rd_cnt_loop),
        .wr_cnt_init                 (wr_cnt_init),
        .wr_cnt_loop                 (wr_cnt_loop),
        .inst_nth_rd                 (inst_nth_rd),
        .inst_nth_wr                 (inst_nth_wr),
        .bus_select                  (bus_select),
        .stack_cache_load            (stack_cache_load),
        .reg_load                    (reg_load),
        .commit                      (commit),
        .pc_write_enable             (pc_write_enable),
        .goto_trap                   (goto_trap),
        .goto_irq                    (goto_irq),
        .nth_writeback               (nth_writeback)
    );

    // ============================================================
    // decode（純組合邏輯）
    // ============================================================
    decode u_decode (
        // 輸入
        .inst                       (ir),   
        .inst_nth_rd                (inst_nth_rd),
        .inst_nth_wr                (inst_nth_wr),
        // 輸出
        .inst_undefined             (inst_undefined),
        .inst_halt                  (inst_halt),
        .inst_trap                  (inst_trap),
        .loop_init                  (loop_init),
        .required_stack_cache_count (required_stack_cache_count),
        .inst_rd_per_loop           (inst_rd_per_loop),
        .inst_wr_per_loop           (inst_wr_per_loop),
        .stack_op                   (stack_op),
        .address_select             (address_select),
        .write_data_select          (write_data_select),
        .result_select              (result_select),
        .result_const               (result_const),
        .pc_select                  (pc_select),
        .sysreg_op                  (sysreg_op),
        .run_check                  (run_check),
        .exec_check                 (exec_check),
        .alu_two_args               (alu_two_args),
        .opcode                     (opcode),
        .byte2                      (byte2),
        .imm16                      (imm16),
        .new_sp_select              (new_sp_select),
        .alloc_size_select          (alloc_size_select)
    );

    // ============================================================
    // runtime_check 檢查模組（純組合邏輯）
    // ============================================================
    runtime_check u_runtime_check (
        // 輸入
        .run_check    (run_check),
        .exec_check   (exec_check),
        .byte2        (byte2),
        .imm16        (imm16),
        .tos          (tos),
        .nos          (nos),
        .r0           (r0),
        .r1           (r1),
        .fp           (fp),
        .hl           (hl),
        .env          (env),
        .new_hp       (new_hp),
        .alu_overflow (alu_overflow),
        // 輸出
        .run_fault    (run_fault),
        .exec_fault   (exec_fault),
        .run_cause    (run_cause),
        .exec_cause   (exec_cause)
    );

    // ============================================================
    // alu_input_selector alu 輸入選擇（純組合邏輯）
    // ============================================================
    alu_input_selector u_alu_input_selector (
        // 輸入
        .alu_two_args (alu_two_args),
        .tos          (tos),
        .nos          (nos),
        .byte2        (byte2),
        // 輸出
        .alu_in1      (alu_in1),
        .alu_in2      (alu_in2)
    );

    // ============================================================
    // alu（純組合邏輯）
    // ============================================================
    alu u_alu (
        // 輸入
        .opcode   (opcode),
        .in1      (alu_in1),        // 埠名 ≠ 線名
        .in2      (alu_in2),        // 埠名 ≠ 線名
        // 輸出
        .out      (alu_out),        // 埠名 ≠ 線名
        .overflow (alu_overflow)    // 埠名 ≠ 線名
    );

    // ============================================================
    // trap_unit trap 模組（有暫存器）
    // ============================================================
    trap_unit u_trap_unit (
        // 輸入
        .clock           (clock),
        .reset           (reset),
        .sysreg_op       (sysreg_op),
        .commit          (commit),
        .goto_trap       (goto_trap),
        .goto_irq        (goto_irq),
        .trap_src        (trap_src),
        .pc              (pc),
        .tos             (tos),
        .byte2           (byte2),
        .run_cause       (run_cause),
        .exec_cause      (exec_cause),
        // 輸出
        .epc             (epc),
        .cause           (cause),
        .status          (status),
        .ie              (ie),
        .in_trap         (in_trap),
        .trap_entrypoint (trap_entrypoint)
    );

    // ============================================================
    // pc（有暫存器）
    // ============================================================
    pc u_pc (
        // 輸入
        .clock        (clock),
        .reset        (reset),
        .write_enable (pc_write_enable),  
        .write_data   (new_pc),           
        // 輸出
        .out          (pc)                
    );

    // ============================================================
    // pc_selector 下一個 PC 選擇（純組合邏輯）
    // ============================================================
    pc_selector u_pc_selector (
        // 輸入
        .pc_select       (pc_select),
        .goto_trap       (goto_trap),
        .goto_irq        (goto_irq),
        .pc              (pc),
        .imm16           (imm16),
        .tos             (tos),
        .r0              (r0),
        .r2              (r2),
        .epc             (epc),
        .trap_entrypoint (trap_entrypoint),
        // 輸出
        .new_pc          (new_pc)
    );

    // ============================================================
    // ir_and_reg 指令和讀取暫存器（有暫存器，圖上沒有接 reset）
    // ============================================================
    ir_and_reg u_ir_and_reg (
        // 輸入
        .clock              (clock),
        .readback           (readback),
        .ir_load            (ir_load),
        .forwarded_readback (forwarded_readback),
        .reg_load           (reg_load),
        .inst_nth_rd        (inst_nth_rd),
        // 輸出
        .ir                 (ir),
        .r0                 (r0),
        .r1                 (r1),
        .r2                 (r2),
        .r3                 (r3)
    );

    // ============================================================
    // stack_unit（有暫存器）
    // ============================================================
    stack_unit u_stack_unit (
        // 輸入
        .clock                       (clock),
        .reset                       (reset),
        .required_stack_cache_count  (required_stack_cache_count),
        .stack_op                    (stack_op),
        .new_tos                     (new_tos),
        .new_sp                      (new_sp),
        .stack_cache_load            (stack_cache_load),
        .nth_writeback               (nth_writeback),
        .commit                      (commit),
        .readback                    (readback),
        .address                     (address),
        .write_data                  (write_data),
        .write_enable                (write_enable),
        // 輸出
        .sp                          (sp),
        .tos                         (tos),
        .nos                         (nos),
        .stack_cache_refill_count    (stack_cache_refill_count),
        .stack_cache_writeback_count (stack_cache_writeback_count),
        .stack_cache_slot            (stack_cache_slot),
        .forwarded_readback          (forwarded_readback)
    );

    // ============================================================
    // result_selector 結果選擇（純組合邏輯）
    // ============================================================
    result_selector u_result_selector (
        // 輸入
        .result_select (result_select),
        .result_const  (result_const),
        .alu_out       (alu_out),
        .tos           (tos),
        .nos           (nos),
        .r0            (r0),
        .r1            (r1),
        .sp            (sp),
        .fp            (fp),
        .hp            (hp),
        .hl            (hl),
        .env           (env),
        .gb            (gb),
        .epc           (epc),
        .cause         (cause),
        .status        (status),
        // 輸出
        .new_tos       (new_tos)
    );

    // ============================================================
    // new_sp_selector 新的 SP 選擇（純組合邏輯）
    // ============================================================
    new_sp_selector u_new_sp_selector (
        // 輸入
        .new_sp_select (new_sp_select),
        .sp            (sp),
        .fp            (fp),
        .tos           (tos),
        .r3            (r3),
        .byte2         (byte2),
        // 輸出
        .new_sp        (new_sp)
    );

    // ============================================================
    // address_selector 位址選擇（純組合邏輯）
    // ============================================================
    address_selector u_address_selector (
        // 輸入
        .address_select   (address_select),
        .bus_select       (bus_select),
        .stack_cache_slot (stack_cache_slot),
        .pc               (pc),
        .sp               (sp),
        .fp               (fp),
        .hp               (hp),
        .gb               (gb),
        .env              (env),
        .tos              (tos),
        .nos              (nos),
        .r0               (r0),
        .loop_n           (loop_n),
        .byte2            (byte2),
        .imm16            (imm16),
        // 輸出
        .address          (address)
    );

    // ============================================================
    // write_data_selector 寫入資料選擇（純組合邏輯）
    // ============================================================
    write_data_selector u_write_data_selector (
        // 輸入
        .write_data_select (write_data_select),
        .bus_select        (bus_select),
        .stack_cache_slot  (stack_cache_slot),
        .tos               (tos),
        .nos               (nos),
        .fp                (fp),
        .env               (env),
        .pc                (pc),
        .byte2             (byte2),
        .imm16             (imm16),
        // 輸出
        .write_data        (write_data)
    );

    // ============================================================
    // sysreg 系統暫存器（有暫存器）
    // ============================================================
    sysreg u_sysreg (
        // 輸入
        .clock          (clock),
        .reset          (reset),
        .sysreg_op      (sysreg_op),
        .commit         (commit),
        .fp_write_data  (fp_write_data),
        .env_write_data (env_write_data),
        .hp_write_data  (hp_write_data),
        .tos            (tos),
        // 輸出
        .fp             (fp),
        .hp             (hp),
        .hl             (hl),
        .env            (env),
        .gb             (gb)
    );

    // ============================================================
    // sysreg_new_data_selector 系統暫存器的新值選擇（純組合邏輯）
    // ============================================================
    sysreg_new_data_selector u_sysreg_new_data_selector (
        // 輸入
        .sysreg_op      (sysreg_op),
        .tos            (tos),
        .sp             (sp),
        .r0             (r0),
        .r1             (r1),
        .new_hp         (new_hp),
        // 輸出
        .fp_write_data  (fp_write_data),
        .env_write_data (env_write_data),
        .hp_write_data  (hp_write_data)
    );

    // ============================================================
    // new_hp_calculator 新的 HP（純組合邏輯）
    // ============================================================
    new_hp_calculator u_new_hp_calculator (
        // 輸入
        .alloc_size_select (alloc_size_select),
        .hp                (hp),
        .tos               (tos),
        .byte2             (byte2),
        .imm16             (imm16),
        // 輸出
        .new_hp            (new_hp)
    );

endmodule

