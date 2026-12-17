use chumsky::error::Rich;

use crate::backend::{
    Diag,
    hir::{Expr, ExprKind, GlobalId, Program, for_each_child},
};

/// 第 i 個全域變數的初始值裡，只要出現 `Global(j)` 且 `j >= i` 就報錯。
/// 不會遇到第一個錯就停，會把所有錯誤都收集起來。
pub fn check_global_init_order(program: &Program<'_>) -> Vec<Diag> {
    let mut errors = Vec::new();
    for (i, def) in program.globals.iter().enumerate() {
        let current = GlobalId(i as u32);
        walk(&def.init, current, &mut errors);
    }
    errors
}

fn walk(expr: &Expr, current: GlobalId, errors: &mut Vec<Diag>) {
    if let ExprKind::Global(target) = &expr.kind {
        let target = *target;
        if target == current {
            errors.push(Rich::custom(expr.span, "cannot self-reference"));
        } else if target > current {
            errors.push(Rich::custom(expr.span, "cannot forward-reference"));
        }
    }
    for_each_child(expr, |child| walk(child, current, errors));
}

pub fn semantic_checks<'src>(prog: &Program<'src>, diags: &mut Vec<Diag>) {
    let errors = check_global_init_order(prog);
    diags.extend(errors);
}
