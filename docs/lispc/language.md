# Lisp 的語法

> Lisp compiler 設計的一部分，從 `docs/lisp-compiler.md` 拆出來（2026-12-17），內文沒有改。狀態、要決定的事和修改紀錄見 [README.md](README.md)。

## 語法（2026-12-17）

這一節定原始碼長什麼樣子，也就是[pipeline.md](pipeline.md)「compiler 的結構」第 1、2 步要讀的東西。每種寫法變成什麼指令在下一節。

### 詞法

- **空白**：空格、tab、換行分開 token。`(`、`)` 自己就是一個 token，前後不用空白。
- **註解**：`;` 到行尾（負責人決定，12/17）。
- **整數**：十進位，例如 `42`、`-7`；十六進位，例如 `#xFF`（負責人決定，12/17）。`#x` 後面接 `0`–`9`、`a`–`f`、`A`–`F`，不能加負號。範圍是 FIXNUM 的 29 位元：−268435456 到 268435455（`#xFFFFFFF`），超出範圍時報錯。一個 32 位元的像素字放不進一個整數，要照[codegen.md](codegen.md)「32 位元的字」拆成兩個 16 位元，例如 `(mem-set2! addr #xFFFF #x0000)`。
- **`#nil`、`#t`**：假和真，只有 `#nil` 算假（負責人決定，12/17）。
- **字元**：`#\` 接一個看得見的字元，例如 `#\A`、`#\(`、`#\;`；或接三個名稱之一：`#\space`（32）、`#\newline`（10）、`#\tab`（9）（負責人決定，12/17）。
  - 怎麼分（負責人決定，12/17）：`#\` 後面如果接著兩個以上的英文字母，整串要是三個名稱之一，否則報錯，例如 `#\spcae`。其他情況只讀一個字元，所以 `#\a)` 是字元 `a` 後面接 `)`。
  - 為什麼加名稱：空白、換行、tab 不是看得見的字元，沒有名稱就寫不出來，只能寫 `(integer->char 32)`，比較難讀。以後要再加名稱，舊的程式不受影響，因為現在拼錯的名稱會報錯，不會被讀成別的東西。
- **名字**：只能用英文字母、數字和 `+`、`-`、`*`、`/`、`<`、`>`、`=`、`?`、`!`、`_`（負責人決定，12/17）。用到表外的字元時報錯。一個 token 寫得像整數就是整數，否則就是名字，所以 `-7` 是整數，`-` 和 `-x` 是名字。
  - 為什麼列出可以用的字元：規則短，打錯字元時馬上報錯。表裡已經有內建運算的名字用到的字元（`+`、`<=`、`char->integer`、`set-car!`、`null?`）。以後要加字元，舊的程式不受影響。
  - 沒選的做法：列出不能用的字元（空白、`(`、`)`、`;`、`"`、`'` 以外都可以，不能用 `#` 開頭），比較像 Scheme。代價是 `a.b`、`x|y` 這種名字也會被接受。
  - 名字分大小寫（負責人決定，12/17）：`Foo` 和 `foo` 是兩個不同的名字，`Define` 也不是保留字。這和現在的 Scheme（R7RS）一樣，parser 照原樣比對字串就好。沒選的做法是讀進來時全部轉成小寫，像舊的 Lisp；代價是 parser 多一步，錯誤訊息裡的名字也會和原始碼寫的不一樣。
- **label**：只出現在 `extern` 的最後，照 [assembler.md](../assembler.md) 的 label 規則：英文字母、數字、`_`、`.`，不能用數字開頭，例如 `io.draw_tile`。
- **保留字**：特殊形式的名字（`define`、`extern`、`set!`、`if`、`while`、`and`、`or`、`begin`、`let`、`let-word`、`lambda`）不能當變數或函式的名字（負責人決定，12/17）。
- **內建運算的名字**：`+`、`car`、`vector-ref` 這些內建運算的名字，也不能當變數、參數或函式的名字（負責人決定，12/17）。和保留字不同的是，內建運算在語法上是普通的名字（見下面「幾點說明」），`(car x)` 的 `car` 要讀得進來，所以 parser 不擋；在建 AST 時，遇到綁定名字的地方（`define`、`extern` 的名字，函式和 `lambda` 的參數，`let`、named let、`let-word` 的名字）才報錯。
  - 好處：看到 `(car x)` 就一定是內建運算，不用查作用域；讀程式的人也不會被同名的變數搞混。
  - 沒選的做法：區域變數優先，像 Scheme 一樣可以遮住內建運算。代價是 `(let ((car 1)) (car x))` 在編譯時不會報錯，到執行時才失敗。
- **內建運算不能當成值**：內建運算的名字只能放在呼叫的第一個位置。`(f car)`、`(define g car)` 這種把它當成值的寫法，在建 AST 時報錯（負責人決定，12/17）。要傳出去時自己包一層：`(f (lambda (p) (car p)))`。
  - 好處：compiler 不用多做事，後面的步驟永遠看不到「當成值的內建運算」；也不用決定 `+`、`-` 這些參數個數不固定的運算要包成幾個參數。以後要開放，原本編得過的程式都還是編得過。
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

- 內建運算（`+`、`car`、`cons`、`mem-set2!`、`vector-ref`……）在語法上都只是 `application`，讀取時不用認得它們。名字是哪一種、參數數量對不對，在第 2 步建 AST 時查表決定。`(- a)` 只有一個運算元，也是在這一步處理。`make-vector` 不是內建運算，用 `extern` 宣告 `rt.make_vector`，見 [codegen.md](codegen.md)「cons 和 vector」（2026-12-21）。
- `let` 和 named let 看第二個元素就分得出來：`(` 是一般的 `let`，名字是 named let。
- `define` 和 `extern` 只能出現在最外層。`(define (f ...) ...)` 是函式，`(define x ...)` 是全域變數，看 `define` 後面是 `(` 還是名字。`extern` 見[interop.md](interop.md)「和組合語言互通」。
- `extern` 的名字和內建運算一樣不能當成值，只能放在呼叫的第一個位置，在 HIR 的語意檢查報錯，見 [interop.md](interop.md)（負責人決定，12/19）。最外層的函式可以當成值。
- `set!` 只能改參數、`let` 的變數和全域變數；改函式、`extern` 的名字會報錯。這在第 2 步查表時檢查，EBNF 看不出來。被 closure 抓走的變數也可以改，見 closure 一節的 assignment conversion（12/17）。
- named let 的名字（`(let loop ...)` 的 `loop`）也不能 `set!`，會報錯（負責人決定，12/18）；它的參數可以改。原因是本體裡的 `(loop ...)` 直接編成 `call`，不經過變數，見[codegen.md](codegen.md)「`lambda` 呼叫自己」；改得了的話，`loop` 就要放進盒子，直接 `call` 和 tail call 都不能用。內層的 `let` 重新綁定同一個名字是另一個變數，照一般的 `let` 變數處理。
- `application` 的第一個元素也可以是運算式，例如 `((make-adder 1) 2)`，見[codegen.md](codegen.md)「函式呼叫」。
