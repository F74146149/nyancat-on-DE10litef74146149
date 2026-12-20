use std::fmt::Write as _;

use crate::backend::{
    hir::PrimOpKind,
    lir::{self, Callee},
};

pub fn emit(p: &lir::Program, entry: usize) -> String {
    let mut e = Emitter {
        p,
        out: String::new(),
        cur: String::new(),
    };

    e.init();
    e.runtime(entry);
    e.func(&p.init, "lisp.init");
    for (i, f) in p.funcs.iter().enumerate() {
        e.func(f, &format!("lisp.fn{i}"));
    }
    e.globals();

    e.out
}

struct Emitter<'a> {
    p: &'a lir::Program,
    out: String,
    /// 目前正在輸出的函式的 label
    cur: String,
}

impl<'a> Emitter<'a> {
    fn inst(&mut self, s: impl AsRef<str>) {
        let _ = writeln!(self.out, "        {}", s.as_ref());
    }

    fn label(&mut self, l: &str) {
        let _ = writeln!(self.out, "{l}:");
    }

    fn init(&mut self) {
        self.inst("pushraw lisp.globals");
        self.inst("wrreg gb");
    }

    fn runtime(&mut self, entry: usize) {
        self.inst("jmp lisp.start");
        self.inst(".org 516");
        self.label("lisp.start");
        self.inst("call lisp.init, 0");
        self.inst("drop");
        self.inst(format!("call lisp.fn{entry}, 0"));
        self.inst("halt");
    }

    fn globals(&mut self) {
        self.inst(format!("        .word {}", self.p.n_globals));
        self.inst("lisp.globals:");
        self.inst(
            (0..self.p.n_globals)
                .map(|_| "        .word 22")
                .collect::<Vec<_>>()
                .join("\n"),
        );
    }

    fn func(&mut self, f: &lir::Func, label: &str) {
        self.label(label);
        self.cur = label.to_string();

        if f.n_slots > 0 {
            self.inst(format!("enter {}", f.n_slots));
        }
        for (k, (bi, b)) in f.blocks.iter().enumerate() {
            let next = f.blocks.get(k + 1).map(|(n, _)| *n);
            self.label(&format!("{label}.b{bi}"));
            for s in &b.stmts {
                self.stmt(s);
            }
            self.term(&b.term, label, next);
        }
    }

    fn stmt(&mut self, s: &lir::Stmt) {
        match s {
            lir::Stmt::Set(i, e) => {
                self.expr(e);
                match i {
                    lir::Place::Arg(i) => self.inst(format!("starg {i}")),
                    lir::Place::Slot(i) => self.inst(format!("stlocal {i}")),
                    lir::Place::Global(i) => self.inst(format!("stglobal {i}")),
                }
            }
            lir::Stmt::Eval(e) => {
                self.expr(e);
                self.inst("drop");
            }
        }
    }

    fn term(&mut self, t: &lir::Term, label: &str, next: Option<usize>) {
        match t {
            lir::Term::Return(e) => {
                self.expr(e);
                self.inst("ret");
            }
            lir::Term::Jump { target, moves } => {
                for (_, arg) in moves {
                    self.expr(arg);
                }
                for (idx, _) in moves.iter().rev() {
                    self.inst(format!("stlocal {idx}"));
                }
                if let Some(next) = next
                    && *target == next
                {
                } else {
                    self.inst(format!("jmp {}.b{}", label, target));
                }
            }
            lir::Term::Branch(cond, then, else_) => {
                self.expr(cond);
                if let Some(next) = next
                    && *then == next
                {
                    self.inst(format!("brnil {}.b{}", label, else_));
                } else if let Some(next) = next
                    && *else_ == next
                {
                    self.inst(format!("brtrue {}.b{}", label, then));
                } else {
                    self.inst(format!("brtrue {}.b{}", label, then));
                    self.inst(format!("jmp {}.b{}", label, else_));
                }
            }
        }
    }

    fn expr(&mut self, e: &lir::Expr) {
        match e {
            lir::Expr::Prim(op, args) => {
                for a in args {
                    self.expr(a);
                }
                self.prim(*op);
            }
            lir::Expr::Int(v) if (-32768..=32767).contains(v) => self.inst(format!("pushi {v}")),
            lir::Expr::Slot(id) => self.inst(format!("ldlocal {id}")),
            lir::Expr::Arg(id) => self.inst(format!("ldarg {id}")),
            lir::Expr::Nil => self.inst("pushnil"),
            lir::Expr::True => self.inst("pusht"),
            lir::Expr::Int(_) => todo!(),
            lir::Expr::Call(callee, args) => {
                for arg in args.iter().rev() {
                    self.expr(arg);
                }
                match callee {
                    Callee::Func(funcid) => {
                        self.inst(format!("call lisp.fn{}, {}", funcid, args.len()))
                    }
                    Callee::Extern(eid) => {
                        self.inst(format!("call {}, {}", self.p.externs[*eid], args.len()));
                    }
                    Callee::SelfFn => self.inst(format!("call {}, {}", self.cur, args.len())),
                    Callee::Closure(c) => {
                        self.expr(c);
                        self.inst(format!("callc {}", args.len()))
                    }
                }
            }
            lir::Expr::Cap(i) => self.inst(format!("ldenv {i}")),
            lir::Expr::Global(i) => self.inst(format!("ldglobal {i}")),
            lir::Expr::MakeClosure(f, caps) => {
                if caps.is_empty() {
                    self.inst("pushnil");
                } else {
                    for c in caps {
                        self.expr(c);
                    }

                    self.inst(format!("makeenv {}", caps.len()));
                }

                self.inst(format!("makeclosure lisp.fn{f}"))
            }
        }
    }

    fn prim(&mut self, op: PrimOpKind) {
        match op {
            PrimOpKind::Add => self.inst("fxadd"),
            PrimOpKind::Sub => self.inst("fxsub"),
            PrimOpKind::Lt => self.inst("fxlt"),
            PrimOpKind::Cons => self.inst("cons"),
            PrimOpKind::Car => self.inst("car"),
            PrimOpKind::Cdr => self.inst("cdr"),
            PrimOpKind::SetCar => self.inst("rplaca"),
            PrimOpKind::SetCdr => self.inst("rplacd"),

            _ => todo!(),
        }
    }
}
