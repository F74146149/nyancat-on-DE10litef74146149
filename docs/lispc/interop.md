# 和組合語言、assembler、OS 互通

> Lisp compiler 設計的一部分，從 `docs/lisp-compiler.md` 拆出來（2026-12-17），內文沒有改。狀態、要決定的事和修改紀錄見 [README.md](README.md)。

## 和組合語言互通（2026-12-17）

負責人希望 OS 的程式大部分用 Lisp 寫，所以 Lisp 和組合語言要能互相呼叫。

範圍（負責人決定，12/17）：**只有在 trap 外執行的 OS 程式用 Lisp**。在 trap 裡執行的程式照 [spec.md](../spec.md) 的「功能清單」下面的說明，一律用組合語言：trap 的進出、切換 task、GC、UNIMPL 的 handler，還有 vblank 裡讀按鈕的程式。

- 為什麼：在 trap 裡再觸發一次 trap，CPU 會 HALT，而一般的 Lisp 程式隨時可能觸發 trap（配置記憶體遇到 heap 滿，`tailcall` 和乘除法在 min 版 CPU 上是 UNIMPL，算錯時是 OVERFLOW、TYPE_ERROR）。切換 task 要換掉整個 stack，Lisp 函式自己的 frame 就在那個 stack 上。GC 要讀完整的 32 位元 header 和指標，`mem-ref` 讀到超過 29 位元的值會觸發 OVERFLOW。
- 沒選的做法：trap 裡也用 Lisp，組合語言只留 trap 的進出和換 stack。compiler 要多一種保證不會觸發 trap 的函式（不能配置記憶體、不能用 `[opt]` 指令、不能呼叫一般的函式），OS 進出 trap 時還要換 `GB`，GC 也還是寫不了。
- OS 的 I/O 程式是組員 4 的，語言要和組員 4 一起定，這裡不改。

### Lisp 呼叫組合語言的函式：`extern`（負責人決定，12/17）

先在最外層宣告，之後用法和一般的函式一樣：

```lisp
(extern (draw-tile x y id) io.draw_tile)

(define (main)
  (draw-tile 1 2 3))
```

前半是 Lisp 裡的名字和參數，後半是組合語言的 label。

| 用在哪 | 指令 |
| --- | --- |
| 呼叫 `(draw-tile <x> <y> <id>)` | 參數由右到左編，`call io.draw_tile, 3`，和呼叫最外層的函式一樣 |
| 當成值 | 不行，報錯，見下面的規則（負責人決定，12/19） |
| 在最後一步呼叫 | `tailcall io.draw_tile, 3`，見[optimization.md](optimization.md)「最佳化」的 tail call |

規則：

- 只能寫在最外層。名字和函式、全域變數共用一張表，撞名時報錯。
- 參數數量在編譯時檢查，和最外層的函式一樣。
- compiler 不檢查 label 存不存在。所有檔案一起交給 assembler 時，沒定義的 label 由 assembler 報錯。
- `extern` 的名字不能 `set!`，和最外層的函式一樣。
- `extern` 不能當成值（負責人決定，12/19）：`extern` 的名字只能放在呼叫的第一個位置。`(f draw-tile)`、`(define g draw-tile)`、`(let ((h draw-tile)) ...)` 這種把它當成值的寫法，在 HIR 的語意檢查報錯。要傳出去時自己包一層：`(f (lambda (x y id) (draw-tile x y id)))`。
  - 好處：MIR 做 closure 的指令只要指向最外層的函式（`FuncId`），不用多一種指向組合語言 label 的目標。規則和「內建運算不能當成值」（見 [language.md](language.md)）一樣，好記。以後要開放，原本編得過的程式都還是編得過。
  - 代價：要傳 `extern` 時多寫一個 `lambda`，執行時多一層呼叫。
  - 沒選的做法：和最外層的函式一樣，用 `pushnil`、`makeclosure io.draw_tile` 做成不抓變數的 closure（12/17 的初稿這樣寫，當時沒有討論過）。少寫一個 `lambda`，但 MIR 做 closure 的指令要能指向 label，透過 `callc` 呼叫時參數數量也沒人檢查。

組合語言那一邊要照 Lisp 的呼叫規則寫，compiler 才能把它當成一般的函式：

- 參數用 `ldarg 0` 到 `ldarg n−1` 讀，`ldarg 0` 是第一個參數。
- 最後剛好留一個 tagged 的值，再 `ret`。沒有結果時留 `#nil`（`pushnil`）。
- `ret` 之前不能在 stack 上留 raw value；中間也要守[codegen.md](codegen.md)「和 GC 的約定」，raw value 不能跨過可能觸發 GC 的指令。
- 不能改 `GB`。`call` 和 `ret` 會存回 `ENV`（frame header 裡有 saved ENV），`GB` 沒有人存。
- 可以用 `enter n` 開 local。

好處：參數數量在編譯時就能抓到錯；呼叫的地方和一般的函式一樣好讀，之後要把組合語言的函式改寫成 Lisp，呼叫的地方不用改。

代價：詞法要在 `extern` 的最後另外收 label，因為 label 有 `.`，Lisp 的名字沒有。

沒選的做法：不宣告，每次呼叫寫 `(call-asm io.draw_tile 1 2 3)`。不用多一種最外層的寫法，但參數數量沒有人檢查，每個呼叫的地方都要寫 label。

### 組合語言呼叫 Lisp 的函式：不給固定的 label（負責人決定，12/17）

Lisp 函式的 label 照舊是編號的 `程式名.fn編號`，compiler 不另外輸出固定的名字。組合語言要用到 Lisp 的程式時，只有兩條路：

- **從頭開始跑一支 Lisp 程式**：用 `程式名.start`（見「需要 OS 配合的事」）。例如排程器開始一個用 Lisp 寫的 OS task。起始程式會先設好 `GB`。
- **組合語言的函式反過來呼叫 Lisp**：Lisp 把 closure 當參數傳進去，組合語言用 `callc` 呼叫它。例如畫圖的函式每畫完一格呼叫一次 Lisp。

trap 裡的程式都是組合語言，而且不能呼叫 Lisp，所以這兩條路都只在 trap 外用得到。

- 為什麼：現在想得到的用法，這兩條路都能做，compiler 不用改。而且這兩條路都不會讓 `GB` 錯掉：`程式名.start` 自己設 `GB`；closure 是 Lisp 傳進去的，呼叫它時還在同一支程式裡。
- 代價：組合語言要呼叫 Lisp 的函式，一定要先拿到一個 closure，不能直接 `call`。
- 沒選的做法：加 `(export 名字 label)`，compiler 在函式的編號 label 旁邊多輸出一個固定的 label，組合語言可以直接 `call`。但組合語言那一邊沒有人檢查參數數量；從別的程式呼叫時 `GB` 是錯的，全域變數會讀寫到別人的區域，而且不會觸發 trap。之後真的需要再加。

### 系統呼叫：用 `extern` 包一層（負責人決定，12/17）

每個系統呼叫寫成一個很短的組合語言函式，Lisp 用 `extern` 宣告，用法和一般的函式一樣：

```lisp
(extern (yield) os.yield)
```

包的函式要做的事（stack 的寫法照 [os.md](../os.md) 8a）：用 `ldarg` 把參數照 8a 的順序推上去，最後推編號，`trap user`。回來後有回傳值的就直接 `ret`；沒有的（例如 `yield`）先推 `#nil` 再 `ret`，照「每個運算式剛好多一個值」的規則。這些函式是 OS 的一部分，和系統呼叫的表放在一起，由 OS 的負責人寫。compiler 產生的起始程式裡那一段 `yield` 空轉迴圈照舊直接寫 `trap user`。

- 為什麼：compiler 不用改，也不用知道哪個系統呼叫有沒有回傳值，這件事只寫在 OS 那一邊。參數數量由 `extern` 在編譯時檢查。之後加新的系統呼叫，只要多寫一個小函式和一行 `extern`。
- 代價：每次呼叫多一組 `call` 和 `ret`。系統呼叫本來就要進一次 trap，OS 還要讀寫呼叫者的 stack，多出來的幾條指令佔的比例很小。
- 沒選的做法：加 `(syscall 編號 參數...)`，compiler 直接輸出參數、`pushi 編號`、`trap user`。比較快，但 compiler 要知道每個編號有沒有回傳值：要嘛 compiler 裡多一張表，要嘛改 os.md 8b，規定每個系統呼叫都留一個值；參數數量也沒有人檢查。

### 不在 Lisp 裡嵌組合語言（負責人決定，12/17）

需要組合語言的地方，一律寫成組合語言的函式，再用 `extern` 呼叫。

- 為什麼：compiler 不用改。組合語言和 Lisp 的界線只有參數和回傳值，「剛好多留一個值」「不能留下 raw value」這些規則只要在函式的邊界上守住，寫錯也比較好查。
- 代價：每次多一組 `call` 和 `ret`。組合語言只能透過參數拿到 Lisp 的值，讀不到 Lisp 的 local。
- 沒選的做法：像 `(asm (ldarg 0) (pushi 1) (fxadd))` 這樣直接嵌。省掉 `call` 和 `ret`，適合很短、又在迴圈裡的東西。但 compiler 要能讀組合語言的指令，還要讓它引用 Lisp 的變數（變數在第幾格 local 是 compiler 決定的）；它有沒有剛好留一個值、有沒有留下 raw value，compiler 檢查不了，寫錯了到執行時才壞；最佳化的 pass 也要知道不能動這一段。之後量出來某個 `extern` 函式真的是瓶頸，再考慮加。

## 需要 assembler 配合的事

assembler 還沒有放進 repo，但寫法已經有提案，見 [assembler.md](../assembler.md)。compiler 原本的四個要求和那份提案的答案：

- **label 可以用哪些字元**：只有英文字母、數字、`_`、`.`，不能用數字開頭。Lisp 的名字會有 `-`、`?`、`!`，所以 compiler 不拿 Lisp 的名字當 label，而是把函式編號（負責人決定，12/16）：
  - 函式（包括 `lambda`）的 label 是 `程式名.fn編號`，例如 `bad.fn0`、`bad.fn1`（2026-12-20 依目前的實作改，原本是 `bad.f0`）。
  - compiler 在函式裡產生的 label（分支、迴圈）是函式的 label 加上 `.b` 和 block 的編號，例如 `bad.fn3.b0`。`b0` 是函式開頭的 block，自己呼叫自己的 tail call 跳回這裡（2026-12-20 依目前的實作改，原本是 `bad.f3.0`）。
  - 設定全域變數初始值的函式不編號，label 是 `程式名.init`，它的 block 是 `程式名.init.b編號`（2026-12-20 依目前的實作寫上）。
  - 全域區的 label 是 `程式名.globals`，常數池是 `程式名.k編號`，見「需要 OS 配合的事」和 [codegen.md](codegen.md)「常數」（2026-12-20 依目前的實作寫上）。
  - 函式的 label 旁邊目前不寫原本的名字（2026-12-20 依目前的實作改，原本定了寫成 `bad.f3:  ; make-adder` 這樣的註解）。
  - 程式名是原始檔的檔名第一個 `.` 前面那段，不含資料夾：`bad.lisp`、`src/bad.lisp` 的程式名都是 `bad`，`a.b.lisp` 的程式名是 `a`（2026-12-20 依目前的實作寫上，`main.rs` 用 `Path::file_prefix`）。
  - 程式名只能用 ASCII 的英文字母、數字、`_`，不能用數字開頭，不符合時 compiler 報錯，不產生輸出檔。比 assembler 的 label 規則少一個 `.`，因為 `.` 是程式名和後面部分的分隔。檢查的是程式名，不是整個檔名，所以副檔名的 `.` 不影響。
  - 好處：永遠不會撞名，compiler 不用換字元，也不用檢查換完有沒有撞名。
  - 代價：模擬器和 IDE 只顯示 `bad.fn3`。組合語言檔裡目前也沒有註解，除錯時要自己數是第幾個函式，才知道是哪個。
  - 沒選的做法：照一張表把 `-`、`?`、`!` 換成 `_`、`_p`、`_x`，換完撞名就報錯。label 看得懂，但多一張表和一個撞名檢查。
- **`call f, 2`、`settag char`、`tagp cons` 這些寫法**：assembler 照規格檔每條指令的寫法收，都支援。
- **多支程式和 OS 怎麼合成一份 `.hex`**：所有檔案一次交給 assembler，共用一份 label 表，重複的 label 會報錯。所以 compiler 自動在每個 label 前面加程式的名字。
- **程式碼超過 64 KB 的檢查**：由 assembler 做，因為只有它知道最後的位址。

本檔例子裡的寫法（`;` 註解、`名字:` 當 label、逗號分開運算元）和那份提案一致。

## 需要 OS 配合的事

- **程式從哪裡開始**（負責人決定，12/16）：compiler 產生的起始 label 叫 `程式名.start`，例如 `bad.start`。OS 用這個名字找到程式的進入點。起始程式先設 `GB`、呼叫設定全域變數初始值的函式，再呼叫 `main`。它不會和函式的 `bad.fn3`、`bad.fn3.b0` 撞名，也和手寫程式「程式名.用途」的寫法一致。沒選的寫法：只用程式名（`bad`），最短，但看不出它是進入點。
- **`main` 回傳之後做什麼**（負責人決定，12/16）：起始程式丟掉 `main` 的回傳值，然後一直呼叫系統呼叫 `yield`（[os.md](../os.md) 的 8b）空轉：

  ```text
  call   bad.fn0, 0  ; main，編號只是示意
  drop             ; 丟掉 main 的回傳值
  L_idle:
  pushi  0         ; yield 的編號
  trap   user
  jmp    L_idle
  ```

  - 好處：OS 不用多寫任何東西，v1 就能用。到 X1，`yield` 會切換到下一個 task，做完的 task 幾乎不佔時間。
  - 代價：做完的 task 不會消失，它的 stack 和 heap 一直佔著。
  - 沒選的做法：加一個 `exit` 系統呼叫，讓 OS 結束這個 task。語意清楚，X1 可以收回記憶體；但 v1 只有一個 task，`exit` 之後也只能 `halt`，和出錯的路分不太出來，OS 在 12/22 前也多一塊工作。之後要收回記憶體時再加。
  - 也沒選：讓 `ret` 在 `FP` = 0 時觸發 BAD_FRAME，由 OS 當成「做完了」。[os.md](../os.md) 第 4 題定了出錯一律 `halt`，BAD_FRAME 又是真的錯誤，兩者會混在一起。
- **全域區放哪裡、多大**（負責人決定，12/16）：照 [os.md](../os.md) 第 3a 題，`GB` 由程式自己設。compiler 在輸出裡留全域區，前面一格放格數：

  ```text
  .word  N         ; 全域變數有幾個
  bad.globals:
  .word  22, 22, ... ; N 個，22 是 SPECIAL unbound，GC 掃到也安全（12/20 改，原本填 FIXNUM 0）
  ```

  起始程式把 `GB` 設成 `程式名.globals`（例如 `bad.globals`）的位址，再呼叫設定全域變數初始值的函式。X1 的 GC 從 `GB − 4` 讀出格數，掃 `GB` 起的 N 格。
  - 好處：OS 不用維護任何表，全域區自己帶著大小，加程式不用改 OS。
  - 代價：「`GB` 前面那一格是格數」是一條約定，硬體不檢查，寫錯 GC 會掃錯範圍。彩虹貓不配置記憶體，GC 不會在它身上跑，所以只有 Lisp 程式要遵守。
  - 沒選的做法：compiler 輸出 `.equ 程式名.nglobals, N`，OS 的 task 表引用它。GC 不用讀程式的記憶體，但每加一支程式 OS 的表就要多一個名字。
- **stack 和 heap 多大**：由 OS 決定，compiler 不管。
- **UNIMPL handler 要做 `tailcall`、`tailcallc`**：compiler 會輸出這兩條 `[opt]` 指令，min 版 CPU 上要由 handler 用軟體搬 frame。搬的方法照規格檔（v0.2.4 的 `tailcall`，2026-12-11 提案）：先讀出 saved FP、saved ENV、return PC，再由低往高把新參數搬到 frame 的底（`FP − 4 × 舊 argc`）開始的位置，`FP` 移到「底 + 4 × 新 argc」並寫回 header 和新的 argc，`SP` = `FP` + 16。
