use std::collections::HashMap;

use chumsky::error::Rich;

use super::*;
use crate::frontend::ast::{Span, Spanned};

mod collect;
mod to_hir;

type Diag = Rich<'static, String>;

#[derive(Debug, Clone, Copy)]
enum Item {
    Global(GlobalId),
    Func(FuncId),
    Extern(ExternId),
}

#[derive(Debug, Clone, Copy)]
enum Res {
    Local(LocalId),
    Item(Item),
}

#[derive(Default)]
pub struct Lowerer<'src> {
    // ---- pass 1 的結果 ----
    items: HashMap<&'src str, Spanned<Item>>,
    func_arity: Vec<usize>,
    extern_arity: Vec<usize>,

    // ---- pass 2 的狀態 ----
    /// 作用域堆疊 名字 -> LocalId
    scopes: Vec<HashMap<&'src str, LocalId>>,
    /// 每個 LocalId 是在第幾層 lambda 裡定義的（0 = 頂層函式本體）
    local_depth: Vec<usize>,
    /// 目前打開的 lambda 的捕獲清單；長度 = 目前的 lambda 深度
    lambdas: Vec<Vec<LocalId>>,

    pub program: Program<'src>,
    pub diags: Vec<Diag>,
}

impl<'src> Lowerer<'src> {
    fn error(&mut self, span: Span, msg: impl Into<String>) {
        self.diags.push(Rich::custom(span, msg.into()));
    }
}
