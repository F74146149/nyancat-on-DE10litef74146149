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
    assert!(diags.is_empty(), "expected no errors, got:\n{diags:#?}\nsource:\n{src}");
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
        es.iter().map(|e| format!(" {}", show(prog, e))).collect::<String>()
    };
    let lambda = |l: &lispc::backend::hir::Lambda| {
        let ps: Vec<_> = l.params.iter().map(local).collect();
        let cs: String = l.captures.iter().map(|c| format!(" {}", local(c))).collect();
        format!("(lambda ({}) (captures{cs}) {})", ps.join(" "), show(prog, &l.body))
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
            let bs: Vec<_> =
                bs.iter().map(|(id, init)| format!("({} {})", local(id), show(prog, init))).collect();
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
