# CPU 內部的接線圖與接線表

2026-12-14 · 依 [cpu-internals.md](cpu-internals.md)、[cpu-fsm.md](cpu-fsm.md) 和 `rtl/cpu/` 現有的程式整理

[interfaces.md](../interfaces.md) 列的是 `cpu` 和其他模組之間的線。這份文件往裡面走一層：把 cpu-internals.md 的「模組一覽」畫成接線圖，列出 CPU 裡面模組之間的每一條線。想先看整體怎麼接，讀「偽代碼版接線」那一節。

**狀態**：線是照 cpu-internals.md 的設計（組員 1 在 2026-12-14 選的）一條一條追出來的，還沒有實作。這些都是 CPU 內部的事，不改任何介面，所以不用全組同意，由組員 1 決定。

- 已經寫好的模組（`fsm`、`pc`、`alu`）和 `decode`，用的是程式裡原有的埠名，寫成 `像這樣`。`decode` 原本寫到一半；2026-12-14 稍晚組員 1 清掉內容，現在只有宣告。
- 其他的線在圖、偽代碼和接線表裡用中文名稱，方便討論。訊號和模組的名字列在「名字表」，組員 1 在 2026-12-14 都取了；每個模組有哪些埠列在「各模組的埠」。模組宣告寫了（2026-12-14）：組員 1 原本說先不要寫，同日稍晚要 Claude 開始寫，還沒寫的 14 個模組各有一個只有宣告的檔案，在 `rtl/cpu/`。
- **`[?]`** 是寬度或編號還沒定。2026-12-14 起接線表裡的寬度都定了，沒有 `[?]`。
- 備註裡寫「Claude 整理」的，是 cpu-internals.md 沒有明寫、整理時為了把表填完整選的一種接法，要組員 1 確認，列在最後的「整理時補上的」。確認過的在備註和清單裡都有寫。
- 追線時發現兩個地方 cpu-internals.md 沒有說由誰做（新的 `SP`、`allocv` 的大小）。組員 1 在 2026-12-14 定了：各多一個小模組，「新的 `SP` 選擇」和「新的 `HP`」，本檔已經照著改。
- 同日再檢查一次時發現少一條線：寫回兩個值時 stack unit 不知道現在是第幾次。組員 1 定為 control unit 多給一條「第幾次寫回」（C10），本檔已經加上。同一次檢查找到的其他地方列在「還沒定的事」。

每個模組做什麼、每條指令的每一拍誰改什麼，以 cpu-internals.md 為準；`fsm` 的行為以 cpu-fsm.md 和 [`rtl/cpu/fsm.v`](../../rtl/cpu/fsm.v) 為準。本檔和它們不一致時以它們為準，並更新本檔。

## 怎麼看這張圖

- **框的顏色**：粉紅底是有暫存器的模組，白底是純組合邏輯。全部都是組員 1 的。
- **線旁邊的編號**對應下面的接線表：E 是 `cpu` 對外的埠，F 是 `fsm` 的輸出，K 是 `decode` 的輸出，C 是 control unit 的輸出，V 是資料路徑上的值，H 是檢查和 trap。
- **三條粗線**不是真的匯流排，只是把很多條線畫在一起：
  - 上面那條是控制給暫存器的線（什麼時候寫、寫什麼）。
  - 中間那條是「值」：上面一排的暫存器把值放上去，下面一排的選擇器和左邊的控制從上面拿。
  - 下面那條是控制給選擇器的線（選哪一個來源）。
- **有圓點的地方才有接**。沒有圓點的交叉只是線跨過去。
- 左邊灰色虛線框裡是控制的四個模組。粗線接在框上，不代表四個模組都接；哪一條線接到哪個模組看接線表。
- 圖上不畫的線：時脈和 reset（E1、E2）；位址和寫入資料接回 stack unit 比對（E6、E7）；`alu` 的 `overflow` 接到檢查模組（H3）。

![圖 1　CPU 內部接線](cpu-interfaces.svg)

## 詳細版的圖

圖 1 把很多條線畫在三條粗線裡，適合看整體。圖 2 把每一條線分開畫，寫 `cpu.v` 的接線或核對模組宣告時用。兩張圖的內容相同，和接線表不一致時以接線表為準。

- **中間每一條直線是一條線**，共 94 條，就是「名字表」的 94 個訊號。最上面寫編號、名字和寬度。
- **兩邊每一列是一個埠**，共 264 個：18 個模組全部的埠，加上左上虛線框裡 `cpu` 對外的 11 個埠。
- **圓點是埠接到線上**。沒有圓點的交叉只是線跨過去。要找一條線接到誰：從埠往中間走到圓點，沿著直線找其他圓點，再往旁邊走到埠。
- **三角形**朝外是這個埠輸出到線上，朝內是從線上讀。每個模組先列輸入、再列輸出，中間用虛線隔開。`cpu` 的框是從 CPU 裡面看的：`cpu` 的輸入（例如 `readback`）在裡面是線的來源。
- **顏色**是線的編號開頭：E 黑、F 藍、K 橘、C 綠、V 紫、H 紅。`clock`、`reset` 是灰色；圖 1 沒有畫這兩條，圖 2 有。粗線是 32 bit。
- 埠名和線名不同時寫成「埠 ▸ 線」，例如 `fsm` 的 `mem_rd ▸ read_enable`。只有 `fsm`、`pc`、`alu` 和 `decode` 的 `inst` 有這種情況。
- `fsm` 有四個輸出目前沒有接（F8），畫成 ×。
- 直接打開 svg 檔（不是在 Markdown 裡看）時，游標移到一條線上，整條線會變粗、其他線變淡，並顯示它從哪個模組到哪些模組。

這張圖是 2026-12-14 用腳本從 `rtl/cpu/` 的模組宣告產生的，不是手畫的：埠的名字、方向和寬度讀自宣告，埠名和線名不同的那 12 個照名字表的備註對上。腳本沒有放進 repo，所以宣告改了之後這張圖不會跟著改，要重新產生。

![圖 2　CPU 內部接線（詳細版）](cpu-interfaces-detail.svg)

## 偽代碼版接線

內容和圖 1、接線表相同，只是換一種寫法；寬度和備註仍然查接線表。

讀法和 [interfaces.md](../interfaces.md) 一樣：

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
暫存器動作, 早的檢查, 晚的檢查, alu 用幾個值, SP 來源, 大小來源,
opcode, byte2, imm16
        = decode(IR, 第幾次讀, 第幾次寫)
# 位址選擇碼、寫入資料選擇碼跟著「第幾次」變，其他的只看 IR

rd_cnt_init, rd_cnt_loop, wr_cnt_init, wr_cnt_loop,
第幾次讀, 第幾次寫, 匯流排聽誰的,
補的載入, Rk 的載入, 第幾次寫回, 生效, PC 寫入, 進 trap, 進中斷
        = control_unit(state, read_need_ram, write_need_ram,
                       rd_data_load, inst_commit,
                       自己讀幾次, 自己寫幾次,
                       要補幾次, 要寫回幾次,
                       in_trap)

run_fault, 早的 cause, exec_fault, 晚的 cause
        = 檢查模組(早的檢查, 晚的檢查, byte2, imm16,
                   T, N, R0, R1, FP, HL, ENV,
                   新的 HP, alu 的 overflow)                # HEAP_FULL：新的 HP > HL

# ── 有暫存器的模組 ───────────────────────────────────────────
PC = pc(PC 寫入, 新的 PC)

IR, R0, R1, R2, R3
        = 指令和讀取暫存器(readback, ir_load,             # IR 直接存匯流排的讀回資料
                           換過的讀回資料, Rk 的載入,     # R0–R3 存 stack unit 換過的
                           第幾次讀)                      # 存進哪一個 Rk

SP, T, N, 要補幾次, 要寫回幾次,                           # 計數器留在 stack unit 裡面
補寫回的哪一格, 換過的讀回資料
        = stack_unit(要用幾個, stack 動作, 值, 新的 SP,
                     補的載入, 第幾次寫回, 生效,
                     readback, address, write_data,       # 這三條是拿來比對位址的
                     write_enable)                        # 這一拍在寫：位址對到就改 cache

FP, HP, HL, ENV, GB
        = 系統暫存器(暫存器動作, 生效,
                     要存的 FP, 要存的 ENV, 要存的 HP,
                     T)                                   # HL、GB 只有 T 一種來源

EPC, CAUSE, STATUS, ie, in_trap, 進入點位址
        = trap 模組(暫存器動作, 生效, 進 trap, 進中斷, trap_src,
                    PC, T, byte2, 早的 cause, 晚的 cause)

# ── 選擇器和運算 ─────────────────────────────────────────────
新的 PC = 下一個 PC 選擇(PC 來源, 進 trap, 進中斷,
                        PC, imm16, T, R0, R2, EPC, 進入點位址)

address = 位址選擇(位址選擇碼, 匯流排聽誰的,
                   PC, 補寫回的哪一格,                    # SP − 4 或 SP − 8
                   SP, FP, HP, GB, ENV, T, N, R0, loop_n,
                   byte2, imm16)

write_data = 寫入資料選擇(寫入資料選擇碼, 匯流排聽誰的,
                          補寫回的哪一格,                 # T 或 N
                          T, N, FP, ENV, PC, byte2, imm16)

值 = 結果選擇(結果選擇碼, 常數,                          # rdreg 讀哪個暫存器也在選擇碼裡
              alu 的 out, T, N, R0, R1,
              SP, FP, HP, HL, ENV, GB, EPC, CAUSE, STATUS)

新的 SP = 新的 SP 選擇(SP 來源, SP, FP, T, R3, byte2)

新的 HP = 新的 HP(大小來源, HP, T, byte2, imm16)           # HP + 大小

要存的 FP, 要存的 ENV, 要存的 HP
        = 系統暫存器的新值選擇(暫存器動作, T, SP, R0, R1, 新的 HP)

in1, in2 = alu 輸入選擇(alu 用幾個值, T, N, byte2)         # byte2 的高 3 bit 是指令裡的 tag

alu 的 out, alu 的 overflow = alu(opcode, in1, in2)
```

## 接線表

每一條線只在它的來源那一組出現一次。K5–K11、K14、K15、C3 這些選擇碼每個號碼代表什麼，見 [cpu-codes.md](cpu-codes.md)（2026-12-14 定）。例如 `fsm` 的輸入 `run_fault` 是檢查模組的輸出，所以在 H 那一組。

### E　`cpu` 對外的埠

埠的名字和寬度是 [interfaces.md](../interfaces.md) 的「`cpu` 的埠名稱」定的，這裡只列它在 CPU 裡面接到誰。

| # | 埠 | 寬度 | 從 | 到 | 備註 |
| --- | --- | --- | --- | --- | --- |
| E1 | `clock` | 1 | 頂層（T2） | 有暫存器的六個模組 | |
| E2 | `reset` | 1 | 頂層（T6） | `fsm`、`pc`、stack unit、系統暫存器、trap 模組 | 同步、高電位有效。reset 值見 cpu-internals.md 的「一條指令裡，哪一拍改什麼」。IR 和 `R0`–`R3` 沒有規定 reset 值，不接 reset（2026-12-14 定）：它們一定是先存後用，模擬時沒存過就用會看到 X |
| E3 | `readback` | 32 | 頂層（B4） | 指令和讀取暫存器、stack unit | IR 直接存這條線。`R0`–`R3` 存的是 stack unit 換過的（V9） |
| E4 | `wait_request` | 1 | 頂層（B5） | `fsm` | |
| E5 | `vblank` | 1 | 頂層（I2） | `fsm` 的 `irq_pending` | |
| E6 | `address` | 32 | 位址選擇 | 頂層（B1）、stack unit | stack unit 拿它和 `SP − 4`、`SP − 8` 比 |
| E7 | `write_data` | 32 | 寫入資料選擇 | 頂層（B2）、stack unit | 寫的位址對到 cache 時，cache 那一格改成這個值。Claude 整理，組員 1 在 2026-12-14 確認 |
| E8 | `read_enable` | 1 | `fsm` 的 `mem_rd` | 頂層（B3） | 直接接 |
| E9 | `write_enable` | 1 | `fsm` 的 `mem_wr` | 頂層（B3）、stack unit | 直接接。stack unit 看到它是 1 就比對位址，對到的那一格改成 E7。不分是誰的寫入：寫回也會對到，但寫進去的是那一格自己的值。2026-12-14 定，原本經過 control unit（C6） |
| E10 | `irq_accepted` | 1 | `fsm` 的 `irq_ack` | 頂層（I3） | 直接接 |
| E11 | `halted` | 1 | `fsm` 的 `halted` | 頂層（I4） | 直接接 |

### F　`fsm` 的輸出

埠的定義見 [cpu-fsm.md](cpu-fsm.md) 的「和解碼器、datapath 之間的訊號」。`mem_rd`、`mem_wr`、`irq_ack`、`halted` 在上面的 E8–E11。

| # | 訊號 | 寬度 | 從 | 到 | 備註 |
| --- | --- | --- | --- | --- | --- |
| F1 | `state` | 4 | `fsm` | control unit | control unit 看現在是不是在 `TRAP`、`IRQ`，也用它分辨取指令和其他讀寫 |
| F2 | `read_need_ram`、`write_need_ram` | 各 3 | `fsm` | control unit | 這一圈還要讀、寫幾次。control unit 用它分辨這一次是 stack unit 的還是指令自己的 |
| F3 | `loop_n` | 8 | `fsm` | 位址選擇 | `enter` 這一圈寫的位址是 `FP + 16 + 4 × loop_n` |
| F4 | `ir_load` | 1 | `fsm` | 指令和讀取暫存器 | 這一拍把 E3 存進 IR。不經過 control unit：這個訊號不用再加條件（Claude 整理，組員 1 在 2026-12-14 確認） |
| F5 | `rd_data_load` | 1 | `fsm` | control unit | 這一拍讀回資料有效。放進 cache（C4）還是 `Rk`（C5）由 control unit 決定 |
| F6 | `inst_commit` | 1 | `fsm` | control unit | 整條指令做完的那一拍。control unit 把它變成 C7、C8 |
| F7 | `trap_src` | 2 | `fsm` | trap 模組 | 從哪裡進 `TRAP`。決定 cause 用哪一個、`EPC` 是 `PC` 還是 `PC + 4` |
| F8 | `iter_commit`、`iter_first`、`first_visit`、`mem_ready` | 各 1 | `fsm` | 目前沒有接 | `fsm` 自己用。`makeenv` 的做法定了之後 `iter_commit` 可能會用到 |

### K　`decode` 的輸出

`decode` 的輸入只有 IR（V3）和「指令自己的第幾次讀、第幾次寫」（C2）。K6、K7 跟著 C2 變；其他的只看 IR。

| # | 訊號 | 寬度 | 從 | 到 | 備註 |
| --- | --- | --- | --- | --- | --- |
| K1 | `inst_undefined`、`inst_halt`、`inst_trap` | 各 1 | `decode` | `fsm` | 第一個的名字定為 `inst_undefined`，和 `fsm.v` 那一頭一樣（2026-12-14）。`decode.v` 的宣告現在三個都有（2026-12-14 稍晚重寫宣告） |
| K2 | `loop_init` | 8 | `decode` | `fsm` | 第一圈之後還要幾圈。不是迴圈的指令給 0 |
| K3 | 要用幾個 | 2 | `decode` | stack unit | 0–2。執行前要在 cache 裡的值有幾個。stack unit 拿它和計數器算「要補幾次」。不接 control unit：control unit 只需要算好的次數（2026-12-14 定） |
| K4 | 指令自己每圈讀幾次、寫幾次 | 各 3 | `decode` | control unit | 各 0–4。不含補和寫回 |
| K5 | stack 動作 | 4 | `decode` | stack unit | 10 種，見 cpu-internals.md 的「stack 動作」。剩 6 個空號（2026-12-14 定寬度） |
| K6 | 位址的選擇碼 | 5 | `decode` | 位址選擇 | 這一次讀或寫的位址是哪一種算式，一種算式一個號碼。31 種（2026-12-16 `makeenv` 加了 2 種），見 cpu-internals.md「位址」的「位址的號碼」，剩 1 個空號。`decode` 不算位移：`byte2`、`imm16`（K13）、`loop_n`（F3）原樣接給位址選擇，由它照號碼算。超過 32 種要加到 6 bit。2026-12-14 定 |
| K7 | 寫入資料的選擇碼 | 4 | `decode` | 寫入資料選擇 | 這一次寫的資料從哪來。10 種：`T`、`N`、`FP`、`ENV`、`PC + 4`、`byte2`、NIL、`alloc` 的 header、`allocv` 的 header、`imm16`。剩 6 個空號（2026-12-14 定寬度） |
| K8 | 結果的選擇碼、常數 | 5 + 32 | `decode` | 結果選擇 | 上格的新值從哪來。常數是 `pushi` 這類指令要放上去的值。`rdreg` 讀哪個暫存器也在選擇碼裡：每個暫存器一個碼，`rdreg tvec` 讀到 0 也是其中一個（2026-12-14 定）。選擇碼 22 種，5 bit（2026-12-14 定寬度）：`HP` 加 tag 的三種 tag 各一個號碼（2026-12-14，組員 1 定；沒選的做法是一個號碼、tag 放在常數裡給，20 種）。號碼見 [cpu-codes.md](cpu-codes.md) |
| K9 | 下一個 `PC` 的來源 | 3 | `decode` | 下一個 PC 選擇 | 8 種：`PC + 4`、`imm16`、`brnil`、`brtrue`、`T`、`R2`、`R0`、`EPC`，剛好用滿 3 bit。進 trap、進中斷不算在內，那是 C9（2026-12-14 定寬度） |
| K10 | 暫存器動作 | 4 | `decode` | 系統暫存器、trap 模組、系統暫存器的新值選擇 | 這條指令最後一拍對系統暫存器做什麼，一個號碼。14 種：不寫；`wrreg` 的 `fp`、`hp`、`hl`、`env`、`gb`、`epc`、`cause`、`status` 各一種；`call`；`callc`；`ret`；配置指令；`iret`。剩 2 個空號。三個模組各自看號碼：系統暫存器和 trap 模組決定哪個暫存器要存，新值選擇決定 `FP`、`ENV`、`HP` 的來源。不接結果選擇：`rdreg` 讀哪一個放在 K8。`wrreg sp` 不在這裡，走 stack 動作（K5）。2026-12-14 定，原本叫「暫存器的寫入選擇」 |
| K11 | 早的檢查、晚的檢查 | 3 + 5 | `decode` | 檢查模組 | 兩個號碼，一個號碼代表一整組檢查。早的 7 種（在 `RUN` 看），晚的 20 種（在 `EXECUTE` 看），見 cpu-internals.md 的「檢查的號碼」。晚的剩 12 個空號。要的 tag 包在號碼裡，不另外給。HEAP_FULL 要比的 `HP + 大小` 不從這裡來，是 V17。2026-12-14 定，原本叫「檢查項目、要的 tag」 |
| K12 | `alu` 用幾個值 | 1 | `decode` | `alu` 輸入選擇 | 2 個：`in1` = `N`、`in2` = `T`。1 個：`in1` = `T`、`in2` = 指令裡的 tag |
| K13 | 指令的欄位：`opcode`、`byte2`、`imm16` | 8 + 8 + 16 | `decode` | `opcode` 給 `alu`；`byte2`、`imm16` 給位址選擇、寫入資料選擇、檢查模組、新的 `HP`；`imm16` 給下一個 PC 選擇；`byte2` 給 trap 模組、`alu` 輸入選擇、新的 `SP` 選擇 | 指令的 bit 31–24、23–16、15–0。中間那一欄的名字定為 `byte2`，照 `decode.v`（2026-12-14；文件原本寫 `b2`）。trap 模組用 `byte2` 當 `trap %a` 的 cause；`alu` 輸入選擇用 `byte2` 的高 3 bit 當 tag |
| K14 | 新的 `SP` 的來源 | 3 | `decode` | 新的 `SP` 選擇 | 五種：`SP + 16`、`SP + 12`、`T`、`FP + 16 + 4 × byte2`、`FP − 4 × R3 + 4`。stack 動作分不出這五種，所以另外給。剩 3 個空號（2026-12-14 定寬度） |
| K15 | 配置大小的來源 | 2 | `decode` | 新的 `HP` | n 從哪來，四種：固定 8 bytes、`imm16`、`byte2`、`T` 右移 3 位。剛好用滿；五條配置指令都算進去了（2026-12-14 定寬度） |
| K16 | （拿掉了） | — | — | — | 原本是「系統暫存器新值的來源」，`decode` 給新值選擇。2026-12-14 併進 K10 的暫存器動作，這條線不要了。編號留著不重排 |

### C　control unit 的輸出

control unit 是純組合邏輯。它的輸入是 F1、F2、F5、F6、K4、V7、H4 的 `in_trap`。

| # | 訊號 | 寬度 | 從 | 到 | 備註 |
| --- | --- | --- | --- | --- | --- |
| C1 | `rd_cnt_init`、`rd_cnt_loop`、`wr_cnt_init`、`wr_cnt_loop` | 各 3 | control unit | `fsm` | 讀 = 要補的 + 指令自己的；寫 = 要寫回的 + 指令自己的。迴圈指令的寫回只算在 `wr_cnt_init` |
| C2 | 指令自己的第幾次讀、第幾次寫 | 各 2 | control unit | `decode`；第幾次讀另外給指令和讀取暫存器 | 扣掉補和寫回之後的編號：指令自己的次數 − 剩下的次數。指令和讀取暫存器用「第幾次讀」當 `Rk` 的 k（2026-12-14 定） |
| C3 | 匯流排這一拍聽誰的 | 2 | control unit | 位址選擇、寫入資料選擇 | 三種：取指令（用 `PC`）、stack unit 的（補、寫回：位址是 `SP − 4` 或 `SP − 8`，資料是 `T` 或 `N`，哪一格看 V8）、指令自己的（照 K6、K7）。剩 1 個空號（2026-12-14 定寬度） |
| C4 | 補的載入 | 1 | control unit | stack unit | F5 是 1 而且這一次是補：讀回資料放進 cache，計數器加 1 |
| C5 | `Rk` 的載入 | 1 | control unit | 指令和讀取暫存器 | F5 是 1 而且這一次是指令自己的讀取：讀回資料放進 `Rk`。存哪一個看 C2 的「第幾次讀」，所以這裡只要 1 bit。補的那幾次 C2 沒有意義，但這條線是 0（2026-12-14 定） |
| C6 | （拿掉了） | — | — | — | 原本是「指令自己的寫入」，control unit 給 stack unit。2026-12-14 改成 stack unit 直接收 E9，這條線不要了。編號留著不重排 |
| C7 | 生效 | 1 | control unit | stack unit、系統暫存器、trap 模組 | `inst_commit` 那一拍：stack 動作、系統暫存器的寫入、`iret` 清 `in_trap` 在這一拍生效 |
| C8 | `PC` 的 `write_enable` | 1 | control unit | `pc` | 三個時機：`inst_commit`；在 `TRAP` 而且 `in_trap` 是 0；在 `IRQ` |
| C9 | 進 trap、進中斷 | 各 1 | control unit | trap 模組、下一個 PC 選擇 | 在 `TRAP`、在 `IRQ` 的那一拍。trap 模組寫 `CAUSE`、`EPC`、`in_trap`；下一個 PC 選擇改選進入點位址（Claude 整理，組員 1 在 2026-12-14 確認） |
| C10 | 第幾次寫回 | 1 | control unit | stack unit | 這一次寫回是第一次還是第二次。只有 `FLUSH_SET` 在 cache 有 2 個值時會寫回兩次（`T` 到 `SP − 4`、`N` 到 `SP − 8`），其他動作最多一次。算法和 C2 一樣：`write_need_ram` − 指令自己寫幾次 = 還剩幾次寫回。stack unit 照它決定 V8 給哪一格。這條線是「還剩幾次寫回」的 bit 1（還剩 2 次是 1、還剩 1 次是 0）；`FLUSH_SET` 的 1 寫下格、0 寫上格，先寫下格（2026-12-14，組員 1 定，見 cpu-internals.md 的「補和寫回」）。2026-12-14 加 |

### V　資料路徑上的值

| # | 訊號 | 寬度 | 從 | 到 | 備註 |
| --- | --- | --- | --- | --- | --- |
| V1 | `PC` | 32 | `pc` 的 `out` | 位址選擇、下一個 PC 選擇、寫入資料選擇、trap 模組 | 取指令的位址；`PC + 4`；frame 裡的返回位址；`EPC` |
| V2 | 新的 `PC` | 32 | 下一個 PC 選擇 | `pc` 的 `write_data` | |
| V3 | IR | 32 | 指令和讀取暫存器 | `decode` 的 `inst` | |
| V4 | `R0`–`R3` | 各 32 | 指令和讀取暫存器 | 位址選擇（`R0`）、結果選擇（`R0`、`R1`）、下一個 PC 選擇（`R0`、`R2`）、系統暫存器的新值選擇（`R0`、`R1`）、檢查模組（`R0`、`R1`）、新的 `SP` 選擇（`R3`） | `R3` 只有 `ret` 算新的 `SP` 時用 |
| V5 | `SP` | 32 | stack unit | 位址選擇、結果選擇、系統暫存器的新值選擇、新的 `SP` 選擇 | 結果選擇：`rdreg sp`。系統暫存器的新值選擇：`call` 的 `FP` ← `SP`、`callc` 的 `FP` ← `SP − 4` |
| V6 | 上格 `T`、下格 `N` | 各 32 | stack unit | `alu` 輸入選擇、位址選擇、寫入資料選擇、結果選擇、檢查模組；`T` 另外給下一個 PC 選擇、系統暫存器、系統暫存器的新值選擇、trap 模組、新的 `SP` 選擇、新的 `HP` | `T` 是 `wrreg` 寫進去的值：`HL`、`GB` 直接在系統暫存器存 `T`；`FP`、`ENV`、`HP` 經過系統暫存器的新值選擇；trap 模組的三個自己存。新的 `SP` 選擇用 `T` 當 `wrreg sp` 的新值；新的 `HP` 用 `T` 算 `allocv` 的大小 |
| V7 | 要補幾次、要寫回幾次 | 各 2 | stack unit | control unit | 各 0–2。control unit 用它們算 C1。計數器（cache 裡有幾個值）不接出來：CPU 裡沒有別的模組要用（2026-12-14 定）。testbench 印 trace 要看計數器，怎麼看由組員 1 定 |
| V8 | 補、寫回的是哪一格 | 1 | stack unit | 位址選擇、寫入資料選擇 | 補和寫回用，上格還是下格。`bus_select` 選到 stack unit 時，位址選擇照它輸出 `SP − 4`（上格）或 `SP − 8`（下格），寫入資料選擇照它輸出 `T` 或 `N`。補的時候 stack unit 看計數器決定哪一格，寫回的時候看 stack 動作、計數器和 C10。0 是上格（`T`、`SP − 4`），1 是下格（`N`、`SP − 8`）（2026-12-14，組員 1 定）。同日改：原本是 stack unit 算好位址和資料給出來（32 + 32 bit） |
| V9 | 換過的讀回資料 | 32 | stack unit | 指令和讀取暫存器 | 讀的位址對到 cache 時是 cache 的值，否則就是 E3 |
| V10 | `FP`、`HP`、`HL`、`ENV`、`GB` | 各 32 | 系統暫存器 | 位址選擇（`FP`、`HP`、`GB`、`ENV`）、寫入資料選擇（`FP`、`ENV`）、結果選擇（五個都要）、檢查模組（`FP`、`HL`、`ENV`）、新的 `SP` 選擇（`FP`）、新的 `HP`（`HP`） | |
| V11 | `EPC`、`CAUSE`、`STATUS` | 各 32 | trap 模組 | 結果選擇；`EPC` 另外給下一個 PC 選擇 | `STATUS` 只有 bit 1（`in_trap`）和 bit 0（IE），其他是 0 |
| V12 | 進入點位址 | 32 | trap 模組 | 下一個 PC 選擇 | 4 × cause |
| V13 | `alu` 的 `in1`、`in2` | 各 32 | `alu` 輸入選擇 | `alu` | |
| V14 | `alu` 的 `out` | 32 | `alu` | 結果選擇 | |
| V15 | 值 | 32 | 結果選擇 | stack unit | 最後一拍寫進上格的值。下格的新值只有舊的 `T`，在 stack unit 裡面，不用線 |
| V16 | 新的 `SP` | 32 | 新的 `SP` 選擇 | stack unit | stack 動作是 `FLUSH_SET`、`POP_FLUSH_SET`、`SET1` 時，最後一拍寫進 `SP`。其他動作的 `SP` 由 stack unit 自己加減 |
| V17 | 新的 `HP` | 32 | 新的 `HP` | 系統暫存器的新值選擇、檢查模組 | `HP + 大小`。檢查模組拿它和 `HL` 比（HEAP_FULL）；配置指令的最後一拍，系統暫存器的新值選擇把它選成要存進 `HP` 的值。`allocv` 的值要等 `T` 補進來才對，所以它的 HEAP_FULL 在 `EXECUTE` 看 |
| V18 | 要存的 `FP`、`ENV`、`HP` | 各 32 | 系統暫存器的新值選擇 | 系統暫存器 | 最後一拍存進這三個暫存器的值，來源照 K10 的暫存器動作選。存不存由系統暫存器照 K10 和 C7 決定。2026-12-14 加 |

### H　檢查和 trap

| # | 訊號 | 寬度 | 從 | 到 | 備註 |
| --- | --- | --- | --- | --- | --- |
| H1 | `run_fault`、`exec_fault` | 各 1 | 檢查模組 | `fsm` | 早的一組在 `RUN` 看，晚的一組在 `EXECUTE` 看 |
| H2 | 早的 cause、晚的 cause | 各 8 | 檢查模組 | trap 模組 | `trap_src` 是 1 用早的，是 3 用晚的。8 bit 是照規格檔的 cause 欄位；`trap %a` 的 `byte2` 也是 8 bit，trap 模組裡幾個來源一樣寬。檢查模組實際最大給到 8，高 4 bit 是 0（2026-12-14 定寬度） |
| H3 | `alu` 的 `overflow` | 1 | `alu` | 檢查模組 | K11 說這條指令要檢查 OVERFLOW 時，它是 1 就是 OVERFLOW。cause 的 2 由檢查模組自己給，和其他 cause 的數字放在同一個地方（2026-12-14 定）。`alu.v` 這個埠原本叫 `trap`，另外有一個 8 bit 的 `cause`；組員 1 在 2026-12-14 下午把 `trap` 改名成 `overflow`、拿掉 `cause`，`alu` 現在只報溢位，UNIMPL 留給 `decode` |
| H4 | `ie`、`in_trap` | 各 1 | trap 模組 | `fsm`；`in_trap` 另外給 control unit | `STATUS` 的 bit 0、bit 1。control unit 用 `in_trap` 決定在 `TRAP` 那一拍寫不寫 `PC`（Claude 整理，組員 1 在 2026-12-14 確認） |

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
| `alu` | `overflow` | output | 1 | H3。原本叫 `trap`；另外那個 `cause` 輸出組員 1 在 2026-12-14 拿掉了 |
| `decode`（只有宣告） | `inst` | input | 32 | V3 |
| `decode`（只有宣告） | `inst_nth_rd`、`inst_nth_wr` | input | 各 2 | C2 |
| `decode`（只有宣告） | `opcode`、`byte2`、`imm16` | output | 8 + 8 + 16 | K13 |
| `decode`（只有宣告） | `inst_undefined` | output | 1 | K1。原本叫 `trap`，組員 1 在 2026-12-14 改了 |
| `decode`（只有宣告） | K1 的另外兩個、K2–K12、K14、K15 的 18 個輸出 | output | 照名字表 | 埠名就是線名，見「名字表」 |

`fsm` 和 `pc` 另外有 `clock`、`reset`（E1、E2）。`decode` 的宣告在 2026-12-14 稍晚重寫：組員 1 清掉原本寫到一半的內容，要 Claude 照接線表和名字表寫宣告。現在是 3 個輸入、22 個輸出，接線表裡 `decode` 的線都有了；原本那個沒有人接的 8 bit `cause` 輸出沒有留。裡面的內容由組員 1 自己寫。

## 名字表

取法是「一條線一個名字」（2026-12-14，組員 1 定）：接線表的每一條線取一個名字，線兩頭的新模組都用這個名字當埠名，`cpu.v` 裡的線也叫這個名字。已經寫好的 `fsm`、`pc`、`alu` 和 `decode` 原有的埠不改，它們的埠名和線名不一樣的地方寫在備註。

- 訊號的名字都填了，共 94 個（2026-12-14）。34 個是程式裡已經有的名字（`cpu.v`、`fsm.v`、`decode.v` 的埠）。18 個是暫存器的值，備註寫「文件寫 …」：16 個照文件現有的寫法改成小寫，上格和下格另外取名 `tos`、`nos`。其餘 42 個是組員 1 取的：K 組 15 個、C 組 10 個、V 組 15 個、H 組 3 個；其中 16 個同日又改了名，新的名字是 Claude 提、組員 1 同意的（K7、K8 的兩個、K12、K15、C4、C5、C7、C8、V7 的「要補幾次」、V8、V9、V15 和 V18 的三個），備註有寫原本的名字和改的理由。文件和說明文字裡還是寫大寫的 `SP`、`T`、`N`，只有 Verilog 的線名和埠名用這張表的名字。
- 組員 1 給的時候打了問號的兩個（V9、V15）已經改名（2026-12-14），現在沒有標「可能再改」的。模組的名稱組員 1 也取了，在下面的「模組」表。
- 接線表裡一列有好幾個訊號的，這裡拆開，一個訊號一列。F8、C6、K16 沒有線，不列。
- 填完之後，每個模組的埠就是接線表裡「從」或「到」有它的那些線，可以照使用規則 10 抄成模組宣告。`makeenv` 之後會讓寫入資料選擇、新的 `SP` 選擇多接線，那幾個埠到時候由組員 1 自己加。

### 訊號

| # | 訊號 | 寬度 | 名字 | 備註 |
| --- | --- | --- | --- | --- |
| E1 | 時脈 | 1 | `clock` | `cpu.v` |
| E2 | reset | 1 | `reset` | `cpu.v` |
| E3 | 讀回資料 | 32 | `readback` | `cpu.v` |
| E4 | 等待 | 1 | `wait_request` | `cpu.v`、`fsm.v` |
| E5 | vblank | 1 | `vblank` | `cpu.v`。`fsm` 那一頭的埠叫 `irq_pending` |
| E6 | 位址 | 32 | `address` | `cpu.v` |
| E7 | 寫入資料 | 32 | `write_data` | `cpu.v` |
| E8 | 讀取 | 1 | `read_enable` | `cpu.v`。`fsm` 那一頭的埠叫 `mem_rd` |
| E9 | 寫入 | 1 | `write_enable` | `cpu.v`。`fsm` 那一頭的埠叫 `mem_wr` |
| E10 | 已接受中斷 | 1 | `irq_accepted` | `cpu.v`。`fsm` 那一頭的埠叫 `irq_ack` |
| E11 | 已停機 | 1 | `halted` | `cpu.v`、`fsm.v` |
| F1 | state | 4 | `state` | `fsm.v` |
| F2 | 這一圈還要讀幾次 | 3 | `read_need_ram` | `fsm.v` |
| F2 | 這一圈還要寫幾次 | 3 | `write_need_ram` | `fsm.v` |
| F3 | 還剩幾圈 | 8 | `loop_n` | `fsm.v` |
| F4 | IR 的載入 | 1 | `ir_load` | `fsm.v` |
| F5 | 讀回資料有效 | 1 | `rd_data_load` | `fsm.v` |
| F6 | 整條指令做完 | 1 | `inst_commit` | `fsm.v` |
| F7 | 從哪裡進 `TRAP` | 2 | `trap_src` | `fsm.v` |
| K1 | 不認得的指令 | 1 | `inst_undefined` | `fsm.v` |
| K1 | `halt` 指令 | 1 | `inst_halt` | `fsm.v` |
| K1 | `trap` 指令 | 1 | `inst_trap` | `fsm.v` |
| K2 | 還要幾圈 | 8 | `loop_init` | `fsm.v` |
| K3 | 要用幾個 | 2 | `required_stack_cache_count` | 組員 1 取的（2026-12-14） |
| K4 | 指令自己每圈讀幾次 | 3 | `inst_rd_per_loop` | 組員 1 取的（2026-12-14） |
| K4 | 指令自己每圈寫幾次 | 3 | `inst_wr_per_loop` | 組員 1 取的（2026-12-14） |
| K5 | stack 動作 | 4 | `stack_op` | 組員 1 取的（2026-12-14） |
| K6 | 位址的選擇碼 | 5 | `address_select` | 組員 1 取的（2026-12-14） |
| K7 | 寫入資料的選擇碼 | 4 | `write_data_select` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `write_to`、`write_from`，後一個同日改掉：選擇碼都叫 `_select`，`write_data_selector` 的選擇碼就是 `write_data_select`。它選的是資料的來源 |
| K8 | 結果的選擇碼 | 5 | `result_select` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `result_from`，同日改掉，理由同上 |
| K8 | 常數 | 32 | `result_const` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `const_to_stack`、`imm`，後一個同日改掉：和 `imm16` 只差字尾，在 `cpu.v` 接錯時只有寬度的 warning。`imm16` 是指令的低 16 bit 原樣，`result_const` 是 `decode` 處理過、要放上 stack 的 32 bit 值 |
| K9 | 下一個 `PC` 的來源 | 3 | `pc_select` | 組員 1 取的（2026-12-14） |
| K10 | 暫存器動作 | 4 | `sysreg_op` | 組員 1 取的（2026-12-14）。原本取 `reg_op`，同日改掉：這裡的暫存器是系統暫存器，不是 `r0`–`r3` |
| K11 | 早的檢查 | 3 | `run_check` | 組員 1 取的（2026-12-14）。和 `run_fault` 是一對 |
| K11 | 晚的檢查 | 5 | `exec_check` | 組員 1 取的（2026-12-14）。和 `exec_fault` 是一對 |
| K12 | `alu` 用幾個值 | 1 | `alu_two_args` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `alu_arg_count`，同日改掉：只有 1 bit，放不下「2」，看名字也不知道 0 和 1 各代表幾個。1 是用兩個值（`in1` = `nos`、`in2` = `tos`），0 是用一個（`in1` = `tos`、`in2` = 指令裡的 tag） |
| K13 | 指令的 bit 31–24 | 8 | `opcode` | `decode.v`、`alu.v` |
| K13 | 指令的 bit 23–16 | 8 | `byte2` | `decode.v`。2026-12-14 定名 |
| K13 | 指令的 bit 15–0 | 16 | `imm16` | `decode.v` |
| K14 | 新的 `SP` 的來源 | 3 | `new_sp_select` | 組員 1 取的（2026-12-14） |
| K15 | 配置大小的來源 | 2 | `alloc_size_select` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `hp_size_select`，同日改掉：讀起來像「`HP` 的大小」，它選的是配置大小的來源 |
| C1 | 第一圈讀幾次 | 3 | `rd_cnt_init` | `fsm.v` |
| C1 | 之後每圈讀幾次 | 3 | `rd_cnt_loop` | `fsm.v` |
| C1 | 第一圈寫幾次 | 3 | `wr_cnt_init` | `fsm.v` |
| C1 | 之後每圈寫幾次 | 3 | `wr_cnt_loop` | `fsm.v` |
| C2 | 指令自己的第幾次讀 | 2 | `inst_nth_rd` | 組員 1 取的（2026-12-14）。也是 `Rk` 的 k |
| C2 | 指令自己的第幾次寫 | 2 | `inst_nth_wr` | 組員 1 取的（2026-12-14） |
| C3 | 匯流排這一拍聽誰的 | 2 | `bus_select` | 組員 1 取的（2026-12-14） |
| C4 | 補的載入 | 1 | `stack_cache_load` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `stack_load`、`stack_putback`、`stack_cache_readback`，最後一個同日改掉：`readback` 在 `cpu.v` 是 32 bit 的讀回資料，這條是 1 bit 的載入線，字尾照 `ir_load`、`rd_data_load` 用 `_load`。這一拍把讀回資料補進 cache。和 `reg_load` 是一對，control unit 把 `rd_data_load` 分成這兩條 |
| C5 | `Rk` 的載入 | 1 | `reg_load` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `reg_nth_load`、`reg_readback`，後一個同日改掉，理由和 `stack_cache_load` 一樣。存哪一個看 `inst_nth_rd` |
| C7 | 生效 | 1 | `commit` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `activated`，同日改掉：看不出是什麼生效，也像一個持續的狀態，但它只有一拍。值和 `inst_commit` 一樣，是 control unit 轉出來的另一條線 |
| C8 | `PC` 的寫入 | 1 | `pc_write_enable` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `pc_write`，同日改掉：它是 enable，不是資料。`pc` 那一頭的埠叫 `write_enable`，和 E9 同名，所以線的名字前面加 `pc_` |
| C9 | 進 trap | 1 | `goto_trap` | 組員 1 取的（2026-12-14） |
| C9 | 進中斷 | 1 | `goto_irq` | 組員 1 取的（2026-12-14） |
| C10 | 第幾次寫回 | 1 | `nth_writeback` | 組員 1 取的（2026-12-14） |
| V1 | `PC` | 32 | `pc` | 文件寫 `PC`，線名用小寫（2026-12-14 定）。`pc` 那一頭的埠叫 `out`。線名和模組名一樣，實例的名字不能也叫 `pc` |
| V2 | 新的 `PC` | 32 | `new_pc` | 組員 1 取的（2026-12-14）。`pc` 那一頭的埠叫 `write_data` |
| V3 | IR | 32 | `ir` | 文件寫 IR，線名用小寫（2026-12-14 定）。`decode` 那一頭的埠叫 `inst` |
| V4 | `R0` | 32 | `r0` | 文件寫 `R0`，線名用小寫（2026-12-14 定） |
| V4 | `R1` | 32 | `r1` | 文件寫 `R1`，線名用小寫（2026-12-14 定） |
| V4 | `R2` | 32 | `r2` | 文件寫 `R2`，線名用小寫（2026-12-14 定） |
| V4 | `R3` | 32 | `r3` | 文件寫 `R3`，線名用小寫（2026-12-14 定） |
| V5 | `SP` | 32 | `sp` | 文件寫 `SP`，線名用小寫（2026-12-14 定） |
| V6 | 上格 | 32 | `tos` | 文件寫 `T`。線名是組員 1 取的（2026-12-14）：`t` 只有一個字母，搜尋時很難找 |
| V6 | 下格 | 32 | `nos` | 文件寫 `N`。線名是組員 1 取的（2026-12-14），理由同上 |
| V7 | 要補幾次 | 2 | `stack_cache_refill_count` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `stack_cache_readback_count`，同日改掉：`readback` 留給 32 bit 的讀回資料，「補」叫 refill。和 `stack_cache_writeback_count` 是一對 |
| V7 | 要寫回幾次 | 2 | `stack_cache_writeback_count` | 組員 1 取的（2026-12-14） |
| V8 | 補、寫回的是哪一格 | 1 | `stack_cache_slot` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `stack_cache_select`，同日改掉：`bus_select` 有一個選項就是 stack unit，原本的名字容易讀成「匯流排選到 stack cache」。0 是上格（`tos`），1 是下格（`nos`） |
| V9 | 換過的讀回資料 | 32 | `forwarded_readback` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `swapped_readback_data`（組員 1 給的時候打了問號），同日改掉：「swapped」會被讀成位元組對調。讀的位址對到 cache 時是 cache 的值，否則是 `readback` |
| V10 | `FP` | 32 | `fp` | 文件寫 `FP`，線名用小寫（2026-12-14 定） |
| V10 | `HP` | 32 | `hp` | 文件寫 `HP`，線名用小寫（2026-12-14 定） |
| V10 | `HL` | 32 | `hl` | 文件寫 `HL`，線名用小寫（2026-12-14 定） |
| V10 | `ENV` | 32 | `env` | 文件寫 `ENV`，線名用小寫（2026-12-14 定） |
| V10 | `GB` | 32 | `gb` | 文件寫 `GB`，線名用小寫（2026-12-14 定） |
| V11 | `EPC` | 32 | `epc` | 文件寫 `EPC`，線名用小寫（2026-12-14 定） |
| V11 | `CAUSE` | 32 | `cause` | 文件寫 `CAUSE`，線名用小寫（2026-12-14 定）。`decode` 原本有一個沒有接的 `cause` 埠，不是這條線；2026-12-14 稍晚重寫宣告時沒有留 |
| V11 | `STATUS` | 32 | `status` | 文件寫 `STATUS`，線名用小寫（2026-12-14 定） |
| V12 | 進入點位址 | 32 | `trap_entrypoint` | 組員 1 取的（2026-12-14） |
| V13 | `alu` 的第一個輸入 | 32 | `alu_in1` | 組員 1 取的（2026-12-14）。`alu` 那一頭的埠叫 `in1` |
| V13 | `alu` 的第二個輸入 | 32 | `alu_in2` | 組員 1 取的（2026-12-14）。`alu` 那一頭的埠叫 `in2` |
| V14 | `alu` 的輸出 | 32 | `alu_out` | 組員 1 取的（2026-12-14）。`alu` 那一頭的埠叫 `out` |
| V15 | 值（寫進上格的） | 32 | `new_tos` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `write_to_stack_tos`（組員 1 給的時候打了問號），同日改掉：它是 32 bit 的值，不是動作。和 `new_sp` 是一對，都是最後一拍 stack unit 可能存進去的值 |
| V16 | 新的 `SP` | 32 | `new_sp` | 組員 1 取的（2026-12-14）。32 bit 的值；選擇碼是 `new_sp_select` |
| V17 | 新的 `HP` | 32 | `new_hp` | 組員 1 取的（2026-12-14）。`HP + 大小`，不一定會存 |
| V18 | 要存的 `FP` | 32 | `fp_write_data` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `save_fp_select`，同日改掉：它是 32 bit 的值，`_select` 留給選擇碼。和 `pc.v`、`cpu.v` 的 `write_data` 同一個說法 |
| V18 | 要存的 `ENV` | 32 | `env_write_data` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `save_env_select`，理由同上 |
| V18 | 要存的 `HP` | 32 | `hp_write_data` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `save_hp_select`，理由同上。可能是 `new_hp`，也可能是 `wrreg hp` 的 `tos` |
| H1 | 早的錯誤 | 1 | `run_fault` | `fsm.v` |
| H1 | 晚的錯誤 | 1 | `exec_fault` | `fsm.v` |
| H2 | 早的 cause | 8 | `run_cause` | 組員 1 取的（2026-12-14）。和 `run_fault`、`run_check` 是一組 |
| H2 | 晚的 cause | 8 | `exec_cause` | 組員 1 取的（2026-12-14）。和 `exec_fault`、`exec_check` 是一組 |
| H3 | `alu` 的溢位 | 1 | `alu_overflow` | 組員 1 取的（2026-12-14）。`alu` 那一頭的埠叫 `overflow`。檢查模組只在 `exec_check` 說要看溢位時才看它 |
| H4 | IE | 1 | `ie` | `fsm.v` |
| H4 | 在 trap 裡 | 1 | `in_trap` | `fsm.v` |

### 模組

模組名稱也是檔名：`rtl/cpu/<名稱>.v`。

| 模組 | 名稱 | 備註 |
| --- | --- | --- |
| `cpu` | `cpu` | `rtl/cpu/cpu.v`，只有宣告 |
| `fsm` | `fsm` | 已寫好 |
| `pc` | `pc` | 已寫好 |
| `alu` | `alu` | 已寫好 |
| `decode` | `decode` | 只有宣告。原本寫到一半、宣告由組員 1 自己補；2026-12-14 稍晚組員 1 清掉內容，要 Claude 照接線表重寫宣告 |
| control unit | `control_unit` | 組員 1 取的（2026-12-14） |
| stack unit | `stack_unit` | 組員 1 取的（2026-12-14） |
| 指令和讀取暫存器 | `ir_and_reg` | 組員 1 取的（2026-12-14） |
| 系統暫存器 | `sysreg` | 組員 1 取的（2026-12-14）。線 `sysreg_op` 是給它的動作碼 |
| trap 模組 | `trap_unit` | Claude 提的，組員 1 同意（2026-12-14）。原本取 `trap`，同日改掉：`trap` 已經是指令、state 和好幾條線（`inst_trap`、`in_trap`、`goto_trap`、`trap_src`）用的字，搜尋時很難只找到模組。和 `stack_unit`、`control_unit` 同一種取法 |
| 檢查模組 | `runtime_check` | 組員 1 取的（2026-12-14）。原本取 `decode_check`，同日改掉：它檢查的是執行時的錯誤，和 `decode` 無關 |
| 位址選擇 | `address_selector` | 組員 1 取的（2026-12-14）。線 `address_select` 是給它的選擇碼 |
| 寫入資料選擇 | `write_data_selector` | 組員 1 取的（2026-12-14）。線 `write_data_select` 是給它的選擇碼 |
| 下一個 PC 選擇 | `pc_selector` | 組員 1 取的（2026-12-14）。線 `pc_select` 是給它的選擇碼 |
| 結果選擇 | `result_selector` | 組員 1 取的（2026-12-14）。線 `result_select` 是給它的選擇碼 |
| `alu` 輸入選擇 | `alu_input_selector` | 組員 1 取的（2026-12-14） |
| 新的 `SP` 選擇 | `new_sp_selector` | 組員 1 取的（2026-12-14）。線 `new_sp_select` 是給它的選擇碼 |
| 新的 `HP` | `new_hp_calculator` | 組員 1 取的（2026-12-14） |
| 系統暫存器的新值選擇 | `sysreg_new_data_selector` | 組員 1 取的（2026-12-14） |

## 各模組的埠

還沒寫的 14 個模組，每個模組有哪些埠。這一節是照接線表和名字表列出來的，不是新的決定：一個模組的輸入是接線表裡「到」有它的線，輸出是「從」是它的線，埠名就是線名，寬度照名字表。和接線表不一致時以接線表為準。

- 這是給組員 1 核對用的，也是照使用規則 10 抄成模組宣告的依據。14 個模組的宣告已經照這一節寫在 `rtl/cpu/<名稱>.v`（2026-12-14，Claude 照表抄的，只有宣告、裡面沒有內容；組員 1 原本說先不要寫，同日稍晚要 Claude 開始寫）。組員 1 開始寫內容之後，那個檔案由組員 1 自己改。
- 有暫存器的模組另外有 `clock`；`reset` 只接有規定 reset 值的（E2）。`ir_and_reg` 有 `clock`、沒有 `reset`。
- `makeenv` 的做法定了（2026-12-16）：`write_data_selector` 要多一個輸入 `r0`（V4），這裡的埠表還沒有加；`new_sp_selector` 的新算式只用到已經接的 `sp`、`byte2`，不用多接線。
- stack unit 的計數器沒有接出來。testbench 要看它的話怎麼看，由組員 1 定；要多一個輸出的話這張表要加。
- 已經寫好的 `fsm`、`pc`、`alu` 和只有宣告的 `decode` 不在這裡，見「已經寫好的模組的埠」。

### `control_unit`（control unit）

| 埠 | 方向 | 寬度 | 編號 |
| --- | --- | --- | --- |
| `state` | input | 4 | F1 |
| `read_need_ram` | input | 3 | F2 |
| `write_need_ram` | input | 3 | F2 |
| `rd_data_load` | input | 1 | F5 |
| `inst_commit` | input | 1 | F6 |
| `inst_rd_per_loop` | input | 3 | K4 |
| `inst_wr_per_loop` | input | 3 | K4 |
| `stack_cache_refill_count` | input | 2 | V7 |
| `stack_cache_writeback_count` | input | 2 | V7 |
| `in_trap` | input | 1 | H4 |
| `rd_cnt_init` | output | 3 | C1 |
| `rd_cnt_loop` | output | 3 | C1 |
| `wr_cnt_init` | output | 3 | C1 |
| `wr_cnt_loop` | output | 3 | C1 |
| `inst_nth_rd` | output | 2 | C2 |
| `inst_nth_wr` | output | 2 | C2 |
| `bus_select` | output | 2 | C3 |
| `stack_cache_load` | output | 1 | C4 |
| `reg_load` | output | 1 | C5 |
| `commit` | output | 1 | C7 |
| `pc_write_enable` | output | 1 | C8 |
| `goto_trap` | output | 1 | C9 |
| `goto_irq` | output | 1 | C9 |
| `nth_writeback` | output | 1 | C10 |

### `stack_unit`（stack unit）

| 埠 | 方向 | 寬度 | 編號 |
| --- | --- | --- | --- |
| `clock` | input | 1 | E1 |
| `reset` | input | 1 | E2 |
| `required_stack_cache_count` | input | 2 | K3 |
| `stack_op` | input | 4 | K5 |
| `new_tos` | input | 32 | V15 |
| `new_sp` | input | 32 | V16 |
| `stack_cache_load` | input | 1 | C4 |
| `nth_writeback` | input | 1 | C10 |
| `commit` | input | 1 | C7 |
| `readback` | input | 32 | E3 |
| `address` | input | 32 | E6 |
| `write_data` | input | 32 | E7 |
| `write_enable` | input | 1 | E9 |
| `sp` | output | 32 | V5 |
| `tos` | output | 32 | V6 |
| `nos` | output | 32 | V6 |
| `stack_cache_refill_count` | output | 2 | V7 |
| `stack_cache_writeback_count` | output | 2 | V7 |
| `stack_cache_slot` | output | 1 | V8 |
| `forwarded_readback` | output | 32 | V9 |

### `ir_and_reg`（指令和讀取暫存器）

| 埠 | 方向 | 寬度 | 編號 |
| --- | --- | --- | --- |
| `clock` | input | 1 | E1 |
| `readback` | input | 32 | E3 |
| `ir_load` | input | 1 | F4 |
| `forwarded_readback` | input | 32 | V9 |
| `reg_load` | input | 1 | C5 |
| `inst_nth_rd` | input | 2 | C2 |
| `ir` | output | 32 | V3 |
| `r0` | output | 32 | V4 |
| `r1` | output | 32 | V4 |
| `r2` | output | 32 | V4 |
| `r3` | output | 32 | V4 |

### `sysreg`（系統暫存器）

| 埠 | 方向 | 寬度 | 編號 |
| --- | --- | --- | --- |
| `clock` | input | 1 | E1 |
| `reset` | input | 1 | E2 |
| `sysreg_op` | input | 4 | K10 |
| `commit` | input | 1 | C7 |
| `fp_write_data` | input | 32 | V18 |
| `env_write_data` | input | 32 | V18 |
| `hp_write_data` | input | 32 | V18 |
| `tos` | input | 32 | V6 |
| `fp` | output | 32 | V10 |
| `hp` | output | 32 | V10 |
| `hl` | output | 32 | V10 |
| `env` | output | 32 | V10 |
| `gb` | output | 32 | V10 |

### `trap_unit`（trap 模組）

| 埠 | 方向 | 寬度 | 編號 |
| --- | --- | --- | --- |
| `clock` | input | 1 | E1 |
| `reset` | input | 1 | E2 |
| `sysreg_op` | input | 4 | K10 |
| `commit` | input | 1 | C7 |
| `goto_trap` | input | 1 | C9 |
| `goto_irq` | input | 1 | C9 |
| `trap_src` | input | 2 | F7 |
| `pc` | input | 32 | V1 |
| `tos` | input | 32 | V6 |
| `byte2` | input | 8 | K13 |
| `run_cause` | input | 8 | H2 |
| `exec_cause` | input | 8 | H2 |
| `epc` | output | 32 | V11 |
| `cause` | output | 32 | V11 |
| `status` | output | 32 | V11 |
| `ie` | output | 1 | H4 |
| `in_trap` | output | 1 | H4 |
| `trap_entrypoint` | output | 32 | V12 |

### `runtime_check`（檢查模組）

| 埠 | 方向 | 寬度 | 編號 |
| --- | --- | --- | --- |
| `run_check` | input | 3 | K11 |
| `exec_check` | input | 5 | K11 |
| `byte2` | input | 8 | K13 |
| `imm16` | input | 16 | K13 |
| `tos` | input | 32 | V6 |
| `nos` | input | 32 | V6 |
| `r0` | input | 32 | V4 |
| `r1` | input | 32 | V4 |
| `fp` | input | 32 | V10 |
| `hl` | input | 32 | V10 |
| `env` | input | 32 | V10 |
| `new_hp` | input | 32 | V17 |
| `alu_overflow` | input | 1 | H3 |
| `run_fault` | output | 1 | H1 |
| `exec_fault` | output | 1 | H1 |
| `run_cause` | output | 8 | H2 |
| `exec_cause` | output | 8 | H2 |

### `address_selector`（位址選擇）

| 埠 | 方向 | 寬度 | 編號 |
| --- | --- | --- | --- |
| `address_select` | input | 5 | K6 |
| `bus_select` | input | 2 | C3 |
| `stack_cache_slot` | input | 1 | V8 |
| `pc` | input | 32 | V1 |
| `sp` | input | 32 | V5 |
| `fp` | input | 32 | V10 |
| `hp` | input | 32 | V10 |
| `gb` | input | 32 | V10 |
| `env` | input | 32 | V10 |
| `tos` | input | 32 | V6 |
| `nos` | input | 32 | V6 |
| `r0` | input | 32 | V4 |
| `loop_n` | input | 8 | F3 |
| `byte2` | input | 8 | K13 |
| `imm16` | input | 16 | K13 |
| `address` | output | 32 | E6 |

### `write_data_selector`（寫入資料選擇）

| 埠 | 方向 | 寬度 | 編號 |
| --- | --- | --- | --- |
| `write_data_select` | input | 4 | K7 |
| `bus_select` | input | 2 | C3 |
| `stack_cache_slot` | input | 1 | V8 |
| `tos` | input | 32 | V6 |
| `nos` | input | 32 | V6 |
| `fp` | input | 32 | V10 |
| `env` | input | 32 | V10 |
| `pc` | input | 32 | V1 |
| `byte2` | input | 8 | K13 |
| `imm16` | input | 16 | K13 |
| `write_data` | output | 32 | E7 |

### `pc_selector`（下一個 PC 選擇）

| 埠 | 方向 | 寬度 | 編號 |
| --- | --- | --- | --- |
| `pc_select` | input | 3 | K9 |
| `goto_trap` | input | 1 | C9 |
| `goto_irq` | input | 1 | C9 |
| `pc` | input | 32 | V1 |
| `imm16` | input | 16 | K13 |
| `tos` | input | 32 | V6 |
| `r0` | input | 32 | V4 |
| `r2` | input | 32 | V4 |
| `epc` | input | 32 | V11 |
| `trap_entrypoint` | input | 32 | V12 |
| `new_pc` | output | 32 | V2 |

### `result_selector`（結果選擇）

| 埠 | 方向 | 寬度 | 編號 |
| --- | --- | --- | --- |
| `result_select` | input | 5 | K8 |
| `result_const` | input | 32 | K8 |
| `alu_out` | input | 32 | V14 |
| `tos` | input | 32 | V6 |
| `nos` | input | 32 | V6 |
| `r0` | input | 32 | V4 |
| `r1` | input | 32 | V4 |
| `sp` | input | 32 | V5 |
| `fp` | input | 32 | V10 |
| `hp` | input | 32 | V10 |
| `hl` | input | 32 | V10 |
| `env` | input | 32 | V10 |
| `gb` | input | 32 | V10 |
| `epc` | input | 32 | V11 |
| `cause` | input | 32 | V11 |
| `status` | input | 32 | V11 |
| `new_tos` | output | 32 | V15 |

### `alu_input_selector`（alu 輸入選擇）

| 埠 | 方向 | 寬度 | 編號 |
| --- | --- | --- | --- |
| `alu_two_args` | input | 1 | K12 |
| `tos` | input | 32 | V6 |
| `nos` | input | 32 | V6 |
| `byte2` | input | 8 | K13 |
| `alu_in1` | output | 32 | V13 |
| `alu_in2` | output | 32 | V13 |

### `new_sp_selector`（新的 SP 選擇）

| 埠 | 方向 | 寬度 | 編號 |
| --- | --- | --- | --- |
| `new_sp_select` | input | 3 | K14 |
| `sp` | input | 32 | V5 |
| `fp` | input | 32 | V10 |
| `tos` | input | 32 | V6 |
| `r3` | input | 32 | V4 |
| `byte2` | input | 8 | K13 |
| `new_sp` | output | 32 | V16 |

### `new_hp_calculator`（新的 HP）

| 埠 | 方向 | 寬度 | 編號 |
| --- | --- | --- | --- |
| `alloc_size_select` | input | 2 | K15 |
| `hp` | input | 32 | V10 |
| `tos` | input | 32 | V6 |
| `byte2` | input | 8 | K13 |
| `imm16` | input | 16 | K13 |
| `new_hp` | output | 32 | V17 |

### `sysreg_new_data_selector`（系統暫存器的新值選擇）

| 埠 | 方向 | 寬度 | 編號 |
| --- | --- | --- | --- |
| `sysreg_op` | input | 4 | K10 |
| `tos` | input | 32 | V6 |
| `sp` | input | 32 | V5 |
| `r0` | input | 32 | V4 |
| `r1` | input | 32 | V4 |
| `new_hp` | input | 32 | V17 |
| `fp_write_data` | output | 32 | V18 |
| `env_write_data` | output | 32 | V18 |
| `hp_write_data` | output | 32 | V18 |

## 會不會繞成一圈

純組合邏輯的模組互相接的時候，要確定訊號不會從一個模組的輸出繞回自己的輸入。下面三處在模組的層次看起來是一圈，照這份接線表看訊號並沒有繞回來。這是照文件檢查的，沒有合成過；實際寫的時候要讓這幾個前提成立。

- **`decode` 和 control unit 互相接**（K4 往上，C2 往下）。前提：K4 只看 IR，不看 C2。這樣順序是 IR → K4 → C2 → K6、K7，走到 K6、K7 就結束了。K3 也只看 IR：它經過 stack unit 變成 V7 再到 control unit，一樣不會繞回來。
- **stack unit 和位址選擇、寫入資料選擇互相接**（V8 過去，E6、E7 回來）。前提：V8 只看計數器、stack 動作和 C10，不看 E6、E7；位址選擇、寫入資料選擇用到的 `SP`、`T`、`N` 是暫存器的值。C10 是從 `fsm` 的 `write_need_ram`（暫存器）和 K4（只看 IR）算的，也不看 E6、E7。E6、E7 回到 stack unit 只用來比對，比對的結果只影響 V9 和 cache 在 clock 邊緣寫進什麼。
- **檢查模組、`fsm`、control unit**（H1 → `fsm` → F6 → C7、C8）。這一串走到暫存器的寫入訊號就結束了；`fsm` 的 `state` 和計數器是暫存器，不會把這一拍的 H1 送回檢查模組。

最後這一串也是一條很長的組合路徑，timing 不過的時候值得先看：`T`、`N`（V6）→ `alu` 輸入選擇 → `alu` 的加法和溢位（H3）→ 檢查模組（H1 的 `exec_fault`）→ `fsm` 算下一個 state → `inst_commit`（F6）→ control unit（C7、C8）→ 各暫存器的寫入。原因是 `fsm.v` 的 `inst_commit` 看的是「下一個 state 是不是 `JUMP`」，而 `EXECUTE` 的下一個 state 要看 `exec_fault`。這只是照接法看出來的，沒有量過；實際哪一條最長要看 Quartus 的 timing report。

## 整理時補上的

cpu-internals.md 沒有明寫，整理時選了一種接法。組員 1 確認或改掉之後打勾。

- [x] **F4**：`ir_load` 直接接到指令和讀取暫存器，不經過 control unit。cpu-internals.md 說 control unit「把 strobe 變成各模組的寫入訊號」，但列出來的只有 `rd_data_load` 和 `inst_commit`。2026-12-14 確認直接接：`ir_load` 是 1 時 IR 一定要存，不用加條件；`read_enable`、`write_enable` 也是從 `fsm` 直接接出去。沒選的做法是經過 control unit 原封不動轉出去：所有暫存器的寫入訊號都從同一個模組出來，但 control unit 多一進一出，裡面沒有邏輯。
- [x] **E9、C6**：寫的位址對到 cache 時 cache 要跟著改，所以 stack unit 要知道「這一拍在寫」。2026-12-14 定為 `mem_wr`（E9）直接進 stack unit，C6 拿掉。寫回的那幾次位址也會對到，但寫進 cache 的是那一格自己的值：`PUSH`、`POP_FLUSH_SET` 寫回下格，`FLUSH_SET` 兩格各寫一次，資料都是那一格本身。control unit 少一進一出，和讀的那一邊一樣不分是誰的。代價：看波形時寫回的那幾拍 cache 也有寫入的動作。沒選的做法是本檔原本畫的：control unit 看 `mem_wr`，確定是指令自己的寫入才給 stack unit。
- [x] **E7 接回 stack unit**：cpu-internals.md 只寫了 stack unit 收讀回資料和位址。位址對到時 cache 要改成的新值就是這一拍的寫入資料，所以多接這一條。寫入資料有十幾種來源，選好的結果只有寫入資料選擇的輸出有，只能從那裡接回來（2026-12-14 確認）。
- [x] **K3 接兩個地方**：改成只接 stack unit（2026-12-14，組員 1 定）。原本 cpu-internals.md 的 `decode` 輸出表把「要用幾個」列給 control unit，「stack unit」那一節又說補幾次由 stack unit 算，本檔就兩邊都接。
- [x] **K10 的編號也給結果選擇**：改成不接（2026-12-14，組員 1 定）。`rdreg` 讀哪一個暫存器併進結果選擇碼（K8），每個暫存器一個碼。結果選擇只看一個選擇碼就決定輸出，測試只要一張表，也少一個輸入。代價：選擇碼多大約 10 個值；`decode` 裡 `rdreg` 那一段要照 `%a` 給不同的碼。沒選的做法是本檔原本畫的：選擇碼只說「選系統暫存器」，結果選擇自己看編號（指令的 bit 23–20）。
- [x] **K13 給原始的欄位**：寫入資料選擇、下一個 PC 選擇這幾個直接拿 `byte2`、`imm16`（2026-12-14 確認）。`decode` 只多 24 bit 的輸出，七個模組共用；各模組只做補 0 或拼接，怎麼用仍然由選擇碼決定。`allocv` 的 header 要拼 `T`，`decode` 看不到 `T`，本來就只能在寫入資料選擇裡拼。沒選的做法是 `decode` 先算成常數，包進 K7、K9 裡：各模組完全不碰指令的欄位，但 `decode` 要多好幾組 32 bit 的輸出。結果選擇的常數（K8）和位址的位移（K6）不受影響，那兩個本來就是 `decode` 算。
- [x] **C9 也給下一個 PC 選擇**：進 trap、進中斷時 `PC` 要選進入點位址，這個時機只有 control unit 知道，`decode` 的 K9 不知道。沒選的做法是 control unit 改寫 K9 再轉給選擇器：結果一樣，但選擇碼要多繞一個模組，control unit 也要認得 K9 的編號（2026-12-14 確認）。
- [x] **H4 的 `in_trap` 也給 control unit**：在 `TRAP` 那一拍，`in_trap` 是 1 就不寫 `PC`。`PC` 的寫入訊號（C8）是 control unit 給的，所以它要看得到 `in_trap`（2026-12-14 確認）。
- [x] **系統暫存器的新值在它自己裡面選**：改成另外一個小選擇器「系統暫存器的新值選擇」（2026-12-14，組員 1 定；V18，選擇碼後來併進 K10）。`FP` 的新值有 `T`、`SP`、`SP − 4`、`R0` 四種來源，`ENV` 有 `T`、`R1`，`HP` 有 `T`、新的 `HP`（V17），都由它選好再給系統暫存器；系統暫存器只剩「存或不存」。和新的 `SP`、新的 `HP` 的做法一致，選擇的部分可以用一張表單獨測。代價：多一個模組和三條 32 bit 的線。沒選的做法是本檔原本畫的：來源直接接進系統暫存器，由 K10 選。`HL`、`GB` 只有 `T` 一種來源，不經過選擇器（Claude 整理）。
- [x] **E2 接到哪些模組**：照「reset 後有規定值的暫存器在哪個模組」列的（2026-12-14 確認）。指令和讀取暫存器不接：IR 在取到指令時才存，`fsm` 到 `DECODE` 才看解碼的結果，`Rk` 在讀回來時才存，reset 後到第一次取指令之間沒有任何暫存器的寫入會看它們。模擬時哪條指令用了沒存過的 `Rk`，X 會傳到 trace。代價：波形開頭有一段 X。沒選的做法是五個都 reset 成 0：所有有暫存器的模組規則一樣，但上面那種錯會變成安靜的 0。系統暫存器裡 `HP`、`HL`、`ENV`、`GB` 沒有規定 reset 值，要不要 reset 由組員 1 寫的時候定。

## 還沒定的事

追線時發現、cpu-internals.md 原本沒有說由誰做的，組員 1 在 2026-12-14 定了：

- [x] **新的 `SP` 由誰算**：多一個小選擇器「新的 `SP` 選擇」（K14、V16）。沒選的做法是 stack unit 自己算，它要多接 `FP`、`R3`、`byte2`。理由見 cpu-internals.md 的「為什麼這樣設計」。
- [x] **`allocv` 的配置大小由誰算**：多一個小模組「新的 `HP`」，五條配置指令的 `HP + 大小` 都由它算（K15、V17），檢查模組和系統暫存器用同一個輸出。沒選的做法是檢查模組算、順便輸出給系統暫存器。
- [x] **寫回兩個值時怎麼知道是第幾次**：control unit 多給 stack unit 一條 1 bit 的線（C10）。沒選的做法是 stack unit 自己放一個 1 bit 的暫存器，每寫回一次翻一次；它還是要 control unit 給一條「這一拍是寫回」的線，線沒有少，還多一個暫存器。理由見 cpu-internals.md 的「為什麼這樣設計」。

同一次檢查（2026-12-14）找到、還沒定的：

- [x] **`makeenv` 會改到的模組**（2026-12-16 定）：寫入資料選擇多接 `R0`；新的 `SP` 選擇多一種算式，不用多接線。K4、F8 都不用改，見 cpu-internals.md 的「`makeenv` 的迴圈」。
- [x] **`alu` 的 `cause` 接不接到檢查模組**：不接（2026-12-14）。檢查模組只收 `trap`，OVERFLOW 的 2 自己給，所有 cause 的數字都在檢查模組查得到，也少一個 8 bit 的輸入。代價：2 在 `alu.v` 和檢查模組各寫一次；`alu.v` 的 `cause` 沒有人接，lint 會多一個 warning。沒選的做法是接過去直接傳出去：2 只寫在一個地方，但檢查模組的 cause 有兩種來源。原本 H3 寫兩個都接、偽代碼只寫 `trap`，現在兩處一致。
- [ ] **檢查模組什麼時候看 `alu` 的 `overflow`**。`alu.v` 只看 opcode 的高 3 bit 和低 5 bit，所以檢查模組只在 K11 說這條指令要檢查 OVERFLOW 時才看它，H3 的備註已經照這樣寫。這是檢查模組裡面的事，不用加線；留著這一項是提醒寫檢查模組時要做到，寫好之後打勾。（原本這裡還寫「低 5 bit 是 01100–01110 時不管高 3 bit 是什麼都會是 1」；組員 1 在 2026-12-14 把 `alu.v` 那三行拿掉了，現在只有溢位會讓它是 1。）
- [x] **同一條線的名字**：指令的 bit 23–16 叫 `byte2`，不認得的 opcode 叫 `inst_undefined`（2026-12-14）。原本 `decode.v` 用 `byte2`、`trap`，文件用 `b2`、`inst_undefined`。`byte2` 比 `b2` 好懂，文件裡的 `b2` 已經全部換掉。`inst_undefined` 和 `fsm.v` 那一頭同名；`trap` 會和 `fsm` 的 `inst_trap`（這條是 `trap` 指令）、`alu` 的 `trap`（溢位）混在一起。`decode.v` 的埠由組員 1 自己改名。
- [x] **V7 的計數器和 K3 要不要接到 control unit**：都不接（2026-12-14）。control unit 算讀寫次數只用「要補幾次」「要寫回幾次」，分辨這一次是誰的只用 `fsm` 剩下的次數和指令自己的次數，`PC` 和 trap 的時機只用 `state`、`inst_commit`、`in_trap`，都用不到這兩條。少兩個輸入，每個輸入都說得出用途；之後真的要用再加。沒選的做法是照原本的表都接：寫的時候想用就有，但沒用到的輸入 lint 會報 warning。

從 cpu-internals.md 的「還沒定的事」帶過來、會改到這份表的：

- [x] 選擇碼的編號：寬度和每個號碼代表什麼都定了（2026-12-14），號碼見 [cpu-codes.md](cpu-codes.md)。原本有 13 條線的寬度是 `[?]`（K5–K11、K14–K16、C3、C5、H2）。編法定為二進位編號（2026-12-14，組員 1 定）：每個選項一個號碼，寬度是能放下選項數的最少 bit 數。線少，測資檔的一欄就是一個數字；代價是看波形要對照號碼表，選項超過 2 的次方時兩頭都要加 1 bit。沒選的做法是一個選項一條線。數得出選項的七條已經照選項數定了寬度（2026-12-14）：K5、K7 是 4 bit，K8 是 5 bit，K9、K14 是 3 bit，K15、C3 是 2 bit；選項是 Claude 照 cpu-internals.md 的來源表數的。C5 定為 1 bit，編號用 C2（2026-12-14；沒選的做法是四條各自的載入線，指令和讀取暫存器比較簡單，但多一條線，編法也和其他選擇碼不一樣）。H2 定為各 8 bit，照規格檔的 cause 欄位（2026-12-14；沒選的做法是 4 bit，線最少，但 trap 模組裡幾個來源寬度不一樣）。K10 和 K16 合成一個 4 bit 的「暫存器動作」（2026-12-14），14 種、剩 2 個空號，K16 拿掉；種類是 Claude 照「每條指令的表」的「還要改」那一欄數的。沒選的做法是分成兩組線：每個暫存器一條「要寫」的線加 `iret` 共 9 bit，再加三個來源的號碼 4 bit；各模組不用解動作碼，但 `decode` 這部分的輸出從 4 bit 變 13 bit，兩組線還要自己保證對得上。K11 定為兩個檢查的號碼，早的 3 bit、晚的 5 bit（2026-12-14）；組合是 Claude 照「每條指令的表」的「檢查」那一欄數的。沒選的做法是每個檢查項目一個欄位，共 16 bit：每項檢查只寫一次，但線多一倍，先報哪一個要另外定順序。K6 定為一個 5 bit 的號碼（2026-12-14），一種位址算式一個號碼，29 種、剩 3 個空號；算式是 Claude 照「每條指令的表」數的，`byte2`、`imm16` 多接到位址選擇。沒選的做法是拆成底（4 bit）、`decode` 算好的常數（19 bit）、加減項（3 bit）三個欄位，共 26 bit：位址選擇不認得算式，但線是 5 倍，`decode` 要做加法。到這裡 13 條線的寬度都定了。每個號碼代表什麼：Claude 在 2026-12-14 起草號碼表 [cpu-codes.md](cpu-codes.md)，組員 1 同日逐題確認定案。K6 要帶三樣：底、常數、要不要加減右移的值（2026-12-14 更正，原本寫成常數和右移的值二選一）。
- [x] **`byte2` 和 `b2` 又對不上**：統一用 `byte2`（2026-12-14，組員 1 定）。上午定名 `byte2` 之後，13:23 的 `decode.v` 這個埠一度叫 `b2`；組員 1 選了留 `byte2`，並把 `decode.v` 改回來（14:13 的版本是 `byte2`）。
- [x] **V8 改成 1 bit 的「哪一格」**（2026-12-14，組員 1 定）。原本 stack unit 算好補和寫回的位址、資料給兩個選擇器（32 + 32 bit）。兩格的位址是固定的（上格 `SP − 4`、下格 `SP − 8`），兩個選擇器本來就收 `SP`、`T`、`N`，所以改成 stack unit 只說是哪一格，位址和資料由選擇器自己出。少 63 條線，stack unit 少兩個 32 bit 的輸出。代價：「上格在 `SP − 4`、下格在 `SP − 8`」變成 stack unit、位址選擇、寫入資料選擇三個模組都知道，改 cache 的擺法要改三個地方；位址選擇的測試表多兩列。
- [ ] 各模組的名稱和埠的名字。取法定為一條線一個名字（2026-12-14，組員 1 定）：線兩頭的新模組都用線的名字當埠名。要取的名字最少，`cpu.v` 接線時線和埠同名，宣告可以直接從接線表抄。沒選的做法是各模組照自己的角度取埠名（像 `pc.v` 的 `write_data`、`out`）：單獨讀一個檔案比較自然，但同一條線兩頭名字不同，要取的名字多一倍。已經寫好的模組不改。暫存器的值照文件的寫法用小寫（2026-12-14，組員 1 定）：和 `fsm.v`、`cpu.v` 現有的埠一致，大寫留給 `localparam`；上格和下格例外，叫 `tos`、`nos`，因為 `t`、`n` 只有一個字母；代價是線名 `pc` 和模組名一樣，`cause` 和 `alu`、`decode` 沒接的埠同名。沒選的做法是照文件大寫。訊號和 14 個模組的名字組員 1 都取了（2026-12-14），列在「名字表」；打過問號的 `write_to_stack_tos`、`swapped_readback_data` 同日改成 `new_tos`、`forwarded_readback`。同日 Claude 檢查名字表，組員 1 同意改 9 個名字：32 bit 的值不叫 `_select`（V18 的三個改成 `fp_write_data`、`env_write_data`、`hp_write_data`），1 bit 的載入線不叫 `readback`（C4、C5 改成 `stack_cache_load`、`reg_load`），K12 改成 `alu_two_args`，C7 改成 `commit`，加上前面兩個。檢查時另外提的 7 項一致性的改名組員 1 同日也同意了：選擇碼都叫 `_select`（K7、K8 的 `write_from`、`result_from` 改成 `write_data_select`、`result_select`），K8 的常數 `imm` 改成 `result_const`，K15 的 `hp_size_select` 改成 `alloc_size_select`，V8 的 `stack_cache_select` 改成 `stack_cache_slot`，C8 的 `pc_write` 改成 `pc_write_enable`，V7 的 `stack_cache_readback_count` 改成 `stack_cache_refill_count`，模組 `trap` 改成 `trap_unit`。每個模組的埠列在「各模組的埠」，給組員 1 核對。模組宣告原本組員 1 說先不要寫；同日稍晚組員 1 要 Claude 開始寫，14 個模組的宣告已經照「各模組的埠」寫在 `rtl/cpu/`。
- [x] `makeenv` 的做法（2026-12-16，組員 1 定）：stack 動作照 n 分三種、header 每圈都寫，所以 K4 不用分第一圈和之後每圈，F8 的 `iter_commit` 也不用接到 control unit。見 cpu-internals.md 的「`makeenv` 的 stack 動作」和「`makeenv` 的迴圈」。

---

本檔由 Claude 依 2026-12-14 Brian Duan 的要求整理：把 [cpu-internals.md](cpu-internals.md)（設計是 Brian 選的）和 `rtl/cpu/fsm.v`、`pc.v`、`alu.v`、`decode.v` 現有的埠整理成接線圖、偽代碼版接線和接線表。線的編號、中文名稱、圖的畫法是 Claude 定的；備註裡寫「Claude 整理」的接法和「會不會繞成一圈」的檢查是 Claude 照文件推的，還沒經過確認。同日 Brian 選了「新的 `SP`」和「新的 `HP`」的做法，Claude 把兩個模組加進圖和表。同日 Brian 要 Claude 再檢查一次有沒有沒討論到的介面：Claude 指出寫回兩個值時少一條線，Brian 選了由 control unit 給（C10），Claude 加進圖和表；同一次檢查找到的其他五點列在「還沒定的事」，K6 的備註照「每條指令的表」更正；五點裡 Brian 先定了 `alu` 的 `cause` 不接到檢查模組（H3 改成只有 `trap`），`decode` 那兩條線的名字（`byte2`、`inst_undefined`；Claude 把兩份文件的 `b2` 換成 `byte2`），和 control unit 不接計數器、「要用幾個」（K3、V7 跟著改），其他的還沒經過確認。同日 Brian 確認了「整理時補上的」裡的 E7、C9、H4、F4 四項，E9、C6 那一項選了另一種接法（`mem_wr` 直接進 stack unit，C6 拿掉），K10 那一項也選了另一種（`rdreg` 讀哪個暫存器併進 K8，K10 不接結果選擇），K13 那一項照原本的確認，系統暫存器的新值改成另外一個選擇器（多一個模組和 K16、V18 兩條線，Claude 加進圖和表），E2 那一項照原本的確認（IR 和 `R0`–`R3` 不接 reset）。到這裡「整理時補上的」十項都看過了。選擇碼的編法 Brian 選了二進位編號，並確認 K5、K7、K8、K9、K14、K15、C3 七條照選項數定寬度（選項是 Claude 數的），C5 定為 1 bit 加 C2 的編號，H2 定為各 8 bit，K10 和 K16 合成一個 4 bit 的暫存器動作（14 種是 Claude 數的），K11 定為早的 3 bit、晚的 5 bit 兩個檢查號碼（組合是 Claude 數的），K6 定為一個 5 bit 的號碼（29 種算式是 Claude 數的）。到這裡接線表裡沒有 `[?]` 了。名字的取法 Brian 選了一條線一個名字，Claude 加了「名字表」，只填程式裡已經有的名字，其他留空給 Brian 填；`byte2` 和 `b2` 又對不上一次，Brian 定為 `byte2`；18 個暫存器的值 Brian 選了小寫，其中上格、下格 Brian 取名 `tos`、`nos`，Claude 填進名字表。K、C、V、H 四組和 14 個模組的名字是 Brian 取的；取 V8 時 Brian 把它改成 1 bit 的「哪一格」（0 是上格）。Claude 照接線表和名字表列出「各模組的埠」，沒有寫模組宣告。同日下午 Brian 改了 `alu.v`（`trap` 改名 `overflow`、拿掉 `cause`），Claude 照著更新本檔。同日 Brian 要 Claude 檢查名字表裡的名字，Claude 提了 6 組值得改的，Brian 同意，Claude 把那 9 個名字改進名字表和「各模組的埠」。Brian 接著也同意了另外 7 項一致性的改名（7 個訊號和模組 `trap`），Claude 一併改了。同日稍晚 Brian 要 Claude 開始寫模組宣告，Claude 照「各模組的埠」在 `rtl/cpu/` 建立 14 個只有宣告的檔案，並更新本檔寫「還沒有寫」的三個地方。接著 Brian 清掉 `decode.v` 原本寫到一半的內容，要 Claude 重寫；Claude 只照接線表和名字表寫了宣告（3 個輸入、22 個輸出，沒有留 `cause`），沒有寫內容，並更新本檔描述 `decode.v` 現況的地方。同日 Brian 要 Claude 再畫一張詳細版的接線圖；Claude 用腳本從 `rtl/cpu/` 的宣告產生圖 2（每條線、每個埠都畫出來），圖 1 沒有動。本檔的內容是設計，沒有包含 Verilog。
