mod lower;
pub use lower::*;

use crate::{
    I29,
    backend::hir::{ExternDef, ExternId, FuncId, GlobalId, PrimOpKind},
    frontend::ast::Span,
    id,
};

id!(TempId, LetVarId, BlockId);

pub struct Program<'src> {
    /// 索引 = FuncId；HIR 的函式在前，之後 lift 出來的 lambda 接在後面
    pub funcs: Vec<Func>,
    /// 設定全域變數初始值的函式
    pub init: Func,
    pub n_globals: u32,
    pub externs: Vec<ExternDef<'src>>,
}

pub struct Func {
    pub name: String, // lift 出來的 lambda 要用產生的名字，所以不用 &'src str
    pub span: Span,
    pub n_args: u8,
    pub n_lets: u32,
    pub n_temps: u32, // 包括 block 參數；LIR 用這三個數算 enter k、檢查 255 格
    pub blocks: Vec<Block>,
    pub entry: BlockId,
}

pub struct Block {
    pub params: Vec<TempId>,
    pub insts: Vec<Inst>,
    pub term: Term,
}

#[derive(Clone, Copy)]
pub enum Var {
    Arg(u8),       // ldarg / starg
    Let(LetVarId), // ldlocal / stlocal；let-word 的兩個名字也是
    Cap(u32),      // ldenv；只能讀
}

#[derive(Clone, Copy)]
pub enum Operand {
    Temp(TempId),
    Int(I29),
    Nil,
    True,
    Char(char),
}

pub enum Inst {
    ReadVar {
        dst: TempId,
        var: Var,
    },
    WriteVar {
        var: Var,
        val: Operand,
    }, // var 不能是 Cap
    ReadGlobal {
        dst: TempId,
        g: GlobalId,
    },
    WriteGlobal {
        g: GlobalId,
        val: Operand,
    },
    MakeClosure {
        dst: TempId,
        func: FuncId,
        caps: Vec<Operand>,
    }, // caps 空 = pushnil
    Call {
        dst: TempId,
        callee: Callee,
        args: Vec<Operand>,
    },
    Prim {
        dst: TempId,
        op: PrimOpKind,
        args: Vec<Operand>,
    },
    LetWord {
        hi: LetVarId,
        lo: LetVarId,
        addr: Operand,
    },
}

pub enum Callee {
    Func(FuncId),
    SelfFn, // 目前這個函式；最後一步 → starg + jmp，其他 → call
    Extern(ExternId),
    Closure(Operand),
}

pub enum Term {
    Jump(BlockId, Vec<Operand>),
    Branch(Operand, BlockId, BlockId), // #nil → 第二個；兩個目標都沒有參數
    Return(Operand),
    TailCall(Callee, Vec<Operand>),
}
