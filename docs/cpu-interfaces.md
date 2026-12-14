# CPU 內部的接線圖與接線表

2026-12-14 · 依 [cpu-internals.md](cpu-internals.md)、[cpu-fsm.md](cpu-fsm.md) 和 `rtl/cpu/` 現有的程式整理

[interfaces.md](interfaces.md) 列的是 `cpu` 和其他模組之間的線。這份文件往裡面走一層：把 cpu-internals.md 的「模組一覽」畫成接線圖，列出 CPU 裡面模組之間的每一條線。想先看整體怎麼接，讀「偽代碼版接線」那一節。

**狀態**：線是照 cpu-internals.md 的設計（組員 1 在 2026-12-14 選的）一條一條追出來的，還沒有實作。這些都是 CPU 內部的事，不改任何介面，所以不用全組同意，由組員 1 決定。

- 已經寫好的模組（`fsm`、`pc`、`alu`）和寫到一半的 `decode`，用的是程式裡現有的埠名，寫成 `像這樣`。
- 其他的線只有中文名稱，方便討論，不是定案的訊號名稱；模組和埠的名字由組員 1 寫的時候定。所以這份文件還不能拿來照抄成模組宣告（[ai-policy.md](ai-policy.md) 使用規則 10 要的是已經寫出來的名字）。
- **`[?]`** 是寬度或編號還沒定。
- 備註裡寫「Claude 整理」的，是 cpu-internals.md 沒有明寫、整理時為了把表填完整選的一種接法，要組員 1 確認，列在最後的「整理時補上的」。
- 追線時發現兩個地方 cpu-internals.md 沒有說由誰做（新的 `SP`、`allocv` 的大小）。組員 1 在 2026-12-14 定了：各多一個小模組，「新的 `SP` 選擇」和「新的 `HP`」，本檔已經照著改。

每個模組做什麼、每條指令的每一拍誰改什麼，以 cpu-internals.md 為準；`fsm` 的行為以 cpu-fsm.md 和 [`rtl/cpu/fsm.v`](../rtl/cpu/fsm.v) 為準。本檔和它們不一致時以它們為準，並更新本檔。

## 怎麼看這張圖

- **框的顏色**：粉紅底是有暫存器的模組，白底是純組合邏輯。全部都是組員 1 的。
- **線旁邊的編號**對應下面的接線表：E 是 `cpu` 對外的埠，F 是 `fsm` 的輸出，K 是 `decode` 的輸出，C 是 control unit 的輸出，V 是資料路徑上的值，H 是檢查和 trap。
- **三條粗線**不是真的匯流排，只是把很多條線畫在一起：
  - 上面那條是控制給暫存器的線（什麼時候寫、寫什麼）。
  - 中間那條是「值」：上面一排的暫存器把值放上去，下面一排的選擇器和左邊的控制從上面拿。
  - 下面那條是控制給選擇器的線（選哪一個來源）。
- **有圓點的地方才有接**。沒有圓點的交叉只是線跨過去。
- 左邊灰色虛線框裡是控制的四個模組。粗線接在框上，不代表四個模組都接；哪一條線接到哪個模組看接線表。
- 圖上不畫的線：時脈和 reset（E1、E2）；位址和寫入資料接回 stack unit 比對（E6、E7）；`alu` 的 `trap` 接到檢查模組（H3）。

![圖 1　CPU 內部接線](cpu-interfaces.svg)

## 偽代碼版接線

內容和圖 1、接線表相同，只是換一種寫法；寬度和備註仍然查接線表。

讀法和 [interfaces.md](interfaces.md) 一樣：

- 每一行是 `輸出 = 模組(輸入)`。一行就是一個模組和它全部的線。
- 同一個名字出現在兩行，代表這兩個模組之間有一條線。
- 時脈和 reset 不寫。
- 這不是 Verilog，不能拿來合成。每個模組和 `cpu.v` 的接線由組員 1 自己寫。

```text
# ── 控制 ─────────────────────────────────────────────────────
state, read_need_ram, write_need_ram, loop_n,
ir_load, rd_data_load, inst_commit, trap_src,
read_enable, write_enable, irq_accepted, halted
        = fsm(wait_request, vblank,
              inst_undefined, inst_halt, inst_trap, loop_init,      # decode 給的
              rd_cnt_init, rd_cnt_loop, wr_cnt_init, wr_cnt_loop,   # control unit 給的
              run_fault, exec_fault,                                # 檢查模組給的
              ie, in_trap)                                          # trap 模組給的
# read_enable、write_enable、irq_accepted、halted 直接接到 cpu 的埠

inst_undefined, inst_halt, inst_trap, loop_init,
要用幾個, 自己讀幾次, 自己寫幾次,
stack 動作, 位址選擇碼, 寫入資料選擇碼, 結果選擇碼, 常數, PC 來源,
暫存器寫入選擇, 檢查項目, alu 用幾個值, SP 來源, 大小來源,
opcode, b2, imm16
        = decode(IR, 第幾次讀, 第幾次寫)
# 位址選擇碼、寫入資料選擇碼跟著「第幾次」變，其他的只看 IR

rd_cnt_init, rd_cnt_loop, wr_cnt_init, wr_cnt_loop,
第幾次讀, 第幾次寫, 匯流排聽誰的,
補的載入, Rk 的載入, 指令自己的寫入, 生效, PC 寫入, 進 trap, 進中斷
        = control_unit(state, read_need_ram, write_need_ram,
                       rd_data_load, write_enable, inst_commit,
                       要用幾個, 自己讀幾次, 自己寫幾次,
                       計數器, 要補幾次, 要寫回幾次,
                       in_trap)

run_fault, 早的 cause, exec_fault, 晚的 cause
        = 檢查模組(檢查項目, b2, imm16,
                   T, N, R0, R1, FP, HL, ENV,
                   新的 HP, alu 的 trap)                   # HEAP_FULL：新的 HP > HL

# ── 有暫存器的模組 ───────────────────────────────────────────
PC = pc(PC 寫入, 新的 PC)

IR, R0, R1, R2, R3
        = 指令和讀取暫存器(readback, ir_load,             # IR 直接存匯流排的讀回資料
                           換過的讀回資料, Rk 的載入)     # R0–R3 存 stack unit 換過的

SP, T, N, 計數器, 要補幾次, 要寫回幾次,
stack 的位址, stack 的資料, 換過的讀回資料
        = stack_unit(要用幾個, stack 動作, 值, 新的 SP,
                     補的載入, 指令自己的寫入, 生效,
                     readback, address, write_data)       # 這三條是拿來比對位址的

FP, HP, HL, ENV, GB
        = 系統暫存器(暫存器寫入選擇, 生效,
                     T, R0, R1, SP, 新的 HP)

EPC, CAUSE, STATUS, ie, in_trap, 進入點位址
        = trap 模組(暫存器寫入選擇, 生效, 進 trap, 進中斷, trap_src,
                    PC, T, b2, 早的 cause, 晚的 cause)

# ── 選擇器和運算 ─────────────────────────────────────────────
新的 PC = 下一個 PC 選擇(PC 來源, 進 trap, 進中斷,
                        PC, imm16, T, R0, R2, EPC, 進入點位址)

address = 位址選擇(位址選擇碼, 匯流排聽誰的,
                   PC, stack 的位址,
                   SP, FP, HP, GB, ENV, T, N, R0, loop_n)

write_data = 寫入資料選擇(寫入資料選擇碼, 匯流排聽誰的,
                          stack 的資料,
                          T, N, FP, ENV, PC, b2, imm16)

值 = 結果選擇(結果選擇碼, 常數, 暫存器寫入選擇,          # 只用裡面 rdreg 的編號
              alu 的 out, T, N, R0, R1,
              SP, FP, HP, HL, ENV, GB, EPC, CAUSE, STATUS)

新的 SP = 新的 SP 選擇(SP 來源, SP, FP, T, R3, b2)

新的 HP = 新的 HP(大小來源, HP, T, b2, imm16)            # HP + 大小

in1, in2 = alu 輸入選擇(alu 用幾個值, T, N, b2)          # b2 的高 3 bit 是指令裡的 tag

alu 的 out, alu 的 trap = alu(opcode, in1, in2)
```

## 接線表

每一條線只在它的來源那一組出現一次。例如 `fsm` 的輸入 `run_fault` 是檢查模組的輸出，所以在 H 那一組。

### E　`cpu` 對外的埠

埠的名字和寬度是 [interfaces.md](interfaces.md) 的「`cpu` 的埠名稱」定的，這裡只列它在 CPU 裡面接到誰。

| # | 埠 | 寬度 | 從 | 到 | 備註 |
| --- | --- | --- | --- | --- | --- |
| E1 | `clock` | 1 | 頂層（T2） | 有暫存器的六個模組 | |
| E2 | `reset` | 1 | 頂層（T6） | `fsm`、`pc`、stack unit、系統暫存器、trap 模組 | 同步、高電位有效。reset 值見 cpu-internals.md 的「一條指令裡，哪一拍改什麼」。IR 和 `R0`–`R3` 沒有規定 reset 值，接不接由組員 1 定 |
| E3 | `readback` | 32 | 頂層（B4） | 指令和讀取暫存器、stack unit | IR 直接存這條線。`R0`–`R3` 存的是 stack unit 換過的（V9） |
| E4 | `wait_request` | 1 | 頂層（B5） | `fsm` | |
| E5 | `vblank` | 1 | 頂層（I2） | `fsm` 的 `irq_pending` | |
| E6 | `address` | 32 | 位址選擇 | 頂層（B1）、stack unit | stack unit 拿它和 `SP − 4`、`SP − 8` 比 |
| E7 | `write_data` | 32 | 寫入資料選擇 | 頂層（B2）、stack unit | 寫的位址對到 cache 時，cache 那一格改成這個值。Claude 整理 |
| E8 | `read_enable` | 1 | `fsm` 的 `mem_rd` | 頂層（B3） | 直接接 |
| E9 | `write_enable` | 1 | `fsm` 的 `mem_wr` | 頂層（B3）、control unit | 直接接。control unit 用它產生 C6。Claude 整理 |
| E10 | `irq_accepted` | 1 | `fsm` 的 `irq_ack` | 頂層（I3） | 直接接 |
| E11 | `halted` | 1 | `fsm` 的 `halted` | 頂層（I4） | 直接接 |

### F　`fsm` 的輸出

埠的定義見 [cpu-fsm.md](cpu-fsm.md) 的「和解碼器、datapath 之間的訊號」。`mem_rd`、`mem_wr`、`irq_ack`、`halted` 在上面的 E8–E11。

| # | 訊號 | 寬度 | 從 | 到 | 備註 |
| --- | --- | --- | --- | --- | --- |
| F1 | `state` | 4 | `fsm` | control unit | control unit 看現在是不是在 `TRAP`、`IRQ`，也用它分辨取指令和其他讀寫 |
| F2 | `read_need_ram`、`write_need_ram` | 各 3 | `fsm` | control unit | 這一圈還要讀、寫幾次。control unit 用它分辨這一次是 stack unit 的還是指令自己的 |
| F3 | `loop_n` | 8 | `fsm` | 位址選擇 | `enter` 這一圈寫的位址是 `FP + 16 + 4 × loop_n` |
| F4 | `ir_load` | 1 | `fsm` | 指令和讀取暫存器 | 這一拍把 E3 存進 IR。Claude 整理：不經過 control unit |
| F5 | `rd_data_load` | 1 | `fsm` | control unit | 這一拍讀回資料有效。放進 cache（C4）還是 `Rk`（C5）由 control unit 決定 |
| F6 | `inst_commit` | 1 | `fsm` | control unit | 整條指令做完的那一拍。control unit 把它變成 C7、C8 |
| F7 | `trap_src` | 2 | `fsm` | trap 模組 | 從哪裡進 `TRAP`。決定 cause 用哪一個、`EPC` 是 `PC` 還是 `PC + 4` |
| F8 | `iter_commit`、`iter_first`、`first_visit`、`mem_ready` | 各 1 | `fsm` | 目前沒有接 | `fsm` 自己用。`makeenv` 的做法定了之後 `iter_commit` 可能會用到 |

### K　`decode` 的輸出

`decode` 的輸入只有 IR（V3）和「指令自己的第幾次讀、第幾次寫」（C2）。K6、K7 跟著 C2 變；其他的只看 IR。

| # | 訊號 | 寬度 | 從 | 到 | 備註 |
| --- | --- | --- | --- | --- | --- |
| K1 | `inst_undefined`、`inst_halt`、`inst_trap` | 各 1 | `decode` | `fsm` | `decode.v` 現在把第一個叫 `trap`，另外兩個還沒有 |
| K2 | `loop_init` | 8 | `decode` | `fsm` | 第一圈之後還要幾圈。不是迴圈的指令給 0 |
| K3 | 要用幾個 | 2 | `decode` | stack unit、control unit | 0–2。執行前要在 cache 裡的值有幾個。Claude 整理：兩邊都接 |
| K4 | 指令自己每圈讀幾次、寫幾次 | 各 3 | `decode` | control unit | 各 0–4。不含補和寫回 |
| K5 | stack 動作 | `[?]` | `decode` | stack unit | 10 種，見 cpu-internals.md 的「stack 動作」 |
| K6 | 位址的選擇碼 | `[?]` | `decode` | 位址選擇 | 這一次讀或寫的位址：選哪個底、位移是哪個常數或 `T`、`N` 右移 1 位 |
| K7 | 寫入資料的選擇碼 | `[?]` | `decode` | 寫入資料選擇 | 這一次寫的資料從哪來 |
| K8 | 結果的選擇碼、常數 | `[?]` + 32 | `decode` | 結果選擇 | 上格的新值從哪來。常數是 `pushi` 這類指令要放上去的值 |
| K9 | 下一個 `PC` 的來源 | `[?]` | `decode` | 下一個 PC 選擇 | |
| K10 | 暫存器的寫入選擇 | `[?]` | `decode` | 系統暫存器、trap 模組、結果選擇 | 最後一拍哪個暫存器要寫、從哪來；`rdreg`／`wrreg` 的編號（指令的 bit 23–20）；是不是 `iret`。結果選擇只用編號，選 `rdreg` 讀哪一個（Claude 整理） |
| K11 | 檢查項目、要的 tag | `[?]` | `decode` | 檢查模組 | 這條指令要做哪幾項檢查。HEAP_FULL 要比的 `HP + 大小` 不從這裡來，是 V17 |
| K12 | `alu` 用幾個值 | 1 | `decode` | `alu` 輸入選擇 | 2 個：`in1` = `N`、`in2` = `T`。1 個：`in1` = `T`、`in2` = 指令裡的 tag |
| K13 | 指令的欄位：`opcode`、`b2`、`imm16` | 8 + 8 + 16 | `decode` | `opcode` 給 `alu`；`b2`、`imm16` 給寫入資料選擇、檢查模組、新的 `HP`；`imm16` 給下一個 PC 選擇；`b2` 給 trap 模組、`alu` 輸入選擇、新的 `SP` 選擇 | 指令的 bit 31–24、23–16、15–0。`decode.v` 現在把 `b2` 叫 `byte2`。trap 模組用 `b2` 當 `trap %a` 的 cause；`alu` 輸入選擇用 `b2` 的高 3 bit 當 tag |
| K14 | 新的 `SP` 的來源 | `[?]` | `decode` | 新的 `SP` 選擇 | 五種：`SP + 16`、`SP + 12`、`T`、`FP + 16 + 4 × b2`、`FP − 4 × R3 + 4`。stack 動作分不出這五種，所以另外給 |
| K15 | 配置大小的來源 | `[?]` | `decode` | 新的 `HP` | n 從哪來，四種：固定 8 bytes、`imm16`、`b2`、`T` 右移 3 位 |

### C　control unit 的輸出

control unit 是純組合邏輯。它的輸入是 F1、F2、F5、F6、E9、K3、K4、V7、H4 的 `in_trap`。

| # | 訊號 | 寬度 | 從 | 到 | 備註 |
| --- | --- | --- | --- | --- | --- |
| C1 | `rd_cnt_init`、`rd_cnt_loop`、`wr_cnt_init`、`wr_cnt_loop` | 各 3 | control unit | `fsm` | 讀 = 要補的 + 指令自己的；寫 = 要寫回的 + 指令自己的。迴圈指令的寫回只算在 `wr_cnt_init` |
| C2 | 指令自己的第幾次讀、第幾次寫 | 各 2 | control unit | `decode` | 扣掉補和寫回之後的編號：指令自己的次數 − 剩下的次數 |
| C3 | 匯流排這一拍聽誰的 | `[?]` | control unit | 位址選擇、寫入資料選擇 | 三種：取指令（用 `PC`）、stack unit 的（補、寫回，用 V8）、指令自己的（照 K6、K7） |
| C4 | 補的載入 | 1 | control unit | stack unit | F5 是 1 而且這一次是補：讀回資料放進 cache，計數器加 1 |
| C5 | `Rk` 的載入 | `[?]` | control unit | 指令和讀取暫存器 | F5 是 1 而且這一次是指令自己的第 k 次讀：讀回資料放進 `Rk`。做成一條載入線加編號，還是四條各自的載入線，由組員 1 定 |
| C6 | 指令自己的寫入 | 1 | control unit | stack unit | 這一拍在寫記憶體，位址對到時 cache 那一格一起改。Claude 整理，另一種接法見「整理時補上的」 |
| C7 | 生效 | 1 | control unit | stack unit、系統暫存器、trap 模組 | `inst_commit` 那一拍：stack 動作、系統暫存器的寫入、`iret` 清 `in_trap` 在這一拍生效 |
| C8 | `PC` 的 `write_enable` | 1 | control unit | `pc` | 三個時機：`inst_commit`；在 `TRAP` 而且 `in_trap` 是 0；在 `IRQ` |
| C9 | 進 trap、進中斷 | 各 1 | control unit | trap 模組、下一個 PC 選擇 | 在 `TRAP`、在 `IRQ` 的那一拍。trap 模組寫 `CAUSE`、`EPC`、`in_trap`；下一個 PC 選擇改選進入點位址（Claude 整理） |

### V　資料路徑上的值

| # | 訊號 | 寬度 | 從 | 到 | 備註 |
| --- | --- | --- | --- | --- | --- |
| V1 | `PC` | 32 | `pc` 的 `out` | 位址選擇、下一個 PC 選擇、寫入資料選擇、trap 模組 | 取指令的位址；`PC + 4`；frame 裡的返回位址；`EPC` |
| V2 | 新的 `PC` | 32 | 下一個 PC 選擇 | `pc` 的 `write_data` | |
| V3 | IR | 32 | 指令和讀取暫存器 | `decode` 的 `inst` | |
| V4 | `R0`–`R3` | 各 32 | 指令和讀取暫存器 | 位址選擇（`R0`）、結果選擇（`R0`、`R1`）、下一個 PC 選擇（`R0`、`R2`）、系統暫存器（`R0`、`R1`）、檢查模組（`R0`、`R1`）、新的 `SP` 選擇（`R3`） | `R3` 只有 `ret` 算新的 `SP` 時用 |
| V5 | `SP` | 32 | stack unit | 位址選擇、結果選擇、系統暫存器、新的 `SP` 選擇 | 結果選擇：`rdreg sp`。系統暫存器：`call` 的 `FP` ← `SP`、`callc` 的 `FP` ← `SP − 4` |
| V6 | 上格 `T`、下格 `N` | 各 32 | stack unit | `alu` 輸入選擇、位址選擇、寫入資料選擇、結果選擇、檢查模組；`T` 另外給下一個 PC 選擇、系統暫存器、trap 模組、新的 `SP` 選擇、新的 `HP` | 系統暫存器和 trap 模組用 `T` 當 `wrreg` 寫進去的值。新的 `SP` 選擇用 `T` 當 `wrreg sp` 的新值；新的 `HP` 用 `T` 算 `allocv` 的大小 |
| V7 | 計數器、要補幾次、要寫回幾次 | 各 2 | stack unit | control unit | 各 0–2。control unit 用後兩個算 C1 |
| V8 | stack unit 的位址、資料 | 32 + 32 | stack unit | 位址選擇、寫入資料選擇 | 補和寫回用。位址是 `SP − 4` 或 `SP − 8`，資料是 `T` 或 `N` |
| V9 | 換過的讀回資料 | 32 | stack unit | 指令和讀取暫存器 | 讀的位址對到 cache 時是 cache 的值，否則就是 E3 |
| V10 | `FP`、`HP`、`HL`、`ENV`、`GB` | 各 32 | 系統暫存器 | 位址選擇（`FP`、`HP`、`GB`、`ENV`）、寫入資料選擇（`FP`、`ENV`）、結果選擇（五個都要）、檢查模組（`FP`、`HL`、`ENV`）、新的 `SP` 選擇（`FP`）、新的 `HP`（`HP`） | |
| V11 | `EPC`、`CAUSE`、`STATUS` | 各 32 | trap 模組 | 結果選擇；`EPC` 另外給下一個 PC 選擇 | `STATUS` 只有 bit 1（`in_trap`）和 bit 0（IE），其他是 0 |
| V12 | 進入點位址 | 32 | trap 模組 | 下一個 PC 選擇 | 4 × cause |
| V13 | `alu` 的 `in1`、`in2` | 各 32 | `alu` 輸入選擇 | `alu` | |
| V14 | `alu` 的 `out` | 32 | `alu` | 結果選擇 | |
| V15 | 值 | 32 | 結果選擇 | stack unit | 最後一拍寫進上格的值。下格的新值只有舊的 `T`，在 stack unit 裡面，不用線 |
| V16 | 新的 `SP` | 32 | 新的 `SP` 選擇 | stack unit | stack 動作是 `FLUSH_SET`、`POP_FLUSH_SET`、`SET1` 時，最後一拍寫進 `SP`。其他動作的 `SP` 由 stack unit 自己加減 |
| V17 | 新的 `HP` | 32 | 新的 `HP` | 系統暫存器、檢查模組 | `HP + 大小`。檢查模組拿它和 `HL` 比（HEAP_FULL）；系統暫存器在配置指令的最後一拍存進 `HP`。`allocv` 的值要等 `T` 補進來才對，所以它的 HEAP_FULL 在 `EXECUTE` 看 |

### H　檢查和 trap

| # | 訊號 | 寬度 | 從 | 到 | 備註 |
| --- | --- | --- | --- | --- | --- |
| H1 | `run_fault`、`exec_fault` | 各 1 | 檢查模組 | `fsm` | 早的一組在 `RUN` 看，晚的一組在 `EXECUTE` 看 |
| H2 | 早的 cause、晚的 cause | 各 `[?]` | 檢查模組 | trap 模組 | `trap_src` 是 1 用早的，是 3 用晚的。`alu.v` 的 `cause` 是 8 bit |
| H3 | `alu` 的 `trap`、`cause` | 1 + 8 | `alu` | 檢查模組 | `trap` 是 1 就是 OVERFLOW。`cause` 這時候是 2；另一個可能的值 9 走不到（cpu-internals.md 的「各種錯誤的條件」） |
| H4 | `ie`、`in_trap` | 各 1 | trap 模組 | `fsm`；`in_trap` 另外給 control unit | `STATUS` 的 bit 0、bit 1。control unit 用 `in_trap` 決定在 `TRAP` 那一拍寫不寫 `PC`（Claude 整理） |

### 已經寫好的模組的埠

程式裡現有的埠對應到上面哪一條線。`fsm` 每個埠的意思見 [cpu-fsm.md](cpu-fsm.md)。

| 模組 | 埠 | 方向 | 寬度 | 編號 |
| --- | --- | --- | --- | --- |
| `fsm` | `irq_pending` | input | 1 | E5 |
| `fsm` | `ie`、`in_trap` | input | 各 1 | H4 |
| `fsm` | `wait_request` | input | 1 | E4 |
| `fsm` | `inst_undefined`、`inst_halt`、`inst_trap` | input | 各 1 | K1 |
| `fsm` | `rd_cnt_init`、`rd_cnt_loop`、`wr_cnt_init`、`wr_cnt_loop` | input | 各 3 | C1 |
| `fsm` | `loop_init` | input | 8 | K2 |
| `fsm` | `run_fault`、`exec_fault` | input | 各 1 | H1 |
| `fsm` | `mem_rd`、`mem_wr` | output | 各 1 | E8、E9 |
| `fsm` | `state` | output | 4 | F1 |
| `fsm` | `read_need_ram`、`write_need_ram` | output | 各 3 | F2 |
| `fsm` | `loop_n` | output | 8 | F3 |
| `fsm` | `ir_load`、`rd_data_load`、`inst_commit` | output | 各 1 | F4、F5、F6 |
| `fsm` | `trap_src` | output | 2 | F7 |
| `fsm` | `iter_commit`、`iter_first`、`first_visit`、`mem_ready` | output | 各 1 | F8 |
| `fsm` | `irq_ack`、`halted` | output | 各 1 | E10、E11 |
| `pc` | `write_enable` | input | 1 | C8 |
| `pc` | `write_data` | input | 32 | V2 |
| `pc` | `out` | output | 32 | V1 |
| `alu` | `opcode` | input | 8 | K13 |
| `alu` | `in1`、`in2` | input | 各 32 | V13 |
| `alu` | `out` | output | 32 | V14 |
| `alu` | `trap`、`cause` | output | 1 + 8 | H3 |
| `decode`（寫到一半） | `inst` | input | 32 | V3 |
| `decode`（寫到一半） | `opcode`、`byte2`、`imm16` | output | 8 + 8 + 16 | K13 |
| `decode`（寫到一半） | `trap` | output | 1 | K1 的 `inst_undefined` |
| `decode`（寫到一半） | `cause` | output | 8 | 用不到：UNIMPL 的 cause 由 trap 模組照 `trap_src` 給 |

`fsm` 和 `pc` 另外有 `clock`、`reset`（E1、E2）。`decode` 還缺的輸入是 C2，還缺的輸出是 K1 的另外兩個和 K2–K12。

## 會不會繞成一圈

純組合邏輯的模組互相接的時候，要確定訊號不會從一個模組的輸出繞回自己的輸入。下面三處在模組的層次看起來是一圈，照這份接線表看訊號並沒有繞回來。這是照文件檢查的，沒有合成過；實際寫的時候要讓這幾個前提成立。

- **`decode` 和 control unit 互相接**（K3、K4 往上，C2 往下）。前提：K3、K4 只看 IR，不看 C2。這樣順序是 IR → K3、K4 → C2 → K6、K7，走到 K6、K7 就結束了。
- **stack unit 和位址選擇、寫入資料選擇互相接**（V8 過去，E6、E7 回來）。前提：V8 只看 `SP`、`T`、`N` 和計數器，不看 E6、E7。E6、E7 回到 stack unit 只用來比對，比對的結果只影響 V9 和 cache 在 clock 邊緣寫進什麼。
- **檢查模組、`fsm`、control unit**（H1 → `fsm` → F6 → C7、C8）。這一串走到暫存器的寫入訊號就結束了；`fsm` 的 `state` 和計數器是暫存器，不會把這一拍的 H1 送回檢查模組。

最後這一串也是一條很長的組合路徑，timing 不過的時候值得先看：`T`、`N`（V6）→ `alu` 輸入選擇 → `alu` 的加法和溢位（H3）→ 檢查模組（H1 的 `exec_fault`）→ `fsm` 算下一個 state → `inst_commit`（F6）→ control unit（C7、C8）→ 各暫存器的寫入。原因是 `fsm.v` 的 `inst_commit` 看的是「下一個 state 是不是 `JUMP`」，而 `EXECUTE` 的下一個 state 要看 `exec_fault`。這只是照接法看出來的，沒有量過；實際哪一條最長要看 Quartus 的 timing report。

## 整理時補上的

cpu-internals.md 沒有明寫，整理時選了一種接法。組員 1 確認或改掉之後打勾。

- [ ] **F4**：`ir_load` 直接接到指令和讀取暫存器，不經過 control unit。cpu-internals.md 說 control unit「把 strobe 變成各模組的寫入訊號」，但列出來的只有 `rd_data_load` 和 `inst_commit`。
- [ ] **E9、C6**：寫的位址對到 cache 時 cache 要跟著改，所以 stack unit 要知道「這一拍在寫」。本檔畫成 control unit 看 `mem_wr`，確定是指令自己的寫入之後給 stack unit。另一種接法是 `mem_wr` 直接進 stack unit：寫回的那幾次位址也會對到，但寫進 cache 的和原本是同一個值。
- [ ] **E7 接回 stack unit**：cpu-internals.md 只寫了 stack unit 收讀回資料和位址。位址對到時 cache 要改成的新值就是這一拍的寫入資料，所以多接這一條。
- [ ] **K3 接兩個地方**：cpu-internals.md 的 `decode` 輸出表把「要用幾個」列給 control unit，「stack unit」那一節又說補幾次由 stack unit 算。本檔兩邊都接。
- [ ] **K10 的編號也給結果選擇**：`rdreg` 讀哪一個暫存器是結果選擇決定的，它要知道編號。
- [ ] **K13 給原始的欄位**：寫入資料選擇、下一個 PC 選擇這幾個直接拿 `b2`、`imm16`。另一種做法是 `decode` 先算成常數，包進 K7、K9 裡。
- [ ] **C9 也給下一個 PC 選擇**：進 trap、進中斷時 `PC` 要選進入點位址，這個時機只有 control unit 知道，`decode` 的 K9 不知道。
- [ ] **H4 的 `in_trap` 也給 control unit**：在 `TRAP` 那一拍，`in_trap` 是 1 就不寫 `PC`。
- [ ] **系統暫存器的新值在它自己裡面選**：`FP` 的新值有 `T`、`SP`、`SP − 4`、`R0` 四種來源，`ENV` 有 `T`、`R1`，`HP` 有 `T`、新的 `HP`（V17）。本檔把這些來源直接接進系統暫存器，由 K10 選。
- [ ] **E2 接到哪些模組**：照「reset 後有規定值的暫存器在哪個模組」列的。

## 還沒定的事

追線時發現、cpu-internals.md 原本沒有說由誰做的，組員 1 在 2026-12-14 定了：

- [x] **新的 `SP` 由誰算**：多一個小選擇器「新的 `SP` 選擇」（K14、V16）。沒選的做法是 stack unit 自己算，它要多接 `FP`、`R3`、`b2`。理由見 cpu-internals.md 的「為什麼這樣設計」。
- [x] **`allocv` 的配置大小由誰算**：多一個小模組「新的 `HP`」，五條配置指令的 `HP + 大小` 都由它算（K15、V17），檢查模組和系統暫存器用同一個輸出。沒選的做法是檢查模組算、順便輸出給系統暫存器。

從 cpu-internals.md 的「還沒定的事」帶過來、會改到這份表的：

- [ ] 選擇碼的編號和寬度：K5–K11、K14、K15、C3、C5、H2 的 `[?]`。
- [ ] 各模組的名稱和埠的名字。定了之後把表裡的中文名稱換掉。
- [ ] `makeenv` 的做法。定了之後 K4 可能要分第一圈和之後每圈，F8 的 `iter_commit` 可能要接到 control unit，[cpu-fsm.md](cpu-fsm.md) 的 `rd_cnt_loop`、`wr_cnt_loop` 才用得到。

---

本檔由 Claude 依 2026-12-14 Brian Duan 的要求整理：把 [cpu-internals.md](cpu-internals.md)（設計是 Brian 選的）和 `rtl/cpu/fsm.v`、`pc.v`、`alu.v`、`decode.v` 現有的埠整理成接線圖、偽代碼版接線和接線表。線的編號、中文名稱、圖的畫法是 Claude 定的；備註裡寫「Claude 整理」的接法和「會不會繞成一圈」的檢查是 Claude 照文件推的，還沒經過確認。同日 Brian 選了「新的 `SP`」和「新的 `HP`」的做法，Claude 把兩個模組加進圖和表。內容是設計，沒有包含 Verilog。
