use chumsky::{combinator::Spanned, span::SimpleSpan};

use crate::backend::{
    Diag,
    hir::{
        Expr,
        ExprKind::{self},
        Lambda, LocalId, LocalInfo, Program, for_each_child, for_each_child_mut,
    },
};
use std::collections::HashSet;

fn collect_to_be_boxed_locals<'src>(prog: &Program<'src>) -> HashSet<LocalId> {
    fn walk(locals: &Vec<LocalInfo>, expr: &Expr, local_ids: &mut HashSet<LocalId>) {
        if let Expr {
            kind: ExprKind::SetLocal(id, _),
            ..
        } = expr
            && locals[id.idx()].captured
        {
            local_ids.insert(*id);
        }

        for_each_child(expr, |child| walk(locals, child, local_ids));
    }
    let mut bound_local_ids = HashSet::new();
    for def in prog.globals.iter() {
        walk(&prog.locals, &def.init, &mut bound_local_ids);
    }
    for def in prog.funcs.iter() {
        walk(&prog.locals, &def.body, &mut bound_local_ids);
    }
    bound_local_ids
}

fn rewrite<'src>(prog: &mut Program<'src>, to_be_boxed: &HashSet<LocalId>) {
    fn walk(expr: &mut Expr, to_be_boxed: &HashSet<LocalId>) {
        let temp = Expr {
            kind: ExprKind::Error,
            span: SimpleSpan::from(0..0),
        };

        if matches!(&expr.kind, ExprKind::Local(id) if to_be_boxed.contains(id)) {
            let Expr { kind, span } = std::mem::replace(expr, temp.clone());
            let ExprKind::Local(id) = kind else {
                unreachable!()
            };
            let new = Expr {
                span,
                kind: ExprKind::BoxGet(id),
            };
            *expr = new;
        } else if matches!(&expr.kind, ExprKind::SetLocal(id,_) if to_be_boxed.contains(id)) {
            let Expr { kind, span } = std::mem::replace(expr, temp.clone());
            let ExprKind::SetLocal(id, mut value) = kind else {
                unreachable!()
            };
            walk(&mut value, to_be_boxed);
            let new = Expr {
                span,
                kind: ExprKind::BoxSet(id, value),
            };
            *expr = new;
        } else if matches!(&expr.kind, ExprKind::Let(_, _)) {
            let Expr { kind, span } = std::mem::replace(expr, temp.clone());
            let ExprKind::Let(mut inits, mut value) = kind else {
                unreachable!()
            };

            walk(&mut value, to_be_boxed);
            for (id, init) in inits.iter_mut() {
                walk(init, to_be_boxed);
                if to_be_boxed.contains(id) {
                    let old = std::mem::replace(init, temp.clone());
                    let new = Expr {
                        span: old.span,
                        kind: ExprKind::BoxNew(Box::new(old)),
                    };
                    *init = new;
                }
            }

            let new = Expr {
                span,
                kind: ExprKind::Let(inits, value),
            };

            *expr = new;
        } else if matches!(&expr.kind, ExprKind::LetRec(id, .. ) if to_be_boxed.contains(id)) {
            todo!()
        } else if matches!(&expr.kind, ExprKind::LetWord(id1, id2, ..) if to_be_boxed.contains(id1) || to_be_boxed.contains(id2))
        {
            todo!()
        } else if matches!(&expr.kind, ExprKind::Lambda(_)) {
            let Expr { kind, span } = std::mem::replace(expr, temp.clone());
            let ExprKind::Lambda(lambda) = kind else {
                unreachable!()
            };
            let Lambda {
                params,
                captures,
                mut body,
            } = *lambda;

            walk(&mut body, to_be_boxed);

            let make_set_boxed_local = |id: &LocalId| Expr {
                span,
                kind: ExprKind::SetLocal(
                    *id,
                    Box::new(Expr {
                        span,
                        kind: ExprKind::BoxNew(Box::new(Expr {
                            span,
                            kind: ExprKind::Local(*id),
                        })),
                    }),
                ),
            };

            let mut need_boxed: Vec<_> = params
                .iter()
                .filter(|&i| to_be_boxed.contains(i))
                .map(make_set_boxed_local)
                .collect();

            let body = if need_boxed.is_empty() {
                body
            } else {
                need_boxed.push(body);

                Expr {
                    kind: ExprKind::Seq(need_boxed),
                    span,
                }
            };

            let new_lambda = ExprKind::Lambda(Box::new(Lambda {
                params,
                captures,
                body,
            }));
            let new = Expr {
                kind: new_lambda,
                span,
            };
            *expr = new;
        } else {
            for_each_child_mut(expr, |child| walk(child, to_be_boxed));
        }
    }

    for def in prog.globals.iter_mut() {
        walk(&mut def.init, to_be_boxed);
    }
    for def in prog.funcs.iter_mut() {
        walk(&mut def.body, to_be_boxed);
    }
}

pub fn assignment_conversion<'src>(prog: &mut Program<'src>) {
    let to_be_boxed = collect_to_be_boxed_locals(prog);
    rewrite(prog, &to_be_boxed);
}
