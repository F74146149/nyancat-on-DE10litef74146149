use std::collections::HashMap;

use chumsky::error::Rich;

use super::*;
use crate::frontend::ast::{self, Body, Name, Span, Spanned, TopLevel};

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

    /// Pass 1：收集頂層名字
    pub fn collect(&mut self, tops: &[TopLevel<'src>]) {
        let (mut ng, mut nf, mut ne) = (0u32, 0u32, 0u32);
        for top in tops {
            // ID 一定要照順序配，就算名字重複也配
            // 這樣 pass 2 照同樣順序 push，索引就會對齊
            let (name, item) = match top {
                TopLevel::GlobalDef { name, .. } => {
                    ng += 1;
                    (*name, Item::Global(GlobalId(ng - 1)))
                }
                TopLevel::FunDef { name, params, .. } => {
                    nf += 1;
                    self.func_arity.push(params.len());
                    (*name, Item::Func(FuncId(nf - 1)))
                }
                TopLevel::ExternDef { name, params, .. } => {
                    ne += 1;
                    self.extern_arity.push(params.len());
                    (*name, Item::Extern(ExternId(ne - 1)))
                }
                TopLevel::Error => continue,
            };
            let (text, span) = name;
            if let Some(&(_, first)) = self.items.get(text) {
                self.error(
                    span,
                    format!("`{text}` is defined multiple times, first appeared at {first:?}"),
                );
            } else if !PrimOpKind::is_builtin_name(text) {
                self.items.insert(text, (item, span));
            } else {
                self.items.insert(text, (item, span));
                self.error(
                    span,
                    format!("builtin operation `{text}` cannot be used as a name"),
                );
            }
        }
    }

    /// Pass 2：lowering
    pub fn lower_tops(&mut self, tops: &[TopLevel<'src>]) {
        for top in tops {
            // 每個頂層形式從空的作用域開始
            self.scopes.clear();
            debug_assert!(self.lambdas.is_empty());

            match top {
                TopLevel::GlobalDef { name, value } => {
                    let init = self.lower_expr(value);
                    self.program.globals.push(GlobalDef {
                        name: name.0,
                        span: name.1,
                        init,
                    });
                }
                TopLevel::FunDef { name, params, body } => {
                    let (params, body) = self.with_scope(|this| {
                        let ps: Vec<_> = params.iter().map(|p| this.declare(*p)).collect();
                        let b = this.lower_body(body, name.1);
                        (ps, b)
                    });
                    self.program.funcs.push(FuncDef {
                        name: name.0,
                        span: name.1,
                        params,
                        body,
                    });
                }
                TopLevel::ExternDef {
                    name,
                    params,
                    label,
                } => {
                    self.program.externs.push(ExternDef {
                        name: name.0,
                        span: name.1,
                        arity: params.len(),
                        label: label.0,
                    });
                }
                TopLevel::Error => {}
            }
        }
    }

    // ---------------------------------------------------------------------
    // 作用域
    // ---------------------------------------------------------------------

    fn with_scope<R>(&mut self, f: impl FnOnce(&mut Self) -> R) -> R {
        self.scopes.push(HashMap::new());
        let r = f(self);
        self.scopes.pop();
        r
    }

    /// 配一個新的 LocalId，但不放進任何作用域（給 desugar 用的暫存變數）
    fn fresh(&mut self, name: &'src str, span: Span) -> LocalId {
        let id = LocalId(self.program.locals.len() as u32);
        self.program.locals.push(LocalInfo {
            name,
            span,
            captured: false,
        });
        self.local_depth.push(self.lambdas.len());
        id
    }

    /// 在最內層作用域宣告一個名字
    fn declare(&mut self, (text, span): Name<'src>) -> LocalId {
        let id = self.fresh(text, span);
        if !PrimOpKind::is_builtin_name(text) {
            let scope = self.scopes.last_mut().expect("declare with no scope");
            if scope.insert(text, id).is_some() {
                self.error(span, format!("`{text}` is bound twice in same scope"));
            }
        } else {
            self.error(
                span,
                format!("builtin operation `{text}` cannot be used as a name"),
            );
            let scope = self.scopes.last_mut().expect("declare with no scope");
            scope.insert(text, id);
        }
        id
    }

    fn resolve(&mut self, text: &'src str) -> Option<Res> {
        // 1. 從內往外找 local
        let local = self.scopes.iter().rev().find_map(|s| s.get(text).copied());
        if let Some(id) = local {
            self.note_use(id);
            return Some(Res::Local(id));
        }
        // 2. 找不到才看頂層
        self.items.get(text).map(|&(item, _)| Res::Item(item))
    }

    /// 用到一個 local 時，檢查它是不是從外層 lambda 來的
    /// 是的話，從它定義的那層「往內到目前這層」的每個 lambda 都要捕獲它
    fn note_use(&mut self, id: LocalId) {
        let def = self.local_depth[id.idx()];
        let cur = self.lambdas.len();
        // lambdas[k] 是深度 k+1 的 lambda；要加的是深度 def+1 ..= cur
        for caps in &mut self.lambdas[def..cur] {
            if !caps.contains(&id) {
                caps.push(id);
            }
        }
        if def < cur {
            self.program.locals[id.idx()].captured = true;
        }
    }

    // ---------------------------------------------------------------------
    // 運算式
    // ---------------------------------------------------------------------

    fn lower_body(&mut self, body: &Body<'src>, span: Span) -> Expr {
        let mut es: Vec<Expr> = body.iter().map(|e| self.lower_expr(e)).collect();
        match es.len() {
            0 => Expr {
                kind: ExprKind::Nil,
                span,
            },
            1 => es.pop().unwrap(),
            _ => Expr {
                kind: ExprKind::Seq(es),
                span,
            },
        }
    }

    fn lower_lambda(&mut self, params: &[Name<'src>], body: &Body<'src>, span: Span) -> Lambda {
        // 先開 lambda，再宣告參數：參數的深度就是這個 lambda 的深度
        self.lambdas.push(Vec::new());
        let (params, body) = self.with_scope(|this| {
            let ps: Vec<_> = params.iter().map(|p| this.declare(*p)).collect();
            let b = this.lower_body(body, span);
            (ps, b)
        });
        let captures = self.lambdas.pop().unwrap();
        Lambda {
            params,
            captures,
            body,
        }
    }

    fn lower_box(&mut self, e: &Spanned<ast::Expr<'src>>) -> Box<Expr> {
        Box::new(self.lower_expr(e))
    }

    fn lower_expr(&mut self, (expr, span): &Spanned<ast::Expr<'src>>) -> Expr {
        use ast::Expr as A;
        let span = *span;

        let kind = match expr {
            A::Int(n) => ExprKind::Int(*n),
            A::Nil => ExprKind::Nil,
            A::True => ExprKind::True,
            A::Char(c) => ExprKind::Char(*c),
            A::Error => ExprKind::Error,

            A::Var(text) => {
                if !PrimOpKind::is_builtin_name(text) {
                    match self.resolve(text) {
                        Some(Res::Local(id)) => ExprKind::Local(id),
                        Some(Res::Item(Item::Global(g))) => ExprKind::Global(g),
                        Some(Res::Item(Item::Func(f))) => ExprKind::Func(f),
                        Some(Res::Item(Item::Extern(e))) => ExprKind::Extern(e),
                        None => {
                            self.error(span, format!("cannot find `{text}`"));
                            ExprKind::Error
                        }
                    }
                } else {
                    self.error(
                        span,
                        format!("`{text}` is a builtin operation which cannot be used as a value"),
                    );
                    ExprKind::Error
                }
            }

            A::Set((text, name_span), value) => {
                let value = self.lower_box(value);
                if !PrimOpKind::is_builtin_name(text) {
                    match self.resolve(text) {
                        Some(Res::Local(id)) => ExprKind::SetLocal(id, value),
                        Some(Res::Item(Item::Global(g))) => ExprKind::SetGlobal(g, value),
                        Some(Res::Item(_)) => {
                            self.error(
                                *name_span,
                                format!("`{text}` is a function which cannot be set!"),
                            );
                            ExprKind::Error
                        }
                        None => {
                            self.error(*name_span, format!("cannot find `{text}`"));
                            ExprKind::Error
                        }
                    }
                } else {
                    self.error(
                        *name_span,
                        format!("`{text}` is a builtin operation which cannot be set!"),
                    );
                    ExprKind::Error
                }
            }

            A::If(c, t, e) => {
                let c = self.lower_box(c);
                let t = self.lower_box(t);
                let e = match e {
                    Some(e) => self.lower_box(e),
                    None => Box::new(Expr {
                        kind: ExprKind::Nil,
                        span,
                    }),
                };
                ExprKind::If(c, t, e)
            }

            A::While(c, body) => {
                let c = self.lower_box(c);
                let b = self.lower_body(body, span);
                ExprKind::While(c, Box::new(b))
            }

            A::Begin(body) => return self.lower_body(body, span),

            // (and)       => #t
            // (and a)     => a
            // (and a b c) => (if a (if b c #nil) #nil)
            A::And(xs) => {
                let Some((last, rest)) = xs.split_last() else {
                    return Expr {
                        kind: ExprKind::True,
                        span,
                    };
                };
                let mut acc = self.lower_expr(last);
                for x in rest.iter().rev() {
                    let c = self.lower_box(x);
                    let nil = Box::new(Expr {
                        kind: ExprKind::Nil,
                        span: x.1,
                    });
                    acc = Expr {
                        kind: ExprKind::If(c, Box::new(acc), nil),
                        span,
                    };
                }
                return acc;
            }

            // (or)     => #nil
            // (or a b) => (let ((t a)) (if t t b))
            // 要暫存變數，否則 a 會算兩次
            A::Or(xs) => {
                let Some((last, rest)) = xs.split_last() else {
                    return Expr {
                        kind: ExprKind::Nil,
                        span,
                    };
                };
                let mut acc = self.lower_expr(last);
                for x in rest.iter().rev() {
                    let v = self.lower_expr(x);
                    let t = self.fresh("%or", x.1);
                    let r = |k| Box::new(Expr { kind: k, span: x.1 });
                    let iff = Expr {
                        kind: ExprKind::If(
                            r(ExprKind::Local(t)),
                            r(ExprKind::Local(t)),
                            Box::new(acc),
                        ),
                        span,
                    };
                    acc = Expr {
                        kind: ExprKind::Let(vec![(t, v)], Box::new(iff)),
                        span,
                    };
                }
                return acc;
            }

            // let 是平行綁定：先在「外層」算完所有初始值，再開新作用域宣告名字
            A::Let(binds, body) => {
                let inits: Vec<_> = binds.iter().map(|(_, v)| self.lower_expr(v)).collect();
                self.with_scope(|this| {
                    let ids: Vec<_> = binds.iter().map(|(n, _)| this.declare(*n)).collect();
                    let b = this.lower_body(body, span);
                    ExprKind::Let(ids.into_iter().zip(inits).collect(), Box::new(b))
                })
            }

            // (let loop ((i 0)) body)
            //   => (letrec ((loop (lambda (i) body))) (loop 0))
            // 初始值在外層算，看不到 loop
            A::NamedLet(name, binds, body) => {
                let args: Vec<_> = binds.iter().map(|(_, v)| self.lower_expr(v)).collect();
                self.with_scope(|this| {
                    let f = this.declare(*name);
                    let params: Vec<_> = binds.iter().map(|(n, _)| *n).collect();
                    let lam = this.lower_lambda(&params, body, span);
                    let call = Expr {
                        kind: ExprKind::Call(
                            Box::new(Expr {
                                kind: ExprKind::Local(f),
                                span: name.1,
                            }),
                            args,
                        ),
                        span,
                    };
                    ExprKind::LetRec(f, Box::new(lam), Box::new(call))
                })
            }

            A::LetWord(a, b, value, body) => {
                let value = self.lower_box(value);
                self.with_scope(|this| {
                    let a = this.declare(*a);
                    let b = this.declare(*b);
                    let body = this.lower_body(body, span);
                    ExprKind::LetWord(a, b, value, Box::new(body))
                })
            }

            A::Lambda(params, body) => {
                ExprKind::Lambda(Box::new(self.lower_lambda(params, body, span)))
            }

            A::App(f, args) => {
                let mut other = || {
                    let f = self.lower_box(f);
                    let args: Vec<_> = args.iter().map(|a| self.lower_expr(a)).collect();
                    // 直接呼叫已知函式時，順便檢查參數個數
                    let expected = match f.kind {
                        ExprKind::Func(id) => Some(self.func_arity[id.idx()]),
                        ExprKind::Extern(id) => Some(self.extern_arity[id.idx()]),
                        _ => None,
                    };
                    if let Some(n) = expected
                        && n != args.len()
                    {
                        self.error(
                            span,
                            format!("expected {n} argument(s) but found {}", args.len()),
                        );
                    }
                    ExprKind::Call(f, args)
                };

                // 處理內建運算
                if let A::Var(name) = &f.0 {
                    match PrimOpKind::from_name(name, args.len()) {
                        Ok(Some(kind)) => {
                            let mut args: Vec<_> =
                                args.iter().map(|item| self.lower_expr(item)).collect();
                            use PrimOpKind as PK;

                            if matches!(kind, PK::MakeVector) && args.len() == 1 {
                                args.push(Expr {
                                    kind: ExprKind::Nil,
                                    span,
                                });
                                ExprKind::PrimOp(kind, args)
                            } else if matches!(kind, PK::Add | PK::Mul) {
                                let make = |a: Expr, b: Expr| Expr {
                                    span: Span::from(a.span.start..b.span.end),
                                    kind: ExprKind::PrimOp(kind, vec![a, b]),
                                };
                                let mut it = args.into_iter();
                                let first = it.next().unwrap();
                                let second = it.next().unwrap();

                                it.fold(make(first, second), make).kind
                            } else {
                                ExprKind::PrimOp(kind, args)
                            }
                        }
                        Ok(None) => other(),
                        Err(err) => {
                            let _: Vec<_> = args.iter().map(|a| self.lower_expr(a)).collect();
                            self.error(span, err);
                            ExprKind::Error
                        }
                    }
                } else {
                    other()
                }
            }
        };
        Expr { kind, span }
    }
}

