use chumsky::span::SimpleSpan;

use crate::backend::hir::{
    Expr,
    ExprKind::{self},
    FuncDef, Lambda, LocalId, LocalInfo, Program, for_each_child, for_each_child_mut,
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
    fn placeholder() -> Expr {
        Expr {
            kind: ExprKind::Error,
            span: SimpleSpan::from(0..0),
        }
    }

    fn walk(expr: &mut Expr, to_be_boxed: &HashSet<LocalId>) {
        if matches!(&expr.kind, ExprKind::Local(id) if to_be_boxed.contains(id)) {
            rewrite_local(expr);
        } else if matches!(&expr.kind, ExprKind::SetLocal(id,_) if to_be_boxed.contains(id)) {
            rewrite_set_local(expr, to_be_boxed);
        } else if matches!(&expr.kind, ExprKind::Let(_, _)) {
            rewrite_let(expr, to_be_boxed);
        } else if matches!(&expr.kind, ExprKind::LetRec(..)) {
            rewrite_named_let(expr, to_be_boxed);
        } else if matches!(&expr.kind, ExprKind::LetWord(id1, id2, ..) if to_be_boxed.contains(id1) || to_be_boxed.contains(id2))
        {
            rewrite_let_word(expr, to_be_boxed);
        } else if matches!(&expr.kind, ExprKind::Lambda(_)) {
            rewrite_lambda(expr, to_be_boxed);
        } else {
            for_each_child_mut(expr, |child| walk(child, to_be_boxed));
        }
    }

    fn rewrite_local(expr: &mut Expr) {
        let Expr { kind, span } = std::mem::replace(expr, placeholder());
        let ExprKind::Local(id) = kind else {
            unreachable!()
        };
        let new = Expr {
            span,
            kind: ExprKind::BoxGet(id),
        };
        *expr = new;
    }

    fn rewrite_let_word(expr: &mut Expr, to_be_boxed: &HashSet<LocalId>) {
        let Expr { kind, span } = std::mem::replace(expr, placeholder());
        let ExprKind::LetWord(hi, lo, mut value, body) = kind else {
            unreachable!()
        };

        walk(&mut value, to_be_boxed);

        let new_body = walk_and_box_at_body_start(&[hi, lo], *body, span, to_be_boxed);
        let new = Expr {
            kind: ExprKind::LetWord(hi, lo, value, Box::new(new_body)),
            span,
        };
        *expr = new;
    }

    fn rewrite_named_let(expr: &mut Expr, to_be_boxed: &HashSet<LocalId>) {
        let Expr { kind, span } = std::mem::replace(expr, placeholder());
        let ExprKind::LetRec(id, lambda, mut body) = kind else {
            unreachable!()
        };

        if to_be_boxed.contains(&id) {
            unreachable!()
        }

        walk(&mut body, to_be_boxed);
        let Lambda {
            params,
            captures,
            body: lambda_body,
        } = *lambda;

        let new_lambda_body = walk_and_box_at_body_start(&params, lambda_body, span, to_be_boxed);

        let new_lambda = Box::new(Lambda {
            params,
            captures,
            body: new_lambda_body,
        });
        let new = Expr {
            kind: ExprKind::LetRec(id, new_lambda, body),
            span,
        };

        *expr = new;
    }

    fn rewrite_set_local(expr: &mut Expr, to_be_boxed: &HashSet<LocalId>) {
        let Expr { kind, span } = std::mem::replace(expr, placeholder());
        let ExprKind::SetLocal(id, mut value) = kind else {
            unreachable!()
        };
        walk(&mut value, to_be_boxed);
        let new = Expr {
            span,
            kind: ExprKind::BoxSet(id, value),
        };
        *expr = new;
    }

    fn rewrite_let(expr: &mut Expr, to_be_boxed: &HashSet<LocalId>) {
        let Expr { kind, span } = std::mem::replace(expr, placeholder());
        let ExprKind::Let(mut inits, mut value) = kind else {
            unreachable!()
        };

        walk(&mut value, to_be_boxed);
        for (id, init) in inits.iter_mut() {
            walk(init, to_be_boxed);
            if to_be_boxed.contains(id) {
                let old = std::mem::replace(init, placeholder());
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
    }

    fn rewrite_lambda(expr: &mut Expr, to_be_boxed: &HashSet<LocalId>) {
        let Expr { kind, span } = std::mem::replace(expr, placeholder());
        let ExprKind::Lambda(lambda) = kind else {
            unreachable!()
        };
        let Lambda {
            params,
            captures,
            body,
        } = *lambda;

        let body = walk_and_box_at_body_start(&params, body, span, to_be_boxed);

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
    }

    fn walk_and_box_at_body_start(
        vars: &[LocalId],
        mut body: Expr,
        span: SimpleSpan,
        to_be_boxed: &HashSet<LocalId>,
    ) -> Expr {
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

        let mut need_boxed: Vec<_> = vars
            .iter()
            .filter(|&i| to_be_boxed.contains(i))
            .map(make_set_boxed_local)
            .collect();

        if need_boxed.is_empty() {
            body
        } else {
            need_boxed.push(body);

            Expr {
                kind: ExprKind::Seq(need_boxed),
                span,
            }
        }
    }

    for def in prog.globals.iter_mut() {
        walk(&mut def.init, to_be_boxed);
    }

    for def in prog.funcs.iter_mut() {
        let FuncDef {
            params,
            body,
            span,
            name,
        } = def;
        let old_body = std::mem::replace(
            body,
            Expr {
                kind: ExprKind::Error,
                span: SimpleSpan::from(0..0),
            },
        );
        let new_body = walk_and_box_at_body_start(params, old_body, *span, to_be_boxed);
        let _ = std::mem::replace(&mut def.body, new_body);
    }
}

pub fn assignment_conversion<'src>(prog: &mut Program<'src>) {
    let to_be_boxed = collect_to_be_boxed_locals(prog);
    rewrite(prog, &to_be_boxed);
}
