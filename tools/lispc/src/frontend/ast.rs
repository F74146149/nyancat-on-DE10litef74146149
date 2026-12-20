use chumsky::span::SimpleSpan;

use crate::I29;

pub type Span = SimpleSpan;
pub type Spanned<T> = (T, Span);

pub type Name<'src> = Spanned<&'src str>;
pub type Body<'src> = Vec<Spanned<Expr<'src>>>;
pub type Binding<'src> = (Name<'src>, Spanned<Expr<'src>>);

#[derive(Debug, Clone, PartialEq)]
pub enum TopLevel<'src> {
    /// (define (f a b) body)
    FunDef {
        name: Name<'src>,
        params: Vec<Name<'src>>,
        body: Body<'src>,
    },
    /// (define x expr)
    GlobalDef {
        name: Name<'src>,
        value: Spanned<Expr<'src>>,
    },
    /// (extern (f a b) label)
    ExternDef {
        name: Name<'src>,
        params: Vec<Name<'src>>,
        label: Spanned<&'src str>,
    },
    /// 解析失敗、已跳過的頂層形式（錯誤恢復用）
    Error,
}

#[derive(Debug, Clone, PartialEq)]
pub enum Expr<'src> {
    Int(I29),
    Nil,
    True,
    Char(char),
    Var(&'src str),
    Set(Name<'src>, Box<Spanned<Expr<'src>>>),
    /// 沒有 else 時是 None，語意上結果是 #nil
    If(
        Box<Spanned<Expr<'src>>>,
        Box<Spanned<Expr<'src>>>,
        Option<Box<Spanned<Expr<'src>>>>,
    ),
    While(Box<Spanned<Expr<'src>>>, Body<'src>),
    And(Vec<Spanned<Expr<'src>>>),
    Or(Vec<Spanned<Expr<'src>>>),
    Begin(Body<'src>),
    Let(Vec<Binding<'src>>, Body<'src>),
    NamedLet(Name<'src>, Vec<Binding<'src>>, Body<'src>),
    /// (let-word (a b) expr body)
    LetWord(Name<'src>, Name<'src>, Box<Spanned<Expr<'src>>>, Body<'src>),
    Lambda(Vec<Name<'src>>, Body<'src>),
    App(Box<Spanned<Expr<'src>>>, Vec<Spanned<Expr<'src>>>),
    /// 解析失敗、已跳過的括號（錯誤恢復用）
    Error,
}
