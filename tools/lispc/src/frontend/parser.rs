use super::ast::Spanned;
use super::lexer::{Token, is_name_char};
use crate::frontend::ast::{Expr, Span, TopLevel};
use chumsky::{input::ValueInput, prelude::*};

type Err<'tokens, 'src> = extra::Err<Rich<'tokens, Token<'src>, Span>>;

pub const RESERVED: &[&str] = &[
    "define", "extern", "set!", "if", "while", "and", "or", "begin", "let", "let-word", "lambda",
];

fn is_name(s: &str) -> bool {
    s.chars().all(is_name_char) && !RESERVED.contains(&s)
}

fn is_label(s: &str) -> bool {
    let mut cs = s.chars();
    cs.next()
        .is_some_and(|c| c.is_ascii_alphabetic() || c == '_')
        && cs.all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '.')
}

pub fn parser<'tokens, 'src: 'tokens, I>()
-> impl Parser<'tokens, I, Vec<Spanned<TopLevel<'src>>>, Err<'tokens, 'src>>
where
    I: ValueInput<'tokens, Token = Token<'src>, Span = Span>,
{
    let lp = just(Token::LParen);
    let rp = just(Token::RParen);
    let kw = |k: &'static str| just(Token::Word(k));

    let name = select! { Token::Word(s) if is_name(s) => s }
        .map_with(|s, e| (s, e.span()))
        .labelled("name");
    let label = select! { Token::Word(s) if is_label(s) => s }
        .map_with(|s, e| (s, e.span()))
        .labelled("label");

    let signature = lp
        .ignore_then(name)
        .then(name.repeated().collect::<Vec<_>>())
        .then_ignore(rp);

    let expr = recursive(|expr| {
        let body = expr.clone().repeated().at_least(1).collect::<Vec<_>>();
        let boxed = expr.clone().map(Box::new);

        let literal = select! {
            Token::Int(n) => Expr::Int(n),
            Token::Nil => Expr::Nil,
            Token::True => Expr::True,
            Token::Char(c) => Expr::Char(c),
        };
        let var = name.map(|(s, _)| Expr::Var(s));

        let set = kw("set!")
            .ignore_then(name)
            .then(boxed.clone())
            .map(|(n, v)| Expr::Set(n, v));

        let if_ = kw("if")
            .ignore_then(boxed.clone())
            .then(boxed.clone())
            .then(boxed.clone().or_not())
            .map(|((c, t), e)| Expr::If(c, t, e));

        let while_ = kw("while")
            .ignore_then(boxed.clone())
            .then(body.clone())
            .map(|(c, b)| Expr::While(c, b));

        let two_or_more = expr.clone().repeated().at_least(2).collect::<Vec<_>>();
        let and = kw("and").ignore_then(two_or_more.clone()).map(Expr::And);
        let or = kw("or").ignore_then(two_or_more).map(Expr::Or);

        let begin = kw("begin").ignore_then(body.clone()).map(Expr::Begin);

        let binding = name.then(expr.clone()).delimited_by(lp, rp);
        let bindings = binding.repeated().collect::<Vec<_>>().delimited_by(lp, rp);

        let let_ = kw("let")
            .ignore_then(bindings.clone())
            .then(body.clone())
            .map(|(bs, b)| Expr::Let(bs, b));

        let named_let = kw("let")
            .ignore_then(name)
            .then(bindings)
            .then(body.clone())
            .map(|((n, bs), b)| Expr::NamedLet(n, bs, b));

        let let_word = kw("let-word")
            .ignore_then(name.then(name).delimited_by(lp, rp))
            .then(boxed.clone())
            .then(body.clone())
            .map(|(((a, b), v), body)| Expr::LetWord(a, b, v, body));

        let lambda = kw("lambda")
            .ignore_then(name.repeated().collect().delimited_by(lp, rp))
            .then(body)
            .map(|(ps, b)| Expr::Lambda(ps, b));

        let app = boxed
            .then(expr.clone().repeated().collect())
            .map(|(f, args)| Expr::App(f, args));

        let compound = choice((
            set, if_, while_, and, or, begin, let_, named_let, let_word, lambda, app,
        ))
        .delimited_by(lp, rp)
        .recover_with(via_parser(nested_delimiters(
            Token::LParen,
            Token::RParen,
            [],
            |_| Expr::Error,
        )));

        choice((literal, var, compound))
            .map_with(|e, x| (e, x.span()))
            .labelled("experssion")
            .boxed()
    });

    let body = expr.clone().repeated().at_least(1).collect::<Vec<_>>();

    let fun_def = kw("define")
        .ignore_then(signature)
        .then(body)
        .map(|((name, params), body)| TopLevel::FunDef { name, params, body });

    let global_def = kw("define")
        .ignore_then(name)
        .then(expr)
        .map(|(name, value)| TopLevel::GlobalDef { name, value });

    let extern_def =
        kw("extern")
            .ignore_then(signature)
            .then(label)
            .map(|((name, params), label)| TopLevel::ExternDef {
                name,
                params,
                label,
            });

    choice((fun_def, global_def, extern_def))
        .delimited_by(lp, rp)
        .recover_with(via_parser(nested_delimiters(
            Token::LParen,
            Token::RParen,
            [],
            |_| TopLevel::Error,
        )))
        .map_with(|t, e| (t, e.span()))
        .labelled("top-level definition")
        .repeated()
        .collect()
}
