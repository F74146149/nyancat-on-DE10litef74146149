# CPU 控制 FSM

Dec 13, 2026 · [Brian Duan](https://github.com/iceice666)

> **狀態（2026-12-13）**：組員 1 在 12/13 逐項選定的設計，並已寫成 [`rtl/cpu/fsm.v`](../../rtl/cpu/fsm.v)。本檔照 `fsm.v` 更新過，兩者不一致時以 `fsm.v` 為準，並更新本檔。FSM 是 CPU 內部的事，不改任何介面，所以不用全組同意。本檔只有設計，沒有 Verilog。還沒定的細節整理在最後一節。

> **2026-12-14 更新**：FSM 以外的部分（TOS cache、系統暫存器、選擇器、`decode` 和 control unit、每條指令讀寫哪些位址）定在 [cpu-internals.md](cpu-internals.md)。`fsm.v` 只改了埠名：`RUN` 的 `type_error`、`heap_full` 合成 `run_fault`，`EXECUTE` 的 `runtime_fault` 改成 `exec_fault`，行為不變。受影響的是本檔的三個地方：讀寫次數不再由解碼器直接給，改由 control unit 加上 TOS cache 要補和寫回的次數；`RUN` 檢查的是「不用看 stack 就知道的錯誤」；原本的讀寫次數表和拍數表假設 TOS 永遠有值，已經改成指向 cpu-internals.md。

這份文件回答三件事：一條指令會經過哪些 state、什麼時候讀寫匯流排、出錯時從哪裡進 `TRAP`。指令的行為以 [slm32-v0.2.4.toml](../slm32-v0.2.4.toml) 為準，匯流排的節奏以 [interfaces.md](../interfaces.md) 的 B1–B5 為準；本檔和它們不一致時以它們為準。

## 狀態轉移圖

![CPU 控制 FSM 狀態轉移圖](cpu-fsm.svg)

一條指令走的路線：`START` → `FETCH` → `FETCH_WAIT` → `DECODE` → `RUN`（需要時到讀取迴圈）→ `EXECUTE`（需要時到寫入迴圈；`makeenv` 回 `RUN` 跑下一圈）→ `JUMP` → `START`。中斷從 `START` 進 `IRQ`，出錯從 `DECODE`、`RUN`、`EXECUTE` 三個地方進 `TRAP`。

## 14 個 state

一共 14 個，`state` 用 4 bit，剩 2 個編碼（14、15）給 `default`，`default` 去 `HALT`。`state` 也是 FSM 的輸出，datapath 看它決定這一拍做什麼。

| 編碼 | state | 用途 | 匯流排 |
| --- | --- | --- | --- |
| 0 | `RESET` | reset 後的第一拍 | 無 |
| 1 | `START` | 一條指令開始前，檢查要不要進中斷 | 無 |
| 2 | `IRQ` | 進入 vblank 中斷，拉「已接受中斷」（I3） | 無 |
| 3 | `FETCH` | 送出取指令的讀取請求，位址是 `PC` | 讀 |
| 4 | `FETCH_WAIT` | 等 `mem_ready`，拿到指令存進 IR | 讀 |
| 5 | `DECODE` | 解碼，載入這條指令的讀寫次數和圈數。不認得的 opcode 和沒實作的 `[opt]` 指令去 `TRAP`（UNIMPL） | 無 |
| 6 | `RUN` | 讀的階段。判斷不用看 stack 就知道的錯誤、`trap`、`halt`；`read_need_ram > 0` 時去讀取迴圈 | 無 |
| 7 | `MEM_REQ_R` | 讀取迴圈：送出一次讀取請求 | 讀 |
| 8 | `MEM_WAIT_R` | 讀取迴圈：等 `mem_ready`，拿到讀回資料 | 讀 |
| 9 | `EXECUTE` | 寫的階段。判斷要讀完才知道的錯誤；`write_need_ram > 0` 時去寫入迴圈；`makeenv` 的迴圈從這裡回 `RUN` | 無 |
| 10 | `MEM_REQ_W` | 寫入迴圈：每拍送一次寫入請求 | 寫 |
| 11 | `TRAP` | 進入 trap；已經 `in_trap` 時改去 `HALT` | 無 |
| 12 | `JUMP` | 指令結束，回 `START` | 無 |
| 13 | `HALT` | 停住，直到 reset。`state == HALT` 就是「已停機」（I4） | 無 |

`reset` 是同步、高態有效：`reset` 為 1 的那個 clock 邊緣，`state` 回到 `RESET`，所有計數器和旗標清成 0。

## 轉移條件

同一個 state 有好幾條出口時，照表裡的順序，先成立的先走。

表裡的 `chk_en` 是「這條指令的第一圈，而且這一圈第一次進這個 state」（`iter_first && first_visit`，見下一節）。`RUN` 和 `EXECUTE` 往 `HALT`、`TRAP` 的線只在 `chk_en` 時成立：第二次進來時已經讀寫過，`makeenv` 第二圈以後更是已經寫進記憶體，這時候再進 `TRAP` 就不是 precise 了。

| 從 | 條件 | 到 |
| --- | --- | --- |
| `RESET` | 無條件 | `START` |
| `START` | `irq_pending && ie && !in_trap` | `IRQ` |
| `START` | 其他 | `FETCH` |
| `IRQ` | 無條件 | `JUMP` |
| `FETCH` | 無條件 | `FETCH_WAIT` |
| `FETCH_WAIT` | `mem_ready` | `DECODE` |
| `FETCH_WAIT` | 其他 | 留在原地 |
| `DECODE` | `inst_undefined` | `TRAP` |
| `DECODE` | 其他 | `RUN` |
| `RUN` | `chk_en && inst_halt` | `HALT` |
| `RUN` | `chk_en &&`（`run_fault` 或 `inst_trap`） | `TRAP` |
| `RUN` | `read_need_ram > 0` | `MEM_REQ_R` |
| `RUN` | 其他 | `EXECUTE` |
| `MEM_REQ_R` | `read_need_ram > 0`（送出讀取） | `MEM_WAIT_R` |
| `MEM_REQ_R` | `read_need_ram = 0` | `RUN` |
| `MEM_WAIT_R` | `mem_ready` | `MEM_REQ_R` |
| `MEM_WAIT_R` | 其他 | 留在原地 |
| `EXECUTE` | `chk_en && exec_fault` | `TRAP` |
| `EXECUTE` | `write_need_ram > 0` | `MEM_REQ_W` |
| `EXECUTE` | `loop_n > 0` | `RUN` |
| `EXECUTE` | 其他 | `JUMP` |
| `MEM_REQ_W` | `write_need_ram > 0`（送出寫入） | 留在原地 |
| `MEM_REQ_W` | `write_need_ram = 0` | `EXECUTE` |
| `TRAP` | `in_trap` | `HALT` |
| `TRAP` | `!in_trap` | `JUMP` |
| `JUMP` | 無條件 | `START` |
| `HALT` | 無條件 | 留在原地 |

`RUN` 和 `EXECUTE` 會進去好幾次：每次讀寫完都會回來，`makeenv` 每一圈也會再經過一次。

`MEM_REQ_W` 送出最後一次寫入之後還會多留一拍：送出的那一拍 `write_need_ram` 從 1 變 0，下一拍看到 0 才回 `EXECUTE`，這一拍不送寫入。讀取迴圈也一樣：最後一次讀回來之後，會再經過一次 `MEM_REQ_R`（不送讀取）才回 `RUN`。

## 計數器和旗標

FSM 自己有五個計數器和旗標，都是 FSM 的輸出，datapath 也看得到。它們只在幾條轉移上改變：

| 暫存器 | 寬度 | 意思 | 什麼時候載入或設定 | 什麼時候減 1 或清除 |
| --- | --- | --- | --- | --- |
| `read_need_ram` | 3 | 這一圈還要讀幾次 | `DECODE`：載入 `rd_cnt_init`；`EXECUTE → RUN`：載入 `rd_cnt_loop` | `rd_data_load` 那一拍（`MEM_WAIT_R` 等到 `mem_ready`）減 1 |
| `write_need_ram` | 3 | 這一圈還要寫幾次 | `RUN → EXECUTE`：第一圈載入 `wr_cnt_init`，之後載入 `wr_cnt_loop` | 送出寫入的那一拍（`mem_wr`）減 1 |
| `loop_n` | 8 | 第一圈之後還剩幾圈 | `DECODE`：載入 `loop_init` | `EXECUTE → RUN` 減 1 |
| `iter_first` | 1 | 這條指令的第一圈 | `DECODE`：設成 1 | `EXECUTE → RUN` 清成 0 |
| `first_visit` | 1 | 這一圈第一次進 `RUN`／`EXECUTE` | `DECODE`、`RUN → EXECUTE`、`EXECUTE → RUN`：設成 1 | `RUN → MEM_REQ_R`、`EXECUTE → MEM_REQ_W` 清成 0 |

- 讀取次數在這一圈開始時就載入（`DECODE` 或 `EXECUTE → RUN`），寫入次數等這一圈讀完、`RUN` 要去 `EXECUTE` 時才載入。
- `loop_n` 每條指令在 `DECODE` 都重新載入，不是迴圈的指令由解碼器給 0。
- `first_visit` 的意思：`RUN` 第一次進來是在讀之前，`EXECUTE` 第一次進來是在寫之前。從讀取或寫入迴圈回來時它是 0。

## 和解碼器、datapath 之間的訊號

`fsm` 模組的埠。方向從 `fsm` 看。

| 埠 | 方向 | 寬度 | 意思 |
| --- | --- | --- | --- |
| `clock` | 輸入 | 1 | |
| `reset` | 輸入 | 1 | 同步、高態有效 |
| `irq_pending` | 輸入 | 1 | vblank 待處理 |
| `ie` | 輸入 | 1 | `STATUS` bit 0，1 = 接受外部中斷 |
| `in_trap` | 輸入 | 1 | `STATUS` bit 1，進入 trap 時設定、`iret` 時清除 |
| `wait_request` | 輸入 | 1 | 匯流排的「等一下」，核心階段接 0 |
| `mem_rd` | 輸出 | 1 | 讀取請求，取指令和讀取迴圈共用 |
| `mem_wr` | 輸出 | 1 | 寫入請求 |
| `mem_ready` | 輸出 | 1 | 這一拍讀回資料有效 |
| `inst_undefined` | 輸入 | 1 | 解碼器：不認得的 opcode、沒實作的 `[opt]`（UNIMPL） |
| `inst_halt` | 輸入 | 1 | 解碼器：這條是 `halt` |
| `inst_trap` | 輸入 | 1 | 解碼器：這條是 `trap` 指令（不是 UNIMPL） |
| `rd_cnt_init` | 輸入 | 3 | control unit：第一圈讀幾次（指令自己的，加上 TOS cache 要補的） |
| `rd_cnt_loop` | 輸入 | 3 | control unit：第二圈以後每圈讀幾次 |
| `wr_cnt_init` | 輸入 | 3 | control unit：第一圈寫幾次（指令自己的，加上 TOS cache 要寫回的） |
| `wr_cnt_loop` | 輸入 | 3 | control unit：第二圈以後每圈寫幾次 |
| `loop_init` | 輸入 | 8 | 解碼器：第一圈之後還要幾圈，不是迴圈的指令給 0 |
| `run_fault` | 輸入 | 1 | 檢查模組：不用看 stack 就知道的錯誤，`RUN` 看。INVALID、BAD_FRAME、`ldenv`／`stenv` 的 `ENV` 型別、`load_abs`／`store_abs` 的 ALIGNMENT、大小寫在指令裡的 HEAP_FULL。2026-12-14 由 `type_error`、`heap_full` 兩個埠合成 |
| `exec_fault` | 輸入 | 1 | 檢查模組：要看 stack 上的值、要讀完或算完才知道的錯誤，`EXECUTE` 看。2026-12-14 由 `runtime_fault` 改名 |
| `state` | 輸出 | 4 | 現在的 state，編碼見上表 |
| `read_need_ram`、`write_need_ram`、`loop_n`、`iter_first`、`first_visit` | 輸出 | 見上節 | 計數器和旗標 |
| `ir_load` | 輸出 | 1 | 這一拍把讀回資料存進 IR |
| `rd_data_load` | 輸出 | 1 | 這一拍把讀回資料存起來 |
| `iter_commit` | 輸出 | 1 | 這一圈讀寫都做完，每圈剛好一拍 |
| `inst_commit` | 輸出 | 1 | 整條指令做完，每條指令剛好一拍 |
| `trap_src` | 輸出 | 2 | 從哪裡進 `TRAP`，見「出錯和 trap 從哪裡進 `TRAP`」 |
| `irq_ack` | 輸出 | 1 | 已接受中斷（I3） |
| `halted` | 輸出 | 1 | 已停機（I4） |

只有一拍的輸出（strobe）什麼時候是 1：

| 訊號 | 條件 |
| --- | --- |
| `mem_rd` | 在 `FETCH`；或在 `MEM_REQ_R` 而且 `read_need_ram > 0` |
| `mem_wr` | 在 `MEM_REQ_W` 而且 `write_need_ram > 0` |
| `mem_ready` | 在 `FETCH_WAIT` 或 `MEM_WAIT_R`，而且 `wait_request` 是 0 |
| `ir_load` | 在 `FETCH_WAIT` 而且 `mem_ready` |
| `rd_data_load` | 在 `MEM_WAIT_R` 而且 `mem_ready` |
| `iter_commit` | `EXECUTE → RUN` 或 `EXECUTE → JUMP` |
| `inst_commit` | `EXECUTE → JUMP` |
| `irq_ack` | 在 `IRQ` |
| `halted` | 在 `HALT` |

走 `TRAP`、`IRQ`、`HALT` 的路線不會拉 `iter_commit`、`inst_commit`。

## 匯流排怎麼用

- **I/O 沒有自己的 state。** I/O 暫存器、frame buffer、SDRAM 都是記憶體位址（[spec.md](../spec.md) 的「模組規格與介面」），讀寫它們和讀寫主記憶體走同一條路。CPU 不用知道讀寫的對象是誰，那是 `bus_decoder` 的事。
- **讀要等，寫不用等。** 讀取在下一拍看「等一下」（`wait_request`）。寫入在請求那一拍結束時就完成了（[interfaces.md](../interfaces.md) 的「B　CPU 匯流排」）。所以讀取是 `MEM_REQ_R`、`MEM_WAIT_R` 兩個 state，寫入只有 `MEM_REQ_W`。
- **請求線看 `state` 和次數。** 讀取請求在 `FETCH`，以及 `MEM_REQ_R` 而且 `read_need_ram > 0` 時拉高；寫入請求只在 `MEM_REQ_W` 而且 `write_need_ram > 0` 時拉高。次數是 0 的那一拍不能送，否則會多讀或多寫一次。
- **`mem_ready` 不是匯流排上的訊號，由 FSM 產生。** 定案的匯流排只有「等一下」，`mem_ready` 要從「前一拍送過讀取請求，而且這一拍 `wait_request` 是 0」推出來。`fsm.v` 用「現在在 `FETCH_WAIT` 或 `MEM_WAIT_R`」代表「前面送過讀取請求、還沒拿到資料」：只有送過讀取請求才會進這兩個 state，而且會一直留到 `mem_ready`。核心階段 `wait_request` 接 0，所以每次讀取只等一拍。

## 為什麼這樣設計

| 選擇 | 理由 | 沒選的做法和代價 |
| --- | --- | --- |
| 讀寫各一組記憶體 state | `state` 本身就說明這一拍在讀還是在寫，`MEM_REQ_R` 一定回 `RUN`，`MEM_REQ_W` 一定回 `EXECUTE`，看波形就知道匯流排在做什麼 | 只用一組 `MEM_REQ`／`MEM_WAIT`，另外用 1 bit 的暫存器記住從哪裡進來。state 比較少，但讀寫方向藏在另一個暫存器裡 |
| 拿掉 `MEM_WAIT_W` | 寫入不用等，每拍寫一次就好。`call` 的 4 到 6 次寫入從每次 2 拍變成每次 1 拍 | 讀寫兩邊對稱，比較好讀。之後如果出現會讓寫入等待的對象，要把它加回來；目前的介面沒有這種對象 |
| 拿掉 `WRITEBACK` | `EXECUTE` 做完直接去 `JUMP`，少一拍 | 原本 `WRITEBACK` 是「最後統一寫回暫存器」的地方。拿掉後，`SP`、TOS、`HP` 的更新要確定只做一次：2026-12-14 定為全部在 `inst_commit` 那一拍改，見 [cpu-internals.md](cpu-internals.md) 的「一條指令裡，哪一拍改什麼」 |
| 先讀、後寫 | 會出錯的檢查都在寫入之前，fault 自然是 precise：出錯的指令沒有留下任何效果。min profile 的指令，除了 `makeenv`，都可以排成先讀完再寫 | 讀寫交錯，每條指令要記住更多步驟 |
| `makeenv` 用「讀一格、寫一格」的迴圈 | `makeenv n` 要搬最多 255 個值。先全部讀完要在 CPU 裡存 254 個值，放不下 | 把 `makeenv` 當成 UNIMPL 交給軟體。規格檔允許，但和 N1「12/22 min profile 全部做完」衝突，要改 spec |
| 三個 `TRAP` 入口 | 每種錯誤在最早能判斷的地方進 `TRAP`，而且一定在第一次寫入之前 | 只在一個地方檢查全部錯誤。那個地方要等所有讀取完成，不用讀記憶體就知道的錯誤也要多等 |

## 出錯和 trap 從哪裡進 `TRAP`

| 入口 | 情況 | 為什麼在這裡 |
| --- | --- | --- |
| `DECODE` | 不認得的 opcode、沒實作的 `[opt]` 指令（UNIMPL） | 看指令本身就知道 |
| `RUN` | 不用看 stack 就知道的錯誤（INVALID、BAD_FRAME、`ldenv`／`stenv` 的 `ENV` 型別、`load_abs`／`store_abs` 的 ALIGNMENT、大小寫在指令裡的 HEAP_FULL）、`trap` 指令 | 只看指令和系統暫存器就知道，讀記憶體之前就擋掉 |
| `EXECUTE` | 要看 stack 上的值、要讀完或算完才知道的錯誤 | TOS cache 可以是空的，運算元可能要先從記憶體補，所以運算元的型別都在這裡檢查。其他例子：OVERFLOW 要等 ALU 算完、`objref` 的 BOUNDS 要先讀 header、`allocv` 的大小在 stack 上 |

2026-12-14 改：原本 `RUN` 寫的是「只看 TOS 或暫存器就知道的型別錯誤」，那時候假設 TOS 永遠在暫存器裡。每一項檢查在哪個入口，見 [cpu-internals.md](cpu-internals.md) 的「錯誤在哪裡檢查」。

HEAP_FULL 的判斷是比 `HP + 大小` 和 `HL`。五條配置指令裡，四條的大小寫在指令裡，在 `RUN` 判斷；`allocv` 的大小在 stack 上，在 `EXECUTE` 判斷。

| 指令 | 大小（bytes） | 從哪裡來 |
| --- | --- | --- |
| `cons`、`makeclosure` | 8 | 固定 |
| `alloc t, n` | 4 × (n + 1)，補齊到 8 的倍數 | 指令裡的立即值 |
| `makeenv n` | 4 × (n + 1)，補齊到 8 的倍數 | 指令裡的 `%a` |
| `allocv t` | 4 × (length + 1)，補齊到 8 的倍數 | TOS（FIXNUM，先右移 3 位） |

`trap` 指令和一般 fault 寫進系統暫存器的值不同（規格檔的「Trap 總則」），所以 `TRAP` 要分得出是哪一種：

| | `EPC` | `CAUSE` |
| --- | --- | --- |
| 一般 fault | `PC`（出錯的指令） | 硬體決定的 cause code |
| `trap %a` | `PC + 4`（下一條指令） | 指令裡的 `%a` |

已經 `in_trap` 時兩者都進 `HALT`：`CAUSE` 改成新的值，`EPC` 保留第一次的值。

FSM 用 `trap_src` 記住從哪裡進 `TRAP`。下一拍要進 `TRAP` 時，依現在的 state 寫入，進了 `TRAP` 之後 datapath 看它決定 `EPC`、`CAUSE`：

| `trap_src` | 名稱 | 從哪裡進來 | `EPC`、`CAUSE` |
| --- | --- | --- | --- |
| 0 | `TS_UNIMPL` | `DECODE` | 一般 fault（UNIMPL） |
| 1 | `TS_RUN_FAULT` | `RUN`：`run_fault`（不用看 stack 就知道的錯誤） | 一般 fault |
| 2 | `TS_TRAP_INST` | `RUN`：`trap` 指令 | `EPC = PC + 4`，`CAUSE = %a` |
| 3 | `TS_EXEC_FAULT` | `EXECUTE`：`exec_fault` | 一般 fault |

`RUN` 同時有錯誤和 `trap` 指令時，記成 `TS_RUN_FAULT`。reset 後 `trap_src` 是 0。

## `makeenv` 的迴圈和 `loop_n`

> 2026-12-14：這一節講的是 FSM 的迴圈，沒有變。`makeenv` 在 stack 這一邊（哪一圈讀哪個位址、TOS cache 怎麼處理）在 TOS cache 改成兩格、可以空之後還沒重新定，見 [cpu-internals.md](cpu-internals.md) 的「還沒定的事」；`enter` 已經定了，見同一份文件的「`enter` 的迴圈」。下面「最上面的那個值已經在 TOS 裡」和每圈的次數是照舊的假設寫的。

`makeenv n` 把 stack 上的 n 個值搬進新配置的 environment。每一圈是「`RUN` 從 stack 讀一格 → `EXECUTE` 寫進 heap 的下一格」，用 `EXECUTE → RUN` 那條線回到下一圈。

- `loop_n` 是「第一圈之後還剩幾圈」，8 bit，在 `DECODE` 從解碼器的 `loop_init` 載入，`EXECUTE → RUN` 時減 1。一條指令一共跑 `loop_init + 1` 圈，所以 `makeenv n`（n ≥ 1）的 `loop_init` 是 n − 1；給 n 會多跑一圈，蓋到 heap 上這個物件後面的東西。
- `loop_n` 和 `read_need_ram`、`write_need_ram` 分開：那兩個是「這一圈還要讀寫幾次」，每圈重新載入。
- header 只寫一次：第一圈寫 `wr_cnt_init` 次（header 加第一格，2），之後每圈寫 `wr_cnt_loop` 次（1）。
- 最上面的那個值已經在 TOS 裡，不用讀：處理它的那一圈讀 0 次。FSM 只分「第一圈」和「之後每圈」，所以讀 0 次的這一圈一定是第一圈（`rd_cnt_init` 是 0，`rd_cnt_loop` 是 1）。
- n = 0 時不進迴圈（`loop_init` 給 0）。
- 每圈約 9 拍：`RUN` 2 拍（進迴圈前、讀完回來各一次）、讀 3 拍（`MEM_REQ_R`、`MEM_WAIT_R`、次數變 0 後再回 `MEM_REQ_R`）、`EXECUTE` 2 拍、寫 2 拍（寫一次，加上次數變 0 的那一拍）。照 compiler 的寫法，n 通常不超過 8（見下一節），一條 `makeenv` 約 70 拍，25 MHz 下約 3 µs。named let 進入一次才做一次，影響很小。

`enter n` 只寫不讀（n 格 NIL），共用這條迴圈，每圈讀 0 次、寫 1 次，`loop_init` 給 n − 1（2026-12-14 定）。每圈寫的位址是 `FP + 16 + 4 × loop_n`，從最後一格往回寫，所以不用另外算現在是第幾圈。沒選的做法：不進迴圈，直接把 `wr_cnt_init` 設成 n；`wr_cnt_init` 只有 3 bit，扣掉 TOS cache 最多 2 次寫回，n 最多 5，要更大就得加寬計數器、改 `fsm.v`。

### `n` 實際上多大

compiler 和 Lisp 程式都還沒寫，下面是照 [lispc/codegen.md](../lispc/codegen.md) 的編譯規則推的：

- **`enter n`**：n 是一個函式裡同時存在的 `let` 變數最多幾個（`let` 結束後格子會重用），加上 `let-word` 的 `hi`、`lo`。named let 的迴圈本體有自己的 frame，所以變數會分散到好幾個 `enter`。估計一般 0–4，大函式 6–10。
- **`makeenv n`**：n 是 `lambda` 或 named let 用到的外層變數個數。巢狀越深越多，最可能變大的是 TinyLM 的巢狀迴圈（例如矩陣乘法），約 6–8。

所以 255 只是理論上限。硬體還是支援完整的 0–255：做成迴圈之後，計數器從 4 bit 加到 8 bit 只多 4 個 FF，手寫組合語言的人也不用受 compiler 的上限限制。

## 每條指令讀寫幾次

2026-12-14 改：TOS cache 定成兩格、可以是空的，所以一條指令讀寫幾次不再是固定的，要看執行前 cache 裡有幾個值。

- 讀 = 指令自己的讀取 + TOS cache 要補的（0–2 次）
- 寫 = 指令自己的寫入 + TOS cache 要寫回的（0–2 次）

指令自己讀寫幾次、哪些位址，見 [cpu-internals.md](cpu-internals.md) 的「每條指令的表」；補和寫回的規則見同一份文件的「stack unit」。`rd_cnt_init`、`wr_cnt_init` 由 control unit 加好之後給 FSM。

次數固定的指令最多讀 5 次（`ret`，cache 是空的時候）、寫 6 次（`call`，cache 有 2 個值的時候），所以 `read_need_ram`、`write_need_ram` 各 3 bit 還是夠。

這一節原本有一張照「TOS 暫存器永遠存著 stack 最上面那格」算的表（最多讀 4 次、寫 5 次），已經不適用，拿掉了。

## 每條指令幾拍

照 `fsm.v` 的轉移算，`wait_request` 一直是 0（核心階段）。從 `START` 算到 `JUMP`，包括取指令。

一條指令 = 5 拍（`START`、`FETCH`、`FETCH_WAIT`、`DECODE`、`JUMP`）加上每一圈的拍數。一圈讀 r 次、寫 w 次時：

| 部分 | 拍數 | 經過的 state |
| --- | --- | --- |
| 固定 | 2 | 第一次進 `RUN`、第一次進 `EXECUTE` |
| 讀（r > 0 時） | 2r + 2 | 每次讀 `MEM_REQ_R`、`MEM_WAIT_R` 各 1 拍；最後多一次 `MEM_REQ_R`（不送讀取），再回 `RUN` |
| 寫（w > 0 時） | w + 2 | 每次寫 `MEM_REQ_W` 1 拍；最後多一拍 `MEM_REQ_W`（不送寫入），再回 `EXECUTE` |

不是迴圈的指令只有一圈，所以是 **7 + (r > 0 ? 2r + 2 : 0) + (w > 0 ? w + 2 : 0)**。例如讀 1 次、寫 1 次：`START`、`FETCH`、`FETCH_WAIT`、`DECODE`、`RUN`、`MEM_REQ_R`、`MEM_WAIT_R`、`MEM_REQ_R`、`RUN`、`EXECUTE`、`MEM_REQ_W`、`MEM_REQ_W`、`EXECUTE`、`JUMP`，共 14 拍。

每條指令在 cache 有 0、1、2 個值時各幾拍，見 [cpu-internals.md](cpu-internals.md) 的「讀寫次數和拍數」。最少還是 7 拍；次數固定的指令最多 21 拍（`callc`，cache 是空的時候）。

迴圈指令。`makeenv` 的拍數是照舊的假設（TOS 永遠有值）算的，stack 這一邊重新定了之後要重算；`enter` 是 2026-12-14 定的做法，TOS cache 有值要寫回時再多幾拍：

| 指令 | 拍數 | 怎麼算 |
| --- | --- | --- |
| `makeenv n`（n ≥ 1） | 9n + 2 | 第一圈讀 0 寫 2 是 6 拍，之後每圈讀 1 寫 1 是 9 拍。n = 8 是 74 拍 |
| `makeenv 0` | 10 | 一圈，讀 0 寫 1（只有 header） |
| `enter n`（n ≥ 1） | 5n + 5 | 每圈讀 0 寫 1 是 5 拍 |
| `enter 0` | 7 | 不寫 |

不是正常做完的路線：

| 路線 | 拍數 |
| --- | --- |
| 中斷：`START`、`IRQ`、`JUMP` | 3（之後從 `START` 取 handler 的第一條指令） |
| UNIMPL：`DECODE → TRAP` | 6 |
| `RUN → TRAP`（不用看 stack 就知道的錯誤、`trap` 指令） | 7 |
| `EXECUTE → TRAP`（`exec_fault`） | 8 + (r > 0 ? 2r + 2 : 0) |
| `halt`：`RUN → HALT` | 5 拍後停在 `HALT` |

- 最少是 7 拍。[emulator.md](../emulator.md) 和 [interfaces.md](../interfaces.md) 估速度時假設「一條指令平均 5 拍」，比任何一條正常做完的指令都少，實際會比估的慢。平均幾拍要看程式用哪些指令，這裡沒有算。
- 讀取遇到「等一下」時，`wait_request` 是 1 的每一拍都多算 1 拍，取指令也一樣。寫入不受影響。之後讀 SDRAM 時讀取會變慢。
- `EXECUTE → TRAP` 的 r 包括 TOS cache 補的次數。

## 還沒定的事

- [x] TOS cache 的做法：兩格、可以是空的，用計數器記有幾個值（2026-12-14，見 [cpu-internals.md](cpu-internals.md) 的「stack unit」）。原本的問題：TOS 永遠有值，還是加一個 valid bit。永遠有值的話，reset 後 TOS 是沒有意義的值，`SP = 0x0001_0000`，第一個 push 會把它寫到 `[0xFFFC]`，那裡是 I/O 暫存器區（`0xFF00`–`0xFFFF`）。加 valid bit 只要 1 個 FF，也對應規格檔說 `wrreg sp` 可以選的「標記為空」
- [x] `loop_n` 的初值和減 1 的時機：`EXECUTE → RUN` 時減 1，`loop_init` 是「第一圈之後還要幾圈」，`makeenv n` 給 n − 1
- [x] `loop_n` 每條指令開頭都要重新載入：在 `DECODE` 載入 `loop_init`，不是迴圈的指令給 0
- [x] `makeenv` 第二圈以後要擋掉 `RUN → TRAP` 和 `EXECUTE → TRAP`：用 `chk_en`（`iter_first && first_visit`），只在第一圈、第一次進來時檢查
- [x] `RUN` 的兩個錯誤輸入 `type_error`、`heap_full` 合成一個並改名：合成 `run_fault`；`EXECUTE` 的 `runtime_fault` 一起改成 `exec_fault`，和 `TS_RUN_FAULT`、`TS_EXEC_FAULT` 對得上（2026-12-14，`fsm.v` 已經改了）。理由見 [cpu-internals.md](cpu-internals.md) 的「錯誤在哪裡檢查」
- [x] `enter` 要不要共用 `makeenv` 的迴圈：共用，每圈寫一格（2026-12-14，見 [cpu-internals.md](cpu-internals.md) 的「`enter` 的迴圈」）
- [x] 讀寫次數什麼時候減 1：讀在 `MEM_WAIT_R` 等到 `mem_ready` 的那一拍（`rd_data_load`），寫在 `MEM_REQ_W` 送出的那一拍（`mem_wr`）
- [x] `MEM_REQ_W` 送出最後一次寫入的同一拍就回 `EXECUTE`，還是多空轉一拍：多空轉一拍，看到 `write_need_ram = 0` 才回 `EXECUTE`
- [x] `SP`、TOS、`HP` 的更新怎麼確定只做一次（`RUN`、`EXECUTE` 會進好幾次）：全部在 `inst_commit` 那一拍改；TOS cache 補的值例外，讀回來就放進去（2026-12-14，見 [cpu-internals.md](cpu-internals.md) 的「一條指令裡，哪一拍改什麼」）。迴圈指令每一圈要不要用 `iter_commit` 還沒定
- [x] `trap` 指令的 `EPC`、`CAUSE` 在 `RUN` 那一拍寫，還是由 `TRAP` 看解碼器的訊號：FSM 在進 `TRAP` 前把來源記在 `trap_src`，`TRAP` 看 `trap_src`（`TS_TRAP_INST`）
- [x] `allocv` 的 length 是負數時的 BOUNDS 只看 TOS，要不要也走 `RUN → TRAP`：不走。要看 stack 上的值的檢查都在 `EXECUTE`（2026-12-14）
- [x] `store_32` 寫的位址剛好是 pop 之後新 TOS 那一格（`[SP−12]`）時，先讀的 TOS 會是舊值，和模擬器不同：不再發生。`store_32` 做完之後 TOS cache 是空的，下一條指令從記憶體補；其他指令的讀寫都比對位址（2026-12-14，見 [cpu-internals.md](cpu-internals.md) 的「比對位址」）
- [x] CPU 每條指令幾拍：見「每條指令幾拍」。[emulator.md](../emulator.md) 的待確認事項在等這個，還沒同步過去；讀寫次數變了要重算

---

本檔由 Claude 依 2026-12-13 與 Brian Duan 的討論起草：狀態、轉移條件和取捨是 Brian 選的，每條指令的讀寫次數和 `n` 的估計是 Claude 依規格檔和 lisp-compiler.md 算的。同日由 Claude 照 Brian 寫的 `rtl/cpu/fsm.v` 更新：state 編碼、`chk_en`、計數器和旗標、埠、`trap_src`，以及 `fsm.v` 已經決定的幾項待定事項；「每條指令幾拍」是 Claude 照 `fsm.v` 的轉移和讀寫次數表算的。2026-12-14 由 Claude 依同日與 Brian 的討論更新：讀寫次數改由 control unit 給、`RUN` 和 `EXECUTE` 各檢查什麼、勾掉已經決定的待定事項，原本的讀寫次數表和拍數表改成指向 [cpu-internals.md](cpu-internals.md)；`enter` 定為共用 `makeenv` 的迴圈；埠名照 Brian 改過的 `fsm.v` 換成 `run_fault`、`exec_fault`。內容是設計，沒有包含 Verilog。
