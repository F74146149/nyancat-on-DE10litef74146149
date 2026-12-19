use chumsky::error::Rich;

use crate::backend::{
    Diag,
    hir::{Expr, ExprKind, GlobalId, Program, for_each_child},
};

/// 第 i 個全域變數的初始值裡，只要出現 `Global(j)` 且 `j >= i` 就報錯。
pub fn check_global_init_order(program: &Program<'_>) -> Vec<Diag> {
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
    let mut errors = Vec::new();
    for (i, def) in program.globals.iter().enumerate() {
        let current = GlobalId(i as u32);
        walk(&def.init, current, &mut errors);
    }
    errors
}

/// 遍歷所有Expr，如果發現有將extern當作值傳遞的就報錯。
pub fn check_extern_pass_as_value(program: &Program<'_>) -> Vec<Diag> {
    fn is_extern(expr: &Expr) -> bool {
        matches!(expr.kind, ExprKind::Extern(_))
    }

    fn walk(expr: &Expr, errors: &mut Vec<Diag>) {
        if let ExprKind::Call(callee, args) = &expr.kind
            && is_extern(callee)
        {
            for arg in args {
                walk(arg, errors);
            }
        } else {
            for_each_child(expr, |child| walk(child, errors));
        }

        if matches!(&expr.kind, ExprKind::Extern(_)) {
            errors.push(Rich::custom(
                expr.span,
                "cannot use extern function as value",
            ));
        }
    }
    let mut errors = Vec::new();
    for def in program.globals.iter() {
        walk(&def.init, &mut errors);
    }
    for def in program.funcs.iter() {
        walk(&def.body, &mut errors);
    }
    errors
}

/// 遍歷所有函數定義，如果有參數數量大於255的就報錯。
pub fn check_func_params_count(program: &Program<'_>) -> Vec<Diag> {
    let mut errors = Vec::new();
    for func in &program.funcs {
        if func.params.len() > 255 {
            errors.push(Rich::custom(
                func.span,
                format!("function {} have more than 255 parameters", func.name),
            ));
        }
    }

    errors
}

pub fn semantic_checks<'src>(prog: &Program<'src>, diags: &mut Vec<Diag>) {
    diags.extend(check_global_init_order(prog));
    diags.extend(check_func_params_count(prog));
    diags.extend(check_extern_pass_as_value(prog));
}
