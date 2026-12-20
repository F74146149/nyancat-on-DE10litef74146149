use std::fmt::Write as _;

use crate::backend::{
    hir::PrimOpKind,
    lir::{self, Callee},
};

pub fn emit(p: &lir::Program, entry: usize) -> String {
    let mut e = Emitter {
        out: String::new(),
        cur: String::new(),
    };
    e.runtime(entry);
    e.func(&p.init, "lisp.init");
    for (i, f) in p.funcs.iter().enumerate() {
        e.func(f, &format!("lisp.fn{i}"));
    }
    e.out
}

struct Emitter {
    out: String,
    /// 目前正在輸出的函式的 label
    cur: String,
}

impl Emitter {
    fn inst(&mut self, s: impl AsRef<str>) {
        let _ = writeln!(self.out, "        {}", s.as_ref());
    }

    fn label(&mut self, l: &str) {
        let _ = writeln!(self.out, "{l}:");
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
            lir::Stmt::SetSlot(i, e) => {
                self.expr(e);
                self.inst(format!("stlocal {i}"));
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
                    Callee::SelfFn => self.inst(format!("call {}, {}", self.cur, args.len())),
                }
            }
        }
    }

    fn prim(&mut self, op: PrimOpKind) {
        match op {
            PrimOpKind::Add => self.inst("fxadd"),
            PrimOpKind::Sub => self.inst("fxsub"),
            PrimOpKind::Lt => self.inst("fxlt"),

            _ => todo!(),
        }
    }
}
