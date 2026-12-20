mod lower;
pub use lower::*;

use crate::backend::hir::PrimOpKind;

pub struct Program {
    pub funcs: Vec<Func>,
    pub init: Func,
    pub externs: Vec<String>,
    pub n_globals: u32,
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
    Char(char),
    Int(i32),
    Arg(u8),
    Slot(u8),
    Prim(PrimOpKind, Vec<Expr>),
    Nil,
    True,
    Call(Callee, Vec<Expr>),
    Cap(u8),                       // ldenv
    Global(u16),                   // ldglobal
    MakeClosure(usize, Vec<Expr>), // 函式編號、captures
}
pub enum Place {
    Arg(u8),
    Slot(u8),
    Global(u16),
}

pub enum Stmt {
    Set(Place, Expr),
    Eval(Expr),
    LetWord { hi: u8, lo: u8, addr: Expr },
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
    TailCall(Callee, Vec<Expr>),
}

pub enum Callee {
    Func(usize),
    SelfFn,
    Extern(usize),
    Closure(Box<Expr>),
}
