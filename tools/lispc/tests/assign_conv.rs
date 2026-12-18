//! Tests for assignment conversion (HIR -> HIR, run inside
//! `lispc::backend::lower_to_hir`).
//!
//! The rule comes from docs/lispc/codegen.md 「被抓走又被修改的變數：
//! assignment conversion」: a local that a `lambda` captures and that is
//! `set!` anywhere goes into a box. Reads become a box read, `set!` becomes a
//! box write, and the binding wraps its initial value in a new box. The HIR
//! nodes for this are the owner's `BoxNew`, `BoxGet` and `BoxSet`.
//!
//! The answers are worked out by hand from the doc, not taken from lispc's
//! output. What each test checks is in tests/README.md.

mod common;

use common::parse_ok;
use lispc::{
    backend::{
        hir::{Expr, ExprKind, Program},
        lower_to_hir,
    },
    frontend::ast::TopLevel,
};

/// Parses and lowers `src`, and checks that there are no errors.
fn lower_ok(src: &str) -> Program<'_> {
    let ast = parse_ok(src);
    let tops: Vec<TopLevel<'_>> = ast.into_iter().map(|(t, _)| t).collect();
    let (prog, diags) = lower_to_hir(&tops);
    assert!(
        diags.is_empty(),
        "expected no errors, got:\n{diags:#?}\nsource:\n{src}"
    );
    prog
}

/// The body of the top-level function `name`, printed with `show`.
fn show_func_body(prog: &Program<'_>, name: &str) -> String {
    let f = prog
        .funcs
        .iter()
        .find(|f| f.name == name)
        .unwrap_or_else(|| panic!("no function `{name}`"));
    show(prog, &f.body)
}

/// Prints an HIR expression in one line, close to the source:
///
/// - a name prints as itself (locals have unique names in these tests);
/// - a call is `(app f x)` and a built-in operation is its `PrimOpKind`
///   name, for example `(Add a b)`;
/// - a body with more than one expression is `(begin ...)`;
/// - a `lambda` prints its captured locals after the parameters:
///   `(lambda (x) (captures n) body)`;
/// - the box nodes are `(box-new e)`, `(box-get n)` and `(box-set! n e)`.
fn show(prog: &Program<'_>, e: &Expr) -> String {
    let local = |id: &lispc::backend::hir::LocalId| prog.locals[id.idx()].name.to_string();
    let list = |es: &[Expr]| {
        es.iter()
            .map(|e| format!(" {}", show(prog, e)))
            .collect::<String>()
    };
    let lambda = |l: &lispc::backend::hir::Lambda| {
        let ps: Vec<_> = l.params.iter().map(local).collect();
        let cs: String = l
            .captures
            .iter()
            .map(|c| format!(" {}", local(c)))
            .collect();
        format!(
            "(lambda ({}) (captures{cs}) {})",
            ps.join(" "),
            show(prog, &l.body)
        )
    };
    match &e.kind {
        ExprKind::Int(n) => n.to_string(),
        ExprKind::Nil => "#nil".to_string(),
        ExprKind::True => "#t".to_string(),
        ExprKind::Char(c) => format!("(char {})", *c as u32),
        ExprKind::Local(id) => local(id),
        ExprKind::Global(id) => prog.globals[id.idx()].name.to_string(),
        ExprKind::Func(id) => prog.funcs[id.idx()].name.to_string(),
        ExprKind::Extern(id) => prog.externs[id.idx()].name.to_string(),
        ExprKind::SetLocal(id, v) => format!("(set! {} {})", local(id), show(prog, v)),
        ExprKind::SetGlobal(id, v) => {
            format!("(set! {} {})", prog.globals[id.idx()].name, show(prog, v))
        }
        ExprKind::If(c, t, f) => {
            format!("(if {} {} {})", show(prog, c), show(prog, t), show(prog, f))
        }
        ExprKind::While(c, b) => format!("(while {} {})", show(prog, c), show(prog, b)),
        ExprKind::Seq(es) => format!("(begin{})", list(es)),
        ExprKind::Let(bs, body) => {
            let bs: Vec<_> = bs
                .iter()
                .map(|(id, init)| format!("({} {})", local(id), show(prog, init)))
                .collect();
            format!("(let ({}) {})", bs.join(" "), show(prog, body))
        }
        ExprKind::LetRec(id, l, body) => {
            format!("(letrec {} {} {})", local(id), lambda(l), show(prog, body))
        }
        ExprKind::LetWord(hi, lo, v, body) => format!(
            "(let-word ({} {}) {} {})",
            local(hi),
            local(lo),
            show(prog, v),
            show(prog, body)
        ),
        ExprKind::Lambda(l) => lambda(l),
        ExprKind::Call(f, args) => format!("(app {}{})", show(prog, f), list(args)),
        ExprKind::PrimOp(op, args) => format!("({op:?}{})", list(args)),
        ExprKind::BoxNew(v) => format!("(box-new {})", show(prog, v)),
        ExprKind::BoxGet(id) => format!("(box-get {})", local(id)),
        ExprKind::BoxSet(id, v) => format!("(box-set! {} {})", local(id), show(prog, v)),
        ExprKind::Error => "<error>".to_string(),
        // HIR is still changing: a node added later prints as Debug instead
        // of breaking the build of these tests.
        #[allow(unreachable_patterns)]
        _ => format!("{:?}", e.kind),
    }
}

/// codegen.md 的例子：`n` 被 `lambda` 抓走，又在 `lambda` 裡被 `set!`，
/// 所以放進盒子。
///
/// - `let` 的初始值 `0` 包進新的盒子；
/// - `lambda` 裡兩次讀 `n` 都變成讀盒子，`set!` 變成寫盒子，寫的對象是
///   `n` 本身（裝著盒子的那個變數），不是再包一層；
/// - 沒有包兩層的 `(box-get (box-get n))`；
/// - `lambda` 抓的還是 `n`：抓到的是盒子，外層和 closure 共用它。
#[test]
fn make_counter() {
    let prog = lower_ok(
        "\
(define (make-counter)
  (let ((n 0))
    (lambda ()
      (set! n (+ n 1))
      n)))
",
    );
    assert_eq!(
        show_func_body(&prog, "make-counter"),
        "(let ((n (box-new 0))) \
         (lambda () (captures n) \
         (begin (box-set! n (Add (box-get n) 1)) (box-get n))))"
    );
}

// =========================================================================
// 參數：在本體開頭做盒子（負責人 12/18 決定，codegen.md「盒子什麼時候做」）
//
// 本體最前面加上 `(set! p (box-new p))`，原本的本體整個接在後面，不攤平。
// =========================================================================

/// 最外層函式的參數 `n` 被 `lambda` 抓走又被 `set!`：函式的本體開頭做盒子。
/// 外面最後讀 `n` 也是讀盒子，和 closure 看到同一個值。
#[test]
fn top_level_param() {
    let prog = lower_ok(
        "\
(define (f n)
  (let ((g (lambda () (set! n (+ n 1)))))
    (g)
    n))
",
    );
    assert_eq!(
        show_func_body(&prog, "f"),
        "(begin (set! n (box-new n)) \
         (let ((g (lambda () (captures n) (box-set! n (Add (box-get n) 1))))) \
         (begin (app g) (box-get n))))"
    );
}

/// `lambda` 的參數 `x`：盒子在這個 `lambda` 的本體開頭做，只做一次。
/// 開頭插入的 `(set! x (box-new x))` 是一般的 `set!`，不會再被改成寫盒子。
#[test]
fn lambda_param() {
    let prog = lower_ok(
        "\
(define (f)
  (lambda (x)
    (lambda () (set! x 1))))
",
    );
    assert_eq!(
        show_func_body(&prog, "f"),
        "(lambda (x) (captures) \
         (begin (set! x (box-new x)) \
         (lambda () (captures x) (box-set! x 1))))"
    );
}

/// 兩層 `lambda` 的參數：每個參數只在定義它的那個 `lambda` 開頭做盒子。
/// 中間那層抓了 `x`（為了傳給最裡面），但 `x` 不是它的參數，所以它的
/// 開頭只做 `y` 的盒子。
#[test]
fn nested_lambda_params() {
    let prog = lower_ok(
        "\
(define (f)
  (lambda (x)
    (lambda (y)
      (lambda () (set! y 1))
      (lambda () (set! x 2)))))
",
    );
    assert_eq!(
        show_func_body(&prog, "f"),
        "(lambda (x) (captures) \
         (begin (set! x (box-new x)) \
         (lambda (y) (captures x) \
         (begin (set! y (box-new y)) \
         (begin (lambda () (captures y) (box-set! y 1)) \
         (lambda () (captures x) (box-set! x 2)))))))"
    );
}

/// named let 的參數 `i`：named let 就是一個 `lambda`，盒子在它的本體開頭做。
/// 外面的 `(loop 0)` 不變，`loop` 本身不放盒子。
#[test]
fn named_let_param() {
    let prog = lower_ok(
        "\
(define (f)
  (let loop ((i 0))
    (let ((g (lambda () (set! i (+ i 1)))))
      (g)
      i)))
",
    );
    assert_eq!(
        show_func_body(&prog, "f"),
        "(letrec loop (lambda (i) (captures) \
         (begin (set! i (box-new i)) \
         (let ((g (lambda () (captures i) (box-set! i (Add (box-get i) 1))))) \
         (begin (app g) (box-get i))))) \
         (app loop 0))"
    );
}

/// 參數 `n` 和 `let` 的變數 `k` 都要放盒子：參數在本體開頭，`k` 包初始值，
/// 各包一次，沒有 `(box-new (box-new ...))`。
#[test]
fn param_and_let_each_boxed_once() {
    let prog = lower_ok(
        "\
(define (f n)
  (let ((k 0))
    (lambda () (set! k 1))
    (lambda () (set! n 2))
    n))
",
    );
    assert_eq!(
        show_func_body(&prog, "f"),
        "(begin (set! n (box-new n)) \
         (let ((k (box-new 0))) \
         (begin (lambda () (captures k) (box-set! k 1)) \
         (lambda () (captures n) (box-set! n 2)) \
         (box-get n))))"
    );
}

/// 只被 `set!`（`a`）或只被抓（`b`）都不放盒子：本體原樣不動，
/// 也不會多包一層 `begin`。
#[test]
fn param_not_boxed() {
    let prog = lower_ok(
        "\
(define (f a b)
  (set! a 1)
  (lambda () b))
",
    );
    assert_eq!(
        show_func_body(&prog, "f"),
        "(begin (set! a 1) (lambda () (captures b) b))"
    );
}

// =========================================================================
// let-word：和參數一樣在本體開頭做盒子（負責人 12/18 決定）
// =========================================================================

/// `hi` 被抓又被 `set!`，所以放盒子；`lo` 沒有被抓，不放。
/// `hi`、`lo` 從同一個字拆出來，沒有各自的初始值可以包，所以盒子在
/// `let-word` 的本體開頭做。
#[test]
fn let_word_var() {
    let prog = lower_ok(
        "\
(define (f p)
  (let-word (hi lo) p
    (lambda () (set! hi 0))
    lo))
",
    );
    assert_eq!(
        show_func_body(&prog, "f"),
        "(let-word (hi lo) p \
         (begin (set! hi (box-new hi)) \
         (begin (lambda () (captures hi) (box-set! hi 0)) lo)))"
    );
}

/// 只有 `lo` 被抓又被 `set!`：本體開頭只做 `lo` 的盒子，`hi` 原樣讀。
#[test]
fn let_word_lo_only() {
    let prog = lower_ok(
        "\
(define (f p)
  (let-word (hi lo) p
    (lambda () (set! lo 0))
    hi))
",
    );
    assert_eq!(
        show_func_body(&prog, "f"),
        "(let-word (hi lo) p \
         (begin (set! lo (box-new lo)) \
         (begin (lambda () (captures lo) (box-set! lo 0)) hi)))"
    );
}

/// `hi`、`lo` 都被抓又被 `set!`：本體開頭先做 `hi` 再做 `lo` 的盒子，
/// 各一次；本體裡讀兩個變數都變成讀盒子。
#[test]
fn let_word_both() {
    let prog = lower_ok(
        "\
(define (f p)
  (let-word (hi lo) p
    (lambda () (set! hi 0))
    (lambda () (set! lo 1))
    (+ hi lo)))
",
    );
    assert_eq!(
        show_func_body(&prog, "f"),
        "(let-word (hi lo) p \
         (begin (set! hi (box-new hi)) (set! lo (box-new lo)) \
         (begin (lambda () (captures hi) (box-set! hi 0)) \
         (lambda () (captures lo) (box-set! lo 1)) \
         (Add (box-get hi) (box-get lo)))))"
    );
}
