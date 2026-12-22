//! Helpers shared by the lispc tests. Test code only: nothing here is part of
//! the compiler.

#![allow(dead_code)]

use std::collections::BTreeSet;

use lispc::frontend::{
    self,
    ast::{Expr, Spanned, TopLevel},
};

/// The line (counted from 1) of the byte offset `off` in `src`.
pub fn line_of(src: &str, off: usize) -> usize {
    src[..off.min(src.len())].matches('\n').count() + 1
}

/// Parses `src`. Panics with the error lines when the parse has errors, so a
/// test that only wants a clean AST does not have to check.
pub fn parse_ok(src: &str) -> Vec<Spanned<TopLevel<'_>>> {
    let (ast, errs) = frontend::parse(src);
    let lines: Vec<_> = errs.iter().map(|e| line_of(src, e.span().start)).collect();
    assert!(
        errs.is_empty(),
        "expected no parse errors, got errors on lines {lines:?}:\n{errs:#?}\nsource:\n{src}"
    );
    ast.expect("no errors but no AST")
}

/// The set of lines that have at least one parse error.
pub fn parse_error_lines(src: &str) -> BTreeSet<usize> {
    let (_, errs) = frontend::parse(src);
    errs.iter().map(|e| line_of(src, e.span().start)).collect()
}

// -------------------------------------------------------------------------
// AST printer
//
// Prints the AST as one fixed S-expression string, so a test can write the
// expected tree by hand without spans. The printed form is close to the
// source, with two differences that make the tree shape visible:
//
//   a call        (f x)     prints as (app f x)
//   a character   #\A       prints as (char 65)
//
// A node the parser gave up on prints as <error>.
// -------------------------------------------------------------------------

pub fn show_program(tops: &[Spanned<TopLevel<'_>>]) -> String {
    tops.iter()
        .map(|(t, _)| show_top(t))
        .collect::<Vec<_>>()
        .join("\n")
}

pub fn show_top(t: &TopLevel<'_>) -> String {
    match t {
        TopLevel::FunDef { name, params, body } => {
            format!("(define ({}) {})", names(name.0, params), body_str(body))
        }
        TopLevel::GlobalDef { name, value } => {
            format!("(define {} {})", name.0, show_expr(&value.0))
        }
        TopLevel::ExternDef {
            name,
            params,
            label,
        } => format!("(extern ({}) {})", names(name.0, params), label.0),
        TopLevel::Error => "<error>".to_string(),
    }
}

fn names(first: &str, rest: &[(&str, lispc::frontend::ast::Span)]) -> String {
    std::iter::once(first)
        .chain(rest.iter().map(|(n, _)| *n))
        .collect::<Vec<_>>()
        .join(" ")
}

fn param_list(ps: &[(&str, lispc::frontend::ast::Span)]) -> String {
    format!(
        "({})",
        ps.iter().map(|(n, _)| *n).collect::<Vec<_>>().join(" ")
    )
}

fn body_str(body: &[Spanned<Expr<'_>>]) -> String {
    body.iter()
        .map(|(e, _)| show_expr(e))
        .collect::<Vec<_>>()
        .join(" ")
}

fn bindings(bs: &[((&str, lispc::frontend::ast::Span), Spanned<Expr<'_>>)]) -> String {
    let inner = bs
        .iter()
        .map(|((n, _), (e, _))| format!("({n} {})", show_expr(e)))
        .collect::<Vec<_>>()
        .join(" ");
    format!("({inner})")
}

pub fn show_expr(e: &Expr<'_>) -> String {
    match e {
        Expr::Int(n) => n.get().to_string(),
        Expr::Nil => "#nil".to_string(),
        Expr::True => "#t".to_string(),
        Expr::Char(c) => format!("(char {})", *c as u32),
        Expr::Var(v) => v.to_string(),
        Expr::Set((n, _), v) => format!("(set! {n} {})", show_expr(&v.0)),
        Expr::If(c, t, None) => format!("(if {} {})", show_expr(&c.0), show_expr(&t.0)),
        Expr::If(c, t, Some(f)) => format!(
            "(if {} {} {})",
            show_expr(&c.0),
            show_expr(&t.0),
            show_expr(&f.0)
        ),
        Expr::While(c, b) => format!("(while {} {})", show_expr(&c.0), body_str(b)),
        Expr::And(xs) => format!("(and {})", body_str(xs)),
        Expr::Or(xs) => format!("(or {})", body_str(xs)),
        Expr::Begin(b) => format!("(begin {})", body_str(b)),
        Expr::Let(bs, b) => format!("(let {} {})", bindings(bs), body_str(b)),
        Expr::NamedLet((n, _), bs, b) => {
            format!("(let {n} {} {})", bindings(bs), body_str(b))
        }
        Expr::LetWord((hi, _), (lo, _), a, b) => {
            format!("(let-word ({hi} {lo}) {} {})", show_expr(&a.0), body_str(b))
        }
        Expr::Lambda(ps, b) => format!("(lambda {} {})", param_list(ps), body_str(b)),
        Expr::App(f, args) if args.is_empty() => format!("(app {})", show_expr(&f.0)),
        Expr::App(f, args) => format!("(app {} {})", show_expr(&f.0), body_str(args)),
        Expr::Error => "<error>".to_string(),
    }
}
