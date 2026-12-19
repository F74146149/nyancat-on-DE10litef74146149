use chumsky::error::Rich;

use crate::{backend::hir::Lowerer, frontend::ast::TopLevel};

pub mod hir;
pub mod lir;
pub mod mir;

type Diag = Rich<'static, String>;

#[macro_export]
macro_rules! id {
    ($($name:ident),*) => {$(
        #[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, PartialOrd, Ord)]
        pub struct $name(pub u32);
        impl $name {
            pub fn idx(self) -> usize { self.0 as usize }
        }
    )*};
}

/// AST -> HIR
pub fn lower_to_hir<'src>(tops: &[TopLevel<'src>]) -> (hir::Program<'src>, Vec<Diag>) {
    let mut l = Lowerer::default();
    // == Passes ==
    // Collect names
    l.collect(tops);
    // To HIR
    l.lower_tops(tops);
    // Semantic checks
    hir::semantic_checks(&l.program, &mut l.diags);
    // assignment conversion
    hir::assignment_conversion(&mut l.program);
    // closure conversion
    // aegraph / egg (const folding, CSE, GVN, ...)
    (l.program, l.diags)
}

/// HIR -> MIR (ANF, block參數)
pub fn lower_to_mir<'src>(hir: hir::Program<'src>) {
    // == Passes ==
    // To MIR
    mir::lower_program(hir);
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
