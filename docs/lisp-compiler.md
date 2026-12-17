# Lisp compiler 設計（提案）

Dec 8, 2026 · [Brian Duan](https://github.com/iceice666)

> **狀態**：整份都是提案，還沒有任何 compiler 的程式碼。照 [ai-policy.md](ai-policy.md)（2026-12-09），compiler 的程式由負責人自己寫，測試可以用 AI 寫，所以這裡只有設計，沒有實作。文中標「還沒定」的事要由負責人或全組決定，整理在最後一節。

這份文件回答三件事：compiler 接受哪些 Lisp 寫法、每一種寫法變成哪一段 SLM32 指令、compiler 需要 assembler 和 OS 配合什麼。指令的定義以 [slm32-v0.2.4.toml](slm32-v0.2.4.toml) 為準，本檔和它不一致時以它為準。

## 範圍

spec 原本對 compiler 的要求是：做最簡單的版本，一趟做完，不做最佳化；每一種 Lisp 寫法對應一段固定的堆疊機指令；輸出組合語言，再交給 assembler。

12/8 負責人改了前半句（提案）：先把原始碼建成 AST，再跑幾個 pass 做最佳化，最後才產生指令。理由是現在連 tail call 都沒處理，程式跑不快；負責人也比較熟這種寫法。「每一種寫法對應一段固定的指令」和「輸出組合語言」不變。最佳化有一條硬規定：不能改變程式會不會觸發 trap，見「最佳化」一節。

| 做 | 不做（第一版） |
| --- | --- |
| 整數（FIXNUM）、`#nil`、`#t`、字元 | 浮點數、bignum |
| 函式、區域變數、全域變數 | macro、`eval` |
| `if`、`while`、`and`、`or`、named let | 例外處理、continuation |
| closure（`lambda` 抓外層變數），被抓走的變數也可以 `set!`（assignment conversion） | |
| cons、vector | symbol、`quote` 的 list、字串常數 |
| 直接讀寫記憶體位址（I/O、frame buffer、SDRAM） | 會讓 trap 消失的最佳化 |
| 不改變 trap 行為的最佳化、tail call | |

不做 symbol 和字串常數的原因：它們要在程式映像裡放靜態資料，GC 要知道這些物件不在 heap 裡。資料本身用 assembler 的 `.word` 放得進去（見 [assembler.md](assembler.md)），麻煩的是 GC 那一半。TinyLM 處理的是數字，用不到。

## 工作順序

compiler 輸出的是組合語言，所以它排在兩個工具後面：

1. **assembler**：沒有它，compiler 的輸出變不成 `.hex`。組合語言的寫法（label、註解、立即值）定在 [assembler.md](assembler.md)，是提案。
2. **SLM32 模擬器**：沒有它，編出來的程式沒有地方跑，compiler 就沒辦法測。設計在 [emulator.md](emulator.md)，是提案。
3. **Lisp compiler**。

先寫 compiler 的話，只能產生文字，不能驗證。

什麼時候要能用（提案，2026-12-09）：12/22 前。spec v15 的提案是 12/22 之後所有人新寫的程式都用 Lisp，Bad Apple 播放程式和 TinyLM 都靠這個 compiler；v14 以前它排在最後的 X3。彩虹貓和在 trap 裡執行的程式（OS 核心、GC、各種 handler）還是用組合語言寫。這也讓下面標「還沒定」的事變急。其中最急的是 Lisp 程式怎麼讀寫完整的 32 位元，做法見「32 位元的字」，是提案。

## compiler 的結構

六個部分，順序執行（負責人決定，12/17，見下面「中間表示法」）：

1. **讀取**：把原始碼的文字變成巢狀的 list。`(+ 1 (f x))` 變成 `["+", 1, ["f", "x"]]` 這種資料。
2. **建 AST**（程式裡叫 HIR）：看 list 的第一個元素決定是哪一種寫法，建成對應的節點（`if` 節點、呼叫節點、`let` 節點……）。名字在這一步查表，決定是參數、local、environment、全域還是函式。寫錯的程式（沒定義的名字、參數數量不對）在這一步報錯。
3. **HIR 的 pass**：語意檢查、assignment conversion、closure conversion，每個 pass 讀 HIR、產生新的 HIR。
4. **MIR**：把 HIR 變成 ANF：每個中間結果都有自己的名字，分支用 block 參數接起來。MIR 裡的值全部是 tagged value。最佳化在這一層做，見「最佳化」一節。
5. **LIR**：決定每個值放在哪裡，並把每個運算展開成指令。tag、untag 和 raw value 到這一步才出現。展開的樣式照下面各節。
6. **輸出**：把指令寫成組合語言文字檔。

編譯時要一張表記錄「每個名字放在哪裡」。一個名字只會是五種之一：

| 名字是什麼 | 放在哪裡 | 讀的指令 | 寫的指令 |
| --- | --- | --- | --- |
| 函式的參數 | frame 的參數區 | `ldarg n` | `starg n` |
| `let` 的變數 | frame 的 local 區 | `ldlocal n` | `stlocal n` |
| 被 `lambda` 抓進來的外層變數 | environment 物件 | `ldenv n` | （不允許寫） |
| 全域變數 | 全域區（`GB` 起算） | `ldglobal n` | `stglobal n` |
| 最外層定義的函式 | 程式碼的 label | 見「函式呼叫」 | （不允許寫） |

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
- **raw value 不放進 local**：MIR 的值全部是 tagged value；raw value 只出現在 LIR 展開單一運算的那幾條指令裡（例如 `mem-set!` 的 `fixraw` 到 `store_32`），從頭到尾留在 stack 上。raw value 如果放進 local，用完之後那一格還留著它，下一次 GC 掃到就會把它當成指標，見「和 GC 的約定」。

## 最重要的一條規則

**每個運算式編完之後，operand stack 剛好多一個值。**

有了這條規則，每種寫法的樣式都可以單獨看：它不用管子運算式裡面做了什麼，只要知道子運算式做完後 stack 頂端多一個結果。`if` 的兩個分支也因此一定留下一樣多的東西。

沒有結果的動作（例如寫記憶體）也要留一個值，統一留 `#nil`。`begin` 裡不是最後一個的運算式，結果用 `drop` 丟掉。

## 語法（2026-12-17）

這一節定原始碼長什麼樣子，也就是「compiler 的結構」第 1、2 步要讀的東西。每種寫法變成什麼指令在下一節。

### 詞法

- **空白**：空格、tab、換行分開 token。`(`、`)` 自己就是一個 token，前後不用空白。
- **註解**：`;` 到行尾（負責人決定，12/17）。
- **整數**：十進位，例如 `42`、`-7`；十六進位，例如 `#xFF`（負責人決定，12/17）。`#x` 後面接 `0`–`9`、`a`–`f`、`A`–`F`，不能加負號。範圍是 FIXNUM 的 29 位元：−268435456 到 268435455（`#xFFFFFFF`），超出範圍時報錯。一個 32 位元的像素字放不進一個整數，要照「32 位元的字」拆成兩個 16 位元，例如 `(mem-set2! addr #xFFFF #x0000)`。
- **`#nil`、`#t`**：假和真，只有 `#nil` 算假（負責人決定，12/17）。
- **字元**：`#\` 接一個看得見的字元，例如 `#\A`、`#\(`、`#\;`；或接三個名稱之一：`#\space`（32）、`#\newline`（10）、`#\tab`（9）（負責人決定，12/17）。
  - 怎麼分（負責人決定，12/17）：`#\` 後面如果接著兩個以上的英文字母，整串要是三個名稱之一，否則報錯，例如 `#\spcae`。其他情況只讀一個字元，所以 `#\a)` 是字元 `a` 後面接 `)`。
  - 為什麼加名稱：空白、換行、tab 不是看得見的字元，沒有名稱就寫不出來，只能寫 `(integer->char 32)`，比較難讀。以後要再加名稱，舊的程式不受影響，因為現在拼錯的名稱會報錯，不會被讀成別的東西。
- **名字**：只能用英文字母、數字和 `+`、`-`、`*`、`/`、`<`、`>`、`=`、`?`、`!`、`_`（負責人決定，12/17）。用到表外的字元時報錯。一個 token 寫得像整數就是整數，否則就是名字，所以 `-7` 是整數，`-` 和 `-x` 是名字。
  - 為什麼列出可以用的字元：規則短，打錯字元時馬上報錯。表裡已經有內建運算的名字用到的字元（`+`、`<=`、`char->integer`、`set-car!`、`null?`）。以後要加字元，舊的程式不受影響。
  - 沒選的做法：列出不能用的字元（空白、`(`、`)`、`;`、`"`、`'` 以外都可以，不能用 `#` 開頭），比較像 Scheme。代價是 `a.b`、`x|y` 這種名字也會被接受。
  - 名字分大小寫（負責人決定，12/17）：`Foo` 和 `foo` 是兩個不同的名字，`Define` 也不是保留字。這和現在的 Scheme（R7RS）一樣，parser 照原樣比對字串就好。沒選的做法是讀進來時全部轉成小寫，像舊的 Lisp；代價是 parser 多一步，錯誤訊息裡的名字也會和原始碼寫的不一樣。
- **label**：只出現在 `extern` 的最後，照 [assembler.md](assembler.md) 的 label 規則：英文字母、數字、`_`、`.`，不能用數字開頭，例如 `io.draw_tile`。
- **保留字**：特殊形式的名字（`define`、`extern`、`set!`、`if`、`while`、`and`、`or`、`begin`、`let`、`let-word`、`lambda`）不能當變數或函式的名字（負責人決定，12/17）。
- **內建運算的名字**：`+`、`car`、`make-vector` 這些內建運算的名字，也不能當變數、參數或函式的名字（負責人決定，12/17）。和保留字不同的是，內建運算在語法上是普通的名字（見下面「幾點說明」），`(car x)` 的 `car` 要讀得進來，所以 parser 不擋；在建 AST 時，遇到綁定名字的地方（`define`、`extern` 的名字，函式和 `lambda` 的參數，`let`、named let、`let-word` 的名字）才報錯。
  - 好處：看到 `(car x)` 就一定是內建運算，不用查作用域；讀程式的人也不會被同名的變數搞混。
  - 沒選的做法：區域變數優先，像 Scheme 一樣可以遮住內建運算。代價是 `(let ((car 1)) (car x))` 在編譯時不會報錯，到執行時才失敗。
- **內建運算不能當成值**：內建運算的名字只能放在呼叫的第一個位置。`(f car)`、`(define g car)` 這種把它當成值的寫法，在建 AST 時報錯（負責人決定，12/17）。要傳出去時自己包一層：`(f (lambda (p) (car p)))`。
  - 好處：compiler 不用多做事，後面的步驟永遠看不到「當成值的內建運算」；也不用決定 `+`、`-`、`make-vector` 這些參數個數不固定的運算要包成幾個參數。以後要開放，原本編得過的程式都還是編得過。
  - 代價：要傳內建運算時多寫一個 `lambda`。現在的程式（彩虹貓、Bad Apple、TinyLM）主要是迴圈和直接呼叫，很少用到。
  - 沒選的做法：compiler 自動把它包成一個 `lambda`，像 Scheme 一樣可以直接傳。代價是每用一次就在執行時配置一個 closure，參數個數不固定的運算也要另外定包成幾個參數。

為什麼用 `#nil`、`#t`，不用 `nil`、`t`：

- `t` 可以當變數名。動畫程式常想用 `t` 當時間或幀數，例如 `(let loop ((t 0)) ...)`。
- `#` 開頭的都是常數：`#nil`、`#t`、`#\A`、`#xFF`。讀取時看到 `#` 就知道不是名字，名字的規則也不用另外扣掉 `nil`、`t`。
- 不用 Scheme 的 `#f`：Scheme 的 `#f` 和空 list `'()` 是兩個不同的值，我們只有一個 `#nil`，它同時是假和空 list。寫成 `#f` 會讓人以為有兩個值。
- 代價：`#nil` 不是標準 Scheme，也不是 Common Lisp 的寫法（Guile Scheme 有），要另外解釋。指令名 `pushnil`、`pusht`、`brnil` 不變。

### EBNF

```ebnf
(* ===== 程式 ===== *)
program      = { toplevel } ;
toplevel     = fun-def | global-def | extern-def ;
fun-def      = "(" "define" "(" name { name } ")" body ")" ;
global-def   = "(" "define" name expr ")" ;
extern-def   = "(" "extern" "(" name { name } ")" label ")" ;

body         = expr { expr } ;

(* ===== 運算式 ===== *)
expr         = literal | name
             | set | if | while | and | or | begin
             | let | named-let | let-word | lambda
             | application ;

set          = "(" "set!" name expr ")" ;
if           = "(" "if" expr expr [ expr ] ")" ;      (* 沒有 else 時結果是 #nil *)
while        = "(" "while" expr body ")" ;
and          = "(" "and" expr expr { expr } ")" ;
or           = "(" "or" expr expr { expr } ")" ;
begin        = "(" "begin" body ")" ;
let          = "(" "let" "(" { binding } ")" body ")" ;
named-let    = "(" "let" name "(" { binding } ")" body ")" ;
binding      = "(" name expr ")" ;
let-word     = "(" "let-word" "(" name name ")" expr body ")" ;
lambda       = "(" "lambda" "(" { name } ")" body ")" ;
application  = "(" expr { expr } ")" ;

(* ===== 詞法 ===== *)
literal      = integer | "#nil" | "#t" | char ;
integer      = decimal | hex ;
decimal      = [ "-" ] digit { digit } ;
hex          = "#x" hex-digit { hex-digit } ;
char         = "#\" ( char-name | visible-char ) ;   (* 後面接兩個以上的英文字母時一定是 char-name，否則報錯 *)
char-name    = "space" | "newline" | "tab" ;
name         = name-char { name-char } ;              (* 不能是整數、保留字 *)
name-char    = letter | digit
             | "+" | "-" | "*" | "/" | "<" | ">" | "=" | "?" | "!" | "_" ;
letter       = "a" | ... | "z" | "A" | ... | "Z" ;
label        = ( letter | "_" ) { letter | digit | "_" | "." } ;   (* 只出現在 extern 的最後 *)
comment      = ";" { any-char - newline } ( newline | end-of-file ) ;
whitespace   = " " | tab | newline ;                    (* 空白和 comment 可以出現在任兩個 token 之間 *)
visible-char = ? ASCII 33 到 126 的字元 ? ;
digit        = "0" | "1" | "2" | "3" | "4" | "5" | "6" | "7" | "8" | "9" ;
hex-digit    = digit | "a" | "b" | "c" | "d" | "e" | "f"
             | "A" | "B" | "C" | "D" | "E" | "F" ;
```

幾點說明：

- 內建運算（`+`、`car`、`cons`、`mem-set2!`、`make-vector`、`vector-ref`……）在語法上都只是 `application`，讀取時不用認得它們。名字是哪一種、參數數量對不對，在第 2 步建 AST 時查表決定。`(make-vector n)` 省略填的值、`(- a)` 只有一個運算元，也是在這一步處理。
- `let` 和 named let 看第二個元素就分得出來：`(` 是一般的 `let`，名字是 named let。
- `define` 和 `extern` 只能出現在最外層。`(define (f ...) ...)` 是函式，`(define x ...)` 是全域變數，看 `define` 後面是 `(` 還是名字。`extern` 見「和組合語言互通」。
- `set!` 只能改參數、`let` 的變數和全域變數；改函式、`extern` 的名字會報錯。這在第 2 步查表時檢查，EBNF 看不出來。被 closure 抓走的變數也可以改，見 closure 一節的 assignment conversion（12/17）。
- `application` 的第一個元素也可以是運算式，例如 `((make-adder 1) 2)`，見「函式呼叫」。

## 每種寫法對應的指令

下面的 `<x>` 代表「把運算式 x 編出來的指令放在這裡」。label 名稱只是示意。

### 常數

| 寫法 | 指令 |
| --- | --- |
| −32768 到 32767 的整數 | `pushi n` |
| 更大的整數（最多 29 位元） | `pushraw 高16位元`、`pushraw 16`、`rshl`、`pushraw 低16位元`、`ror` |
| `#nil`、`#t` | `pushnil`、`pusht` |
| 字元 `#\A` | `pushi 65`、`settag char` |

大整數那一列：compiler 先算出 tag 過的 32 位元字（數值左移 3 位），再把它切成高低兩半。組出來的位元樣式本身就是合法的 FIXNUM，所以不用 `rawfix`。五條指令中間沒有會觸發 GC 的指令，raw value 不會被 GC 看到。

沒選的做法：把常數放在程式碼旁邊的資料區，用一條 `load_abs` 讀進來。它只要一條指令，資料用 assembler 的 `.word` 也放得進去；代價是 compiler 要多輸出一塊資料區，而且這塊資料要落在 `load_abs` 碰得到的前 64 KB。大整數很少出現，先用五條指令的版本。

### 變數和賦值

讀變數就是上表「讀的指令」。`(set! x <e>)` 是：

```text
<e>
dup
st... n        ; 依 x 的種類用 starg / stlocal / stglobal
```

`dup` 是為了讓 `set!` 留下一個值（規則要求）。

### 算術和比較

運算元由左到右編，因為 `fxsub` 這類指令要「先 push 的當左邊」。

| 寫法 | 指令（在 `<a>` `<b>` 之後） | 備註 |
| --- | --- | --- |
| `(+ a b)`、`(- a b)` | `fxadd`、`fxsub` | 溢位會觸發 OVERFLOW trap |
| `(- a)` | `fxneg` | |
| `(* a b)`、`(/ a b)`、`(mod a b)` | `fxmul`、`fxdiv`、`fxmod` | 這三條是 `[opt]`。硬體沒做的話由 OS 的 UNIMPL handler 模擬，會慢很多 |
| `(= a b)`、`(< a b)`、`(<= a b)`、`(> a b)`、`(>= a b)` | `fxeq`、`fxlt`、`fxle`、`fxgt`、`fxge` | 結果是 `#t` 或 `#nil` |
| `(eq? a b)` | `eq` | 比整個 32 位元 |
| `(not a)`、`(null? a)` | `pushnil`、`eq` | |
| `(logand a b)`、`(logior a b)`、`(logxor a b)` | `rand`、`ror`、`rxor` | 見下面說明 |
| `(shl a n)` | `fixraw`、`rshl` | |
| `(shr a n)` | `fixraw`、`rsar`、`settag fixnum` | |

只有 `+`、`*` 可以接兩個以上的運算元（負責人決定，12/17），由左到右兩個兩個做：`(+ a b c)` 是 `(+ (+ a b) c)`。拆開之後每個 `+`、`*` 都只有兩個運算元，後面的步驟不用處理多個運算元的情況。其他內建運算的參數個數是固定的（`-`、`make-vector` 是一個或兩個），寫錯個數在建 AST 時報錯。

沒選的做法：`-` 也接兩個以上（Scheme 的寫法，`(- a b c)` 是 `(a − b) − c`）；`logand`、`logior`、`logxor` 也接兩個以上。

位元運算的說明：SLM32 沒有 FIXNUM 版的 AND、OR、移位，只有 raw 版。可以直接拿來用，是因為 FIXNUM 的 tag 是 `000`：

- 兩個 FIXNUM 做 `rand`，低 3 位元是 `000 AND 000`，還是 `000`，結果仍是合法的 FIXNUM。`ror`、`rxor` 同理。
- 左移：tag 過的值再往左移，低 3 位元還是 0。移位量要先用 `fixraw` 變成 raw，因為 `rshl` 讀的是 raw 的數字。
- 右移：高位的資料會掉進低 3 位元，所以最後用 `settag fixnum` 把低 3 位元清成 0。

代價：這幾條不檢查型別，也不檢查溢位。傳進不是 FIXNUM 的值會得到沒有意義的結果，不會觸發 trap。

### 條件和迴圈

`(if <c> <a> <b>)`：

```text
<c>
brnil  L_else
<a>
jmp    L_end
L_else:
<b>
L_end:
```

只有 `#nil` 算假，其他值都算真，這和 `brnil` 的定義一致。沒寫 `<b>` 時，`L_else` 後面放 `pushnil`。

`(while <c> <body>...)`：

```text
L_top:
<c>
brnil  L_end
<body>         ; 每個運算式後面接 drop
jmp    L_top
L_end:
pushnil
```

`and`、`or` 可以接兩個以上的運算元（負責人決定，12/17），由左到右算，結果一確定就不算後面的。

`(and <a1> <a2> ... <an>)`：

```text
<a1>
brnil  L_false
<a2>
brnil  L_false
...            ; 最後一個以外，每個運算元後面都接 brnil L_false
<an>
jmp    L_end
L_false:
pushnil
L_end:
```

全部為真時，結果是最後一個運算元的值。

`(or <a1> <a2> ... <an>)`：

```text
<a1>
dup
brtrue L_end
drop
<a2>
dup
brtrue L_end
drop
...            ; 最後一個以外，每個運算元後面都接 dup、brtrue L_end、drop
<an>
L_end:
```

`dup` 是因為 `brtrue` 會把條件 pop 掉，而為真的那個值就是結果。跳到 `L_end` 時 stack 上剩下那個值，走到底時剩下 `<an>` 的值，兩條路都剛好多一個值。

`(begin <a> <b> <c>)`：`<a>`、`drop`、`<b>`、`drop`、`<c>`。

為什麼要有 `while`：純 Lisp 用遞迴寫迴圈，每跑一圈多一層 frame，永遠不結束的畫圖迴圈會把 stack 用完。解法有兩個，`while` 或 tail call。`tailcall` 在 SLM32 是 `[opt]`，硬體沒做就要靠 OS 用軟體搬 frame；`while` 只用 `brnil` 和 `jmp`，一定有。所以第一版一定提供 `while`；tail call 怎麼做見「最佳化」一節。

### 區域變數

`(let ((x <e1>) (y <e2>)) <body>...)`：

```text
<e1>
stlocal i
<e2>
stlocal i+1
<body>
```

每個 `let` 變數分到 frame 裡的一格 local。`let` 結束後這幾格可以給後面的 `let` 重用。函式開頭的 `enter n` 一次把最多會用到的格數配好，並全部填成 `#nil`。填 `#nil` 很重要：GC 掃 stack 時會看到這些格子，裡面不能是垃圾。

`<e1>`、`<e2>` 看不到 `x`、`y`（要等 `<body>` 才看得到），這是一般 `let` 的規則。

### 函式定義

`(define (f a b) <body>...)`：

```text
f:
enter n        ; n 是 0 時省略
<body>
ret
```

`ret` 會把 stack 頂端當成回傳值，丟掉 local、暫存值、frame header 和參數，再把回傳值放回去。所以函式本體照「留一個值」的規則編完，直接接 `ret` 就對了。

### 全域變數（負責人決定，2026-12-17）

寫法：最外層的 `(define x <e>)`。和函式定義的差別只在 `define` 後面接的是名字，還是括號。

```lisp
(define frame-count 0)
(define line-buf (make-vector 40 0))
```

規則：

- 只能寫在最外層。寫在函式、`let`、`lambda` 裡面時報錯；區域變數用 `let`。
- 全域變數照在原始碼出現的順序編號 0、1、2……。讀是 `ldglobal n`，`(set! x <e>)` 是 `<e>`、`dup`、`stglobal n`（見「變數和賦值」）。
- 同一個名字只能定義一次。兩個全域變數撞名、全域變數和函式撞名都報錯。函式的參數和 `let` 的變數可以和全域變數同名，在它們的範圍裡蓋掉全域的那一個。
- closure 不抓全域變數。`lambda` 裡讀寫全域變數直接用 `ldglobal`、`stglobal`，不經過 environment，所以全域變數只有一份。closure 一節的 assignment conversion 也和全域變數無關：全域變數只有一份，在哪裡都可以 `set!`，不用放進盒子。

初始值：compiler 把所有 `(define x <e>)` 的 `<e>` 照原始碼的順序收進一個函式，就是「需要 OS 配合的事」裡起始程式在 `main` 之前呼叫的那一個：

```text
<e0>
stglobal 0
<e1>
stglobal 1
...
pushnil
ret
```

它是一個普通的函式：label 照函式的編號規則取，`<e>` 裡有 `let` 時開頭一樣放 `enter n`。它回傳 `#nil`，起始程式把這個值丟掉。

- `<e>` 可以呼叫任何最外層的函式，定義在前面或後面都可以，因為函式只是 label。
- `<e>` 可以讀寫定義在它上面的全域變數。讀定義在它下面的全域變數時報錯。讀自己也報錯，例如 `(define a a)`。
  - `<e>` 裡的 `lambda` 讀到下面的全域變數也報錯（負責人決定，12/17），就算這個 `lambda` 要等全部的初始值設好才會被呼叫。為什麼：檢查只要走遍整個 `<e>`，不用分哪些部分會在初始化時執行。代價是 `(define h (lambda () counter))` 這種其實安全的寫法也被擋下來，要把 `counter` 搬到上面。沒選的做法：不檢查 `lambda` 的本體，代價是 `(define a ((lambda () b)))` 這種當場呼叫的寫法抓不到，執行時讀到 FIXNUM 0。
  - `<e>` 呼叫的函式讀到下面的全域變數不報錯，因為函式可以呼叫任何最外層的函式（上一點），要抓到得分析整支程式誰呼叫誰。執行時讀到的是 FIXNUM 0。
- `<e>` 可以配置記憶體，例如 `make-vector`。GC 的 root 包括全域區，還沒設定的格子是 FIXNUM 0，GC 掃到也安全。

`(define f (lambda (x) ...))` 和 `(define (f x) ...)` 都可以寫，但意思不同：

- 前者是一個裝著 closure 的全域變數。呼叫時是 `ldglobal`、`callc`，compiler 不檢查參數數量，之後也可以 `set!` 成別的 closure。
- 後者是 label。呼叫時直接 `call`，參數數量在編譯時檢查，不能 `set!`。

好處和代價：

- 好處：和 Scheme 一樣的寫法，和函式定義共用 `define`。初始值可以是任何運算式，所以 buffer 這種要執行時才配置的東西也能直接放進全域變數。
- 代價：初始值是常數也要在執行時設定，每個多兩條指令（`pushi`、`stglobal`）。只在開始時跑一次，影響很小。
- 代價：`<e>` 呼叫的函式如果讀了還沒設定的全域變數，compiler 抓不到。讀到的是全域區一開始的內容 FIXNUM 0，不會觸發 trap。

沒選的做法：

- 只允許常數當初始值，compiler 直接把 tag 過的值寫進全域區的 `.word`，不用設定初始值的函式。比較省，但 buffer 要在 `main` 裡另外 `set!`。而且起始程式已經定了要呼叫設定初始值的函式（12/16）。
- 用 Common Lisp 的 `defvar`。12/16 已經定了用 Scheme 的名字。

### 函式呼叫

呼叫最外層定義的函式 `(f <x> <y>)`：

```text
<y>            ; 參數由右到左編
<x>
call f, 2
```

`call` 規定最後 push 的是第 0 個參數，所以參數要倒著編。compiler 知道 `f` 有幾個參數，數量不對在編譯時就報錯。

呼叫其他東西（變數裡的 closure，或一個會算出 closure 的運算式）`(<g> <x> <y>)`：

```text
<y>
<x>
<g>
callc 2
```

把最外層的函式當成值來用（例如傳給別的函式）：`pushnil`、`makeclosure f`，做出一個沒有 environment 的 closure。內建運算不能這樣用，見「語法」。

代價（Q&A 可能問）：函式的參數是由右到左計算的，內建運算的運算元是由左到右。兩邊不一致，是因為兩種指令對 stack 順序的要求相反。沒選的做法是參數也由左到右算、再把順序反過來，每次呼叫要多好幾條指令。所以程式不能依賴「參數裡的副作用誰先發生」。

### closure

`(lambda (x) <body>...)`，本體用到外層的變數 `n`、`m`：

```text
; 建立 closure 的地方
<讀 n>         ; ldarg / ldlocal / ldenv，看 n 在外層是什麼
<讀 m>
makeenv 2
makeclosure L_lambda

; 本體，放在外層函式的後面
L_lambda:
enter k
<body>         ; x 用 ldarg 0，n 用 ldenv 0，m 用 ldenv 1
ret
```

沒有用到外層變數時，建立的地方只有 `pushnil`、`makeclosure L_lambda`。

做法是「把值複製進去」：建立 closure 的那一刻，把用到的外層變數的值各複製一份，放進一個 environment 物件。之後 closure 讀的是自己那一份。

這帶來一個問題：被 closure 抓走的變數如果再用 `set!` 修改，複製之後有兩份，改了其中一份，另一份不會跟著變，程式的行為會和一般的 Lisp 不一樣。SLM32 的 `stenv` 也解決不了：它只改 closure 自己那份。

#### 被抓走又被修改的變數：assignment conversion（負責人決定，2026-12-17）

12/17 負責人把做法從 12/8 的 `ref`（見下面「沒選的做法」）改成 assignment conversion，`ref`、`deref`、`set-ref!` 也一起拿掉：被 closure 抓走、而且在任何地方被 `set!` 的變數，compiler 自動放進一個盒子。變數本身放的是盒子，closure 抓的也是盒子，外層和 closure 改的是同一個盒子，改哪邊另一邊都看得到。讀這個變數時多讀一次盒子，`set!` 改的是盒子裡的值。只被抓、沒被 `set!` 的變數照舊複製，不放進盒子。

```lisp
(define (make-counter)
  (let ((n 0))
    (lambda ()
      (set! n (+ n 1))
      n)))
```

`n` 被 `lambda` 抓走，又被 `set!`，所以 `n` 放進盒子。

為什麼這樣做：

- 寫法和一般的 Lisp 一樣，不用另外學一套盒子的寫法。
- 有 AST 之後分析不難：名字解析時已經知道每個變數有沒有被抓（HIR 的 `captured`），再看它有沒有被 `set!` 就好。

代價：

- `set!` 會偷偷帶出 heap 配置：看原始碼看不出哪裡會配置記憶體、觸發 GC。這是 12/8 選 `ref` 的主要理由。
- compiler 多一個 pass。

還沒定（負責人決定）：

- 盒子用什麼表示，讀和寫各用哪幾條指令。例如 cdr 放 `#nil` 的 cons，讀是 `car`、寫是 `rplaca`。
- 盒子什麼時候做：參數的盒子在函式開頭做，`let` 的變數在給初始值的時候做，named let 和 `let-word` 的變數怎麼處理。

沒選的做法：

- **`ref`**（12/8 負責人原本選的，12/17 換掉並拿掉 `ref`）：被抓走的變數不能 `set!`，compiler 遇到就報錯；要共用可以改的狀態，程式自己寫 `(ref v)` 做一個盒子（cdr 放 `#nil` 的 cons），用 `(deref r)` 讀、`(set-ref! r v)` 寫。好處是只有 `(ref v)` 會配置記憶體，原始碼裡看得到每一次配置，compiler 也不用多一個 pass。代價是寫法比一般的 Lisp 囉嗦，每次讀都要 `deref`，名字也不是標準的 Scheme。
- 像 Rust 的 `let mut` 一樣，宣告時標記可以改的變數，被抓的 `mut` 變數自動放進盒子。配置看得見一半；代價是用 `while` 寫的迴圈，計數器全部都要標 `mut`。
- environment 一層接一層串起來，不複製。讀外層變數要沿著鏈走，SLM32 的 `ldenv` 只能讀目前這一層。

### `lambda` 呼叫自己（提案）

問題：`lambda` 沒有名字，要呼叫自己就得先拿到自己這個 closure。但 closure 是「建立的那一刻把外層變數複製進去」，那一刻 closure 還沒做出來，沒有東西可以複製。一般的 Scheme 用 `letrec` 先放空位、做好再 `set!` 填回去。12/8 規定被抓走的變數不能 `set!`，這條路走不通；12/17 改成 assignment conversion 之後走得通，但那個名字會被放進盒子，每次進入都要配置一次記憶體。下面的做法不受影響。

12/8 負責人選的做法：讓 `lambda` 有一個只有自己本體看得到的名字。名字表多一種東西「自己」，用兩個固定樣式處理：

| 名字出現在哪 | 指令 | 為什麼對 |
| --- | --- | --- |
| 呼叫的位置 `(self <x>)` | 參數由右到左編，`call L_lambda, n` | 直接 `call` 不改 `ENV`。本體執行時 `ENV` 就是自己的 environment，所以呼叫自己時 environment 自然是對的。不用配置記憶體 |
| 當成值（例如傳給別的函式） | `rdreg env`、`makeclosure L_lambda` | 用目前的 `ENV` 做出一個一模一樣的 closure。`ENV` 是 tagged value，不受 raw value 規則限制。代價是配置一次記憶體 |

限制：

- **只在自己的本體裡直接 `call`**。本體裡如果還有另一個 `lambda` 用到這個名字，執行到內層時 `ENV` 已經是內層的 environment，不能直接 `call`。這時把名字當成值：建立內層 closure 時用第二個樣式做出自己，放進內層的 environment，內層再用 `callc` 呼叫。
- **兩個區域 `lambda` 互相呼叫不支援**。互相遞迴還是要用最外層的 `define`。
- 呼叫自己而且在最後一步時，編成「換掉參數、跳回開頭」，見「最佳化」的 tail call 一節。

寫法用 named let（12/8 負責人選的，提案）：

```lisp
(let loop ((i 0) (acc 1))
  (if (< i 10)
      (loop (+ i 1) (* acc 2))
      acc))
```

意思是「定義一個名叫 `loop`、參數是 `i`、`acc` 的 `lambda`，並馬上用 `0`、`1` 呼叫它一次」。`i`、`acc` 是這個 `lambda` 的參數，本體裡用 `ldarg`、`starg` 讀寫。

第一次呼叫的指令：

| 本體有沒有抓外層變數 | 指令 |
| --- | --- |
| 沒有 | 初始值由右到左編，`call L_loop, n`。本體不讀 `ENV`，所以不用做 closure，也不用配置記憶體 |
| 有 | 初始值由右到左編，讀出要抓的變數，`makeenv k`、`makeclosure L_loop`、`callc n`。每次進入這個 named let 配置一次記憶體，之後每一圈都不用 |

本體裡的 `(loop ...)` 就是上表「呼叫的位置」的樣式。如果它在最後一步，就編成「換掉參數、跳回開頭」：每一圈是幾條 `starg` 加一條 `jmp`，不會多一層 frame。

沒選的寫法：`(fn 名字 (參數) ...)`，建一個有名字、可以存起來或傳出去的遞迴 closure。用途比較廣，但不是標準的 Scheme，而且 TinyLM 和畫圖程式最常用到的是迴圈。之後需要再加，它和 named let 用的是同一套樣式。

沒選的做法：保留「`lambda` 不能呼叫自己」的限制，遞迴一律寫成最外層的 `define`，用到外層的值就多傳參數。compiler 不用改；代價是輔助函式用到很多外層變數時參數列很長。

### cons 和 vector

| 寫法 | 指令（在參數之後） | 留下的值 |
| --- | --- | --- |
| `(cons a b)` | `cons` | 新的 pair |
| `(car p)`、`(cdr p)` | `car`、`cdr` | |
| `(set-car! p v)`、`(set-cdr! p v)` | `rplaca`、`rplacd` | pair 本身 |
| `(pair? x)`、`(fixnum? x)`、`(char? x)`、`(procedure? x)` | `tagp cons`、`tagp fixnum`、`tagp char`、`tagp closure` | `#t` 或 `#nil` |
| `(vector-ref v i)` | `objref` | |
| `(vector-set! v i x)` | `objset` | vector 本身 |
| `(vector-length v)` | `objlen` | |
| `(char->integer c)`、`(integer->char n)` | `settag fixnum`、`settag char` | |

`(make-vector <n> <x>)`：用一個 pass 改寫成填值的迴圈（負責人決定，12/16）。沒寫 `<x>` 時填 `#nil`。

問題在 `allocv`：它照長度配一個 object，但規格檔寫 payload 未初始化，裡面是上一次留下的垃圾。GC 會把垃圾當成指標，所以下一次可能觸發 GC 的指令之前，每一格都要填好。

這個 pass 把 `make-vector` 節點換成下面這些節點：

1. 算 `<n>`、`<x>`，各放進一格沒有名字的 local。
2. 一個只有 compiler 能產生的 `allocv` 節點，原始碼寫不出來。
3. 一個 `while` 迴圈：用一格沒有名字的 local 當索引，從 0 數到 `n − 1`，每一圈做一次 `objset`。
4. 最後留下 vector。

為什麼這樣是安全的：

- `<n>`、`<x>` 在 `allocv` 之前算完，所以 `<x>` 本身要配置記憶體也沒關係。
- 從 `allocv` 到迴圈結束，只有 `objset`、比較、`fxadd` 和跳躍，沒有會配置記憶體的指令，也沒有 `call`。這幾條都不是 `[opt]`，不會進 UNIMPL handler。
- 索引最大到 `n`，`n` 是 FIXNUM，所以 `fxadd` 不會溢位。
- vblank 中斷可能發生在迴圈中間，但 OS 的 GC 只掃自己這個 task 的 stack 和 heap，而且只在這個 task 自己配置記憶體時才跑（見「和 GC 的約定」、[spec.md](spec.md) 的 X1）。
- `n` 是負數或不是 FIXNUM 時，`allocv` 照規格檔觸發 TYPE_ERROR 或 BOUNDS，迴圈還沒開始。

pass 的位置（提案）：放在最佳化的 pass 之後、產生指令之前。這樣後面不會有 pass 把會配置記憶體的運算式搬進 `allocv` 和迴圈之間。

- 好處：完全是 compiler 自己的事，不用另外寫一個每支程式都要一起組譯的函式；產生指令的那一步不用知道 `make-vector`，只看到 `let`、`while`、`vector-set!` 這些已經有的節點，加上一個 `allocv`。
- 代價：每個用到 `make-vector` 的地方多十幾條指令。程式通常只在開頭配幾個 buffer，影響很小。
- 沒選的做法：另外寫一個共用的函式，compiler 產生呼叫它的指令。程式碼只有一份，但用 Lisp 寫的話要給 Lisp 一個「配好但還沒填」的寫法，GC 的規則變成寫的人自己守；用組合語言寫的話，它算不算 compiler、能不能用 AI 寫都要先定。

### 直接讀寫記憶體

I/O 暫存器、frame buffer、SDRAM 都是記憶體位址，Lisp 程式要能碰到。位址用 FIXNUM 表示；spec 把所有位址排在 256 MB 以下，就是為了這個。

`(mem-ref <addr>)`：

```text
<addr>
fixraw
load_32
rawfix
```

`(mem-set! <addr> <v>)`：

```text
<addr>
<v>
fixraw         ; v 變成 raw
swap
fixraw         ; addr 變成 raw
swap
store_32
pushnil
```

這裡的順序是故意的：先把 `<addr>` 和 `<v>` 兩個運算式都算完，才開始轉成 raw。如果先把 `<addr>` 轉成 raw 再去算 `<v>`，而 `<v>` 裡面有函式呼叫，raw 的位址就會留在 stack 上跨過一次可能的 GC，違反下一節的規則。

### 32 位元的字（提案，2026-12-09）

> 2026-12-16：負責人先照這個提案寫 compiler，全組還沒確認。

問題：FIXNUM 只有 29 位元，但 frame buffer 的一個字是 8 個像素共 32 位元，SDRAM 一次也讀 32 位元。`rawfix` 遇到裝不下的值會觸發 OVERFLOW。所以只靠上面兩個寫法，Lisp 程式畫不出完整的 8 個像素。

卡住的不是指令，是變數。SLM32 的 raw 指令本來就能算 32 位元，組合語言寫得出來。但 Lisp 的值一定要放得進變數、傳得進函式，而 raw value 不能跨過可能觸發 GC 的指令（見「和 GC 的約定」）。一個 32 位元的值在 Lisp 裡沒有地方放。

做法：Lisp 程式永遠不拿完整的 32 位元，一律拆成兩個 16 位元的 FIXNUM。32 位元的值只在一個樣式的內部短暫存在，和 `mem-set!` 一樣。

| 寫法 | 意思 |
| --- | --- |
| `(mem-set2! <addr> <hi> <lo>)` | 寫入一個字：高 16 位元是 `hi`，低 16 位元是 `lo`。只寫一次記憶體 |
| `(let-word (<hi> <lo>) <addr> <body>...)` | 讀一個字，高 16 位元放進變數 `hi`，低 16 位元放進變數 `lo`，然後執行 `<body>`。只讀一次記憶體 |
| `(mem-hi <addr>)`、`(mem-lo <addr>)` | 讀一個字，只回傳其中一半。只要一半時用 |

`hi`、`lo` 要在 0 到 65535 之間，compiler 不檢查。16 位元剛好是 4 個像素，所以畫圖的程式一次處理 4 個像素，兩組合起來寫一次。

`(mem-set2! <addr> <hi> <lo>)`：

```text
<addr>
<hi>
<lo>
fixraw         ; lo 變成 raw
swap
fixraw         ; hi 變成 raw
pushraw 16
rshl           ; hi 移到高 16 位元
ror            ; 合成一個 32 位元的 raw 字
swap
fixraw         ; addr 變成 raw
swap
store_32
pushnil
```

`(let-word (<hi> <lo>) <addr> <body>...)`：

```text
<addr>
fixraw
load_32        ; 只讀這一次
dup
pushraw 16
rshr
rawfix         ; 高 16 位元，一定裝得下
stlocal i
pushraw 65535
rand
rawfix         ; 低 16 位元
stlocal i+1
<body>
```

`hi`、`lo` 和 `let` 的變數一樣各佔一格 local。`mem-hi`、`mem-lo` 是上面這段的前半或後半，結果留在 stack 上。

三個樣式都照「和 GC 的約定」的寫法：子運算式全部算完才產生 raw value，用掉之前沒有會觸發 GC 的指令。

`hi`、`lo` 都是常數時（例如整張塗成同一個顏色），compiler 在編譯時就把整個字算出來，用「常數」那一節的五條指令放上 stack，不用執行時再合。

- 好處：compiler 只多一個和 `let` 很像的節點；Lisp 的值永遠是 tagged 的，GC 的約定不用改；在 min 版 CPU 上全部是硬體有做的指令，不會進 UNIMPL handler。
- 代價：寫一個字，除了算三個運算元以外還要 11 條指令，比手寫的組合語言多；程式要自己把 8 個像素分成兩組；`let-word` 不是標準的 Lisp 寫法，要另外教。
- 有號數：SDRAM 裡的 16 位元如果是有號數（TinyLM 的權重可能是），讀出來是 0 到 65535，程式要自己轉。要不要再加有號的版本，和寫 TinyLM 的人一起定。

沒選的做法：

- **用兩個分開的 `mem-hi`、`mem-lo` 讀**（12/8 的提案）：compiler 最簡單，但讀一個完整的字要 load 兩次。SDRAM 每次 load 都要讓 CPU 停下來等，播 Bad Apple 時成本加倍。所以加上 `let-word`。
- **把 32 位元的值放進 heap 的 object**：每讀一個字就配置一次記憶體。一張畫面 2,400 個字，GC 會一直跑。
- **在 Lisp 裡加一種「raw 的運算式」**：可以直接寫 32 位元的運算。但 compiler 要多一套規則分辨哪些運算式是 raw 的，還要保證它們不跨過函式呼叫，比現在的 compiler 複雜很多。
- **把指令集改成變長的**（負責人 12/9 提過）：多一種後面跟著一個 32 位元常數的指令。它解決的是另一個問題：把 32 位元的常數放上 stack 要五條指令，改了以後只要一條。這裡卡住的是執行時算出來的值沒有地方放，不是常數。而且常用的大常數（frame buffer 和 SDRAM 的位址）可以先放進變數，迴圈裡不用重新合成。代價是 CPU 的取指令、trap 的 `EPC`、UNIMPL handler、assembler 算 label 的位址、模擬器都要改，而 CPU 的第一批指令 12/15 就要做完。之後量出來常數真的是瓶頸，再考慮。

## 最佳化（提案）

12/8 負責人選的做法：算術最佳化用 [egg](https://egraphs-good.github.io/) 做。egg 是 Rust 的 e-graph 函式庫：把一個運算式所有等價的寫法都放進同一張圖，最後依照成本挑最便宜的寫法。tail call 是另一個獨立的 pass，不交給 egg。

### 最重要的規定：trap 行為不能變

SLM32 的 FIXNUM 指令在硬體裡檢查型別和溢位，錯了就觸發 TYPE_ERROR、OVERFLOW 或 DIV_ZERO。最佳化前後，對同樣的輸入：

- 原本不會觸發 trap 的，改寫後也不會，而且結果相同。
- 原本會觸發 trap 的，改寫後也觸發同一種 trap。

所以有些看起來沒問題的改寫是不允許的：

| 改寫 | 為什麼不行 |
| --- | --- |
| `(+ x 0)` → `x`、`(* x 1)` → `x` | `x` 不是 FIXNUM 時，原本會觸發 TYPE_ERROR，改寫後不會 |
| `(- x x)` → `0`、`(* x 0)` → `0` | 同上 |
| `(* x 8)` → raw 的左移 3 位 | 左移不檢查型別，也不檢查溢位 |

允許的例子：

| 改寫 | 為什麼可以 |
| --- | --- |
| `(+ 3 4)` → `7` | 兩邊都是常數，編譯時就能算出結果。算出來超過 29 位元，或除數是 0 時不摺疊，留給執行時觸發 trap |
| `(* x 2)` → `(+ x x)` | `fxadd` 的型別檢查和溢位條件，跟 `fxmul` 乘 2 完全一樣，而且不會進 UNIMPL |
| `(* x 4)` → `(+ (+ x x) (+ x x))` | 中間的 `x + x` 溢位時，最後的 `x * 4` 一定也溢位，所以 trap 的條件不變 |

`(+ x x)` 產生指令時是 `<x>`、`dup`、`fxadd`：兩邊是同一個子樹，算一次就好。

沒選的做法：假設程式不會觸發 trap，像 C 的「未定義行為」一樣，能用的規則比較多。代價是有 bug 的程式開了最佳化之後，錯誤會靜靜消失，算出錯的數字；模擬器上不開最佳化抓得到的錯，上板開了最佳化就抓不到。而且 CPU 花了資源在硬體裡檢查型別，compiler 再把檢查拿掉，Q&A 不好解釋。

### egg 只改沒有副作用的子樹

e-graph 只知道「哪些寫法等價」，不知道誰要先做。所以 egg 只用在由這些東西組成的子樹上：常數、讀變數、算術、比較、`eq?`、`not`。

這些都不能進 egg，照原樣留著：`set!`、`mem-ref`、`mem-set!`（I/O 暫存器讀一次值就可能變）、函式呼叫、`cons` 和其他會配置記憶體的寫法、`car`、`cdr`、`deref`、`vector-ref`（讀的是可以被改的資料）。

### 成本怎麼算

每條指令成本 1。`fxmul`、`fxdiv`、`fxmod` 是 `[opt]`，min 版 CPU 要進 UNIMPL handler 用軟體算，成本要設得很高。實際的數字等模擬器能量出 handler 跑一次要幾條指令再定，不要先猜。

在這台機器上，最佳化最大的好處是避開這三條指令，不是省一兩條普通指令。

除以 2 的次方（`(/ x 4)`）也想換成移位，但要額外處理兩件事：負數要「往 0 截斷」，跟 `fxdiv` 一樣；型別檢查也不能少。多出來的指令值不值得，等量過再說。

### tail call

tail call 不是代數改寫，而是看 AST 的結構：一個呼叫是不是函式的最後一步。最後一步的定義是：函式本體（包括 named let 的本體）的最後一個運算式；`if` 在最後一步時，它的兩個分支；`begin`、`let` 在最後一步時，它們的最後一個運算式；`and`、`or` 在最後一步時，它們的最後一個運算元。

用一個 pass 把這些呼叫標出來，再依呼叫的對象編成不同的指令（12/8 負責人選的做法，提案）：

| 最後一步呼叫的是 | 指令 | 在 min 版 CPU 上 |
| --- | --- | --- |
| 自己（最外層 `define` 的函式呼叫自己，或 named let 呼叫自己） | 新參數照 `call` 的順序由右到左全部算完，從 `starg 0` 開始依序寫回參數區，`jmp` 到 `enter` 之後 | 只用一定有的指令，比 `call` 加 `ret` 還快 |
| 其他最外層的函式 | 參數由右到左編，`tailcall f, n` | `tailcall` 是 `[opt]`，進 UNIMPL handler 用軟體搬 frame，比 `call` 慢 |
| closure | 參數由右到左編，再編 closure，`tailcallc n` | 同上 |

自己呼叫自己的幾個細節：

- 新參數要**全部算完**才開始覆寫，因為算新參數時可能還要讀舊參數。
- 跳到 `enter` 之後，不重新配置 local。local 裡留著上一圈的值，但 `let` 一定先寫再讀，所以讀不到舊值；舊值都是 tagged 的，GC 看到也沒問題。
- 參數數量在編譯時就檢查過，和原本一樣，參數區不用伸縮。

為什麼其他 tail call 也要處理：兩個函式互相呼叫、或在最後一步呼叫 closure（例如把「下一步做什麼」當成參數傳下去的寫法），stack 才不會一直長。代價是在 min 版 CPU 上這些呼叫變慢。

這和效能提升的 bonus 有關：bonus 是「把一條軟體模擬的指令改成硬體做」，用哪一條還沒定，要全組決定（[spec.md](spec.md)）。`tailcall` 是候選之一：規格檔估計硬體只多約 2 個 FSM state；compiler 輸出了 `tailcall` 之後，同一份 binary 在 v1（UNIMPL）和 v2（硬體做）上跑，速度差別量得出來。

沒選的做法：只處理自己呼叫自己，其他 tail call 照舊用 `call`。不會變慢，也不依賴 OS 的 handler；代價是互相遞迴和 closure 的 tail call 會讓 stack 一直長。

## 和 GC 的約定

SLM32 的 raw value liveness rule：raw value 不能跨過可能觸發 GC 的指令留在 stack、local、參數或 environment 裡。硬體不檢查，要 compiler 保證。

compiler 靠結構保證，不用另外分析：

- raw value 只出現在一個樣式的內部，例如 `fixraw` 到 `store_32` 之間。
- 每個樣式都是先把所有子運算式編完，才開始產生 raw value；產生之後到用掉之前，沒有 `cons`、`alloc`、`makeenv`、`makeclosure` 和任何 `call`。
- 樣式結束時留在 stack 上的一定是 tagged value。
- 走 MIR、LIR 之後（12/17）：MIR 的值全部是 tagged value，可以放進 local；raw value 只在 LIR 展開單一運算時出現，不分配 local，見「MIR 的值放在哪裡」。

所以任何會觸發 GC 的指令執行時，stack 上屬於這支程式的值都是 tagged 的。frame header 裡的 saved FP、return PC、argc 是 raw 的，那是硬體放的，GC 要照 frame layout 跳過它們，這是 GC 的工作。

compiler 對 OS 的假設（要和寫 GC 的人確認，剛好是同一個人）：

- GC 只在這個 task 自己執行到會配置的指令時發生。vblank 切換 task 不會去回收被切走的 task。
- GC 的 root 是 operand stack、全域區和 `ENV`。

## 和組合語言互通（2026-12-17）

負責人希望 OS 的程式大部分用 Lisp 寫，所以 Lisp 和組合語言要能互相呼叫。

範圍（負責人決定，12/17）：**只有在 trap 外執行的 OS 程式用 Lisp**。在 trap 裡執行的程式照 [spec.md](spec.md) 的「功能清單」下面的說明，一律用組合語言：trap 的進出、切換 task、GC、UNIMPL 的 handler，還有 vblank 裡讀按鈕的程式。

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
| 當成值 | `pushnil`、`makeclosure io.draw_tile`，和最外層的函式一樣 |
| 在最後一步呼叫 | `tailcall io.draw_tile, 3`，見「最佳化」的 tail call |

規則：

- 只能寫在最外層。名字和函式、全域變數共用一張表，撞名時報錯。
- 參數數量在編譯時檢查，和最外層的函式一樣。
- compiler 不檢查 label 存不存在。所有檔案一起交給 assembler 時，沒定義的 label 由 assembler 報錯。
- `extern` 的名字不能 `set!`，和最外層的函式一樣。

組合語言那一邊要照 Lisp 的呼叫規則寫，compiler 才能把它當成一般的函式：

- 參數用 `ldarg 0` 到 `ldarg n−1` 讀，`ldarg 0` 是第一個參數。
- 最後剛好留一個 tagged 的值，再 `ret`。沒有結果時留 `#nil`（`pushnil`）。
- `ret` 之前不能在 stack 上留 raw value；中間也要守「和 GC 的約定」，raw value 不能跨過可能觸發 GC 的指令。
- 不能改 `GB`。`call` 和 `ret` 會存回 `ENV`（frame header 裡有 saved ENV），`GB` 沒有人存。
- 可以用 `enter n` 開 local。

好處：參數數量在編譯時就能抓到錯；呼叫的地方和一般的函式一樣好讀，之後要把組合語言的函式改寫成 Lisp，呼叫的地方不用改。

代價：詞法要在 `extern` 的最後另外收 label，因為 label 有 `.`，Lisp 的名字沒有。

沒選的做法：不宣告，每次呼叫寫 `(call-asm io.draw_tile 1 2 3)`。不用多一種最外層的寫法，但參數數量沒有人檢查，每個呼叫的地方都要寫 label。

### 組合語言呼叫 Lisp 的函式：不給固定的 label（負責人決定，12/17）

Lisp 函式的 label 照舊是編號的 `程式名.f編號`，compiler 不另外輸出固定的名字。組合語言要用到 Lisp 的程式時，只有兩條路：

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

包的函式要做的事（stack 的寫法照 [os.md](os.md) 8a）：用 `ldarg` 把參數照 8a 的順序推上去，最後推編號，`trap user`。回來後有回傳值的就直接 `ret`；沒有的（例如 `yield`）先推 `#nil` 再 `ret`，照「每個運算式剛好多一個值」的規則。這些函式是 OS 的一部分，和系統呼叫的表放在一起，由 OS 的負責人寫。compiler 產生的起始程式裡那一段 `yield` 空轉迴圈照舊直接寫 `trap user`。

- 為什麼：compiler 不用改，也不用知道哪個系統呼叫有沒有回傳值，這件事只寫在 OS 那一邊。參數數量由 `extern` 在編譯時檢查。之後加新的系統呼叫，只要多寫一個小函式和一行 `extern`。
- 代價：每次呼叫多一組 `call` 和 `ret`。系統呼叫本來就要進一次 trap，OS 還要讀寫呼叫者的 stack，多出來的幾條指令佔的比例很小。
- 沒選的做法：加 `(syscall 編號 參數...)`，compiler 直接輸出參數、`pushi 編號`、`trap user`。比較快，但 compiler 要知道每個編號有沒有回傳值：要嘛 compiler 裡多一張表，要嘛改 os.md 8b，規定每個系統呼叫都留一個值；參數數量也沒有人檢查。

### 不在 Lisp 裡嵌組合語言（負責人決定，12/17）

需要組合語言的地方，一律寫成組合語言的函式，再用 `extern` 呼叫。

- 為什麼：compiler 不用改。組合語言和 Lisp 的界線只有參數和回傳值，「剛好多留一個值」「不能留下 raw value」這些規則只要在函式的邊界上守住，寫錯也比較好查。
- 代價：每次多一組 `call` 和 `ret`。組合語言只能透過參數拿到 Lisp 的值，讀不到 Lisp 的 local。
- 沒選的做法：像 `(asm (ldarg 0) (pushi 1) (fxadd))` 這樣直接嵌。省掉 `call` 和 `ret`，適合很短、又在迴圈裡的東西。但 compiler 要能讀組合語言的指令，還要讓它引用 Lisp 的變數（變數在第幾格 local 是 compiler 決定的）；它有沒有剛好留一個值、有沒有留下 raw value，compiler 檢查不了，寫錯了到執行時才壞；最佳化的 pass 也要知道不能動這一段。之後量出來某個 `extern` 函式真的是瓶頸，再考慮加。

## 需要 assembler 配合的事

assembler 還沒有放進 repo，但寫法已經有提案，見 [assembler.md](assembler.md)。compiler 原本的四個要求和那份提案的答案：

- **label 可以用哪些字元**：只有英文字母、數字、`_`、`.`，不能用數字開頭。Lisp 的名字會有 `-`、`?`、`!`，所以 compiler 不拿 Lisp 的名字當 label，而是把函式編號（負責人決定，12/16）：
  - 函式（包括 `lambda`）的 label 是 `程式名.f編號`，例如 `bad.f0`、`bad.f1`。
  - compiler 在函式裡產生的 label（分支、迴圈）是 `程式名.f編號.編號`，例如 `bad.f3.0`。
  - 每個函式的 label 旁邊用註解寫原本的名字，例如 `bad.f3:  ; make-adder`。
  - 程式名是原始檔的檔名：`bad.lisp` 的程式名是 `bad`。檔名不符合 label 的規則時 compiler 報錯。
  - 好處：永遠不會撞名，compiler 不用換字元，也不用檢查換完有沒有撞名。
  - 代價：模擬器和 IDE 只顯示 `bad.f3`，除錯時要對照組合語言檔裡的註解，才知道是哪個函式。
  - 沒選的做法：照一張表把 `-`、`?`、`!` 換成 `_`、`_p`、`_x`，換完撞名就報錯。label 看得懂，但多一張表和一個撞名檢查。
- **`call f, 2`、`settag char`、`tagp cons` 這些寫法**：assembler 照規格檔每條指令的寫法收，都支援。
- **多支程式和 OS 怎麼合成一份 `.hex`**：所有檔案一次交給 assembler，共用一份 label 表，重複的 label 會報錯。所以 compiler 自動在每個 label 前面加程式的名字。
- **程式碼超過 64 KB 的檢查**：由 assembler 做，因為只有它知道最後的位址。

本檔例子裡的寫法（`;` 註解、`名字:` 當 label、逗號分開運算元）和那份提案一致。

## 需要 OS 配合的事

- **程式從哪裡開始**（負責人決定，12/16）：compiler 產生的起始 label 叫 `程式名.start`，例如 `bad.start`。OS 用這個名字找到程式的進入點。起始程式先設 `GB`、呼叫設定全域變數初始值的函式，再呼叫 `main`。它不會和函式的 `bad.f3`、`bad.f3.0` 撞名，也和手寫程式「程式名.用途」的寫法一致。沒選的寫法：只用程式名（`bad`），最短，但看不出它是進入點。
- **`main` 回傳之後做什麼**（負責人決定，12/16）：起始程式丟掉 `main` 的回傳值，然後一直呼叫系統呼叫 `yield`（[os.md](os.md) 的 8b）空轉：

  ```text
  call   bad.f0, 0   ; main，編號只是示意
  drop             ; 丟掉 main 的回傳值
  L_idle:
  pushi  0         ; yield 的編號
  trap   user
  jmp    L_idle
  ```

  - 好處：OS 不用多寫任何東西，v1 就能用。到 X1，`yield` 會切換到下一個 task，做完的 task 幾乎不佔時間。
  - 代價：做完的 task 不會消失，它的 stack 和 heap 一直佔著。
  - 沒選的做法：加一個 `exit` 系統呼叫，讓 OS 結束這個 task。語意清楚，X1 可以收回記憶體；但 v1 只有一個 task，`exit` 之後也只能 `halt`，和出錯的路分不太出來，OS 在 12/22 前也多一塊工作。之後要收回記憶體時再加。
  - 也沒選：讓 `ret` 在 `FP` = 0 時觸發 BAD_FRAME，由 OS 當成「做完了」。[os.md](os.md) 第 4 題定了出錯一律 `halt`，BAD_FRAME 又是真的錯誤，兩者會混在一起。
- **全域區放哪裡、多大**（負責人決定，12/16）：照 [os.md](os.md) 第 3a 題，`GB` 由程式自己設。compiler 在輸出裡留全域區，前面一格放格數：

  ```text
  .word  N         ; 全域變數有幾個
  L_globals:
  .word  0, 0, ... ; N 個，0 是 FIXNUM 0，GC 掃到也安全
  ```

  起始程式把 `GB` 設成 `L_globals` 的位址，再呼叫設定全域變數初始值的函式。X1 的 GC 從 `GB − 4` 讀出格數，掃 `GB` 起的 N 格。
  - 好處：OS 不用維護任何表，全域區自己帶著大小，加程式不用改 OS。
  - 代價：「`GB` 前面那一格是格數」是一條約定，硬體不檢查，寫錯 GC 會掃錯範圍。彩虹貓不配置記憶體，GC 不會在它身上跑，所以只有 Lisp 程式要遵守。
  - 沒選的做法：compiler 輸出 `.equ 程式名.nglobals, N`，OS 的 task 表引用它。GC 不用讀程式的記憶體，但每加一支程式 OS 的表就要多一個名字。
- **stack 和 heap 多大**：由 OS 決定，compiler 不管。
- **UNIMPL handler 要做 `tailcall`、`tailcallc`**：compiler 會輸出這兩條 `[opt]` 指令，min 版 CPU 上要由 handler 用軟體搬 frame。搬的方法照規格檔（v0.2.4 的 `tailcall`，2026-12-11 提案）：先讀出 saved FP、saved ENV、return PC，再由低往高把新參數搬到 frame 的底（`FP − 4 × 舊 argc`）開始的位置，`FP` 移到「底 + 4 × 新 argc」並寫回 header 和新的 argc，`SP` = `FP` + 16。

## 例子

用和專題無關的階乘函式說明。原始碼：

```lisp
(define (fact n)
  (if (< n 2)
      1
      (* n (fact (- n 1)))))
```

編出來的指令（註解的寫法只是示意）：

```text
fact:
    ldarg 0          ; n
    pushi 2
    fxlt             ; (< n 2)
    brnil fact_L1
    pushi 1          ; 條件為真的結果
    jmp   fact_L2
fact_L1:
    ldarg 0          ; * 的左邊：n
    ldarg 0          ; fact 的參數 (- n 1)
    pushi 1
    fxsub
    call  fact, 1    ; 回來後 stack 頂端是 (fact (- n 1))
    fxmul
fact_L2:
    ret
```

可以對照的地方：

- 每個運算式做完都剛好多一個值。`call` 回來時，`ret` 已經把那一個參數丟掉、換成回傳值。
- `*` 的左邊 `n` 在呼叫 `fact` 之前就放在 stack 上。它是 tagged 的，所以跨過 `call` 沒有問題。
- 沒有 `let`，所以沒有 `enter`。
- 這個函式每遞迴一次多一層 frame，這是遞迴本來的代價，不是 compiler 的問題。

## 怎麼測（寫的時候）

- 每一種寫法一個小程式，經過 assembler，在 SLM32 模擬器上跑，比對最後留下的值。
- 故意寫錯的程式（沒定義的名字、參數數量不對）要在編譯時報錯。
- `set!` 被抓走的變數之後，外層和 closure 讀到的值要一樣（assignment conversion）。
- 一個會一直配置的程式，確認 GC 發生之後結果還是對的。這同時測到「和 GC 的約定」。
- 每個測試程式都開、關最佳化各跑一次，最後的值和觸發的 trap 都要一樣。這是在測「trap 行為不能變」。

## Q&A 可能會問的取捨

| 問題 | 答案的方向 |
| --- | --- |
| 為什麼堆疊機適合當 Lisp 的編譯目標 | 巢狀的運算式照「先算子運算式、再做運算」的順序輸出，就是堆疊機的指令順序，不用分配暫存器 |
| 為什麼每個運算式要剛好留一個值 | 每種寫法可以單獨編，分支兩邊的 stack 高度一定一樣 |
| 為什麼參數由右到左算 | `call` 規定第 0 個參數最後 push；反過來做每次呼叫要多幾條指令 |
| closure 為什麼用複製的 | `makeenv` 一條指令就做完，讀取是一條 `ldenv`。代價是被抓走又被修改的變數要另外放進盒子 |
| `lambda` 怎麼呼叫自己 | 直接 `call` 不改 `ENV`，本體執行時 `ENV` 就是自己的 environment，所以直接 `call` 自己的 label 就對了。要當成值時用 `rdreg env` 加 `makeclosure` 重做一個 |
| 被抓走的變數為什麼可以 `set!` | assignment conversion：被抓又被修改的變數自動放進盒子，寫法和一般的 Lisp 一樣。代價是 `set!` 會帶出原始碼看不見的 heap 配置。12/8 原本選 `ref`：配置看得見、不用多一個 pass，但寫法囉嗦，12/17 換掉 |
| 位元運算為什麼可以用 raw 指令 | FIXNUM 的 tag 是 `000`，AND、OR、XOR、左移都不會弄髒低 3 位元 |
| raw value 規則怎麼保證 | 靠樣式的寫法：子運算式全部算完才產生 raw value，用掉之前不放會觸發 GC 的指令 |
| 有 tail call 為什麼還要 `while` | `while` 只用一定有的指令，不依賴 OS 的 handler；寫畫圖迴圈的人不用懂 tail call |
| tail call 為什麼分兩種 | 自己呼叫自己可以只用 `starg` 和 `jmp`，比 `call` 還快；其他的要搬 frame，用 `tailcall`，min 版 CPU 上靠軟體，換成硬體就是效能 bonus 的候選 |
| 為什麼先建 AST 再做 pass | 每個最佳化各自是一個 pass，可以單獨開關、單獨測；一趟做完的話，最佳化都擠在產生指令的函式裡 |
| 最佳化為什麼不能讓 trap 消失 | 開不開最佳化行為都一樣，模擬器上抓到的錯上板也抓得到；硬體做的型別檢查也不會被 compiler 拿掉 |
| 最佳化主要省在哪 | 避開 `fxmul`、`fxdiv`、`fxmod`：min 版 CPU 要進 UNIMPL handler，比普通指令慢很多 |

## 要決定的事

要全組決定：

- [x] Lisp compiler 的程式由負責人自己寫，測試可以用 AI 寫（[ai-policy.md](ai-policy.md)，2026-12-09）
- [ ] 讀寫 32 位元的字用什麼寫法（影響 TinyLM 和畫圖的程式）。負責人 12/16 先照提案寫 compiler：拆成兩個 16 位元，`mem-set2!`、`let-word`、`mem-hi`、`mem-lo`，見「32 位元的字」。全組還要確認；要不要加有號的版本，和寫 TinyLM 的人一起定

負責人決定：

- [x] 語法用 Scheme 的名字（`define`、`set!`、`begin`），不用 Common Lisp 的名字（`defun`、`setq`、`progn`）：函式和變數共用一種名字，呼叫 closure 不用另外寫 `funcall`（12/16）
- [x] 真假寫成 `#nil`、`#t`，不用 `nil`、`t`：`t` 可以當變數名，`#` 開頭的都是常數，見「語法」（12/17）
- [x] 註解用 `;` 到行尾（12/17）
- [x] `and`、`or` 可以接兩個以上的運算元（12/17）
- [x] 內建運算只有 `+`、`*` 可以接兩個以上的運算元，見「算術和比較」（12/17）
- [x] 整數支援十六進位，寫成 `#xFF`（12/17）
- [x] 全域變數用最外層的 `(define x <e>)`，初始值照順序收進設定初始值的函式，見「全域變數」（12/17）
- [x] 全域變數的初始值讀到自己或下面的全域變數時報錯，`<e>` 裡的 `lambda` 本體也算；呼叫的函式不檢查，見「全域變數」（12/17）
- [x] 名字只能用英文字母、數字和 `+ - * / < > = ? ! _`，表外的字元報錯，見「語法」（12/17）
- [x] 名字分大小寫（12/17）
- [x] OS 只有在 trap 外執行的程式用 Lisp，trap 裡照 spec 用組合語言，見「和組合語言互通」（12/17）
- [x] Lisp 呼叫組合語言的函式：在最外層寫 `(extern (名字 參數...) label)`，參數數量在編譯時檢查，見「和組合語言互通」（12/17）
- [x] 組合語言呼叫 Lisp 不給固定的 label，只用 `程式名.start` 和 Lisp 傳進去的 closure，見「和組合語言互通」（12/17）
- [x] Lisp 的系統呼叫用 `extern` 包一層組合語言的函式，見「和組合語言互通」（12/17）
- [x] 不在 Lisp 裡嵌組合語言，需要時寫成組合語言的函式再用 `extern` 呼叫，見「和組合語言互通」（12/17）
- [x] 字元有三個名稱：`#\space`、`#\newline`、`#\tab`，見「語法」（12/17）。`#\` 後面接兩個以上的英文字母時，整串要是三個名稱之一，否則報錯
- [x] 特殊形式的名字不能當變數或函式的名字，見「語法」（12/17）
- [x] 內建運算的名字也不能當變數、參數或函式的名字，在建 AST 時報錯，見「語法」（12/17）
- [x] 內建運算不能當成值，只能放在呼叫的第一個位置；要傳出去時自己包一個 `lambda`，見「語法」（12/17）
- [x] 先建 AST 再跑 pass，不是一趟做完（12/8，提案）
- [x] HIR 之後先變成 MIR（ANF、block 參數）、再變成 LIR，最後才輸出指令，不直接從 HIR 產生指令，見「中間表示法」（12/17）
- [x] 第一版每個 MIR 的值都放進一格 local，之後再做 stackify；格子不重用，一個函式超過 255 格時報錯；raw value 不放進 local，見「MIR 的值放在哪裡」（12/17）
- [x] 算術最佳化用 egg，而且不能改變 trap 行為（12/8，提案）
- [x] 被 closure 抓走的變數可以 `set!`：用 assignment conversion，被抓又被修改的變數自動放進盒子（12/17）。12/8 原本選的是「不能 `set!`，改用 `ref`」
- [ ] assignment conversion 的盒子用什麼表示、讀寫用哪幾條指令、什麼時候做，見 closure 一節
- [x] 拿掉 `ref`、`deref`、`set-ref!`（12/17）
- [x] `lambda` 可以呼叫自己：呼叫的位置用直接 `call`，當成值時用 `rdreg env`、`makeclosure`；不支援區域 `lambda` 互相呼叫（12/8，提案）
- [x] `lambda` 呼叫自己的寫法用 named let；`(fn 名字 (參數) ...)` 之後需要再加（12/8，提案）
- [x] compiler 用 Rust 寫：egg 是 Rust 的函式庫，也可以和 assembler 共用讀規格檔的程式（12/8，提案）
- [ ] `fxmul`、`fxdiv`、`fxmod` 的成本設多少（等模擬器能量）
- [x] 原始碼放 `tools/` 的 Cargo workspace，和 assembler 共用讀規格檔的 crate；測試放 `tests/`，不寫在 `src/` 裡；輸出的組合語言放 `build/asm/`，不進版控（2026-12-09，提案，見 [project-structure.md](project-structure.md)）
- [x] `make-vector` 怎麼把內容填好：用一個 pass 改寫成填值的迴圈，沒寫填的值時填 `#nil`，見「cons 和 vector」（12/16）。pass 放在最佳化之後是提案
- [x] tail call：自己呼叫自己編成 `starg` 加 `jmp`；其他的輸出 `tailcall`、`tailcallc`（12/8，提案）
- [x] `main` 回傳之後一直呼叫 `yield` 空轉，見「需要 OS 配合的事」（12/16）
- [x] 全域區前面一格放格數，GC 從 `GB − 4` 讀，見「需要 OS 配合的事」（12/16）
- [x] 起始 label 叫 `程式名.start`，例如 `bad.start`（12/16）
- [x] Lisp 的名字怎麼變成 label：不換字元，函式編號成 `程式名.f編號`，旁邊用註解寫原本的名字，見「需要 assembler 配合的事」（12/16）
- [x] label 前面加的程式名字用原始檔的檔名：`bad.lisp` 的程式名是 `bad`。檔名不符合 label 的規則（英文字母、數字、`_`，不能用數字開頭）時 compiler 報錯；兩支程式同名時 assembler 報 label 重複（12/16）

---

本檔由 Claude 依 2026-12-08 與 Brian Duan 的討論起草；同日依討論改成「先建 AST 再跑 pass」，並加上「最佳化」一節，closure 一節加上 `ref` 和「`lambda` 呼叫自己」，並定了 tail call 的做法。2026-12-09 加上「什麼時候要能用」和「32 位元的字」。2026-12-16 記下負責人的決定：用 Scheme 的名字，32 位元的字先照提案做，函式的 label 用編號，程式名用檔名，`make-vector` 用一個 pass 改寫成迴圈，`main` 回傳之後呼叫 `yield` 空轉，全域區前面一格放格數，起始 label 叫 `程式名.start`。2026-12-17 依負責人的決定加上「語法」一節（含 EBNF）和「全域變數」一節，真假改寫成 `#nil`、`#t`，`and`、`or` 改成可以接兩個以上的運算元；同日定了名字可以用的字元，名字分大小寫，字元加上三個名稱；同日負責人確認 `#x` 的寫法、全域變數的規則、保留字和字元名稱的分法。同日依負責人的決定，把被抓走的變數改成 assignment conversion，`ref`、`deref`、`set-ref!` 一起拿掉。同日加上「和組合語言互通」一節，記下 OS 只有在 trap 外的程式用 Lisp，Lisp 用 `extern` 呼叫組合語言的函式，組合語言呼叫 Lisp 不給固定的 label，系統呼叫用 `extern` 包一層，不在 Lisp 裡嵌組合語言。同日依負責人的決定，記下內建運算只有 `+`、`*` 可以接兩個以上的運算元，內建運算的名字不能當變數、參數或函式的名字，內建運算不能當成值。同日依負責人的決定加上「中間表示法」和「MIR 的值放在哪裡」兩小節：HIR 之後先變成 MIR、LIR 再輸出指令，第一版每個值都放進 local，超過 255 格時報錯；再依負責人的決定在「全域變數」寫上初始值讀到自己、`lambda` 裡讀到下面的全域變數也報錯，呼叫的函式不檢查。內容是設計提案，沒有包含 compiler 的程式碼。
