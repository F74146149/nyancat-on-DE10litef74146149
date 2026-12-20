use chumsky::error::Rich;

use crate::backend::{
    Diag,
    lir::{self, Expr},
    mir::{self, Operand, TempId},
};

pub fn lower_program(p: &mir::Program<'_>) -> Result<lir::Program, Diag> {
    let mut funcs = Vec::new();
    for func in &p.funcs {
        let func = lower_func(func)?;
        funcs.push(func);
    }

    let init = lower_func(&p.init)?;
    let externs = p.externs.iter().map(|ext| ext.label.to_string()).collect();
    let n_globals = p.n_globals;

    Ok(lir::Program {
        funcs,
        init,
        externs,
        n_globals,
    })
}

struct Lower<'m> {
    f: &'m mir::Func,
}

fn lower_func(f: &mir::Func) -> Result<lir::Func, Diag> {
    let n_slots = f.n_lets + f.n_temps;
    if n_slots > 255 {
        return Err(Rich::custom(
            f.span,
            format!(
                "function `{}` needs {n_slots} local slots, but at most 255 fit",
                f.name
            ),
        ));
    }

    let lw = Lower { f };
    let entry = f.entry.idx();
    let order = std::iter::once(entry).chain((0..f.blocks.len()).filter(|&i| i != entry));
    let blocks = order.map(|bi| (bi, lw.block(&f.blocks[bi]))).collect();

    Ok(lir::Func {
        name: f.name.to_owned(),
        n_args: f.n_args,
        n_slots: n_slots as u8,
        blocks,
    })
}

impl Lower<'_> {
    fn block(&self, b: &mir::Block) -> lir::Block {
        let stmts = b.insts.iter().map(|inst| self.stmt(inst)).collect();
        let term = self.term(&b.term);
        lir::Block { stmts, term }
    }

    /// 這條 inst 的結果要放到哪裡
    fn stmt(&self, inst: &mir::Inst) -> lir::Stmt {
        match inst {
            mir::Inst::ReadVar { dst, .. }
            | mir::Inst::Prim { dst, .. }
            | mir::Inst::Call { dst, .. }
            | mir::Inst::MakeClosure { dst, .. } => {
                lir::Stmt::Set(lir::Place::Slot(self.temp_slot(*dst)), self.value(inst))
            }
            mir::Inst::WriteVar { var, val } => {
                let arg = match var {
                    mir::Var::Arg(i) => lir::Place::Arg(*i),
                    mir::Var::Let(let_var_id) => lir::Place::Slot(let_var_id.idx() as u8),
                    mir::Var::Cap(_) => unreachable!(),
                };
                lir::Stmt::Set(arg, self.operand(*val))
            }
            mir::Inst::WriteGlobal { g, val } => {
                lir::Stmt::Set(lir::Place::Global(g.idx() as u16), self.operand(*val))
            }
            mir::Inst::ReadGlobal { dst, .. } => {
                lir::Stmt::Set(lir::Place::Slot(self.temp_slot(*dst)), self.value(inst))
            }
            mir::Inst::LetWord { hi, lo, addr } => {
                let addr = self.operand(*addr);
                lir::Stmt::LetWord {
                    hi: hi.idx() as u8,
                    lo: lo.idx() as u8,
                    addr,
                }
            }
            _ => todo!(),
        }
    }

    /// 這條 inst 算出什麼值
    fn value(&self, inst: &mir::Inst) -> lir::Expr {
        match inst {
            mir::Inst::Prim { op, args, .. } => {
                lir::Expr::Prim(*op, args.iter().map(|a| self.operand(*a)).collect())
            }
            mir::Inst::ReadVar { var, .. } => match var {
                mir::Var::Arg(i) => lir::Expr::Arg(*i),
                mir::Var::Let(l) => lir::Expr::Slot(l.idx() as u8),
                mir::Var::Cap(i) => lir::Expr::Cap(*i as u8),
            },

            mir::Inst::Call { callee, args, .. } => lir::Expr::Call(
                self.callee(callee),
                args.iter().map(|a| self.operand(*a)).collect(),
            ),

            mir::Inst::ReadGlobal { g, .. } => lir::Expr::Global(g.idx() as u16),
            mir::Inst::MakeClosure { func, caps, .. } => {
                lir::Expr::MakeClosure(func.idx(), caps.iter().map(|c| self.operand(*c)).collect())
            }
            _ => todo!(),
        }
    }

    fn term(&self, t: &mir::Term) -> lir::Term {
        match t {
            mir::Term::Return(op) => lir::Term::Return(self.operand(*op)),
            mir::Term::Jump(b_id, b_args) => lir::Term::Jump {
                target: b_id.idx(),
                moves: self.f.blocks[b_id.idx()]
                    .params
                    .iter()
                    .zip(b_args)
                    .map(|(t_id, op)| {
                        let op = self.operand(*op);
                        let slot = self.temp_slot(*t_id);
                        (slot, op)
                    })
                    .collect(),
            },
            mir::Term::Branch(cond, then, else_) => {
                lir::Term::Branch(self.operand(*cond), then.idx(), else_.idx())
            }
            mir::Term::TailCall(callee, args) => {
                if matches!(callee, mir::Callee::SelfFn) {
                    assert_eq!(
                        args.len(),
                        self.f.n_args as usize,
                        "function `{}`have different arity with n_args when tailcalling itself ",
                        self.f.name,
                    );
                }
                lir::Term::TailCall(
                    self.callee(callee),
                    args.iter().map(|a| self.operand(*a)).collect(),
                )
            }
            _ => todo!(),
        }
    }
}
impl Lower<'_> {
    fn callee(&self, c: &mir::Callee) -> lir::Callee {
        match c {
            mir::Callee::Func(f) => lir::Callee::Func(f.idx()),
            mir::Callee::SelfFn => lir::Callee::SelfFn,
            mir::Callee::Extern(e) => lir::Callee::Extern(e.idx()),
            mir::Callee::Closure(op) => lir::Callee::Closure(Box::new(self.operand(*op))),
        }
    }
    fn operand(&self, op: Operand) -> Expr {
        match op {
            Operand::Temp(t) => Expr::Slot(self.temp_slot(t)),
            Operand::Int(v) => Expr::Int(v.get()),
            Operand::Nil => Expr::Nil,
            Operand::True => Expr::True,
            Operand::Char(c) => Expr::Char(c),
        }
    }

    /// 步驟 1 的固定規則：let 在前，temp 接在後面
    fn temp_slot(&self, t: TempId) -> u8 {
        (self.f.n_lets + t.idx() as u32) as u8
    }
}
