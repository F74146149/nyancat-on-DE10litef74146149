//! Tests for name resolution: AST -> HIR (`lispc::backend::lower_to_hir`).
//!
//! These tests check only the diagnostics: how many errors and on which
//! lines. They do not look at the shape of the HIR tree, which the owner is
//! still changing. Every case parses cleanly, so an error here comes from
//! name resolution or the semantic checks, not from the parser.
//!
//! The rules come from docs/lispc/: the name table in pipeline.md
//! 「compiler 的結構」, and in codegen.md 「全域變數」, 「函式呼叫」,
//! 「區域變數」, closure and 「`lambda` 呼叫自己」. What each test checks is in tests/README.md.

mod common;

use common::{line_of, parse_ok};
use lispc::{backend::lower_to_hir, frontend::ast::TopLevel};

/// The lines of all name-resolution errors in `src`, sorted, one entry per
/// error (two errors on one line give the line twice).
fn error_lines(src: &str) -> Vec<usize> {
    let ast = parse_ok(src);
    let tops: Vec<TopLevel<'_>> = ast.into_iter().map(|(t, _)| t).collect();
    let (_, diags) = lower_to_hir(&tops);
    let mut lines: Vec<usize> = diags.iter().map(|d| line_of(src, d.span().start)).collect();
    lines.sort();
    lines
}

#[track_caller]
fn ok(src: &str) {
    assert_eq!(error_lines(src), Vec::<usize>::new(), "source:\n{src}");
}

/// Exactly one error on each line in `lines`.
#[track_caller]
fn err(src: &str, lines: &[usize]) {
    assert_eq!(error_lines(src), lines, "source:\n{src}");
}

/// Exactly one error, on one of `lines`. For a name defined twice: the doc
/// says it is an error but not which of the two places it points at.
#[track_caller]
fn one_err_on_one_of(src: &str, lines: &[usize]) {
    let got = error_lines(src);
    assert!(
        got.len() == 1 && lines.contains(&got[0]),
        "expected one error on one of lines {lines:?}, got {got:?}; source:\n{src}"
    );
}

// =========================================================================
// 名字查得到：五種名字
// =========================================================================

/// 參數、`let` 的變數、全域變數、最外層的函式、`extern` 都查得到，
/// 讀和 `set!`（函式、`extern` 以外）都不報錯。
#[test]
fn every_kind_of_name_resolves() {
    ok("\
(extern (draw x y) io.draw)
(define count 0)
(define (tick n)
  (let ((m n))
    (set! n m)
    (set! m n)
    (set! count m)
    (draw count m)
    (tick m)))");
}

/// 函式只是 label，呼叫定義在後面的函式不報錯（互相遞迴要用到）。
#[test]
fn function_defined_later() {
    ok("\
(define (even n) (odd n))
(define (odd n) (even n))");
}

/// 最外層的函式可以當成值，例如傳給別的函式（「函式呼叫」）。
#[test]
fn function_as_value() {
    ok("\
(define (id x) x)
(define (main) (id id))");
}

/// 全域變數的初始值可以呼叫定義在後面的函式，可以讀定義在上面的全域變數。
#[test]
fn global_init_order_ok() {
    ok("\
(define a 1)
(define b a)
(define buf (make b))
(define (make n) n)");
}

/// `(define f (lambda ...))` 是一個裝著 closure 的全域變數：可以 `set!`，
/// 呼叫時不檢查參數個數（「全域變數」）。
#[test]
fn global_holding_closure() {
    ok("\
(define f (lambda (x) x))
(define (main) (f 1 2 3) (set! f (lambda () 0)))");
}

/// 參數和 `let` 的變數可以和全域變數同名，在範圍裡蓋掉全域的那一個。
#[test]
fn local_shadows_global() {
    ok("\
(define x 0)
(define (f x) (set! x 1) x)
(define (g) (let ((x 2)) (set! x 3) x))");
}

/// named let：本體看得到迴圈的名字和參數。
#[test]
fn named_let_body_sees_name_and_params() {
    ok("(define (f) (let loop ((i 0) (acc 1)) (loop i acc)))");
}

/// `let-word` 的兩個名字在本體裡看得到。
#[test]
fn let_word_names_visible_in_body() {
    ok("(define (f a) (let-word (hi lo) a hi lo))");
}

/// `lambda` 讀外層的參數和 `let` 變數（closure 抓變數）不報錯，巢狀兩層也一樣。
#[test]
fn lambda_reads_outer_variables() {
    ok("\
(define (f n)
  (let ((m n))
    (lambda (x) (lambda () n m x))))");
}

// =========================================================================
// 名字查不到
// =========================================================================

#[test]
fn undefined_name() {
    err(
        "\
(define (f x) x)
(define (g) nope)
(define (h) (f 1))",
        &[2],
    );
}

#[test]
fn undefined_function_call() {
    err(
        "\
(define (f x) x)
(define (g) (nope 1))
(define (h) (f 1))",
        &[2],
    );
}

#[test]
fn undefined_set() {
    err(
        "\
(define (f x) x)
(define (g) (set! nope 1))
(define (h) (f 1))",
        &[2],
    );
}

/// 名字分大小寫：定義的是 `count`，`Count` 查不到。
#[test]
fn names_are_case_sensitive() {
    err(
        "\
(define count 0)
(define (f) Count)
(define (g) count)",
        &[2],
    );
}

/// 全域變數的初始值不在任何函式裡，查不到參數。
#[test]
fn undefined_in_global_init() {
    err(
        "\
(define a 1)
(define b c)
(define d a)",
        &[2],
    );
}

// =========================================================================
// 範圍
// =========================================================================

/// 「`<e1>`、`<e2>` 看不到 `x`、`y`（要等 `<body>` 才看得到）」。
#[test]
fn let_inits_do_not_see_let_names() {
    err(
        "\
(define (f)
  (let ((x 1)
        (y x))
    y))",
        &[3],
    );
}

/// `let` 的變數只在本體裡看得到。
#[test]
fn let_name_not_visible_after_let() {
    err(
        "\
(define (f)
  (let ((x 1)) x)
  x)",
        &[3],
    );
}

/// `lambda` 的參數只在它的本體裡看得到。
#[test]
fn lambda_param_not_visible_outside() {
    err(
        "\
(define (f)
  (lambda (x) x)
  x)",
        &[3],
    );
}

/// 函式的參數不會漏到下一個函式。
#[test]
fn param_not_visible_in_other_function() {
    err(
        "\
(define (f x) x)
(define (g) x)",
        &[2],
    );
}

/// named let 的初始值在外面算，看不到迴圈的名字
/// （文件說 named let 是「定義一個 lambda，並馬上用初始值呼叫它一次」）。
#[test]
fn named_let_inits_do_not_see_name() {
    err(
        "\
(define (f)
  (let loop ((g loop))
    g))",
        &[2],
    );
}

/// named let 的名字只在它的本體裡看得到。
#[test]
fn named_let_name_not_visible_after() {
    err(
        "\
(define (f)
  (let loop ((i 0)) i)
  (loop 1))",
        &[3],
    );
}

// =========================================================================
// set! 只能改參數、let 的變數和全域變數
// =========================================================================

#[test]
fn set_function_is_error() {
    err(
        "\
(define (f) 1)
(define (g) (set! f 2))
(define x 0)
(define (h) (set! x 2))",
        &[2],
    );
}

#[test]
fn set_extern_is_error() {
    err(
        "\
(extern (yield) os.yield)
(define (g) (set! yield 2))
(define x 0)
(define (h) (set! x 2))",
        &[2],
    );
}

/// named let 的名字不能 `set!`（負責人 12/18 決定，language.md「幾點說明」）：
/// 在本體裡直接改、在本體裡的 `lambda` 裡改，都報錯。
#[test]
fn set_named_let_name_is_error() {
    err(
        "\
(define (f)
  (let loop ((i 0))
    (set! loop 1)))
(define (g)
  (let loop ((i 0))
    (lambda ()
      (set! loop 2))))",
        &[3, 7],
    );
}

/// named let 的參數可以 `set!`，被 `lambda` 抓走也可以；本體裡的 `let`
/// 重新綁定 `loop` 是另一個變數，也可以 `set!`。
#[test]
fn set_named_let_param_and_shadowing_name() {
    ok("\
(define (f)
  (let loop ((i 0))
    (set! i 1)
    (let ((loop 2))
      (set! loop 3)
      loop)))
(define (g)
  (let loop ((i 0))
    (lambda () (set! i 1))))");
}

// =========================================================================
// 參數個數（最外層的函式和 extern 在編譯時檢查）
// =========================================================================

#[test]
fn function_arity() {
    err(
        "\
(define (f a b) a)
(define (g0) (f 1 2))
(define (g1) (f 1))
(define (g2) (f 1 2 3))
(define (g3) (f))",
        &[3, 4, 5],
    );
}

#[test]
fn zero_param_function_arity() {
    err(
        "\
(define (main) 1)
(define (g0) (main))
(define (g1) (main 1))",
        &[3],
    );
}

#[test]
fn extern_arity() {
    err(
        "\
(extern (draw x y) io.draw)
(define (g0) (draw 1 2))
(define (g1) (draw 1))
(define (g2) (draw 1 2 3))",
        &[3, 4],
    );
}

/// 呼叫參數或 `let` 變數裡的 closure，compiler 不知道參數個數，不檢查。
#[test]
fn closure_call_arity_not_checked() {
    ok("(define (f g) (g) (g 1) (g 1 2))");
}

// =========================================================================
// 同一個名字只能定義一次
// =========================================================================

#[test]
fn duplicate_global() {
    one_err_on_one_of(
        "\
(define x 1)
(define y 2)
(define x 3)",
        &[1, 3],
    );
}

#[test]
fn duplicate_global_and_function() {
    one_err_on_one_of(
        "\
(define x 1)
(define (y) 2)
(define (x) 3)",
        &[1, 3],
    );
}

#[test]
fn duplicate_function() {
    one_err_on_one_of(
        "\
(define (f) 1)
(define (g) 2)
(define (f a) 3)",
        &[1, 3],
    );
}

#[test]
fn duplicate_extern_and_function() {
    one_err_on_one_of(
        "\
(extern (f) lib.f)
(define (g) 2)
(define (f) 3)",
        &[1, 3],
    );
}

// =========================================================================
// 一次列出所有錯誤
// =========================================================================

#[test]
fn several_errors_reported_together() {
    err(
        "\
(define (f a) a)
(define (g) nope)
(define (h) (f))
(define (i) (set! f 1))
(define (j) (f 1))",
        &[2, 3, 4],
    );
}

// =========================================================================
// 內建運算
//
// 文件：「名字是哪一種、參數數量對不對，在第 2 步建 AST 時查表決定」。
// 名字和參數個數照「每種寫法對應的指令」各節的表。
// =========================================================================

/// 每個內建運算用文件寫的參數個數各用一次，不報錯。
#[test]
fn builtins_resolve() {
    ok("\
(define (f p v)
  (+ 1 2)
  (+ 1 2 3)
  (- 1 2)
  (- 1)
  (* 1 2)
  (/ 1 2)
  (mod 1 2)
  (= 1 2)
  (< 1 2)
  (<= 1 2)
  (> 1 2)
  (>= 1 2)
  (eq? p v)
  (not p)
  (null? p)
  (logand 1 2)
  (logior 1 2)
  (logxor 1 2)
  (shl 1 2)
  (shr 1 2)
  (cons 1 2)
  (car p)
  (cdr p)
  (set-car! p 1)
  (set-cdr! p 1)
  (pair? p)
  (fixnum? p)
  (char? p)
  (procedure? p)
  (vector-ref v 0)
  (vector-set! v 0 1)
  (vector-length v)
  (char->integer #\\A)
  (integer->char 65)
  (mem-ref 0)
  (mem-set! 0 1)
  (mem-set2! 0 1 2)
  (mem-hi 0)
  (mem-lo 0))");
}

/// `make-vector` 不是內建運算（docs/lispc/codegen.md「cons 和 vector」，12/21），
/// 所以可以拿來當 `extern` 的名字，照 `extern` 的參數個數呼叫。
#[test]
fn make_vector_is_not_builtin() {
    ok("\
(extern (make-vector n x) rt.make_vector)
(define (f) (make-vector 3 0))");
}

/// 沒有宣告時 `make-vector` 只是一個查不到的名字。
#[test]
fn make_vector_without_extern_is_error() {
    err(
        "\
(define (f) 1)
(define (g) (make-vector 3 0))",
        &[2],
    );
}

/// 固定參數個數的內建運算，個數不對時報錯。
#[test]
fn builtin_arity() {
    err(
        "\
(define (f p v)
  (car p p)
  (cons 1)
  (not)
  (vector-ref v)
  (mem-set! 0)
  (mem-set2! 0 1)
  (car p))",
        &[2, 3, 4, 5, 6, 7],
    );
}

// =========================================================================
// 語意檢查：全域變數的初始值讀到自己或下面的全域變數（「全域變數」）
// =========================================================================

/// 「`<e>` 可以讀寫定義在它上面的全域變數。讀定義在它下面的全域變數時報錯。」
#[test]
fn global_init_reads_later_global() {
    err(
        "\
(define a b)
(define b 1)
(define c b)",
        &[1],
    );
}

/// 「讀自己也報錯，例如 `(define a a)`。」前後兩行是正常的定義。
#[test]
fn global_init_reads_itself() {
    err(
        "\
(define a 1)
(define b b)
(define c a)",
        &[2],
    );
}

/// 讀到下面的全域變數藏在 `let`、`if`、呼叫的參數裡，一樣報錯。
#[test]
fn global_init_reads_later_global_nested() {
    err(
        "\
(define a (let ((x 1)) (if x b 0)))
(define c (car (cons 1 b)))
(define b 1)",
        &[1, 2],
    );
}

/// 「`<e>` 裡的 `lambda` 讀到下面的全域變數也報錯（負責人決定，12/17）」，
/// 巢狀兩層的 `lambda` 和 named let 的本體也算。
#[test]
fn global_init_lambda_reads_later_global() {
    err(
        "\
(define h (lambda () b))
(define k (lambda () (lambda () b)))
(define n (let loop ((i 0)) b))
(define b 1)",
        &[1, 2, 3],
    );
}

/// 「`<e>` 呼叫的函式讀到下面的全域變數不報錯」：`f` 的本體不是 `a` 的初始值。
#[test]
fn global_init_calls_function_reading_later_global() {
    ok("\
(define a (f))
(define (f) b)
(define b 1)");
}

// =========================================================================
// set! 被 closure 抓走的變數：assignment conversion（負責人 12/17 決定）
//
// 被抓又被修改的變數由 compiler 自動放進盒子，所以不報錯。盒子怎麼做還沒定，
// 這裡只測「不報錯」。
// =========================================================================

/// 在 `lambda` 裡改、在外面改、巢狀兩層的 `lambda` 裡改、改 `let` 的變數，
/// 都不報錯。
#[test]
fn set_captured_variable_is_allowed() {
    ok("\
(define (f n)
  (lambda () (set! n 1)))
(define (g n)
  (let ((k (lambda () n)))
    (set! n 2)
    k))
(define (h n)
  (lambda () (lambda () (set! n 3))))
(define (k)
  (let ((c 0))
    (lambda () (set! c 1) c)))");
}

// =========================================================================
// 語意檢查：`extern` 不能當成值（interop.md，負責人 12/19 決定）
// =========================================================================

/// `extern` 的名字只放在呼叫的第一個位置時不報錯：直接呼叫、呼叫的結果
/// 當參數、包一層 `lambda` 再傳出去、在 `lambda` 和 named let 裡呼叫。
/// 最外層的函式當成值不受這條規則影響。
#[test]
fn extern_called_directly_is_ok() {
    ok("\
(extern (draw x y) io.draw)
(extern (yield) os.yield)
(define (f g) g)
(define (id x) x)
(define (a) (draw 1 2))
(define (b) (f (draw 1 2)))
(define (c) (f (lambda (x y) (draw x y))))
(define (d) (let loop ((i 0)) (yield) (loop (+ i 1))))
(define (e) (f id))
(define r (yield))");
}

/// 每一行一種把 `extern` 當成值的寫法，各報一次錯：當參數、全域變數的
/// 初始值、`set!` 的值、`let` 的初始值、`if` 的分支、`lambda` 的結果、
/// 呼叫 `lambda` 得到的結果、內建運算的參數、自己的參數。
#[test]
fn extern_as_value_is_error() {
    err(
        "\
(extern (draw x y) io.draw)
(define (f g) g)
(define (a) (f draw))
(define g draw)
(define (b x) (set! x draw))
(define (c) (let ((h draw)) h))
(define (d c) (if c draw #nil))
(define (e) (lambda () draw))
(define (k) ((lambda () draw)))
(define (m) (cons draw #nil))
(define (n) (draw draw 1))",
        &[3, 4, 5, 6, 7, 8, 9, 10, 11],
    );
}

/// 藏在比較深的地方一樣報錯：巢狀兩層的 `lambda`、named let 的本體、
/// `while` 的本體、全域變數初始值裡的 `lambda`。
#[test]
fn extern_as_value_nested_is_error() {
    err(
        "\
(extern (yield) os.yield)
(define (f g) g)
(define (a) (lambda () (lambda () yield)))
(define (b) (let loop ((i 0)) (f yield)))
(define (c) (while #t (f yield)))
(define h (lambda () yield))",
        &[3, 4, 5, 6],
    );
}

/// 參數、`let` 的變數、named let 的名字、`lambda` 的參數和 extern 同名時，
/// 蓋掉 extern，讀到的是 local，不是當成值的 extern，不報錯（名字先從內往外
/// 找 local，找不到才查最外層的表）。
#[test]
fn local_shadowing_extern_is_ok() {
    ok("\
(extern (draw x y) io.draw)
(define (f g) g)
(define (a draw) (f draw))
(define (b) (let ((draw 1)) (f draw)))
(define (c) (let draw ((i 0)) (f draw)))
(define (d) (lambda (draw) (f draw)))");
}

/// 值被丟掉的位置也算當成值：`begin` 和函式本體中間的運算式、`while` 的
/// 本體，各報一次錯。規則是「只能放在呼叫的第一個位置」，不看值有沒有被用到。
#[test]
fn extern_in_discarded_position_is_error() {
    err(
        "\
(extern (yield) os.yield)
(define (a) (begin yield 1))
(define (b) yield 1)
(define (c) (while #nil yield))",
        &[2, 3, 4],
    );
}

/// 同一行把 `extern` 當成值兩次，報兩次；同一行的直接呼叫不算。
#[test]
fn extern_as_value_each_use_reported() {
    err(
        "\
(extern (yield) os.yield)
(define (f a b) a)
(define (g) (yield) (f yield yield))",
        &[3, 3],
    );
}

/// 函式本體只有一個運算式、而且就是 extern 時報錯：它是本體的根，上面沒有
/// 別的節點。這個函式有沒有被呼叫、被當成值都一樣報錯。
#[test]
fn extern_as_whole_function_body_is_error() {
    err(
        "\
(extern (draw x y) io.draw)
(define (f) draw)
(define (g h) (h))
(define (k) (g f))",
        &[2],
    );
}

/// 同一個 `if` 的兩個分支都是 extern，報兩次；條件裡直接呼叫的不算。
#[test]
fn extern_twice_in_one_if_reported_twice() {
    err(
        "\
(extern (yield) os.yield)
(define (f c) (if (yield) yield yield))",
        &[2, 2],
    );
}
