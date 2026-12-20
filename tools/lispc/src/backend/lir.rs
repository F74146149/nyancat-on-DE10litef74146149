mod lower;
pub use lower::*;

use crate::{
    I29,
    backend::hir::{ExternDef, ExternId, FuncId, GlobalId, PrimOpKind},
    backend::mir::{BlockId, LetVarId, TempId},
    frontend::ast::Span,
};

pub struct Program {
    pub funcs: Vec<Func>,
    pub init: Func,
}

pub struct Func {
    pub name: String,
    pub n_args: u8,
    pub n_slots: u8,
    pub blocks: Vec<(usize, Block)>,
}

pub struct Block {
    pub stmts: Vec<Stmt>,
    pub term: Term,
}

pub enum Expr {
    Int(i32),
    Arg(u8),
    Slot(u8),
    Prim(PrimOpKind, Vec<Expr>),
    Nil,
    True,
}

pub enum Stmt {
    SetSlot(u8, Expr),
    Eval(Expr),
}

pub enum Term {
    Return(Expr),
    /// 先依序 push 所有值，再倒著存進各個 slot
    Jump {
        target: usize,
        moves: Vec<(u8, Expr)>,
    },
    /// 值是 #nil 時走第二個
    Branch(Expr, usize, usize),
}
