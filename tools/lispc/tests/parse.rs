//! Tests for the reader: lexer + parser (`lispc::frontend::parse`).
//!
//! Every expected value comes from the 語法 section of docs/lisp-compiler.md
//! (詞法 and EBNF), worked out by hand. None was copied from lispc's output.
//! What each test checks is in tests/README.md.
//!
//! Success cases print the AST with `common::show_program` and compare the
//! string. Error cases compare only the set of lines that have an error, like
//! the asm judge: the message text and the column are not compared.

mod common;

use std::collections::BTreeSet;

use common::{parse_error_lines, parse_ok, show_program};

/// `src` parses with no errors and prints as `want`.
#[track_caller]
fn ok(src: &str, want: &str) {
    let ast = parse_ok(src);
    assert_eq!(show_program(&ast), want, "source:\n{src}");
}

/// `src` has errors on exactly the lines in `lines`.
#[track_caller]
fn err(src: &str, lines: &[usize]) {
    let got = parse_error_lines(src);
    let want: BTreeSet<usize> = lines.iter().copied().collect();
    assert_eq!(got, want, "error lines differ; source:\n{src}");
}

// =========================================================================
// 詞法：整數
// =========================================================================

#[test]
fn int_decimal() {
    ok("(define x 42)", "(define x 42)");
    ok("(define x 0)", "(define x 0)");
    ok("(define x -7)", "(define x -7)");
}

/// 範圍是 FIXNUM 的 29 位元：−268435456 到 268435455。
#[test]
fn int_decimal_range_edges() {
    ok("(define x 268435455)", "(define x 268435455)");
    ok("(define x -268435456)", "(define x -268435456)");
}

#[test]
fn int_decimal_out_of_range() {
    err("(define x 1)\n(define y 268435456)\n(define z 2)", &[2]);
    err("(define x 1)\n(define y -268435457)\n(define z 2)", &[2]);
}

/// `#x` 後面接 0–9、a–f、A–F，值是十六進位。
#[test]
fn int_hex_value() {
    ok("(define x #x10)", "(define x 16)");
    ok("(define x #xFF)", "(define x 255)");
    ok("(define x #xff)", "(define x 255)");
    ok("(define x #x0)", "(define x 0)");
}

/// `#xFFFFFFF` 是最大的 FIXNUM 268435455；多一位就超出範圍。
#[test]
fn int_hex_range() {
    ok("(define x #xFFFFFFF)", "(define x 268435455)");
    err("(define x 1)\n(define y #x10000000)\n(define z 2)", &[2]);
}

/// `#x` 不能加負號，後面也一定要有數字。
#[test]
fn int_hex_bad() {
    err("(define x 1)\n(define y #x-1)\n(define z 2)", &[2]);
    err("(define x 1)\n(define y #x)\n(define z 2)", &[2]);
    err("(define x 1)\n(define y #xG)\n(define z 2)", &[2]);
}

/// 「一個 token 寫得像整數就是整數，否則就是名字，所以 `-7` 是整數，`-` 和 `-x`
/// 是名字。」EBNF 的 decimal 只有 `-` 號，所以 `+5` 是名字；`1a` 也是名字。
#[test]
fn int_or_name() {
    ok("(define (f x) (- x))", "(define (f x) (app - x))");
    ok("(define (f -x) -x)", "(define (f -x) -x)");
    ok("(define +5 1)", "(define +5 1)");
    ok("(define 1a 1)", "(define 1a 1)");
    ok("(define (f) (- 7))", "(define (f) (app - 7))");
    ok("(define (f) (-7))", "(define (f) (app -7))");
}

// =========================================================================
// 詞法：#nil、#t
// =========================================================================

#[test]
fn nil_and_true() {
    ok("(define x #nil)", "(define x #nil)");
    ok("(define x #t)", "(define x #t)");
}

/// `t`、`nil` 不是常數，可以當名字（「為什麼用 `#nil`、`#t`」）。
#[test]
fn t_and_nil_are_names() {
    ok(
        "(define (f t nil) (t nil))",
        "(define (f t nil) (app t nil))",
    );
    ok("(define t 0)", "(define t 0)");
}

// =========================================================================
// 詞法：字元
// =========================================================================

/// `#\` 接一個看得見的字元，包括 `(`、`;`。
#[test]
fn char_visible() {
    ok("(define c #\\A)", "(define c (char 65))");
    ok("(define c #\\a)", "(define c (char 97))");
    ok("(define c #\\0)", "(define c (char 48))");
    ok("(define c #\\()", "(define c (char 40))");
    ok("(define c #\\))", "(define c (char 41))");
    ok("(define c #\\;)", "(define c (char 59))");
    ok("(define c #\\#)", "(define c (char 35))");
    ok("(define c #\\~)", "(define c (char 126))");
}

/// 三個名稱：space（32）、newline（10）、tab（9）。
#[test]
fn char_names() {
    ok(
        "(define (f) (g #\\space #\\newline #\\tab))",
        "(define (f) (app g (char 32) (char 10) (char 9)))",
    );
}

/// 「其他情況只讀一個字元，所以 `#\a)` 是字元 `a` 後面接 `)`。」
#[test]
fn char_one_letter_then_paren() {
    ok("(define (f) (g #\\a))", "(define (f) (app g (char 97)))");
}

/// 「`#\` 後面如果接著兩個以上的英文字母，整串要是三個名稱之一，否則報錯。」
/// 名字分大小寫，所以 `#\Space` 也不是三個名稱之一。
#[test]
fn char_bad_names() {
    err("(define a 1)\n(define c #\\spcae)\n(define b 2)", &[2]);
    err("(define a 1)\n(define c #\\ab)\n(define b 2)", &[2]);
    err("(define a 1)\n(define c #\\Space)\n(define b 2)", &[2]);
}

/// 空白不是看得見的字元，要寫 `#\space`。
#[test]
fn char_not_visible() {
    err("(define a 1)\n(define (f) (g #\\ ))\n(define b 2)", &[2]);
}

// =========================================================================
// 詞法：名字
// =========================================================================

/// 名字可以用英文字母、數字和 `+ - * / < > = ? ! _`。
#[test]
fn name_all_allowed_chars() {
    ok(
        "(define (f a_B9 <=> !? */+- char->integer set-car!) a_B9)",
        "(define (f a_B9 <=> !? */+- char->integer set-car!) a_B9)",
    );
}

/// 用到表外的字元時報錯。`.` 只能出現在 label。
#[test]
fn name_bad_chars() {
    err("(define a 1)\n(define a.b 2)\n(define c 3)", &[2]);
    err("(define a 1)\n(define x|y 2)\n(define c 3)", &[2]);
    err("(define a 1)\n(define x@ 2)\n(define c 3)", &[2]);
    err("(define a 1)\n(define (f) \"hi\")\n(define c 3)", &[2]);
    err("(define a 1)\n(define (f) 'x)\n(define c 3)", &[2]);
}

/// 名字分大小寫：`Foo` 和 `foo` 是兩個名字，`Define` 不是保留字。
#[test]
fn name_case_sensitive() {
    ok(
        "(define (Define) 1)\n(define (f Foo foo) Foo)",
        "(define (Define) 1)\n(define (f Foo foo) Foo)",
    );
}

/// 特殊形式的名字（11 個）不能當變數或函式的名字。
#[test]
fn name_reserved() {
    let src = "\
(define define 1)
(define extern 1)
(define set! 1)
(define if 1)
(define while 1)
(define and 1)
(define or 1)
(define begin 1)
(define let 1)
(define let-word 1)
(define lambda 1)
(define ok 1)";
    err(src, &[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]);
}

#[test]
fn name_reserved_as_param_or_local() {
    err("(define a 1)\n(define (f if) 1)\n(define c 3)", &[2]);
    err("(define a 1)\n(define (if) 1)\n(define c 3)", &[2]);
    err(
        "(define a 1)\n(define (f) (let ((begin 1)) 2))\n(define c 3)",
        &[2],
    );
    err(
        "(define a 1)\n(define (f) (lambda (and) 2))\n(define c 3)",
        &[2],
    );
}

// =========================================================================
// 詞法：空白、註解
// =========================================================================

/// `(`、`)` 自己就是一個 token，前後不用空白。
#[test]
fn parens_need_no_space() {
    ok("(define(f)(g(h)1))", "(define (f) (app g (app h) 1))");
}

/// 空白是空格、tab、換行。
#[test]
fn whitespace_kinds() {
    ok("(define\tx\n\n  1)", "(define x 1)");
}

/// 註解是 `;` 到行尾，檔案最後一行的註解後面可以沒有換行。
#[test]
fn comments() {
    let src = "\
; header
(define x 1) ; trailing
;; between
(define (f) ; inside
  x)
; last line, no newline";
    ok(src, "(define x 1)\n(define (f) x)");
}

#[test]
fn empty_program() {
    ok("", "");
    ok("   \n\t\n", "");
    ok("; only a comment", "");
}

// =========================================================================
// EBNF：最外層
// =========================================================================

#[test]
fn top_fun_def() {
    ok("(define (f) 1)", "(define (f) 1)");
    ok("(define (f a b) a b)", "(define (f a b) a b)");
}

#[test]
fn top_global_def() {
    ok("(define x 1)", "(define x 1)");
    ok("(define f (lambda (x) x))", "(define f (lambda (x) x))");
}

/// label 照 assembler 的規則：英文字母、數字、`_`、`.`，不能用數字開頭。
#[test]
fn top_extern_def() {
    ok("(extern (yield) os.yield)", "(extern (yield) os.yield)");
    ok(
        "(extern (draw x y) io.draw_tile)",
        "(extern (draw x y) io.draw_tile)",
    );
    ok("(extern (f) _x9.a)", "(extern (f) _x9.a)");
}

#[test]
fn top_extern_bad_label() {
    err("(define a 1)\n(extern (f) 1abc)\n(define c 3)", &[2]);
    err("(define a 1)\n(extern (f) a-b)\n(define c 3)", &[2]);
    err("(define a 1)\n(extern (f) a?)\n(define c 3)", &[2]);
    err("(define a 1)\n(extern (f))\n(define c 3)", &[2]);
}

/// 「`define` 和 `extern` 只能出現在最外層」；最外層也只能是這三種。
#[test]
fn top_level_only_definitions() {
    err("(define a 1)\n42\n(define c 3)", &[2]);
    err("(define a 1)\n(f 1)\n(define c 3)", &[2]);
    err("(define a 1)\nx\n(define c 3)", &[2]);
    err(
        "(define a 1)\n(define (f) (define y 1))\n(define c 3)",
        &[2],
    );
    err(
        "(define a 1)\n(define (f) (extern (g) g.g))\n(define c 3)",
        &[2],
    );
}

#[test]
fn top_bad_shapes() {
    // body = expr { expr }：至少一個運算式
    err("(define a 1)\n(define (f))\n(define c 3)", &[2]);
    err("(define a 1)\n(define x)\n(define c 3)", &[2]);
    err("(define a 1)\n(define x 1 2)\n(define c 3)", &[2]);
    err("(define a 1)\n(define)\n(define c 3)", &[2]);
}

#[test]
fn unbalanced_parens() {
    err("(define x 1", &[1]);
    err("(define x 1))", &[1]);
}

// =========================================================================
// EBNF：運算式
// =========================================================================

#[test]
fn expr_set() {
    ok("(define (f x) (set! x 1))", "(define (f x) (set! x 1))");
    err("(define a 1)\n(define (f) (set! 1 2))\n(define c 3)", &[2]);
    err("(define a 1)\n(define (f x) (set! x))\n(define c 3)", &[2]);
}

/// 沒有 else 的 `if` 也合法。
#[test]
fn expr_if() {
    ok("(define (f c) (if c 1 2))", "(define (f c) (if c 1 2))");
    ok("(define (f c) (if c 1))", "(define (f c) (if c 1))");
    err("(define a 1)\n(define (f c) (if c))\n(define b 2)", &[2]);
    err(
        "(define a 1)\n(define (f c) (if c 1 2 3))\n(define b 2)",
        &[2],
    );
}

#[test]
fn expr_while() {
    ok(
        "(define (f c) (while c 1 2))",
        "(define (f c) (while c 1 2))",
    );
    err("(define a 1)\n(define (f c) (while c))\n(define b 2)", &[2]);
}

/// `and`、`or` 接兩個以上的運算元。
#[test]
fn expr_and_or() {
    ok("(define (f a b) (and a b))", "(define (f a b) (and a b))");
    ok(
        "(define (f a b c) (or a b c))",
        "(define (f a b c) (or a b c))",
    );
    err("(define a 1)\n(define (f x) (and x))\n(define b 2)", &[2]);
    err("(define a 1)\n(define (f x) (or x))\n(define b 2)", &[2]);
    err("(define a 1)\n(define (f) (and))\n(define b 2)", &[2]);
}

#[test]
fn expr_begin() {
    ok("(define (f) (begin 1 2))", "(define (f) (begin 1 2))");
    err("(define a 1)\n(define (f) (begin))\n(define b 2)", &[2]);
}

/// `let` 和 named let 看第二個元素分：`(` 是一般的 `let`，名字是 named let。
/// binding 可以是零個。
#[test]
fn expr_let() {
    ok(
        "(define (f) (let ((x 1) (y 2)) x y))",
        "(define (f) (let ((x 1) (y 2)) x y))",
    );
    ok("(define (f) (let () 1))", "(define (f) (let () 1))");
    ok(
        "(define (f) (let loop ((i 0) (a 1)) (loop i a)))",
        "(define (f) (let loop ((i 0) (a 1)) (app loop i a)))",
    );
    ok(
        "(define (f) (let loop () 1))",
        "(define (f) (let loop () 1))",
    );
}

#[test]
fn expr_let_bad() {
    err(
        "(define a 1)\n(define (f) (let ((x 1))))\n(define b 2)",
        &[2],
    );
    err(
        "(define a 1)\n(define (f) (let ((x)) x))\n(define b 2)",
        &[2],
    );
    err(
        "(define a 1)\n(define (f) (let (x 1) x))\n(define b 2)",
        &[2],
    );
    err(
        "(define a 1)\n(define (f) (let ((1 2)) 3))\n(define b 2)",
        &[2],
    );
}

#[test]
fn expr_let_word() {
    ok(
        "(define (f a) (let-word (hi lo) a hi lo))",
        "(define (f a) (let-word (hi lo) a hi lo))",
    );
    err(
        "(define a 1)\n(define (f m) (let-word (hi) m hi))\n(define b 2)",
        &[2],
    );
    err(
        "(define a 1)\n(define (f m) (let-word (hi lo) m))\n(define b 2)",
        &[2],
    );
}

#[test]
fn expr_lambda() {
    ok("(define (f) (lambda () 1))", "(define (f) (lambda () 1))");
    ok(
        "(define (f) (lambda (x y) x y))",
        "(define (f) (lambda (x y) x y))",
    );
    err(
        "(define a 1)\n(define (f) (lambda (x)))\n(define b 2)",
        &[2],
    );
    err(
        "(define a 1)\n(define (f) (lambda x x))\n(define b 2)",
        &[2],
    );
}

/// `application` 的第一個元素也可以是運算式，例如 `((make-adder 1) 2)`；
/// 零個參數也可以。
#[test]
fn expr_application() {
    ok("(define (f) (g))", "(define (f) (app g))");
    ok(
        "(define (f) ((make-adder 1) 2))",
        "(define (f) (app (app make-adder 1) 2))",
    );
    ok(
        "(define (f) ((lambda (x) x) 1))",
        "(define (f) (app (lambda (x) x) 1))",
    );
    err("(define a 1)\n(define (f) ())\n(define b 2)", &[2]);
}

/// 一個有好幾層的例子，確認巢狀的節點都在對的位置。
#[test]
fn expr_nested() {
    let src = "\
(define (main)
  (let ((n 0))
    (while (< n 10)
      (set! n (+ n 1))
      (if (and (> n 3) (or (= n 5) (= n 7)))
          (draw n #\\*)))
    n))";
    ok(
        src,
        "(define (main) (let ((n 0)) \
         (while (app < n 10) \
         (set! n (app + n 1)) \
         (if (and (app > n 3) (or (app = n 5) (app = n 7))) (app draw n (char 42)))) \
         n))",
    );
}

// =========================================================================
// 錯誤恢復：一次列出所有錯誤，錯誤後面的定義照樣讀
// =========================================================================

#[test]
fn several_errors_reported_together() {
    let src = "\
(define a 1)
(define (f) (if))
(define b 2)
(define c #\\spcae)
(define d 3)
(define if 4)
(define e 5)";
    err(src, &[2, 4, 6]);
}
