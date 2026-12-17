# compiler 的結構和中間表示法

> Lisp compiler 設計的一部分，從 `docs/lisp-compiler.md` 拆出來（2026-12-17），內文沒有改。狀態、要決定的事和修改紀錄見 [README.md](README.md)。

## compiler 的結構

六個部分，順序執行（負責人決定，12/17，見下面「中間表示法」）：

1. **讀取**：把原始碼的文字變成巢狀的 list。`(+ 1 (f x))` 變成 `["+", 1, ["f", "x"]]` 這種資料。
2. **建 AST**（程式裡叫 HIR）：看 list 的第一個元素決定是哪一種寫法，建成對應的節點（`if` 節點、呼叫節點、`let` 節點……）。名字在這一步查表，決定是參數、local、environment、全域還是函式。寫錯的程式（沒定義的名字、參數數量不對）在這一步報錯。
3. **HIR 的 pass**：語意檢查、assignment conversion、closure conversion，每個 pass 讀 HIR、產生新的 HIR。
4. **MIR**：把 HIR 變成 ANF：每個中間結果都有自己的名字，分支用 block 參數接起來。MIR 裡的值全部是 tagged value。最佳化在這一層做，見[optimization.md](optimization.md)「最佳化」一節。
5. **LIR**：決定每個值放在哪裡，並把每個運算展開成指令。tag、untag 和 raw value 到這一步才出現。展開的樣式照下面各節。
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
- 沒選的做法：直接從 HIR 產生指令，一個遞迴的函式照下面各節的樣式輸出，子節點就遞迴呼叫自己。堆疊機不用分配暫存器，所以這樣最快能跑；代價是最佳化要在 HIR 上做。

### MIR 的值放在哪裡（負責人決定，2026-12-17）

- **第一版每個值都放進 local**：每個 MIR 的值分到 frame 裡自己的一格 local，算出來就 `stlocal`，用的時候 `ldlocal`。好處是規則只有一條，最快能跑。代價是每個中間結果多一條 `stlocal`、一條 `ldlocal`，frame 也變大。
- **之後的最佳化（stackify）**：只用一次、而且剛好下一個就用到的值留在 stack 上，不分配 local。這是 LIR 的事，不用改 MIR。
- **格子不重用，超過 255 格時報錯**：`enter`、`stlocal`、`ldlocal` 的格數是 `U8`，一個函式最多 255 格。超過時 compiler 報錯，寫的人把函式拆小。沒選的做法：一個值最後一次被用到之後，把它的格子給後面的值用；要先算出每個值最後一次被用到的位置。
- **raw value 不放進 local**：MIR 的值全部是 tagged value；raw value 只出現在 LIR 展開單一運算的那幾條指令裡（例如 `mem-set!` 的 `fixraw` 到 `store_32`），從頭到尾留在 stack 上。raw value 如果放進 local，用完之後那一格還留著它，下一次 GC 掃到就會把它當成指標，見[codegen.md](codegen.md)「和 GC 的約定」。
