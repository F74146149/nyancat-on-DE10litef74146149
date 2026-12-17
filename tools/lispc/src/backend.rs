use chumsky::error::Rich;

use crate::{
    backend::{hir::Lowerer, hir::Program},
    frontend::ast::TopLevel,
};

pub mod hir;
pub mod lir;
pub mod mir;

type Diag = Rich<'static, String>;

/// AST -> HIR
pub fn lower_to_hir<'src>(tops: &[TopLevel<'src>]) -> (Program<'src>, Vec<Diag>) {
    let mut l = Lowerer::default();
    // == Passes ==
    // Collect names
    l.collect(tops);
    // To HIR
    l.lower_tops(tops);
    // Semantic checks
    hir::semantic_checks(&l.program, &mut l.diags);
    // assignment conversion
    // closure conversion
    (l.program, l.diags)
}

/// HIR -> MIR (ANF, block參數)
pub fn lower_to_mir() {
    // == Passes ==
    // To MIR
    // aegraph / egg (const folding, CSE, GVN, ...)
    // DCE, inlining, tailcall
    // escape analysis
    todo!()
}

/// MIR -> LIR
pub fn lower_to_lir() {
    // == Passes ==
    // To LIR
    // Tag/Untag
    // ...
    todo!()
}
