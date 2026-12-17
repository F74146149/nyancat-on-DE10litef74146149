use chumsky::prelude::*;

use crate::frontend::ast::{Spanned, TopLevel};

pub mod ast;
pub mod lexer;
pub mod parser;

pub fn parse(
    src: &str,
) -> (
    Option<Vec<Spanned<TopLevel<'_>>>>,
    Vec<Rich<'static, String>>,
) {
    let (tokens, lex_errs) = lexer::lexer().parse(src).into_output_errors();
    let mut errs: Vec<Rich<'static, String>> = lex_errs
        .into_iter()
        .map(|e| e.map_token(|c| c.to_string()).into_owned())
        .collect();

    let Some(tokens) = tokens else {
        return (None, errs);
    };

    let eoi = SimpleSpan::from(src.len()..src.len());
    let (ast, parse_errs) = parser::parser()
        .parse(tokens.as_slice().map(eoi, |(t, s)| (t, s)))
        .into_output_errors();
    errs.extend(
        parse_errs
            .into_iter()
            .map(|e| e.map_token(|t| t.to_string()).into_owned()),
    );
    (ast, errs)
}
