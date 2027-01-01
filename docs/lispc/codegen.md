# 每種寫法變成哪些指令

> Lisp compiler 設計的一部分，從 `docs/lisp-compiler.md` 拆出來（2026-12-17），內文沒有改。狀態、要決定的事和修改紀錄見 [README.md](README.md)。

## 最重要的一條規則

**每個運算式編完之後，operand stack 剛好多一個值。**

有了這條規則，每種寫法的樣式都可以單獨看：它不用管子運算式裡面做了什麼，只要知道子運算式做完後 stack 頂端多一個結果。`if` 的兩個分支也因此一定留下一樣多的東西。

沒有結果的動作（例如寫記憶體）也要留一個值，統一留 `#nil`。`begin` 裡不是最後一個的運算式，結果用 `drop` 丟掉。

## 每種寫法對應的指令

下面的 `<x>` 代表「把運算式 x 編出來的指令放在這裡」。label 名稱只是示意。

### 常數

| 寫法 | 指令 |
| --- | --- |
| −32768 到 32767 的整數 | `pushi n` |
| 更大的整數（最多 29 位元） | `load_abs` 常數池裡的那一格 |
| `#nil`、`#t` | `pushnil`、`pusht` |
| 字元 `#\A` | `pushi 65`、`settag char` |

大整數那一列（負責人決定，2026-12-20）：compiler 先算出 tag 過的 32 位元字（數值左移 3 位），放進常數池，用一條 `load_abs` 讀進來。讀進來的字本身就是合法的 FIXNUM，所以不用 `rawfix`；它也不是指標，GC 看到它沒有問題。

- 常數池接在全域區後面，一個值一格 `.word`，label 是 `程式名.k編號`，例如 `bad.k0`（2026-12-20 依目前的實作改，原本寫 `lisp.k編號`，沒有程式名的前綴，多支程式合在一起時會撞名）。同一個值用了好幾次，也只放一格。
- 為什麼：一條指令就讀進來，compiler 只要寫一個 `.word`，不用把字切成兩半再組回去。五條指令的版本是手寫的位元樣式，切法、移位或 `ror` 的順序寫錯了，組出來的就是另一個數，很容易出錯。
- 代價：compiler 要多輸出一塊資料區；這塊資料要落在 `load_abs` 碰得到的前 64 KB，因為 `load_abs` 的位址是 U16。它和 `jmp`、`call` 的目標一樣是 U16 的 label，超過時應該由 assembler 報錯（[assembler.md](../assembler.md) 的檢查目前只寫到 `jmp`、`call` 這類指令，要確認也包括 `load_abs`）。
- 沒選的做法：`pushraw 高16位元`、`pushraw 16`、`rshl`、`pushraw 低16位元`、`ror` 五條指令，把字切成高低兩半再組回去。不用資料區，位址也沒有限制；中間沒有會觸發 GC 的指令，raw value 不會被 GC 看到。代價是每用一次多 4 條指令，而且手寫的位元樣式容易出錯。12/8 的初稿原本選這個。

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
| `(* a b)`、`(/ a b)`、`(mod a b)` | `fxmul`、`fxdiv`、`fxmod` | 這三條是 `[opt]`。`fxmul` 2026-12-26 起由硬體做，和 `fxadd` 一樣快；`fxdiv`、`fxmod` 由 OS 的 UNIMPL handler 模擬，會慢很多 |
| `(= a b)`、`(< a b)`、`(<= a b)`、`(> a b)`、`(>= a b)` | `fxeq`、`fxlt`、`fxle`、`fxgt`、`fxge` | 結果是 `#t` 或 `#nil` |
| `(eq? a b)` | `eq` | 比整個 32 位元 |
| `(not a)`、`(null? a)` | `pushnil`、`eq` | |
| `(logand a b)`、`(logior a b)`、`(logxor a b)` | `rand`、`ror`、`rxor` | 見下面說明 |
| `(shl a n)` | `fixraw`、`rshl` | |
| `(shr a n)` | `fixraw`、`rsar`、`settag fixnum` | |

只有 `+`、`*` 可以接兩個以上的運算元（負責人決定，12/17），由左到右兩個兩個做：`(+ a b c)` 是 `(+ (+ a b) c)`。拆開之後每個 `+`、`*` 都只有兩個運算元，後面的步驟不用處理多個運算元的情況。其他內建運算的參數個數是固定的（`-` 是一個或兩個），寫錯個數在建 AST 時報錯。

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

為什麼要有 `while`：純 Lisp 用遞迴寫迴圈，每跑一圈多一層 frame，永遠不結束的畫圖迴圈會把 stack 用完。解法有兩個，`while` 或 tail call。`tailcall` 在 SLM32 是 `[opt]`，硬體沒做就要靠 OS 用軟體搬 frame；`while` 只用 `brnil` 和 `jmp`，一定有。所以第一版一定提供 `while`；tail call 怎麼做見[optimization.md](optimization.md)「最佳化」一節。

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
(extern (make-vector n x) rt.make_vector)

(define frame-count 0)
(define line-buf (make-vector 40 0))
```

規則：

- 只能寫在最外層。寫在函式、`let`、`lambda` 裡面時報錯；區域變數用 `let`。
- 全域變數照在原始碼出現的順序編號 0、1、2……。讀是 `ldglobal n`，`(set! x <e>)` 是 `<e>`、`dup`、`stglobal n`（見「變數和賦值」）。
- 同一個名字只能定義一次。兩個全域變數撞名、全域變數和函式撞名都報錯。函式的參數和 `let` 的變數可以和全域變數同名，在它們的範圍裡蓋掉全域的那一個。
- closure 不抓全域變數。`lambda` 裡讀寫全域變數直接用 `ldglobal`、`stglobal`，不經過 environment，所以全域變數只有一份。closure 一節的 assignment conversion 也和全域變數無關：全域變數只有一份，在哪裡都可以 `set!`，不用放進盒子。

初始值：compiler 把所有 `(define x <e>)` 的 `<e>` 照原始碼的順序收進一個函式，就是[interop.md](interop.md)「需要 OS 配合的事」裡起始程式在 `main` 之前呼叫的那一個：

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
  - `<e>` 裡的 `lambda` 讀到下面的全域變數也報錯（負責人決定，12/17），就算這個 `lambda` 要等全部的初始值設好才會被呼叫。為什麼：檢查只要走遍整個 `<e>`，不用分哪些部分會在初始化時執行。代價是 `(define h (lambda () counter))` 這種其實安全的寫法也被擋下來，要把 `counter` 搬到上面。沒選的做法：不檢查 `lambda` 的本體，代價是 `(define a ((lambda () b)))` 這種當場呼叫的寫法抓不到，執行時讀到 `unbound`。
  - `<e>` 呼叫的函式讀到下面的全域變數不報錯，因為函式可以呼叫任何最外層的函式（上一點），要抓到得分析整支程式誰呼叫誰。執行時讀到的是 `unbound`。
- `<e>` 可以配置記憶體，例如 `cons`，或呼叫 `rt.make_vector`。GC 的 root 包括全域區，還沒設定的格子是 SPECIAL `unbound`（`.word 22`），不是指標，GC 掃到也安全。
- 全域區一開始每格填 `unbound`（負責人決定，12/20）：規格檔 `fields.special` 的 `unbound = 2`，tag 過是 `(2 << 3) | 0b110` = 22。
  - 為什麼：讀到還沒設定的全域變數時，值一看就知道是「還沒設定」，除錯時分得出來；FIXNUM 0 和真的設成 0 分不出來。
  - 代價：`ldglobal` 本身不檢查，讀到 `unbound` 不會 trap；要等拿它去算，例如 `fxadd`，才觸發 TYPE_ERROR，停下來的地方離讀的地方可能很遠。拿去當條件時 `unbound` 不是 `#nil`，算成真。
  - 沒選的做法：填 FIXNUM 0（12/20 以前文件這樣寫）。拿去算數不會 trap，錯的值會一路算下去，更難找。

`(define f (lambda (x) ...))` 和 `(define (f x) ...)` 都可以寫，但意思不同：

- 前者是一個裝著 closure 的全域變數。呼叫時是 `ldglobal`、`callc`，compiler 不檢查參數數量，之後也可以 `set!` 成別的 closure。
- 後者是 label。呼叫時直接 `call`，參數數量在編譯時檢查，不能 `set!`。

好處和代價：

- 好處：和 Scheme 一樣的寫法，和函式定義共用 `define`。初始值可以是任何運算式，所以 buffer 這種要執行時才配置的東西也能直接放進全域變數。
- 代價：初始值是常數也要在執行時設定，每個多兩條指令（`pushi`、`stglobal`）。只在開始時跑一次，影響很小。
- 代價：`<e>` 呼叫的函式如果讀了還沒設定的全域變數，compiler 抓不到。讀到的是全域區一開始的內容 `unbound`，讀的時候不會觸發 trap，拿去算時才 TYPE_ERROR。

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

把最外層的函式當成值來用（例如傳給別的函式）：`pushnil`、`makeclosure f`，做出一個沒有 environment 的 closure。內建運算不能這樣用，見[language.md](language.md)「語法」。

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

盒子什麼時候做（負責人決定，2026-12-18）：

- 參數（最外層函式、`lambda`、named let 的參數）：在本體開頭做。本體最前面加上「把參數換成裝著它的盒子」，之後參數的格子放的是盒子。named let 就是一個 `lambda`，參數照同樣的方式處理。
- `let` 的變數：在給初始值的時候做，初始值算完直接放進盒子。
- `let-word` 的兩個變數：和參數一樣在本體開頭做。兩個變數是從同一個字拆出來的，沒有各自的初始值可以包，所以拆完之後，本體最前面把要放盒子的那個換成裝著它的盒子。
- named let 的名字：不能 `set!`（見[language.md](language.md)「幾點說明」），所以不會放進盒子。本體裡的 `(loop ...)` 照「`lambda` 呼叫自己」直接 `call`。如果允許 `set!`，`loop` 要放進盒子，每次呼叫都要先讀盒子再 `callc`，tail call 的「換掉參數、跳回開頭」也不能用，每次進入 named let 還要多配置一次記憶體。

還沒定（負責人決定）：

- 盒子用什麼表示，讀和寫各用哪幾條指令。例如 cdr 放 `#nil` 的 cons，讀是 `car`、寫是 `rplaca`。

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
- 呼叫自己而且在最後一步時，編成「換掉參數、跳回開頭」，見[optimization.md](optimization.md)「最佳化」的 tail call 一節。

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

沒有 `make-vector` 這個內建運算（負責人決定，2026-12-21）。要配 vector 時，用 `extern` 宣告組合語言的函式 `rt.make_vector`，見[interop.md](interop.md)「Lisp 呼叫組合語言的函式：`extern`」：

```lisp
(extern (make-vector n x) rt.make_vector)

(define line-buf (make-vector 40 0))
```

`make-vector` 不再是內建運算的名字，所以可以拿來當 `extern` 的名字；要叫別的名字也可以。參數個數照 `extern` 的規則固定是兩個，沒有「省略 `<x>` 時填 `#nil`」的寫法，要填 `#nil` 就自己寫 `#nil`。

`rt.make_vector` 照 Lisp 的呼叫規則寫：`ldarg 0` 是 `n`、`ldarg 1` 是 `x`，最後留下 vector 再 `ret`。它做的事：

1. `enter 1` 開一格 local，`ldarg 0`、`allocv vector` 配出 vector，存進 local 0。
2. 從 `i = n` 開始往前數：`i` 是 0 就結束；否則 `i` 減一，`objset` 把第 `i` 格設成 `x`。
3. 讀回 local 0，`ret`。

為什麼要整段填完：`allocv` 照長度配一個 object，但規格檔寫 payload 未初始化，裡面是上一次留下的垃圾。GC 會把垃圾當成指標，所以下一次可能觸發 GC 的指令之前，每一格都要填好。

為什麼這樣是安全的：

- `n`、`x` 是參數，呼叫之前就算完了，所以 `x` 本身要配置記憶體也沒關係。
- 從 `allocv` 到 `ret`，只有 `objset`、`fxeq`、`fxsub`、`dup`、`swap`、`drop`、local 的讀寫和跳躍，沒有會配置記憶體的指令，也沒有 `call`。這幾條都不是 `[opt]`，不會進 UNIMPL handler。
- vector 在填值的整段時間都放在 local 0（`enter` 先填 `#nil`），是 GC 會掃的地方。
- 從 `n` 往下數，只有 `i > 0` 時才做 `fxsub`，不會溢位；也不用另外存 `n`。`n` 是 0 時第一圈就結束。
- vblank 中斷可能發生在迴圈中間，但 OS 的 GC 只掃自己這個 task 的 stack 和 heap，而且只在這個 task 自己配置記憶體時才跑（見「和 GC 的約定」、[spec.md](../spec.md) 的 X1）。
- `n` 是負數或不是 FIXNUM 時，`allocv` 照規格檔觸發 TYPE_ERROR 或 BOUNDS，迴圈還沒開始。
- 這段是手寫的，不經過最佳化，所以不會有 pass 把會配置記憶體的運算式搬進 `allocv` 和迴圈之間。

- 好處：compiler 不用知道 vector 怎麼配，沒有 `make-vector` 節點、沒有只有 compiler 能產生的 `allocv` 節點，也沒有改寫的 pass。呼叫的地方就是一般的 `extern` 呼叫，最佳化把它當成一般的函式呼叫，本來就當作可能會配置記憶體。程式碼只有一份。GC 的安全理由只要在這一個函式裡守住。
- 代價：
  - 每次多一組 `call`、`ret`。程式通常只在開頭配幾個 buffer，影響很小。
  - 每支要配 vector 的程式都要自己寫一行 `extern`。
  - `n` 不對時，trap 的 PC 在 `rt.make_vector` 裡面，不在呼叫它的 Lisp 程式裡。IDE 和 OS 顯示的錯誤位置是這個函式，要看 stack 上的 return PC 才知道是誰呼叫的。
  - 迴圈裡每一圈都 `ldarg 1`；v0.2.4 的 `ldarg` 要多讀一次 argc，比 `ldlocal` 多一次記憶體存取。要省可以先把 `x` 放進第二格 local。
- 沒選的做法：
  - `make-vector` 當內建運算，用一個 pass 改寫成填值的迴圈（12/16 選的做法，12/21 換掉）：compiler 自己處理，每個用到的地方多十幾條指令；要一個原始碼寫不出來的 `allocv` 節點，pass 還要放在最佳化之後，免得會配置記憶體的運算式被搬進 `allocv` 和迴圈之間。
  - `make-vector` 當內建運算，compiler 把它編成 `call rt.make_vector, 2`，只有一個參數時補 `#nil`：寫法和 Scheme 一樣，但 compiler 要多一種「呼叫固定 label 的內建運算」，`make-vector` 也要繼續佔一個內建運算的名字。
  - 用 Lisp 寫一個共用的函式：要給 Lisp 一個「配好但還沒填」的寫法，GC 的規則變成寫的人自己守，最佳化也可能動到它。

放在哪裡（負責人決定，12/21）：`tools/lispc/rt/make_vector.asm`。compiler 不會自動把它加進輸出；要用的程式自己把這個檔案和其他檔案一起交給 assembler。所有檔案共用一份 label 表（見[interop.md](interop.md)「需要 assembler 配合的事」），所以一次組譯只能放一份。沒有放進去時，assembler 會報 `rt.make_vector` 沒有定義。寫法的約定（label、給 IDE 讀的 `;!` 那一行，格式負責人 12/21 確認）見 [tools/lispc/rt/README.md](../../tools/lispc/rt/README.md)。

SLM32 IDE 是例外（負責人決定，12/21）：Lisp 程式呼叫了 runtime 的函式時，IDE 自動把那個檔案加進這次的組譯，文字的 `.lisp` 和積木都一樣；如果已經自己加了定義那個 label 的檔案，就不再加。`extern` 那一行：文字的 `.lisp` 照舊自己寫；積木由 IDE 自動加在產生的 Lisp 最前面，因為寫積木的人看不到、也改不了產生的 Lisp。命令列的 `lispc`、`asm` 沒有這個例外，照上面自己加檔案。

- 為什麼文字檔不自動加 `extern`：IDE 不改使用者打的原始碼，compiler 編的和畫面上看到的一樣，錯誤的行號也不會偏掉。
- 代價：同一支 `.lisp` 在 IDE 裡編得過，換到命令列要記得自己加 runtime 的檔案。

`rt` 這個前綴保留給 runtime（負責人決定，12/21），但只是約定，compiler 和 assembler 都不檢查：程式不要取名 `rt`，手寫的組合語言 label 也不要用 `rt.` 開頭。

- 為什麼只是約定：真的撞名時，所有檔案共用一份 label 表，assembler 會報 label 重複，不會靜靜地出錯。lispc 自己產生的 label（`rt.start`、`rt.fn0`、`rt.init` 這些）也不會和 `rt.make_vector` 撞到。
- 代價：`rt.lisp` 這種檔名還是編得過，要等到和 runtime 的 label 撞名時才在組譯時報錯。
- 沒選的做法：lispc 遇到程式名是 `rt` 時報錯。多一條檢查，但手寫的組合語言還是擋不到。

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

## 和 GC 的約定

SLM32 的 raw value liveness rule：raw value 不能跨過可能觸發 GC 的指令留在 stack、local、參數或 environment 裡。硬體不檢查，要 compiler 保證。

compiler 靠結構保證，不用另外分析：

- raw value 只出現在一個樣式的內部，例如 `fixraw` 到 `store_32` 之間。
- 每個樣式都是先把所有子運算式編完，才開始產生 raw value；產生之後到用掉之前，沒有 `cons`、`alloc`、`makeenv`、`makeclosure` 和任何 `call`。
- 樣式結束時留在 stack 上的一定是 tagged value。
- 走 MIR、LIR 之後（12/17）：MIR 的值全部是 tagged value，可以放進 local；raw value 只在 LIR 展開單一運算時出現，不分配 local，見[pipeline.md](pipeline.md)「MIR 的值放在哪裡」。

所以任何會觸發 GC 的指令執行時，stack 上屬於這支程式的值都是 tagged 的。frame header 裡的 saved FP、return PC、argc 是 raw 的，那是硬體放的，GC 要照 frame layout 跳過它們，這是 GC 的工作。

compiler 對 OS 的假設（要和寫 GC 的人確認，剛好是同一個人）：

- GC 只在這個 task 自己執行到會配置的指令時發生。vblank 切換 task 不會去回收被切走的 task。
- GC 的 root 是 operand stack、全域區和 `ENV`。
