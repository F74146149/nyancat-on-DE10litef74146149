//! Tests for HIR -> MIR (`lispc::backend::mir::lower_program`).
//!
//! The rules come from docs/lispc/pipeline.md 「MIR 的形狀」 and 「MIR 印成
//! 文字」, and the order of evaluation from docs/lispc/codegen.md 「函式呼叫」.
//! The answers are worked out by hand from the docs, not taken from lispc's
//! output. What each test checks is in tests/README.md.
//!
//! pipeline.md says the owner writes the MIR printer. It is not there yet, so
//! this file has its own printer, `show_func`, test code only. It follows the
//! table in 「MIR 印成文字」. Things the table has no form for (tail calls,
//! calls to the function itself, captured variables, closures with captured
//! values) print as `<...>`; no test here expects them.
//!
//! pipeline.md also says how temps, `let` variables and blocks are numbered
//! is the owner's choice. So the printer renumbers them before printing:
//!
//! - blocks: breadth-first from the entry block, the successors of a block in
//!   the order its end names them (`branch c, then, else`);
//! - temps and `let` variables: in the order they first show up in the
//!   printed text (a block's parameters count where the block header is).
//!
//! With this the doc's `sum` example comes out exactly as written in the doc
//! (test `doc_sum_example`).

mod common;

use std::collections::{HashMap, VecDeque};

use common::parse_ok;
use lispc::{
    backend::{
        lower_to_hir,
        mir::{self, Callee, Func, Inst, Operand, Program, Term, Var},
    },
    frontend::ast::TopLevel,
};

/// Parses `src`, lowers it to HIR (no errors allowed), then to MIR.
fn lower_ok(src: &str) -> Program<'_> {
    let ast = parse_ok(src);
    let tops: Vec<TopLevel<'_>> = ast.into_iter().map(|(t, _)| t).collect();
    let (hir, diags) = lower_to_hir(&tops);
    assert!(
        diags.is_empty(),
        "expected no errors, got:\n{diags:#?}\nsource:\n{src}"
    );
    mir::lower_program(hir)
}

/// The MIR of the top-level function `name`, printed.
fn show_named(prog: &Program<'_>, name: &str) -> String {
    let (i, f) = prog
        .funcs
        .iter()
        .enumerate()
        .find(|(_, f)| f.name == name)
        .unwrap_or_else(|| panic!("no function `{name}`"));
    show_func(&format!("f{i} {name}"), f)
}

/// The MIR of the function that sets the globals, printed.
fn show_init(prog: &Program<'_>) -> String {
    show_func("init", &prog.init)
}

// -------------------------------------------------------------------------
// MIR printer (pipeline.md 「MIR 印成文字」)
// -------------------------------------------------------------------------

/// Gives new numbers in the order `get` is first called.
#[derive(Default)]
struct Renumber(HashMap<u32, u32>);

impl Renumber {
    fn get(&mut self, old: u32) -> u32 {
        let next = self.0.len() as u32;
        *self.0.entry(old).or_insert(next)
    }
}

struct Printer {
    temps: Renumber,
    lets: Renumber,
    /// old block number -> printed block number
    blocks: HashMap<u32, u32>,
}

fn successors(t: &Term) -> Vec<u32> {
    match t {
        Term::Jump(b, _) => vec![b.0],
        Term::Branch(_, b1, b2) => vec![b1.0, b2.0],
        Term::Return(_) | Term::TailCall(..) => vec![],
    }
}

/// Block order: breadth-first from the entry; blocks that cannot be reached
/// go last, in their old order.
fn block_order(f: &Func) -> Vec<u32> {
    let mut order = Vec::new();
    let mut seen = vec![false; f.blocks.len()];
    let mut queue = VecDeque::from([f.entry.0]);
    seen[f.entry.idx()] = true;
    while let Some(b) = queue.pop_front() {
        order.push(b);
        for s in successors(&f.blocks[b as usize].term) {
            if !seen[s as usize] {
                seen[s as usize] = true;
                queue.push_back(s);
            }
        }
    }
    order.extend((0..f.blocks.len() as u32).filter(|b| !seen[*b as usize]));
    order
}

/// `PrimOpKind` name in lower case with `_` between words: `NumEq` -> `num_eq`.
fn snake(name: &str) -> String {
    let mut s = String::new();
    for (i, c) in name.chars().enumerate() {
        if c.is_ascii_uppercase() {
            if i > 0 {
                s.push('_');
            }
            s.push(c.to_ascii_lowercase());
        } else {
            s.push(c);
        }
    }
    s
}

impl Printer {
    fn temp(&mut self, t: mir::TempId) -> String {
        format!("t{}", self.temps.get(t.0))
    }

    fn block(&self, b: mir::BlockId) -> String {
        format!("b{}", self.blocks[&b.0])
    }

    fn op(&mut self, o: &Operand) -> String {
        match o {
            Operand::Temp(t) => self.temp(*t),
            Operand::Int(n) => n.to_string(),
            Operand::Nil => "#nil".to_string(),
            Operand::True => "#t".to_string(),
            Operand::Char(' ') => "#\\space".to_string(),
            Operand::Char('\n') => "#\\newline".to_string(),
            Operand::Char('\t') => "#\\tab".to_string(),
            Operand::Char(c) => format!("#\\{c}"),
        }
    }

    fn ops(&mut self, os: &[Operand]) -> String {
        os.iter().map(|o| self.op(o)).collect::<Vec<_>>().join(", ")
    }

    fn var(&mut self, v: &Var) -> String {
        match v {
            Var::Arg(n) => format!("a{n}"),
            Var::Let(l) => format!("l{}", self.lets.get(l.0)),
            Var::Cap(i) => format!("<cap {i}>"),
        }
    }

    fn callee(&mut self, c: &Callee) -> String {
        match c {
            Callee::Func(f) => format!("call f{}", f.0),
            Callee::Extern(e) => format!("call e{}", e.0),
            Callee::Closure(o) => format!("callc {}", self.op(o)),
            Callee::SelfFn => "<call self>".to_string(),
        }
    }

    fn inst(&mut self, i: &Inst) -> String {
        match i {
            Inst::ReadVar { dst, var } => {
                let v = self.var(var);
                format!("{} = get {v}", self.temp(*dst))
            }
            Inst::WriteVar { var, val } => {
                let v = self.var(var);
                format!("set {v}, {}", self.op(val))
            }
            Inst::ReadGlobal { dst, g } => format!("{} = getglobal g{}", self.temp(*dst), g.0),
            Inst::WriteGlobal { g, val } => format!("setglobal g{}, {}", g.0, self.op(val)),
            Inst::MakeClosure { dst, func, caps } => {
                let d = self.temp(*dst);
                if caps.is_empty() {
                    format!("{d} = closure f{}", func.0)
                } else {
                    format!("{d} = <closure f{} caps {}>", func.0, self.ops(caps))
                }
            }
            Inst::Call { dst, callee, args } => {
                // Operands are always defined earlier in the text, so asking
                // for them before `dst` does not change the numbering.
                let c = self.callee(callee);
                let a = self.ops(args);
                format!("{} = {c}({a})", self.temp(*dst))
            }
            Inst::Prim { dst, op, args } => {
                let a = self.ops(args);
                format!("{} = {} {a}", self.temp(*dst), snake(&format!("{op:?}")))
            }
            Inst::LetWord { hi, lo, addr } => {
                let h = self.lets.get(hi.0);
                let l = self.lets.get(lo.0);
                format!("letword l{h}, l{l}, {}", self.op(addr))
            }
        }
    }

    fn term(&mut self, t: &Term) -> String {
        match t {
            Term::Jump(b, args) if args.is_empty() => format!("jump {}", self.block(*b)),
            Term::Jump(b, args) => {
                let b = self.block(*b);
                format!("jump {b}({})", self.ops(args))
            }
            Term::Branch(c, b1, b2) => {
                let c = self.op(c);
                format!("branch {c}, {}, {}", self.block(*b1), self.block(*b2))
            }
            Term::Return(o) => format!("return {}", self.op(o)),
            Term::TailCall(c, args) => {
                let c = self.callee(c);
                format!("<tail {c}({})>", self.ops(args))
            }
        }
    }
}

/// Prints one function. `title` is `f0 sum` or `init`.
fn show_func(title: &str, f: &Func) -> String {
    let order = block_order(f);
    let mut p = Printer {
        temps: Renumber::default(),
        lets: Renumber::default(),
        blocks: order
            .iter()
            .enumerate()
            .map(|(new, old)| (*old, new as u32))
            .collect(),
    };
    let mut out = format!(
        "fn {title} (args {}, lets {}, temps {}) entry b0\n",
        f.n_args, f.n_lets, f.n_temps
    );
    for old in order {
        let b = &f.blocks[old as usize];
        let name = format!("b{}", p.blocks[&old]);
        if b.params.is_empty() {
            out.push_str(&format!("{name}:\n"));
        } else {
            let ps: Vec<_> = b.params.iter().map(|t| p.temp(*t)).collect();
            out.push_str(&format!("{name}({}):\n", ps.join(", ")));
        }
        for i in &b.insts {
            out.push_str(&format!("  {}\n", p.inst(i)));
        }
        out.push_str(&format!("  {}\n", p.term(&b.term)));
    }
    out
}

// =========================================================================
// The doc's own example (pipeline.md 「MIR 印成文字」)
// =========================================================================

/// pipeline.md 的 `sum` 例子，答案照文件一字不改。`while` 變成 head、
/// body、exit 三個 block；`set!` 參數 `n` 是 `set a0`；`let` 的 `s` 是 `l0`；
/// 每次讀變數都是新的暫存值。
#[test]
fn doc_sum_example() {
    let prog = lower_ok(
        "\
(define (sum n)
  (let ((s 0))
    (while (< 0 n)
      (set! s (+ s n))
      (set! n (- n 1)))
    s))
",
    );
    assert_eq!(
        show_named(&prog, "sum"),
        "\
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
"
    );
}

// =========================================================================
// Operands and straight-line code
// =========================================================================

/// 常數直接當運算元，不佔暫存值：`#\A`、`#t`、`#nil`、整數。內建運算的
/// 運算元由左到右算，所以最裡面的 `cons` 先做。
#[test]
fn constants_are_operands() {
    let prog = lower_ok(
        "\
(define (f x) (cons #\\A (cons #t (cons #nil x))))
(define (g) #\\A)
(define (h) -7)
",
    );
    assert_eq!(
        show_named(&prog, "f"),
        "\
fn f0 f (args 1, lets 0, temps 4) entry b0
b0:
  t0 = get a0
  t1 = cons #nil, t0
  t2 = cons #t, t1
  t3 = cons #\\A, t2
  return t3
"
    );
    assert_eq!(
        show_named(&prog, "g"),
        "\
fn f1 g (args 0, lets 0, temps 0) entry b0
b0:
  return #\\A
"
    );
    assert_eq!(
        show_named(&prog, "h"),
        "\
fn f2 h (args 0, lets 0, temps 0) entry b0
b0:
  return -7
"
    );
}

/// 內建運算的運算元由左到右（pipeline.md「計算順序」）：`(- x y)` 先讀 `x`；
/// 三個運算元的 `mem-set2!` 照 `a h l` 的順序讀。`(- a)` 是 `neg`。
#[test]
fn prim_operands_left_to_right() {
    let prog = lower_ok(
        "\
(define (f x y) (- x y))
(define (g a h l) (mem-set2! a h l) (- a))
",
    );
    assert_eq!(
        show_named(&prog, "f"),
        "\
fn f0 f (args 2, lets 0, temps 3) entry b0
b0:
  t0 = get a0
  t1 = get a1
  t2 = sub t0, t1
  return t2
"
    );
    assert_eq!(
        show_named(&prog, "g"),
        "\
fn f1 g (args 3, lets 0, temps 6) entry b0
b0:
  t0 = get a0
  t1 = get a1
  t2 = get a2
  t3 = mem_set2 t0, t1, t2
  t4 = get a0
  t5 = neg t4
  return t5
"
    );
}

/// `begin` 前面的運算式結果丟掉，但指令還是要產生（`car`、`cdr` 可能觸發
/// trap，不能刪，見 optimization.md「trap 行為不能變」）。
#[test]
fn begin_keeps_discarded_results() {
    let prog = lower_ok("(define (f x) (car x) (cdr x) 0)\n");
    assert_eq!(
        show_named(&prog, "f"),
        "\
fn f0 f (args 1, lets 0, temps 4) entry b0
b0:
  t0 = get a0
  t1 = car t0
  t2 = get a0
  t3 = cdr t2
  return 0
"
    );
}

/// `let` 的變數各一格 `let` 變數，算完初始值就 `set`；`let-word` 是一條
/// `letword 高半, 低半, 位址`，兩個名字也是 `let` 變數，不定義暫存值。
#[test]
fn let_and_let_word() {
    let prog = lower_ok(
        "\
(define (f p)
  (let ((x (car p)) (y 2))
    (let-word (hi lo) x
      (cons hi (cons lo y)))))
",
    );
    assert_eq!(
        show_named(&prog, "f"),
        "\
fn f0 f (args 1, lets 4, temps 8) entry b0
b0:
  t0 = get a0
  t1 = car t0
  set l0, t1
  set l1, 2
  t2 = get l0
  letword l2, l3, t2
  t3 = get l2
  t4 = get l3
  t5 = get l1
  t6 = cons t4, t5
  t7 = cons t3, t6
  return t7
"
    );
}

/// `set!` 和 `while` 的結果直接用常數 `#nil`（pipeline.md「指令有哪些」），
/// 不佔暫存值：`(cons (set! ...) (while ...))` 是 `cons #nil, #nil`。
#[test]
fn set_and_while_give_nil() {
    let prog = lower_ok(
        "\
(define (f x)
  (cons (set! x 1)
        (while x (set! x #nil))))
",
    );
    assert_eq!(
        show_named(&prog, "f"),
        "\
fn f0 f (args 1, lets 0, temps 2) entry b0
b0:
  set a0, 1
  jump b1
b1:
  t0 = get a0
  branch t0, b2, b3
b2:
  set a0, #nil
  jump b1
b3:
  t1 = cons #nil, #nil
  return t1
"
    );
}

// =========================================================================
// if, and, or: block parameters (pipeline.md 「MIR 的形狀」)
// =========================================================================

/// `if` 的結果當值用：兩個分支各自 `jump join(值)`，join block 有一個參數。
/// block 參數也算進暫存值的個數（`temps 3` 裡有 join 的參數）。
#[test]
fn if_value_uses_block_param() {
    let prog = lower_ok("(define (f x) (+ (if x 1 2) 3))\n");
    assert_eq!(
        show_named(&prog, "f"),
        "\
fn f0 f (args 1, lets 0, temps 3) entry b0
b0:
  t0 = get a0
  branch t0, b1, b2
b1:
  jump b3(1)
b2:
  jump b3(2)
b3(t1):
  t2 = add t1, 3
  return t2
"
    );
}

/// `if` 在最後一步：兩個分支各自 `return`，不需要 join block。沒寫 else
/// 時 else 是 `#nil`。
#[test]
fn if_in_tail_position_returns_in_each_branch() {
    let prog = lower_ok(
        "\
(define (f x) (if x 1 2))
(define (g x) (if x 1))
",
    );
    assert_eq!(
        show_named(&prog, "f"),
        "\
fn f0 f (args 1, lets 0, temps 1) entry b0
b0:
  t0 = get a0
  branch t0, b1, b2
b1:
  return 1
b2:
  return 2
"
    );
    assert_eq!(
        show_named(&prog, "g"),
        "\
fn f1 g (args 1, lets 0, temps 1) entry b0
b0:
  t0 = get a0
  branch t0, b1, b2
b1:
  return 1
b2:
  return #nil
"
    );
}

/// pipeline.md 的例子 `(and a b)`：`a` 是 `#nil` 時先跳到一個小 block，
/// 再 `jump join(#nil)`，因為 `branch` 不能帶參數。
#[test]
fn and_value() {
    let prog = lower_ok("(define (f a b) (cons (and a b) 0))\n");
    assert_eq!(
        show_named(&prog, "f"),
        "\
fn f0 f (args 2, lets 0, temps 4) entry b0
b0:
  t0 = get a0
  branch t0, b1, b2
b1:
  t1 = get a1
  jump b3(t1)
b2:
  jump b3(#nil)
b3(t2):
  t3 = cons t2, 0
  return t3
"
    );
}

/// `(or a b)`：HIR 先把 `a` 放進一個看不見的 `let` 變數（`a` 只算一次），
/// 所以多一格 `l0`；結果一樣用 join block 的參數接回來。
#[test]
fn or_value() {
    let prog = lower_ok("(define (f a b) (cons (or a b) 0))\n");
    assert_eq!(
        show_named(&prog, "f"),
        "\
fn f0 f (args 2, lets 1, temps 6) entry b0
b0:
  t0 = get a0
  set l0, t0
  t1 = get l0
  branch t1, b1, b2
b1:
  t2 = get l0
  jump b3(t2)
b2:
  t3 = get a1
  jump b3(t3)
b3(t4):
  t5 = cons t4, 0
  return t5
"
    );
}

// =========================================================================
// Globals and the init function
// =========================================================================

/// 全域變數用 `getglobal`、`setglobal`。初始值照定義的順序在 `fn init`
/// 裡算，算完 `setglobal`；`(define a 1)` 的常數直接寫進去。
#[test]
fn globals_and_init() {
    let prog = lower_ok(
        "\
(define a 1)
(define b (+ a 1))
(define (f) (set! b (+ a b)) b)
",
    );
    assert_eq!(prog.n_globals, 2);
    assert_eq!(
        show_init(&prog),
        "\
fn init (args 0, lets 0, temps 2) entry b0
b0:
  setglobal g0, 1
  t0 = getglobal g0
  t1 = add t0, 1
  setglobal g1, t1
  return #nil
"
    );
    assert_eq!(
        show_named(&prog, "f"),
        "\
fn f0 f (args 0, lets 0, temps 4) entry b0
b0:
  t0 = getglobal g0
  t1 = getglobal g1
  t2 = add t0, t1
  setglobal g1, t2
  t3 = getglobal g1
  return t3
"
    );
}

// =========================================================================
// Calls (codegen.md 「函式呼叫」)
//
// Every call here is not the last step of the function, so it is a `call`,
// not a tail call: the doc has no printed form for tail calls yet.
// =========================================================================

/// 最外層的函式當成值：`closure f0`（`pushnil`、`makeclosure`）。
/// 沒有參數的呼叫印成 `call f0()`。
#[test]
fn function_as_value_and_zero_arg_call() {
    let prog = lower_ok(
        "\
(define (g) 1)
(define (f) (cons g (g)))
",
    );
    assert_eq!(
        show_named(&prog, "f"),
        "\
fn f1 f (args 0, lets 0, temps 3) entry b0
b0:
  t0 = closure f0
  t1 = call f0()
  t2 = cons t0, t1
  return t2
"
    );
}

/// 函式的參數由右到左算（codegen.md「函式呼叫」，pipeline.md「計算順序」）：
/// `(g (car p) (cdr p))` 先算 `(cdr p)`。印的時候參數照原始碼的順序，
/// 所以括號裡的暫存值編號是倒過來的：`call f0(t3, t1)`。
#[test]
fn call_args_right_to_left() {
    let prog = lower_ok(
        "\
(define (g a b) a)
(define (f p)
  (+ (g (car p) (cdr p)) 1))
",
    );
    assert_eq!(
        show_named(&prog, "g"),
        "\
fn f0 g (args 2, lets 0, temps 1) entry b0
b0:
  t0 = get a0
  return t0
"
    );
    assert_eq!(
        show_named(&prog, "f"),
        "\
fn f1 f (args 1, lets 0, temps 6) entry b0
b0:
  t0 = get a0
  t1 = cdr t0
  t2 = get a0
  t3 = car t2
  t4 = call f0(t3, t1)
  t5 = add t4, 1
  return t5
"
    );
}

/// 呼叫 `extern` 也是 `call`，參數一樣由右到左算。
#[test]
fn extern_call_args_right_to_left() {
    let prog = lower_ok(
        "\
(extern (draw x y) io.draw)
(define (f p) (draw (car p) (cdr p)) 0)
",
    );
    assert_eq!(
        show_named(&prog, "f"),
        "\
fn f0 f (args 1, lets 0, temps 5) entry b0
b0:
  t0 = get a0
  t1 = cdr t0
  t2 = get a0
  t3 = car t2
  t4 = call e0(t3, t1)
  return 0
"
    );
}

/// 呼叫 closure 值：codegen.md 的樣式是 `<y>`、`<x>`、`<g>`、`callc 2`，
/// 參數由右到左算完，最後才算被呼叫的那個值。
#[test]
fn closure_call_args_then_callee() {
    let prog = lower_ok(
        "\
(define (f h x)
  (+ (h (car x) (cdr x)) 1))
",
    );
    assert_eq!(
        show_named(&prog, "f"),
        "\
fn f0 f (args 2, lets 0, temps 7) entry b0
b0:
  t0 = get a1
  t1 = cdr t0
  t2 = get a1
  t3 = car t2
  t4 = get a0
  t5 = callc t4(t3, t1)
  t6 = add t5, 1
  return t6
"
    );
}

/// 和上一個一樣，但只有一個參數，所以和參數存的順序無關：只看被呼叫的
/// 值是不是在參數之後才算。
#[test]
fn closure_call_callee_after_single_arg() {
    let prog = lower_ok(
        "\
(define (f h x)
  (+ (h (car x)) 1))
",
    );
    assert_eq!(
        show_named(&prog, "f"),
        "\
fn f0 f (args 2, lets 0, temps 5) entry b0
b0:
  t0 = get a1
  t1 = car t0
  t2 = get a0
  t3 = callc t2(t1)
  t4 = add t3, 1
  return t4
"
    );
}
