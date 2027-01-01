# CPU 內部選擇碼的號碼表

Dec 14, 2026 · [Brian Duan](https://github.com/iceice666)

> **狀態（2026-12-14）**：定案。Claude 起草，組員 1 在 2026-12-14 逐題確認（見最後的「組員 1 確認的事」）。選項是照 [cpu-internals.md](cpu-internals.md) 和 [cpu-interfaces.md](cpu-interfaces.md) 現有的表抄的，沒有加新的選項。`decode`、各選擇器和它們的測資檔照這份表寫；要改號碼時，用到那個號碼的模組和測資檔要一起改。

[cpu-internals.md](cpu-internals.md) 的「還沒定的事」寫著：選擇碼用二進位編號，寬度都定了，但每個號碼代表什麼還沒定。這份文件就是那張表。`decode` 輸出這些號碼，各選擇器、stack unit、檢查模組、系統暫存器、trap 模組照號碼做事，testbench 讀的測資檔也用這些號碼。

這份文件只寫「號碼代表什麼」。哪條指令給哪個號碼，照 cpu-internals.md 的「每條指令的表」，這裡的「用在哪」只是方便對照。

## 排號碼的原則

1. **0 是「什麼都不做」**（2026-12-14，組員 1 定）。有「不做」這個選項的線，0 就給它：stack 動作的 `KEEP`、暫存器動作的「不寫」、早的和晚的檢查的「不檢查」、下一個 `PC` 的 `PC + 4`。這樣 `decode` 遇到不認得的指令、或是一條線用不到時都給 0，就算這個值走到最後一拍也不會改到任何東西。位址、寫入資料、結果、新的 `SP`、配置大小這五條沒有「不做」，0 只是第一個選項。
2. **用不到的線一律給 0**（2026-12-14，組員 1 定）。例如 `nop` 不讀不寫，它的位址選擇碼給 0。不給 0 也不會錯，因為那一拍沒有人看這條線；但每條線都有固定的值，測資檔的預期輸出才只有一個答案，看波形也不會看到亂跳的號碼。代價是 `decode` 每一段都要把用不到的線寫成 0。這條原則只管 `decode` 的輸出：control unit 的 `bus_select`、`inst_nth_rd`、`inst_nth_wr`、`nth_writeback` 在沒有人看的拍是「不在乎」，測資寫 x、不檢查（2026-12-14，組員 1 定）。control unit 因此比較好寫，例如「指令自己的次數 − 剩下的次數」可以直接接出去；代價是看波形時這幾條線在那些拍會有沒意義的值。
3. **規格檔已經有編號的，照規格檔的順序排**（`rdreg`、`wrreg` 是組員 1 在 2026-12-14 定的）。`rdreg` 的十個碼照 sysreg 的編號排，暫存器動作裡 `wrreg` 的八種也是；`HP` 加 tag 的三個碼，低 3 bit 剛好是那個 tag。好處和代價寫在各表下面。
4. **其他的照 cpu-internals.md 表裡的順序**，從 0 往上排，對照時比較好找（2026-12-14，組員 1 定）。
5. **空號留在後面**，`makeenv` 定了之後要加的選項從空號拿。

已經定好、這裡不重排的：

- V8「哪一格」：0 是上格（`T`、`SP − 4`），1 是下格（`N`、`SP − 8`）。見 cpu-interfaces.md 的 V8。
- `trap_src`、`state`：照 [`fsm.v`](../../rtl/cpu/fsm.v) 的 `localparam`。
- sysreg、tag、cause 的編號：照 [slm32-v0.2.4.toml](../slm32-v0.2.4.toml)。

## K5　stack 動作（`stack_op`，4 bit）

10 種，剩 6 個空號。動作的意思見 cpu-internals.md 的「stack 動作」。

| 號碼 | 二進位 | 動作 | 用在哪 |
| --- | --- | --- | --- |
| 0 | 0000 | `KEEP` | `nop`、`jmp`、`iret`；`halt`、`trap` 和 UNIMPL 也給 0（它們走不到最後一拍） |
| 1 | 0001 | `PUSH` | 放一個值上去 |
| 2 | 0010 | `DROP1` | 拿走最上面一個 |
| 3 | 0011 | `DROP2` | 拿走最上面兩個 |
| 4 | 0100 | `REPL` | 最上面的值換掉 |
| 5 | 0101 | `BIN` | 兩個變一個 |
| 6 | 0110 | `REPL2` | `swap`、`rot` |
| 7 | 0111 | `FLUSH_SET` | `call`、`enter` |
| 8 | 1000 | `POP_FLUSH_SET` | `callc`、`wrreg sp` |
| 9 | 1001 | `SET1` | `ret` |
| 10–15 | 1010–1111 | 空號 | （`makeenv` 用現有的 `PUSH`、`REPL`、`SET1`，2026-12-16） |

用新的 `SP`（V16）的三種動作是 7、8、9，排在一起。

## K6　位址的選擇碼（`address_select`，5 bit）

31 種，剩 1 個空號。照 cpu-internals.md「位址的號碼」那張表的順序。只有 `bus_select` 選到「指令自己的」時才有人看這條線。

| 號碼 | 二進位 | 算式 | 用在哪 |
| --- | --- | --- | --- |
| 0 | 00000 | `SP − 12` | `rot` 的讀和寫、`objset` 的第一次讀 |
| 1 | 00001 | `SP − 4 × (byte2 + 1)` | `pick` |
| 2 | 00010 | `SP − 4` | `callc` 的第一次寫 |
| 3 | 00011 | `SP` | `call` 的第一次寫、`callc` 的第二次寫 |
| 4 | 00100 | `SP + 4` | `call` 的第二次寫、`callc` 的第三次寫 |
| 5 | 00101 | `SP + 8` | `call` 的第三次寫、`callc` 的第四次寫 |
| 6 | 00110 | `SP + 12` | `call` 的第四次寫 |
| 7 | 00111 | `FP` | `ret` 的第一次讀 |
| 8 | 01000 | `FP + 4` | `ret` 的第二次讀 |
| 9 | 01001 | `FP + 8` | `ret` 的第三次讀 |
| 10 | 01010 | `FP + 12` | `ret` 的第四次讀；`ldarg`、`starg`、`argc`、`argref` 讀 argc |
| 11 | 01011 | `FP + 16 + 4 × byte2` | `ldlocal`、`stlocal` |
| 12 | 01100 | `FP + 16 + 4 × loop_n` | `enter` |
| 13 | 01101 | `FP − 4 × (byte2 + 1)` | `ldarg`、`starg` |
| 14 | 01110 | `FP − 4 − (T >> 1)` | `argref` |
| 15 | 01111 | `GB + 4 × imm16` | `ldglobal`、`stglobal` |
| 16 | 10000 | `imm16` | `load_abs`、`store_abs` |
| 17 | 10001 | `T` | `load_32` |
| 18 | 10010 | `N` | `store_32` |
| 19 | 10011 | `HP` | `cons`、`alloc`、`allocv`、`makeclosure` 的第一次寫；`makeenv` 的 header |
| 20 | 10100 | `HP + 4` | `cons`、`makeclosure` 的第二次寫 |
| 21 | 10101 | `ptr(T)` | `car`、`objlen`、`objtype`、`closurecode`、`callc` 的第一次讀 |
| 22 | 10110 | `ptr(T) + 4` | `cdr`、`closureenv`、`callc` 的第二次讀 |
| 23 | 10111 | `ptr(N)` | `rplaca`、`objref` 的第一次讀 |
| 24 | 11000 | `ptr(N) + 4` | `rplacd` |
| 25 | 11001 | `ptr(N) + 4 + (T >> 1)` | `objref` 的第二次讀 |
| 26 | 11010 | `ptr(R0)` | `objset` 的第二次讀 |
| 27 | 11011 | `ptr(R0) + 4 + (N >> 1)` | `objset` 的寫 |
| 28 | 11100 | `ptr(ENV) + 4 + 4 × byte2` | `ldenv`、`stenv` |
| 29 | 11101 | `SP − 4 × (byte2 − loop_n)` | `makeenv` 的讀（2026-12-16） |
| 30 | 11110 | `HP + 4 + 4 × loop_n` | `makeenv` 的第 0 次寫（2026-12-16） |
| 31 | 11111 | 空號 | |

`imm16`、`byte2` 當位址或位移時補 0，不做符號擴充（cpu-internals.md 已經寫了）。

## K7　寫入資料的選擇碼（`write_data_select`，4 bit）

12 種，剩 4 個空號。順序照 cpu-interfaces.md K7 的備註。只有 `bus_select` 選到「指令自己的」寫入時才有人看這條線；寫回的資料由 V8 選。

| 號碼 | 二進位 | 資料 | 用在哪 |
| --- | --- | --- | --- |
| 0 | 0000 | `T` | `store_32`、`store_abs`、`stlocal`、`stglobal`、`starg`、`rplaca`、`rplacd`、`stenv`、`objset`、`cons` 和 `makeclosure` 的第二次寫 |
| 1 | 0001 | `N` | `rot`、`cons` 的第一次寫 |
| 2 | 0010 | `FP` | `call`、`callc` 的 frame |
| 3 | 0011 | `ENV` | `call`、`callc` 的 frame |
| 4 | 0100 | `PC + 4` | `call`、`callc` 的 frame（返回位址） |
| 5 | 0101 | `byte2`，補 0 | `call`、`callc` 的 frame（argc） |
| 6 | 0110 | NIL | `enter` |
| 7 | 0111 | `alloc` 的 header：type 是 `byte2`、length 是 `imm16` | `alloc` |
| 8 | 1000 | `allocv` 的 header：type 是 `byte2`、length 是 `T` 右移 3 位 | `allocv` |
| 9 | 1001 | `imm16`，補 0 | `makeclosure` 的第一次寫（程式位址） |
| 10 | 1010 | `R0` | `makeenv` 搬到 heap 的值（2026-12-16） |
| 11 | 1011 | environment 的 header：type 5、flags 0、length 是 `byte2` | `makeenv`（2026-12-16） |
| 12–15 | 1100–1111 | 空號 | |

`allocv` 的 type：cpu-internals.md「寫入資料」那張表只寫了 length，沒寫 type。規格檔 `allocv` 的 pattern 是 `01100110 aaaaaaaa 00000000 00000000`，`%a` 是 otype，就在 `byte2`，和 `alloc` 一樣。

## K8　結果的選擇碼（`result_select`，5 bit）

22 種，剩 10 個空號。`HP` 加 tag 用三個碼，一個 tag 一個碼（2026-12-14，組員 1 定）。

| 號碼 | 二進位 | 上格的新值 | 用在哪 |
| --- | --- | --- | --- |
| 0 | 00000 | `alu` 的輸出 | 算術、邏輯、比較、tag 操作 |
| 1 | 00001 | `T` | `dup`；`ret`（上格不變） |
| 2 | 00010 | `N` | `over`、`swap` |
| 3 | 00011 | `R0` | 從記憶體讀一次的指令、`rot` |
| 4 | 00100 | `R1` | `ldarg`、`argref`、`objref` |
| 5 | 00101 | `result_const` | `pushi`、`pushraw`、`pushspecial`、`pushcode`、`pushptr` |
| 6 | 00110 | `R0` 左移 3 位 | `argc` |
| 7 | 00111 | `R0` 的 bit 15–0 左移 3 位 | `objlen` |
| 8 | 01000 | `R0` 的 bit 31–24 左移 3 位 | `objtype` |
| 9 | 01001 | `HP` 加 CONS tag（001） | `cons` |
| 10 | 01010 | `HP` 加 OBJECT tag（010） | `alloc`、`allocv` |
| 11 | 01011 | `HP` 加 CLOSURE tag（011） | `makeclosure` |
| 12–15 | 01100–01111 | 空號 | |
| 16 | 10000 | `SP` | `rdreg sp` |
| 17 | 10001 | `FP` | `rdreg fp` |
| 18 | 10010 | `HP` | `rdreg hp` |
| 19 | 10011 | `HL` | `rdreg hl` |
| 20 | 10100 | `ENV` | `rdreg env` |
| 21 | 10101 | 0 | `rdreg tvec` |
| 22 | 10110 | `EPC` | `rdreg epc` |
| 23 | 10111 | `CAUSE` | `rdreg cause` |
| 24 | 11000 | `GB` | `rdreg gb` |
| 25 | 11001 | `STATUS`（只有 bit 1、bit 0） | `rdreg status` |
| 26–31 | 11010–11111 | 空號 | |

排法的兩個性質（原則 3）。`rdreg` 照編號排是組員 1 在 2026-12-14 定的：

- **`rdreg` 的碼是 16 + sysreg 編號**，也就是最高 bit 是 1、低 4 bit 就是指令裡的 `%a`（bit 23–20）。`decode` 不用逐一對照十個暫存器。`%a` 是保留的編號（1010–1111）時會變成 26–31，這些碼是空號；但那種指令在 `RUN` 就報 INVALID，走不到最後一拍，結果選擇給什麼都不會存進去。代價：這個性質要靠 INVALID 檢查一定擋得住；不想靠它的話，`decode` 遇到保留的編號另外給 0 也可以，號碼表不用改。
- **`HP` 加 tag 的三個碼，低 3 bit 就是那個 tag**（9 = 01001、10 = 01010、11 = 01011，對到 CONS = 001、OBJECT = 010、CLOSURE = 011）。要不要利用這一點由寫結果選擇的人定，不利用也照樣能用。

## K9　下一個 `PC` 的來源（`pc_select`，3 bit）

8 種，剛好用滿。進 trap、進中斷不在這裡，由 C9 決定。

| 號碼 | 二進位 | 新的 `PC` | 用在哪 |
| --- | --- | --- | --- |
| 0 | 000 | `PC + 4` | 一般指令 |
| 1 | 001 | `imm16` | `jmp`、`call` |
| 2 | 010 | `T` 等於 NIL 時 `imm16`，否則 `PC + 4` | `brnil` |
| 3 | 011 | `T` 不等於 NIL 時 `imm16`，否則 `PC + 4` | `brtrue` |
| 4 | 100 | `T` | `jmp_star` |
| 5 | 101 | `R2` | `ret` |
| 6 | 110 | `R0` | `callc` |
| 7 | 111 | `EPC` | `iret` |

## K10　暫存器動作（`sysreg_op`，4 bit）

14 種，剩 2 個空號。動作的意思見 cpu-internals.md 的「暫存器動作」。

| 號碼 | 二進位 | 動作 | 用在哪 |
| --- | --- | --- | --- |
| 0 | 0000 | 不寫 | 其他指令，包括 `wrreg sp`（`SP` 走 stack 動作） |
| 1 | 0001 | `FP` ← `T` | `wrreg fp` |
| 2 | 0010 | `HP` ← `T` | `wrreg hp` |
| 3 | 0011 | `HL` ← `T` | `wrreg hl` |
| 4 | 0100 | `ENV` ← `T` | `wrreg env` |
| 5 | 0101 | 空號 | （sysreg 的 5 是 `tvec`，`wrreg tvec` 是 INVALID） |
| 6 | 0110 | `EPC` ← `T` | `wrreg epc` |
| 7 | 0111 | `CAUSE` ← `T` | `wrreg cause` |
| 8 | 1000 | `GB` ← `T` | `wrreg gb` |
| 9 | 1001 | IE ← `T` 的 bit 0 | `wrreg status` |
| 10 | 1010 | 呼叫：`FP` ← `SP` | `call` |
| 11 | 1011 | 呼叫 closure：`FP` ← `SP − 4`、`ENV` ← `R1` | `callc` |
| 12 | 1100 | 返回：`FP` ← `R0`、`ENV` ← `R1` | `ret` |
| 13 | 1101 | 配置：`HP` ← 新的 `HP` | `cons`、`alloc`、`allocv`、`makeclosure`、`makeenv` |
| 14 | 1110 | 離開 trap：`in_trap` ← 0 | `iret` |
| 15 | 1111 | 空號 | |

排法的性質（原則 3，組員 1 在 2026-12-14 定）：**`wrreg` 的號碼就是 sysreg 的編號**。`wrreg sp` 的編號是 0，剛好是「不寫」；`wrreg tvec` 是 5，這裡留空。所以 `wrreg` 這一段可以直接把 `%a` 當號碼給出去。代價和 K8 的 `rdreg` 一樣：`%a` 是 5 或 10–15 時會對到空號或 `call` 這些動作，要靠 `RUN` 的 INVALID 檢查擋住，指令走不到最後一拍才不會存進去。不想靠它的話，`decode` 遇到這幾個編號給 0 就好。

## K11　早的檢查、晚的檢查（`run_check` 3 bit、`exec_check` 5 bit）

檢查的條件和 cause 見 cpu-internals.md 的「檢查的號碼」和「各種錯誤的條件」。

早的，7 種，剩 1 個空號：

| 號碼 | 二進位 | 檢查 | 用在哪 |
| --- | --- | --- | --- |
| 0 | 000 | 不檢查 | 其他指令 |
| 1 | 001 | `%a` 是保留的編號 → INVALID | `rdreg` |
| 2 | 010 | `%a` 是保留的編號或 `tvec` → INVALID | `wrreg` |
| 3 | 011 | `FP` 是 0 → BAD_FRAME | `ret` |
| 4 | 100 | `imm16` 低 2 bit 不是 0 → ALIGNMENT | `load_abs`、`store_abs` |
| 5 | 101 | 新的 `HP` > `HL` → HEAP_FULL | `cons`、`alloc`、`makeenv`（`makeclosure` 2026-12-16 移到晚的 18） |
| 6 | 110 | `ENV` 不是 OBJECT → TYPE_ERROR | `ldenv`、`stenv` |
| 7 | 111 | 空號 | |

晚的，20 種，剩 12 個空號。同一個號碼裡有好幾項時照寫的順序報第一個。

| 號碼 | 二進位 | 檢查，照順序 | 用在哪 |
| --- | --- | --- | --- |
| 0 | 00000 | 不檢查 | 其他指令 |
| 1 | 00001 | `T`、`N` 是 FIXNUM；溢位 | `fxadd`、`fxsub`、`fxmul` |
| 2 | 00010 | `T`、`N` 是 FIXNUM | `fxeq`、`fxlt`、`fxle`、`fxgt`、`fxge` |
| 3 | 00011 | `T` 是 FIXNUM；溢位 | `fxneg` |
| 4 | 00100 | 溢位 | `rawfix` |
| 5 | 00101 | `T` 是 FIXNUM | `fixraw` |
| 6 | 00110 | `T` 是 CODE | `codeaddr` |
| 7 | 00111 | `T` 是 CONS、OBJECT 或 CLOSURE | `ptraddr` |
| 8 | 01000 | `T` 低 2 bit 是 0 | `load_32` |
| 9 | 01001 | `N` 低 2 bit 是 0 | `store_32` |
| 10 | 01010 | `byte2` < `R0` | `ldarg`、`starg` |
| 11 | 01011 | `T` 是 FIXNUM；`T` 右移 3 位 < `R0`（無號數） | `argref` |
| 12 | 01100 | `T` 是 CONS | `car`、`cdr` |
| 13 | 01101 | `N` 是 CONS | `rplaca`、`rplacd` |
| 14 | 01110 | `T` 是 FIXNUM；length 在 0–65535；新的 `HP` ≤ `HL` | `allocv` |
| 15 | 01111 | `N` 是 OBJECT；`T` 是 FIXNUM；index 在範圍內（看 `R0`） | `objref` |
| 16 | 10000 | `R0` 是 OBJECT；`N` 是 FIXNUM；index 在範圍內（看 `R1`） | `objset` |
| 17 | 10001 | `T` 是 OBJECT | `objlen`、`objtype` |
| 18 | 10010 | `T` 是 NIL 或 OBJECT；新的 `HP` ≤ `HL`（2026-12-16 加） | `makeclosure` |
| 19 | 10011 | `T` 是 CLOSURE | `closureenv`、`closurecode`、`callc` |
| 20–31 | 10100–11111 | 空號 | |

第一批指令用到的晚的檢查是 0–11，第二批是 12–19。

## K14　新的 `SP` 的來源（`new_sp_select`，3 bit）

6 種，剩 2 個空號。只有 stack 動作是 7、8、9 時有人看這條線。

| 號碼 | 二進位 | 新的 `SP` | 用在哪 |
| --- | --- | --- | --- |
| 0 | 000 | `SP + 16` | `call` |
| 1 | 001 | `SP + 12` | `callc` |
| 2 | 010 | `T` | `wrreg sp` |
| 3 | 011 | `FP + 16 + 4 × byte2` | `enter` |
| 4 | 100 | `FP − 4 × R3 + 4` | `ret` |
| 5 | 101 | `SP − 4 × byte2 + 4` | `makeenv`，n ≥ 2（2026-12-16） |
| 6–7 | 110–111 | 空號 | |

## K15　配置大小的來源（`alloc_size_select`，2 bit）

4 種，剛好用滿。大小是 4 × (n + 1) 補齊到 8 的倍數，這裡選的是 n 從哪來。

| 號碼 | 二進位 | n | 用在哪 |
| --- | --- | --- | --- |
| 0 | 00 | 固定 1（大小 8 bytes） | `cons`、`makeclosure` |
| 1 | 01 | `imm16` | `alloc` |
| 2 | 10 | `byte2` | `makeenv` |
| 3 | 11 | `T` 右移 3 位 | `allocv` |

## C3　匯流排這一拍聽誰的（`bus_select`，2 bit）

3 種，剩 1 個空號。這條是 control unit 給的，不是 `decode`。

| 號碼 | 二進位 | 位址、寫入資料 | 什麼時候 |
| --- | --- | --- | --- |
| 0 | 00 | 位址是 `PC` | 取指令 |
| 1 | 01 | 位址是 `SP − 4` 或 `SP − 8`，資料是 `T` 或 `N`，照 V8 | 補、寫回 |
| 2 | 10 | 照 K6、K7 | 指令自己的讀寫 |
| 3 | 11 | 空號 | |

照一條指令裡發生的順序排：先取指令，再補和寫回，最後是指令自己的讀寫。

## 1 bit 的線

- **K12 `alu_two_args`**：1 是用 2 個值（`in1` = `N`、`in2` = `T`），0 是用 1 個值（`in1` = `T`、`in2` = 指令裡的 tag）。照名字的意思排，提案。
- **C5 `reg_load`**：1 是這一拍把讀回資料存進 `Rk`。沒有號碼要排。
- **C10 第幾次寫回**：「還剩幾次寫回」的 bit 1，還剩 2 次是 1、還剩 1 次是 0。`FLUSH_SET` 的 1 寫下格、0 寫上格，先寫下格（2026-12-14，組員 1 定，見 cpu-internals.md 的「補和寫回」）。

## 組員 1 確認的事

2026-12-14 照順序一題一題確認。

1. [x] **`HP` 加 tag 用三個碼還是一個碼**（K8）：三個碼（2026-12-14，組員 1 定）。結果選擇只看號碼就知道要加哪個 tag，不用多接線，`result_const` 也只給 `push` 系列用。沒選的做法是一個碼：K8 少兩個號碼，但結果選擇沒有 tag 的輸入，`decode` 要把 tag 放在 `result_const` 的低 3 bit 給它。
2. [x] **`rdreg` 和 `wrreg` 要不要照 sysreg 的編號排**（K8 的 16–25、K10 的 1–9）：照編號排（2026-12-14，組員 1 定）。`decode` 可以直接用 `%a`，不用逐一對照；代價是保留的編號要靠 `RUN` 的 INVALID 檢查擋住。沒選的做法是不照編號排：號碼可以擠在一起、空號集中，但 `decode` 要多寫十幾種對照。
3. [x] **原則 1、2（0 是「什麼都不做」、用不到的線給 0）要不要採用**：兩條都採用（2026-12-14，組員 1 定）。沒選的做法是只採用第 1 條：`decode` 不用把用不到的線寫成 0，但測資檔的那一欄要能寫「不在乎」，波形上也會看到沒意義的號碼。
4. [x] **其他號碼的順序**：照草稿定案（2026-12-14，組員 1 定）。照表的順序排沒有特別的理由，之後要換順序直接改這份文件，用到那個號碼的模組和測資檔要跟著改。

---

本檔由 Claude 在 2026-12-14 依 Brian Duan 的要求起草。選項照 cpu-internals.md 和 cpu-interfaces.md 現有的表抄，選項數逐一和 cpu-interfaces.md 寫的數目對過（K5 10、K6 29、K7 10、K8 22、K9 8、K10 14、K11 7 和 20、K14 5、K15 4、C3 3）。`HP` 加 tag 用三個碼、`rdreg`／`wrreg` 照 sysreg 的編號排、原則 1 和 2 是組員 1 在同日選的，其他號碼照草稿的順序也是組員 1 同日確認的。號碼的排法、「0 是什麼都不做」「用不到的線給 0」兩條原則、`rdreg`／`wrreg` 照 sysreg 編號排、`HP` 加 tag 的低 3 bit 對到 tag，最初都是 Claude 提的。沒有寫 Verilog，也沒有列每條指令給哪些號碼（那是 `decode` 的內容）。 2026-12-26 由 Claude 依組員 1 的 RTL，在執行檢查碼 1 加上 `fxmul`。
