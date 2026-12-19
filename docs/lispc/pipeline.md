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
- **計算順序在 HIR → MIR 這一步就定死了**：ANF 把每個中間結果照順序排好，LIR 不能再改。內建運算的運算元由左到右，函式的參數由右到左（[codegen.md](codegen.md)「函式呼叫」）。不開最佳化時，先算哪個也決定先觸發哪個 trap；最佳化可以在程式的錯（第 4 類 trap）之間調順序，見 [optimization.md](optimization.md)「最重要的規定：哪些 trap 可以變」。
  - **呼叫 closure 時，被呼叫的值最後算**（負責人決定，2026-12-19）：`(<g> <x> <y>)` 先由右到左算完 `<y>`、`<x>`，最後才算 `<g>`，照 [codegen.md](codegen.md)「函式呼叫」的樣式。
    - 為什麼：`callc` 要 closure 在 `arg0` 的上面（`... arg1 arg0 closure`），最後算的值剛好在 stack 頂端，不用搬。
    - 代價：被呼叫的值裡的副作用和 trap 發生在參數之後，例如 `((make-adder 1) (car p))` 是 `car` 先 trap。
    - 沒選的做法：先算被呼叫的值。第一版每個值都放進 local，產生的指令一樣多；但 stackify 之後它壓在參數下面，`callc` 之前要先存進一格 local 再讀回來。呼叫最外層的函式、`extern` 用 `call`，要呼叫誰寫在指令裡，沒有這個問題。
  - **呼叫的參數照原始碼的順序存**（負責人決定，2026-12-19）：呼叫指令和 tail call 的參數列表第 i 個就是第 i 個參數，和計算順序無關。計算順序由 HIR → MIR 決定（由右到左），LIR 輸出時把列表倒過來 push。
    - 為什麼：和「MIR 印成文字」的印法一致，讀 MIR 時第 i 個就是第 i 個參數，不用記哪裡是倒的。
    - 代價：產生指令的地方要記得倒過來 push。
    - 沒選的做法：照計算順序（push 的順序）存，LIR 照順序 push 就好；代價是 MIR 裡的參數列表和原始碼相反，印的時候和最佳化的 pass 都要倒過來看。
- **運算元可以是暫存值或常數**：常數就是 HIR 的四種（整數、`#nil`、`#t`、字元）。`(+ x 1)` 是一條 `t1 = add t0, 1`；`jump`、`branch`、`return` 帶的也是運算元，所以可以寫 `jump b4(#nil)`。
  - 為什麼：LIR 遇到常數時直接在用到的地方輸出 `pushi`，不佔 local，比較不會碰到 255 格的上限，指令也少。
  - 代價：每個用到運算元的地方都要處理「暫存值」「常數」兩種情況。
  - 沒選的做法：運算元只能是暫存值，常數要先用一條指令放進暫存值。每個運算元都一樣，但每個常數都多佔一格 local。
- **變數分成兩種：第 n 個參數、第 k 個 `let` 變數**：讀寫變數的指令直接寫是哪一種。參數的 `n` 就是 `ldarg n`、`starg n` 的 `n`；`let` 變數各佔一格 local。`let-word` 的兩個名字也是 `let` 變數。
  - 為什麼：LIR 一看就知道用哪一組指令，不用查表。
  - 代價：HIR → MIR 開新變數時就要分是哪一種；之後把變數轉成 SSA 的 pass 也要處理兩種。
  - 沒選的做法：只有一種變數編號，函式裡記一張表寫每個變數是參數還是 `let` 變數，LIR 再查表。
  - HIR 的 `LocalId` 是整支程式一起編的，轉 MIR 時每個函式用一張對照表把 `LocalId` 換成 MIR 的變數；這張表只在轉換時用，不放進 MIR。
- **`let-word` 是一條特別的指令，直接寫兩個變數**：讀位址上的字，高半寫進一個 `let` 變數、低半寫進另一個，不定義暫存值。文件規定只能讀一次記憶體（[codegen.md](codegen.md)「32 位元的字」），所以不能拆成 `mem-hi`、`mem-lo` 兩次讀。
  - 為什麼：「每條指令最多定義一個暫存值」不用改；文件的指令樣式本來就是 `stlocal i`、`stlocal i+1`。
  - 代價：它是唯一一條會寫變數的運算指令，之後做最佳化要特別處理；不過它會讀記憶體，本來就不能搬動或刪掉。
  - 沒選的做法：指令可以定義好幾個暫存值，`let-word` 定義兩個，再用兩條寫變數的指令寫進去。比較通用，但每條指令都要處理「結果有幾個」，現在只有 `let-word` 用得到。
- **指令有哪些**（照 HIR 的每一種寫法對過）：讀、寫變數；讀、寫全域變數；把最外層的函式做成 closure（`pushnil`、`makeclosure`）；三種呼叫：呼叫最外層的函式（`call`）、呼叫 `extern`（`call` 組合語言的 label）、呼叫一個 closure 值（`callc`）；內建運算（直接用 HIR 的 `PrimOpKind`）；`let-word`。會產生值的指令各定義一個暫存值；寫變數、寫全域變數、`let-word` 不定義。`set!`、`while` 的結果直接用常數 `#nil`。`if`、`while`、`begin`、`let` 只變成 block 和跳躍，不需要新的指令。
- **程式和函式要記的東西**：程式有每個最外層函式的 MIR（索引是 HIR 的 `FuncId`），另外一份設定全域變數初始值的函式，和全域變數的個數。函式記參數、`let` 變數、暫存值各有幾個（block 參數也是暫存值），所有 block，和從哪個 block 開始；LIR 用這些數量算 `enter n` 和檢查 255 格。
- 暫存值和變數怎麼編號、block 和指令用什麼資料結構存，是負責人寫程式時的選擇，不影響輸出的指令。

### MIR 印成文字（負責人決定，2026-12-17）

MIR 可以印成像組合語言的文字，除錯時看，測試也拿它和手寫的答案比（像 `parse.rs` 比 AST）。印的函式由負責人寫。

- 為什麼：block 一多，`#[derive(Debug)]` 的巢狀輸出很難看出跳來跳去的關係。
- 代價：多寫一個印的函式；資料結構改了，印的函式和測試的答案也要跟著改。

例子：

```lisp
(define (sum n)
  (let ((s 0))
    (while (< 0 n)
      (set! s (+ s n))
      (set! n (- n 1)))
    s))
```

```text
fn f0 sum (args 1, lets 1, temps 8) entry b0
b0:
  set l0, 0
  jump b1
b1:
  t0 = get a0
  t1 = lt 0, t0
  branch t1, b2, b3
b2:
  t2 = get l0
  t3 = get a0
  t4 = add t2, t3
  set l0, t4
  t5 = get a0
  t6 = sub t5, 1
  set a0, t6
  jump b1
b3:
  t7 = get l0
  return t7
```

| 東西 | 寫法 | 例子 |
| --- | --- | --- |
| 參數、`let` 變數、暫存值、block | `a`、`l`、`t`、`b` 加編號 | `a0`、`l0`、`t3`、`b2` |
| 常數 | 照 Lisp 的寫法 | `1`、`#nil`、`#t`、`#\A` |
| 讀、寫變數 | `get`、`set` | `t0 = get a0`、`set l0, t4` |
| 讀、寫全域變數 | `getglobal`、`setglobal`，全域變數寫成 `g` 加編號 | `t1 = getglobal g0` |
| 內建運算 | `PrimOpKind` 的名字改成小寫，用 `_` 隔開 | `add`、`num_eq`、`is_null`、`mem_set2` |
| 三種呼叫 | `call f2(...)`、`call e0(...)`、`callc t5(...)` | `t4 = call f2(t1, t0)` |
| 函式做成 closure | `closure` | `t2 = closure f1` |
| `let-word` | `letword 高半, 低半, 位址` | `letword l0, l1, t3` |
| block 參數 | 寫在 block 名字後面 | `b4(t8):` |
| 結尾 | `jump`、`branch`、`return` | `jump b4(#nil)`、`branch t1, b2, b3` |
| 函式的第一行 | `fn`、編號、原本的名字、三個數量、從哪個 block 開始 | 設定初始值的函式寫成 `fn init` |

- 呼叫的參數照原始碼的順序印，第 0 個參數在最前面。參數是由右到左算的，所以括號裡的暫存值編號是倒過來的，例如 `call f2(t1, t0)`；這是在 MIR 裡檢查計算順序的方法。
- 內建運算的運算元照原始碼的順序印：`(< 0 n)` 是 `lt 0, t0`。

### MIR 的值放在哪裡（負責人決定，2026-12-17）

- **第一版每個值都放進 local**：每個 MIR 的值（暫存值和 `let` 變數；常數不算，參數在參數區）分到 frame 裡自己的一格 local，算出來就 `stlocal`，用的時候 `ldlocal`。好處是規則只有一條，最快能跑。代價是每個中間結果多一條 `stlocal`、一條 `ldlocal`，frame 也變大。
- **之後的最佳化（stackify）**：只用一次、而且剛好下一個就用到的值留在 stack 上，不分配 local。這是 LIR 的事，不用改 MIR。
- **格子不重用，超過 255 格時報錯**：`enter`、`stlocal`、`ldlocal` 的格數是 `U8`，一個函式最多 255 格。超過時 compiler 報錯，寫的人把函式拆小。沒選的做法：一個值最後一次被用到之後，把它的格子給後面的值用；要先算出每個值最後一次被用到的位置。
- **raw value 不放進 local**：MIR 的值全部是 tagged value；raw value 只出現在 LIR 展開單一運算的那幾條指令裡（例如 `mem-set!` 的 `fixraw` 到 `store_32`），從頭到尾留在 stack 上。raw value 如果放進 local，用完之後那一格還留著它，下一次 GC 掃到就會把它當成指標，見[codegen.md](codegen.md)「和 GC 的約定」。
