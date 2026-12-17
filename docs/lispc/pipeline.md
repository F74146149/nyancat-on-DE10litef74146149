# compiler 的結構和中間表示法

> Lisp compiler 設計的一部分，從 `docs/lisp-compiler.md` 拆出來（2026-12-17），拆的時候內文沒有改；同日之後加的小節見 README 的修改紀錄。狀態、要決定的事和修改紀錄見 [README.md](README.md)。

## compiler 的結構

六個部分，順序執行（負責人決定，12/17，見下面「中間表示法」）：

1. **讀取**：把原始碼的文字變成巢狀的 list。`(+ 1 (f x))` 變成 `["+", 1, ["f", "x"]]` 這種資料。
2. **建 AST**（程式裡叫 HIR）：看 list 的第一個元素決定是哪一種寫法，建成對應的節點（`if` 節點、呼叫節點、`let` 節點……）。名字在這一步查表，決定是參數、local、environment、全域還是函式。寫錯的程式（沒定義的名字、參數數量不對）在這一步報錯。
3. **HIR 的 pass**：語意檢查、assignment conversion、closure conversion，每個 pass 讀 HIR、產生新的 HIR。
4. **MIR**：把 HIR 變成 ANF：每個中間結果都有自己的名字，分支用 block 參數接起來。MIR 裡的值全部是 tagged value。最佳化在這一層做，見[optimization.md](optimization.md)「最佳化」一節。
5. **LIR**：決定每個值放在哪裡，並把每個運算展開成指令。tag、untag 和 raw value 到這一步才出現。展開的樣式照 [codegen.md](codegen.md) 各節。
6. **輸出**：把指令寫成組合語言文字檔。

編譯時要一張表記錄「每個名字放在哪裡」。一個名字只會是五種之一：

| 名字是什麼 | 放在哪裡 | 讀的指令 | 寫的指令 |
| --- | --- | --- | --- |
| 函式的參數 | frame 的參數區 | `ldarg n` | `starg n` |
| `let` 的變數 | frame 的 local 區 | `ldlocal n` | `stlocal n` |
| 被 `lambda` 抓進來的外層變數 | environment 物件 | `ldenv n` | （不允許寫） |
| 全域變數 | 全域區（`GB` 起算） | `ldglobal n` | `stglobal n` |
| 最外層定義的函式 | 程式碼的 label | 見[codegen.md](codegen.md)「函式呼叫」 | （不允許寫） |

有兩件事要看完整個函式才知道。有了 AST，它們在產生指令之前就能先算好，不用把輸出先存起來：

- 函式開頭的 `enter n`：`n` 是這個函式用到的 local 格數，見下面「MIR 的值放在哪裡」。
- `lambda` 抓了哪些外層變數。

沒選的做法：原本提案的「一趟做完」，原始碼只讀一次、沒有中間表示法。它比較短，但每個最佳化都要擠進產生指令的那個函式裡，很快就難以修改。

### 中間表示法（負責人決定，2026-12-17）

HIR 之後先變成 MIR，再變成 LIR，最後才輸出指令。

- 好處：MIR 的每個中間結果都有名字，最佳化（egg、tail call、刪掉沒用到的程式）在這一層比較好做。
- 代價：SLM32 是堆疊機，指令只從 stack 頂端拿值，所以 LIR 要決定每個有名字的值放在哪裡（下一小節）。要寫的東西比直接產生指令多，第一次能在模擬器上跑的時間比較晚。
- 沒選的做法：直接從 HIR 產生指令，一個遞迴的函式照 [codegen.md](codegen.md) 各節的樣式輸出，子節點就遞迴呼叫自己。堆疊機不用分配暫存器，所以這樣最快能跑；代價是最佳化要在 HIR 上做。

### 第一版先打通到輸出（負責人決定，2026-12-17）

先讓沒有 `lambda` 的程式走完 HIR → MIR → LIR → 組合語言，交給 assembler，在模擬器上跑起來；assignment conversion 和 closure conversion 之後再補。

- 第一版遇到 `lambda` 報「還沒支援」。named let 在 HIR 裡變成 `LetRec` 加 `lambda`，所以也一樣；迴圈先用 `while`。
- 好處：每一層都能早點用真的程式測，哪一層有 bug 比較快看出來。`while`、全域變數、函式呼叫、內建運算都能先用。
- 代價：MIR 要先替 closure 留好位置（建立 closure、讀 environment、呼叫 closure），不然之後補 closure 時可能要改 MIR 的形狀。
- 沒選的做法：照 `backend.rs` 的順序，先做完 assignment conversion 和 closure conversion 再做 MIR。HIR 完整之後 MIR 一次設計好；代價是要等兩個 conversion 都做完，才第一次在模擬器上跑起來。

### MIR 的形狀（負責人決定，2026-12-17）

- **一個函式一份 MIR**：最外層的每個函式各一份，設定全域變數初始值的那個函式也一份。
- **變數和暫存值分開**：
  - 變數：原始碼的參數和 `let` 變數，用「讀變數」「寫變數」存取，可以寫很多次，`set!` 就是寫變數。
  - 暫存值：中間結果，例如 `(+ i 1)` 的結果，只定義一次（SSA）。
  - 為什麼：從 HIR 轉過來幾乎一對一，也剛好配合下一小節「每個值都放進 local」：變數本來就是一格 local。Cranelift 的 `Variable`、LLVM 的 `alloca`／`load`／`store` 也是這樣。
  - 代價：做最佳化之前，要先把變數轉成 SSA，不然變數的讀寫會擋住一些改寫。這可以之後再加一個 pass，MIR 不用改。
  - 沒選的做法：全部都是 SSA，轉 MIR 時就把被改的變數拆成好幾個版本，迴圈開頭用 block 參數接（SSA construction，例如 Braun 等人的演算法）。MIR 一開始就是乾淨的 SSA，但 HIR → MIR 要多寫一整個演算法。
- **block 和結尾**：每個 block 是一串指令，最後接一個結尾：
  - `jump B(值...)`：無條件跳到 B，帶值給 B 的參數。
  - `branch c, B1, B2`：`c` 是 `#nil` 就去 B2，否則去 B1，對到 `brnil`（只有 `#nil` 算假）。
  - `return 值`。
- **`if`、`and`、`or` 的結果用 block 參數接回來**：兩個分支各自 `jump join(值)`。
  - 為什麼：暫存值全部維持 SSA，之後做最佳化比較乾淨。
  - 代價：block 要有參數、跳躍要帶值；LIR 要在跳之前把值寫進參數那一格。
  - 沒選的做法：compiler 開一個看不見的變數，兩個分支各寫它，後面再讀。第一版的 MIR 就不需要 block 參數；代價是 `if` 的結果不是 SSA，要等「把變數轉成 SSA」的 pass 才變成 block 參數。第一版每個值都放進 local，所以兩種做法產生的指令一樣。
- **只有 `jump` 能帶參數，`branch` 的兩個目標都沒有參數**：
  - 為什麼：堆疊機的 `brnil` 跳之前，沒辦法只替其中一邊寫參數，所以 LIR 不用處理這件事。
  - 代價：有時候要多一個只有 `jump` 的小 block。例如 `(and a b)`：`a` 是 `#nil` 時要先跳到一個小 block，再 `jump join(#nil)`。
  - 沒選的做法：`branch` 也能帶參數，block 比較少；代價是 LIR 要自己在中間插一個小 block 先寫參數（edge splitting）。Cranelift 是這樣做，但它是暫存器機器，跳之前可以先搬值。
- **計算順序在 HIR → MIR 這一步就定死了**：ANF 把每個中間結果照順序排好，LIR 不能再改。內建運算的運算元由左到右，函式的參數由右到左（[codegen.md](codegen.md)「函式呼叫」）。先算哪個也決定先觸發哪個 trap，見 [optimization.md](optimization.md)「最重要的規定：trap 行為不能變」。
- 暫存值和變數怎麼編號、block 和指令用什麼資料結構存，是負責人寫程式時的選擇，不影響輸出的指令。

### MIR 的值放在哪裡（負責人決定，2026-12-17）

- **第一版每個值都放進 local**：每個 MIR 的值分到 frame 裡自己的一格 local，算出來就 `stlocal`，用的時候 `ldlocal`。好處是規則只有一條，最快能跑。代價是每個中間結果多一條 `stlocal`、一條 `ldlocal`，frame 也變大。
- **之後的最佳化（stackify）**：只用一次、而且剛好下一個就用到的值留在 stack 上，不分配 local。這是 LIR 的事，不用改 MIR。
- **格子不重用，超過 255 格時報錯**：`enter`、`stlocal`、`ldlocal` 的格數是 `U8`，一個函式最多 255 格。超過時 compiler 報錯，寫的人把函式拆小。沒選的做法：一個值最後一次被用到之後，把它的格子給後面的值用；要先算出每個值最後一次被用到的位置。
- **raw value 不放進 local**：MIR 的值全部是 tagged value；raw value 只出現在 LIR 展開單一運算的那幾條指令裡（例如 `mem-set!` 的 `fixraw` 到 `store_32`），從頭到尾留在 stack 上。raw value 如果放進 local，用完之後那一格還留著它，下一次 GC 掃到就會把它當成指標，見[codegen.md](codegen.md)「和 GC 的約定」。
