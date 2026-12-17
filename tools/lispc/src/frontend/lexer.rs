use core::fmt;

use super::ast::{Span, Spanned};
use chumsky::prelude::*;

use crate::I29;

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Token<'src> {
    LParen,
    RParen,
    Int(I29),
    Nil,
    True,
    Char(char),
    Word(&'src str),
}

impl fmt::Display for Token<'_> {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        match self {
            Token::LParen => write!(f, "("),
            Token::RParen => write!(f, ")"),
            Token::Int(n) => write!(f, "{n}"),
            Token::Nil => write!(f, "#nil"),
            Token::True => write!(f, "#t"),
            Token::Char(c) => write!(f, "#\\{c}"),
            Token::Word(s) => write!(f, "{s}"),
        }
    }
}

pub fn is_name_char(c: char) -> bool {
    c.is_ascii_alphanumeric() || "+-*/<>=?!_".contains(c)
}

fn is_decimal(s: &str) -> bool {
    let digits = s.strip_prefix('-').unwrap_or(s);
    !digits.is_empty() && digits.bytes().all(|b| b.is_ascii_digit())
}

pub fn lexer<'src>()
-> impl Parser<'src, &'src str, Vec<Spanned<Token<'src>>>, extra::Err<Rich<'src, char, Span>>> {
    let comment = just(';')
        .then(any().and_is(just('\n').not()).repeated())
        .ignored();

    let skip = choice((one_of(" \t\n\r").ignored(), comment)).repeated();

    let delim = one_of(" \t\n\r();")
        .ignored()
        .or(end())
        .rewind()
        .labelled("delimiter");

    let word = any()
        .filter(|c: &char| is_name_char(*c) || *c == '.')
        .repeated()
        .at_least(1)
        .to_slice()
        .validate(|s: &str, e, emitter| {
            if is_decimal(s) {
                match I29::parse(s) {
                    Ok(num) => Token::Int(num),
                    Err(err) => {
                        emitter.emit(Rich::custom(e.span(), err));
                        Token::Int(I29::new(0).unwrap())
                    }
                }
            } else {
                Token::Word(s)
            }
        });

    let hex = just("#x")
        .ignore_then(
            any()
                .filter(|c: &char| c.is_ascii_hexdigit())
                .repeated()
                .at_least(1)
                .to_slice(),
        )
        .validate(|s: &str, e, emitter| match i64::from_str_radix(s, 16) {
            Ok(v) => match I29::new(v) {
                Some(v) => Token::Int(v),
                None => {
                    emitter.emit(Rich::custom(
                        e.span(),
                        format!("number {s} is too big or small to fit in i29"),
                    ));
                    Token::Int(I29::new(0).unwrap())
                }
            },
            Err(err) => {
                emitter.emit(Rich::custom(
                    e.span(),
                    format!("cannot parse {s} as hex number"),
                ));
                Token::Int(I29::new(0).unwrap())
            }
        });

    let char_name = any()
        .filter(|c: &char| c.is_ascii_alphabetic())
        .repeated()
        .at_least(2)
        .to_slice()
        .validate(|s: &str, e, emitter| match s {
            "space" => ' ',
            "newline" => '\n',
            "tab" => '\t',
            _ => {
                emitter.emit(Rich::custom(
                    e.span(),
                    format!("unknown char name `{s}`, only accept space, newline, tab）"),
                ));
                '?'
            }
        });
    let visible_char = any()
        .filter(|c: &char| ('!'..='~').contains(c))
        .labelled("visible ascii char");
    let chr = just("#\\")
        .ignore_then(char_name.or(visible_char))
        .map(Token::Char);

    let atom = choice((
        just("#nil").to(Token::Nil),
        hex,
        chr,
        just("#t").to(Token::True),
        word,
    ))
    .then_ignore(delim);

    let token = choice((
        just('(').to(Token::LParen),
        just(')').to(Token::RParen),
        atom,
    ))
    .map_with(|t, e| (t, e.span()));

    skip.ignore_then(
        token
            .then_ignore(skip)
            .recover_with(skip_then_retry_until(any().ignored(), end()))
            .repeated()
            .collect(),
    )
}
