# Lisp compiler 的測試

這個資料夾放 Lisp compiler（lispc）的測試，可以用 AI 寫（[ai-policy.md](../../../docs/ai-policy.md)）。compiler 本身在 `../src/`，由負責人自己寫。設計見 [docs/lispc/](../../../docs/lispc/README.md)。

```bash
cd tools
cargo test -p lispc                                   # 全部（ignore 的不跑）
cargo test -p lispc --test parse                      # 只跑讀取
cargo test -p lispc --test resolve                    # 只跑名字解析
cargo test -p lispc --test assign_conv                # 只跑 assignment conversion
```

測試直接呼叫函式庫，不經過執行檔：

| 檔案 | 測哪一步 | 呼叫的函式 |
| --- | --- | --- |
| `parse.rs` | 讀取：lexer 加 parser | `lispc::frontend::parse` |
| `resolve.rs` | 名字解析：AST 變成 HIR | `lispc::backend::lower_to_hir` |
| `assign_conv.rs` | assignment conversion：被抓又被 `set!` 的變數放進盒子 | `lispc::backend::lower_to_hir`（這個 pass 在裡面跑） |
| `common/mod.rs` | 共用的小工具：位元組位置換成行號、把 AST 印成字串 | — |

答案都是照 `docs/lispc/` 的文件手算的，沒有拿 lispc 的輸出當答案。

## 怎麼比

- **讀取成功的測試**：`common::show_program` 把 AST 印成一行一個最外層定義的字串，和手寫的答案比。印的樣子和原始碼很像，只差兩處，讓樹的形狀看得出來：呼叫 `(f x)` 印成 `(app f x)`，字元 `#\A` 印成 `(char 65)`。parser 放棄的節點印成 `<error>`。
- **讀取出錯的測試**：只比「哪幾行有錯」，用集合比，不比訊息的文字和欄位，和 asm 的 judge 一樣。錯的那一行前後各放一行正確的定義，確認錯誤恢復之後不會多報。
- **名字解析的測試**：只看錯誤，不看 HIR 的形狀，因為 HIR 還在改。每個例子都先確定讀取沒有錯，所以錯誤一定是名字解析報的。比的是排好的行號列表，一個錯誤一個行號，所以同一行報兩次也會被抓到。
- **assignment conversion 的測試**：要看 HIR 的形狀，所以檔案裡有一個 HIR 印表函式 `show`，把一個函式的本體印成一行，和手寫的答案比。印的樣子和原始碼很像：盒子的三個節點印成 `(box-new e)`、`(box-get n)`、`(box-set! n e)`，內建運算印成 `PrimOpKind` 的名字（`(Add a b)`），多個運算式的本體印成 `(begin ...)`，`lambda` 在參數後面印出抓了哪些變數 `(captures n)`。HIR 之後加的節點印成 `Debug`，不會讓測試編不過。
- **名字定義兩次**：文件只說報錯，沒說指向哪一個，所以只要求剛好一個錯誤，而且在兩行的其中一行。

## 現在的結果（2026-12-18）

- `parse.rs`：42 個，全部通過。
- `resolve.rs`：41 個，全部通過。
- `assign_conv.rs`：10 個，全部通過。`let_word_var` 在 `let-word` 的盒子寫好之後拿掉 ignore，同時補了 `let_word_lo_only`、`let_word_both`（2026-12-18）。
- 內建運算的兩個測試（`builtins_resolve`、`builtin_arity`）在內建運算寫好之後拿掉 ignore（2026-12-17）。
- `global_init_reads_later_global` 在語意檢查寫好之後拿掉 ignore，同時補了初始值順序的另外四個測試（2026-12-17）。

## 找到的問題

- **`#x` 的數字被當成十進位讀**（已修）：`src/frontend/lexer.rs` 的 `hex` 原本把 `#x` 後面的字串交給 `I29::parse`，它用十進位解析，所以 `#x10` 讀成 10、`#xFF` 報錯。`int_hex_value`、`int_hex_range` 抓到這個問題，負責人 12/17 修好了。

## judge 先假設、要負責人確認的事

- 一個錯誤的位置用 `Rich` 的 span 開頭算行號。錯誤指向整個運算式或指向那個名字都可以，因為例子裡兩者在同一行。
- 參數和 `let-word` 的盒子插在本體最前面，原本的本體整個接在後面，不攤平：本體有好幾個運算式時印成 `(begin (set! p (box-new p)) (begin ...))`。這是負責人 12/18 選的做法（`Seq` 不攤平），文件只寫了「本體最前面加上」，沒寫攤不攤平。
- `builtin_arity` 假設 `car`、`cons`、`not`、`vector-ref`、`mem-set!`、`mem-set2!` 的參數個數是固定的，照文件各表的寫法。`+` 可以接兩個以上（「`(+ a b c)` … 由左到右兩個兩個做」），`-` 可以只接一個（`(- a)`），所以這兩個沒放進參數個數錯誤的測試。寫這個測試時 `*` 能不能接三個文件還沒寫；12/17 負責人定了只有 `+`、`*` 可以接兩個以上，這些情況（`(* 1 2 3)`、`(+ 1)`、`(- 1 2 3)`、`make-vector` 的個數）還沒有測試。

## 每個測試在測什麼

### `parse.rs`

| 測試 | 測什麼 | 答案的重點 |
| --- | --- | --- |
| `int_decimal` | 十進位整數 | `42`、`0`、`-7` |
| `int_decimal_range_edges` | 29 位元的兩端 | `268435455`、`-268435456` 讀得進來 |
| `int_decimal_out_of_range` | 超出 29 位元 | `268435456`、`-268435457` 在第 2 行報錯 |
| `int_hex_value` | `#x` 的值是十六進位，大小寫都可以 | `#x10` = 16、`#xFF` = `#xff` = 255 |
| `int_hex_range` | `#x` 的範圍 | `#xFFFFFFF` = 268435455；`#x10000000` 報錯 |
| `int_hex_bad` | `#x` 不能加負號、不能沒有數字、不能有十六進位以外的字 | `#x-1`、`#x`、`#xG` 都報錯 |
| `int_or_name` | 「寫得像整數就是整數，否則就是名字」 | `(- x)` 的 `-` 是名字；`-x`、`+5`、`1a` 是名字（EBNF 的 decimal 只有 `-` 號）；`(- 7)` 是呼叫 `-`，`(-7)` 是呼叫整數 −7 |
| `nil_and_true` | `#nil`、`#t` | |
| `t_and_nil_are_names` | `t`、`nil` 不是常數 | 可以當參數名和全域變數名 |
| `char_visible` | `#\` 接一個看得見的字元 | `#\(`、`#\)`、`#\;`、`#\#` 都是字元，`;` 不會被當成註解；`#\~` = 126 是最後一個 |
| `char_names` | 三個名稱 | `#\space` = 32、`#\newline` = 10、`#\tab` = 9 |
| `char_one_letter_then_paren` | 文件的例子 `#\a)` | 字元 `a`（97）後面接 `)` |
| `char_bad_names` | 兩個以上的英文字母時，整串要是三個名稱之一 | `#\spcae`、`#\ab`、`#\Space` 報錯 |
| `char_not_visible` | 空白不是看得見的字元 | `#\ ` 報錯 |
| `name_all_allowed_chars` | 名字可以用的字元全部用一次 | `a_B9`、`<=>`、`!?`、`*/+-`、`char->integer`、`set-car!` |
| `name_bad_chars` | 表外的字元報錯 | `a.b`（`.` 只能在 label）、`x|y`、`x@`、`"hi"`、`'x` |
| `name_case_sensitive` | 名字分大小寫 | `Define` 不是保留字；`Foo`、`foo` 是兩個參數 |
| `name_reserved` | 11 個特殊形式的名字不能當全域變數名 | 第 1–11 行各報一次，第 12 行的 `ok` 沒錯 |
| `name_reserved_as_param_or_local` | 保留字也不能當函式名、參數名、`let` 變數名、`lambda` 參數名 | |
| `parens_need_no_space` | `(`、`)` 前後不用空白 | `(define(f)(g(h)1))` |
| `whitespace_kinds` | 空格、tab、換行 | |
| `comments` | `;` 到行尾；行尾、兩行之間、定義裡面的註解；最後一行沒有換行 | 只剩兩個定義 |
| `empty_program` | 空的檔案、只有空白、只有註解 | 零個定義，沒有錯誤 |
| `top_fun_def` | 函式定義，零個或多個參數，本體多個運算式 | |
| `top_global_def` | 全域變數，初始值可以是 `lambda` | |
| `top_extern_def` | `extern`，label 可以有 `.`、`_`、數字 | `os.yield`、`io.draw_tile`、`_x9.a` |
| `top_extern_bad_label` | label 不能用數字開頭、不能有 `-`、`?`，不能沒有 label | |
| `top_level_only_definitions` | 最外層只能是 `define`、`extern`；`define`、`extern` 不能在函式裡 | `42`、`(f 1)`、`x` 在最外層都報錯 |
| `top_bad_shapes` | 函式本體至少一個運算式；全域變數剛好一個初始值 | `(define (f))`、`(define x)`、`(define x 1 2)`、`(define)` |
| `unbalanced_parens` | 少一個或多一個 `)` | |
| `expr_set` | `set!` 接一個名字和一個運算式 | `(set! 1 2)`、`(set! x)` 報錯 |
| `expr_if` | 有沒有 else 都可以，其他個數報錯 | `(if c)`、`(if c 1 2 3)` 報錯 |
| `expr_while` | 本體至少一個運算式 | |
| `expr_and_or` | 兩個以上的運算元 | `(and x)`、`(or x)`、`(and)` 報錯 |
| `expr_begin` | 至少一個運算式 | `(begin)` 報錯 |
| `expr_let` | 一般的 `let` 和 named let；零個 binding | `(let () 1)`、`(let loop () 1)` 都合法 |
| `expr_let_bad` | 沒有本體、binding 沒有值、binding 沒有括號、binding 的名字是整數 | |
| `expr_let_word` | `(let-word (hi lo) addr body...)` | 只有一個名字、沒有本體報錯 |
| `expr_lambda` | 零個或多個參數；參數要有括號 | `(lambda (x))`、`(lambda x x)` 報錯 |
| `expr_application` | 零個參數的呼叫；第一個元素是運算式 | `((make-adder 1) 2)` = `(app (app make-adder 1) 2)`；`()` 報錯 |
| `expr_nested` | 一個有 `let`、`while`、`set!`、`if`、`and`、`or`、字元的函式 | 每一層都在對的位置 |
| `several_errors_reported_together` | 錯誤恢復 | 第 2、4、6 行的錯一次報出來，中間的定義沒有多報 |

### `resolve.rs`

| 測試 | 測什麼 |
| --- | --- |
| `every_kind_of_name_resolves` | 參數、`let` 變數、全域變數、函式、`extern` 都查得到；參數、`let` 變數、全域變數可以 `set!` |
| `function_defined_later` | 呼叫定義在後面的函式（互相遞迴） |
| `function_as_value` | 最外層的函式當成值傳給別的函式 |
| `global_init_order_ok` | 初始值讀上面的全域變數、呼叫後面的函式 |
| `global_holding_closure` | `(define f (lambda ...))` 可以 `set!`，呼叫時不檢查參數個數 |
| `local_shadows_global` | 參數和 `let` 變數蓋掉同名的全域變數 |
| `named_let_body_sees_name_and_params` | named let 的本體看得到名字和參數 |
| `let_word_names_visible_in_body` | `let-word` 的兩個名字在本體裡看得到 |
| `lambda_reads_outer_variables` | `lambda` 讀外層的參數和 `let` 變數，巢狀兩層 |
| `undefined_name` | 讀沒定義的名字 |
| `undefined_function_call` | 呼叫沒定義的名字 |
| `undefined_set` | `set!` 沒定義的名字 |
| `names_are_case_sensitive` | 定義 `count`，用 `Count` 報錯 |
| `undefined_in_global_init` | 全域變數的初始值用了沒定義的名字 |
| `let_inits_do_not_see_let_names` | `let` 的初始值看不到同一個 `let` 的名字 |
| `let_name_not_visible_after_let` | `let` 結束之後名字看不到 |
| `lambda_param_not_visible_outside` | `lambda` 的參數在外面看不到 |
| `param_not_visible_in_other_function` | 參數不會漏到下一個函式 |
| `named_let_inits_do_not_see_name` | named let 的初始值看不到迴圈的名字 |
| `named_let_name_not_visible_after` | named let 結束之後迴圈的名字看不到 |
| `set_function_is_error` | `set!` 函式名報錯 |
| `set_extern_is_error` | `set!` `extern` 的名字報錯 |
| `set_named_let_name_is_error` | `set!` named let 的名字報錯（負責人 12/18 決定）：在本體裡直接改、在本體裡的 `lambda` 裡改 |
| `set_named_let_param_and_shadowing_name` | named let 的參數可以 `set!`，被 `lambda` 抓走也可以；本體裡的 `let` 重新綁定 `loop` 是另一個變數，可以 `set!`。確認檢查的是變數本身，不是名字的字串 |
| `function_arity` | 函式的參數太多、太少 |
| `zero_param_function_arity` | 零個參數的函式多給一個 |
| `extern_arity` | `extern` 的參數太多、太少 |
| `closure_call_arity_not_checked` | 呼叫參數裡的 closure 不檢查個數 |
| `duplicate_global` | 兩個全域變數同名 |
| `duplicate_global_and_function` | 全域變數和函式同名 |
| `duplicate_function` | 兩個函式同名（參數個數不同也算） |
| `duplicate_extern_and_function` | `extern` 和函式同名 |
| `several_errors_reported_together` | 三種錯誤一次報出來 |
| `builtins_resolve` | 每個內建運算照文件的參數個數用一次，不報錯 |
| `builtin_arity` | 固定參數個數的內建運算，個數不對時報錯 |
| `global_init_reads_later_global` | 初始值讀下面的全域變數報錯，讀上面的不報錯 |
| `global_init_reads_itself` | 初始值讀自己報錯，例如 `(define b b)` |
| `global_init_reads_later_global_nested` | 讀到下面的全域變數藏在 `let`、`if`、呼叫的參數裡，一樣報錯 |
| `global_init_lambda_reads_later_global` | 初始值裡的 `lambda`、巢狀兩層的 `lambda`、named let 的本體讀到下面的全域變數，都報錯（負責人 12/17 決定） |
| `global_init_calls_function_reading_later_global` | 初始值呼叫的函式讀到下面的全域變數，不報錯 |
| `set_captured_variable_is_allowed` | `set!` 被 `lambda` 抓走的變數不報錯（assignment conversion，負責人 12/17 決定）：在 `lambda` 裡改、在外面改、巢狀兩層的 `lambda` 裡改、改 `let` 的變數。盒子怎麼做還沒定，所以只測不報錯 |

### `assign_conv.rs`

| 測試 | 測什麼 | 答案的重點 |
| --- | --- | --- |
| `make_counter` | codegen.md 的例子：`n` 被 `lambda` 抓走，又在 `lambda` 裡被 `set!` | `let` 的初始值變成 `(box-new 0)`；`lambda` 裡兩次讀 `n` 都是 `(box-get n)`；`set!` 變成 `(box-set! n ...)`，寫的對象是 `n` 本身，不是包過的；沒有包兩層；`lambda` 抓的還是 `n` |
| `top_level_param` | 最外層函式的參數被抓又被 `set!` | 函式本體最前面是 `(set! n (box-new n))`；外面最後讀 `n` 也是 `(box-get n)` |
| `lambda_param` | `lambda` 的參數 | 盒子在這個 `lambda` 的本體開頭做；插入的 `set!` 沒有再被改成 `box-set!`（之前同一棵樹走兩次時會） |
| `nested_lambda_params` | 兩層 `lambda` 各有一個要放盒子的參數 | 每個參數只在自己的 `lambda` 開頭做盒子；中間那層抓了 `x`，但開頭只做 `y` 的盒子 |
| `named_let_param` | named let 的參數 | 盒子在 named let 的 `lambda` 本體開頭做；`(loop 0)` 不變，`loop` 不放盒子 |
| `param_and_let_each_boxed_once` | 參數和 `let` 的變數都要放盒子 | 參數在本體開頭、`let` 包初始值，各一次，沒有 `(box-new (box-new ...))` |
| `param_not_boxed` | 只被 `set!` 或只被抓的參數 | 都不放盒子，本體原樣，不多包 `begin` |
| `let_word_var` | `let-word` 的變數被抓又被 `set!` | 盒子在 `let-word` 的本體開頭做；`lo` 沒被抓，不放盒子 |
| `let_word_lo_only` | 只有 `lo` 被抓又被 `set!` | 本體開頭只做 `lo` 的盒子；`hi` 原樣讀，不是 `(box-get hi)` |
| `let_word_both` | `hi`、`lo` 都被抓又被 `set!` | 本體開頭先 `hi` 再 `lo`，各做一次盒子；本體裡讀兩個都是 `(box-get ...)` |

## 之後要補的

- **端到端**：Lisp 原始碼經過 lispc、`asm::assemble`，在模擬器上跑，比對結果。要等產生指令的部分和 `main.rs` 寫好，也要在 `tools/lispc/Cargo.toml` 加 `asm`、`emu` 當 dev-dependencies。
- 文件「怎麼測」裡的 GC 測試和「開、關最佳化結果一樣」的測試，也要等端到端可以跑。
