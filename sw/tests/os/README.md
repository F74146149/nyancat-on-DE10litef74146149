# OS 的測試

測 `sw/os/core/` 的 OS：開機、系統呼叫、vblank 中斷、出錯停機，和 `sys.asm` 的小函式。全部在模擬器上跑，不需要真的彩虹貓。設計見 [docs/os.md](../../../docs/os.md)。

## 怎麼跑

```bash
python3 sw/tests/os/check.py            # 全部
python3 sw/tests/os/check.py yield      # 只跑名稱含有 yield 的
```

全部通過時狀態碼 0。`check.py` 先建 assembler、模擬器和 lispc，再對每支測試做編譯、組譯、執行，拿模擬器的輸出和檔案開頭寫的答案比。

- 用 `emu --min` 跑，lispc 用 `min-profile` 建，和板子上的 CPU 一樣。預設的 lispc 會輸出 `tailcall`，min 版 CPU 會觸發 UNIMPL。
- `min-profile` 的 lispc 放在 `build/cargo-min/`，不會蓋掉 `tools/target/` 裡的。第一次要多編譯一次，比較久。
- 組譯順序照 os.md 第 3d 題：`handlers.asm`、`bootstrap.asm`、OS 的 Lisp、`sys.asm`、`syscall.asm`、`make_vector.asm`、測試自己的組合語言、`programs.asm`、`hex7seg.asm`。測試自己定義了 `programs.table` 時，不加 `programs.asm`。

## 兩種測試

- **`.asm`**：假的彩虹貓，提供 `nyan.start`。開機、handler 都是真的 `os.lisp`、`task.lisp`。
- **`.lisp`**：取代 `os.lisp`，直接呼叫 `sys.asm` 的小函式，不經過 handler。`lib/support.asm` 是它們共用的組合語言。結果是 0，或第一個不對的檢查的編號。開頭寫 `; with: os.lisp` 的，接在真的 `os.lisp`、`task.lisp` 後面，可以直接呼叫裡面的函式（原本的 `main` 改名，不會執行）。

| 測試 | 測什麼 |
| --- | --- |
| `boot` | task 開始時的 `SP`、`FP`、`ENV`，中斷已打開、已離開 trap |
| `boot_heap` | task 0 開始時有自己的空 heap（os.md 3e），`cons` 配在起點 |
| `yield` | `yield` 回傳 `#nil`，不動呼叫者的 stack 和 `GB` |
| `yield_many` | 連續 2,000 次，`SP` 沒有慢慢移動；中間會碰到 vblank |
| `vblank_ticks` | 每次 vblank `ticks` 加 1 |
| `ticks` | 系統呼叫 1 回傳 `ticks`，不切換 task，不動 `SP` 和 `GB` |
| `vblank_state` | 被中斷兩次的程式，參數、local、`FP`、`GB`、全域變數、`SP` 都不變 |
| `task_table` | `main` 建的 task 表：每個 task 的起始值、入口和狀態（os.md 3e、9f）。用自己的入口表，裡面有兩支程式 |
| `task_move` | `save-task`、`load-task` 搬的是對的格子，兩個 task 不會互相影響 |
| `task_next` | `next-task` 挑的順序：從下一個開始、繞回 0、跳過空的和已結束的、都不行時是 −1 |
| `switch_yield` | 三支程式輪流 `yield`，順序是 0、2、3（沒有 task 1），各自從自己的 `SP` 開始 |
| `switch_vblank` | 兩支都不 `yield`，只靠 vblank 切換；stack、暫存器、全域變數、heap 都還是自己的 |
| `switch_mixed` | 兩支各 `yield` 1,000 次，中間也有 vblank |
| `board_vblank` | 上板用：兩支都不 `yield` 的程式在七段上數數字，見下面「上板」。模擬器上 `SW` 全部是 0，數到 `0x20` 就停 |
| `start_twice` | 編號 −1 只能用一次 |
| `bad_number`、`bad_negative`、`bad_type` | 不認得的編號、−2、不是 FIXNUM 的編號；只有一支程式，所以都停機，cause 是 128 |
| `fault` | 只有一支程式，它出錯時停機，cause 是那個錯誤 |
| `end_fault` | 四支程式，其中三支各出一種錯：只有它們結束，task 0 繼續跑，結束的不會再執行 |
| `end_last` | 兩支先後出錯，最後一支結束時才停機，cause 是最後那個錯誤 |
| `end_number`、`end_type` | 編號不認得、不是 FIXNUM 時，只結束呼叫的那個 task |
| `end_boot` | 第一個 task 開始之前就出錯：直接停機，cause 是那個錯誤 |
| `sys_saved` | `saved-ref`、`saved-set!` 的每一格，`ENV` 不轉換 |
| `sys_memory` | `peek`、`poke!` 原樣讀寫 tagged 的字 |
| `sys_control` | `use-os-globals`、`enable-interrupts` |

`.asm` 測試要讀 OS 的全域變數時，用 `os.globals` 加 `t.os.<名字>`。這個位移由 `check.py` 照 `os.lisp`、`task.lisp` 裡 `(define 名字 ...)` 的順序算，所以加變數、換順序都不用改測試。變數改名才要改。

## 上板

`board_vblank` 測板子上的 vblank 中斷和切換 task。先跑一次 `python3 sw/tests/os/check.py board`，再把 `build/hex/tests/os/board_vblank.hex` 複製成 `build/hex/main.hex`，然後 `just build`、`just program`。

| 位置 | 內容（十六進位） |
| --- | --- |
| `HEX1`、`HEX0` | task 0 的計數 |
| `HEX3`、`HEX2` | task 1 的計數。沒有 vblank 中斷時不會亮 |
| `HEX5`、`HEX4` | `ticks` ÷ 64，約 1.08 秒加 1 |

- `SW0` 往上：慢慢數，不會停。往下：很快數完，停機並顯示 `PASS`。按 `KEY0` 重來。
- 每一圈都檢查自己的 stack、`SP`、`FP`、`GB`、`ENV`、heap、`HP`、`HL`。不對就顯示 `FAIL` 和 task 的編號。
- 2026-12-27 在 DE10-Lite 上通過：`SW0` 往上時兩組都在數，往下時顯示 `PASS`。

## 沒有測到的

- 板子。模擬器不管拍數，也看不到 TOS cache。上板只測過 `board_vblank`：兩個 task、只靠 vblank 切換；`yield` 和結束 task 還沒在板子上測。
- 按鈕、七段的平常顯示、真的彩虹貓：還沒寫。
- 停機時七段顯示的內容：`tools/lispc/tests/rt_handlers.rs` 有測。
