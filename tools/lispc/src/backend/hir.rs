mod assignment_conversion;
mod lower;
mod semantic;
pub use assignment_conversion::*;
pub use lower::*;
pub use semantic::*;

use crate::{I29, frontend::ast::Span, id};

id!(LocalId, GlobalId, FuncId, ExternId);

#[derive(Debug, Default)]
pub struct Program<'src> {
    /// 索引 = GlobalId
    pub globals: Vec<GlobalDef<'src>>,
    /// 索引 = FuncId（只有頂層的 define 函式）
    pub funcs: Vec<FuncDef<'src>>,
    /// 索引 = ExternId
    pub externs: Vec<ExternDef<'src>>,
    /// 索引 = LocalId；整個程式共用一張表，每個綁定都有唯一 ID
    pub locals: Vec<LocalInfo<'src>>,
}

#[derive(Debug)]
pub struct GlobalDef<'src> {
    pub name: &'src str,
    pub span: Span,
    pub init: Expr,
}

#[derive(Debug)]
pub struct FuncDef<'src> {
    pub name: &'src str,
    pub span: Span,
    pub params: Vec<LocalId>,
    pub body: Expr,
}

#[derive(Debug)]
pub struct ExternDef<'src> {
    pub name: &'src str,
    pub span: Span,
    pub arity: usize,
    pub label: &'src str,
}

#[derive(Debug)]
pub struct LocalInfo<'src> {
    /// 原始名字，只給錯誤訊息和除錯輸出用
    pub name: &'src str,
    pub span: Span,
    /// 有沒有被某個內層 lambda 捕獲（之後決定要不要 box 起來）
    pub captured: bool,
    /// 是不是named let
    pub is_named_let: bool,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Expr {
    pub kind: ExprKind,
    pub span: Span,
}

#[derive(Debug, Clone, PartialEq)]
pub enum ExprKind {
    Int(I29),
    Nil,
    True,
    Char(char),

    // 解析後的變數參照：四種名字各一個節點
    Local(LocalId),
    Global(GlobalId),
    Func(FuncId),
    Extern(ExternId),

    SetLocal(LocalId, Box<Expr>),
    SetGlobal(GlobalId, Box<Expr>),

    /// else 一定存在（沒寫的話補 Nil）
    If(Box<Expr>, Box<Expr>, Box<Expr>),
    While(Box<Expr>, Box<Expr>),
    /// begin 和多個 expr 的 body 都變成 Seq
    Seq(Vec<Expr>),
    Let(Vec<(LocalId, Expr)>, Box<Expr>),
    /// named let 拆成：letrec 一個 lambda，再呼叫它
    LetRec(LocalId, Box<Lambda>, Box<Expr>),
    LetWord(LocalId, LocalId, Box<Expr>, Box<Expr>),
    Lambda(Box<Lambda>),
    Call(Box<Expr>, Vec<Expr>),

    PrimOp(PrimOpKind, Vec<Expr>),

    // For assignment conversion
    BoxNew(Box<Expr>),
    BoxGet(LocalId),
    BoxSet(LocalId, Box<Expr>),

    Error,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Lambda {
    pub params: Vec<LocalId>,
    /// 這個 lambda 用到、但定義在它外面的 local
    pub captures: Vec<LocalId>,
    pub body: Expr,
}

/// 內建運算。照 docs/lispc/codegen.md「每種寫法對應的指令」的表抄的，
/// 一個寫法一個成員；註解是原始碼的寫法和產生的指令。
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum PrimOpKind {
    // ---- 算術和比較 ----
    /// `(+ a b)`：`fxadd`
    Add,
    /// `(- a b)`：`fxsub`
    Sub,
    /// `(- a)`：`fxneg`
    Neg,
    /// `(* a b)`：`fxmul`（`[opt]`）
    Mul,
    /// `(/ a b)`：`fxdiv`（`[opt]`）
    Div,
    /// `(mod a b)`：`fxmod`（`[opt]`）
    Mod,
    /// `(= a b)`：`fxeq`
    NumEq,
    /// `(< a b)`：`fxlt`
    Lt,
    /// `(<= a b)`：`fxle`
    Le,
    /// `(> a b)`：`fxgt`
    Gt,
    /// `(>= a b)`：`fxge`
    Ge,
    /// `(eq? a b)`：`eq`
    Eq,
    /// `(not a)`：`pushnil`、`eq`
    Not,
    /// `(null? a)`：`pushnil`、`eq`
    IsNull,
    /// `(logand a b)`：`rand`
    LogAnd,
    /// `(logior a b)`：`ror`
    LogIor,
    /// `(logxor a b)`：`rxor`
    LogXor,
    /// `(shl a n)`：`fixraw`、`rshl`
    Shl,
    /// `(shr a n)`：`fixraw`、`rsar`、`settag fixnum`
    Shr,

    // ---- cons 和 vector ----
    /// `(cons a b)`：`cons`
    Cons,
    /// `(car p)`：`car`
    Car,
    /// `(cdr p)`：`cdr`
    Cdr,
    /// `(set-car! p v)`：`rplaca`
    SetCar,
    /// `(set-cdr! p v)`：`rplacd`
    SetCdr,
    /// `(pair? x)`：`tagp cons`
    IsPair,
    /// `(fixnum? x)`：`tagp fixnum`
    IsFixnum,
    /// `(char? x)`：`tagp char`
    IsChar,
    /// `(procedure? x)`：`tagp closure`
    IsProcedure,
    /// `(make-vector n x)`：之後由一個 pass 改寫成填值的迴圈
    MakeVector,
    /// `(vector-ref v i)`：`objref`
    VectorRef,
    /// `(vector-set! v i x)`：`objset`
    VectorSet,
    /// `(vector-length v)`：`objlen`
    VectorLength,
    /// `(char->integer c)`：`settag fixnum`
    CharToInteger,
    /// `(integer->char n)`：`settag char`
    IntegerToChar,

    // ---- 直接讀寫記憶體 ----
    /// `(mem-ref addr)`：`fixraw`、`load_32`、`rawfix`
    MemRef,
    /// `(mem-set! addr v)`：`store_32`，留下 `#nil`
    MemSet,
    /// `(mem-set2! addr hi lo)`：合成一個字再 `store_32`，留下 `#nil`
    MemSet2,
    /// `(mem-hi addr)`：讀一個字，留下高 16 位元
    MemHi,
    /// `(mem-lo addr)`：讀一個字，留下低 16 位元
    MemLo,
}

impl PrimOpKind {
    pub fn from_name(name: &str, argc: usize) -> Result<Option<Self>, String> {
        match name {
            "-" => {
                if argc == 1 {
                    Ok(Some(Self::Neg))
                } else if argc == 2 {
                    Ok(Some(Self::Sub))
                } else {
                    Err(format!("expected 1 or 2 argument(s) but found {argc}"))
                }
            }
            "+" | "*" => {
                if argc < 2 {
                    Err(format!("expected 2 or more arguments but found {argc}"))
                } else {
                    Ok(Some(if name == "+" { Self::Add } else { Self::Mul }))
                }
            }

            "make-vector" => {
                if !(1..=2).contains(&argc) {
                    Err(format!("expected 1 or 2 arguments but found {argc}"))
                } else {
                    Ok(Some(Self::MakeVector))
                }
            }
            _ => match Self::by_name(name) {
                None => Ok(None),
                Some(kind) => {
                    if argc != kind.arity() {
                        Err(format!(
                            "expected {} argument(s) but found {argc}",
                            kind.arity()
                        ))
                    } else {
                        Ok(Some(kind))
                    }
                }
            },
        }
    }

    /// 這個名字是不是內建運算。只看名字，不看參數個數：
    /// `by_name` 查得到的，加上 `from_name` 自己處理的 `+`、`-`、`*`、`make-vector`。
    pub fn is_builtin_name(name: &str) -> bool {
        matches!(name, "+" | "-" | "*" | "make-vector") || Self::by_name(name).is_some()
    }

    /// 名字對到哪個運算，照 docs/lispc/codegen.md 的表抄的。只查名字，不檢查參數個數。
    /// `+`、`-`、`*`、`make-vector` 不在這裡：它們的參數個數不固定
    /// （例如 `-` 要看個數才知道是 `Neg` 還是 `Sub`），由 `from_name` 自己處理。
    pub fn by_name(name: &str) -> Option<Self> {
        use PrimOpKind as PK;
        Some(match name {
            // ---- 算術和比較 ----
            "/" => PK::Div,
            "mod" => PK::Mod,
            "=" => PK::NumEq,
            "<" => PK::Lt,
            "<=" => PK::Le,
            ">" => PK::Gt,
            ">=" => PK::Ge,
            "eq?" => PK::Eq,
            "not" => PK::Not,
            "null?" => PK::IsNull,
            "logand" => PK::LogAnd,
            "logior" => PK::LogIor,
            "logxor" => PK::LogXor,
            "shl" => PK::Shl,
            "shr" => PK::Shr,

            // ---- cons 和 vector ----
            "cons" => PK::Cons,
            "car" => PK::Car,
            "cdr" => PK::Cdr,
            "set-car!" => PK::SetCar,
            "set-cdr!" => PK::SetCdr,
            "pair?" => PK::IsPair,
            "fixnum?" => PK::IsFixnum,
            "char?" => PK::IsChar,
            "procedure?" => PK::IsProcedure,
            "vector-ref" => PK::VectorRef,
            "vector-set!" => PK::VectorSet,
            "vector-length" => PK::VectorLength,
            "char->integer" => PK::CharToInteger,
            "integer->char" => PK::IntegerToChar,

            // ---- 直接讀寫記憶體 ----
            "mem-ref" => PK::MemRef,
            "mem-set!" => PK::MemSet,
            "mem-set2!" => PK::MemSet2,
            "mem-hi" => PK::MemHi,
            "mem-lo" => PK::MemLo,

            _ => return None,
        })
    }

    /// HIR 節點固定有幾個運算元。原始碼可以寫幾個參數不看這裡：
    /// `(+ a b c)` 進 HIR 前拆成兩個 `Add`，`(make-vector n)` 補上 `#nil`。
    pub fn arity(self) -> usize {
        use PrimOpKind as PK;
        match self {
            PK::Neg
            | PK::Not
            | PK::IsNull
            | PK::Car
            | PK::Cdr
            | PK::IsPair
            | PK::IsFixnum
            | PK::IsChar
            | PK::IsProcedure
            | PK::VectorLength
            | PK::CharToInteger
            | PK::IntegerToChar
            | PK::MemRef
            | PK::MemHi
            | PK::MemLo => 1,

            PK::Add
            | PK::Sub
            | PK::Mul
            | PK::Div
            | PK::Mod
            | PK::NumEq
            | PK::Lt
            | PK::Le
            | PK::Gt
            | PK::Ge
            | PK::Eq
            | PK::LogAnd
            | PK::LogIor
            | PK::LogXor
            | PK::Shl
            | PK::Shr
            | PK::Cons
            | PK::SetCar
            | PK::SetCdr
            | PK::MakeVector
            | PK::VectorRef
            | PK::MemSet => 2,

            PK::VectorSet | PK::MemSet2 => 3,
        }
    }
}

pub fn for_each_child<'a>(expr: &'a Expr, mut f: impl FnMut(&'a Expr)) {
    match &expr.kind {
        ExprKind::Int(_)
        | ExprKind::Nil
        | ExprKind::True
        | ExprKind::Char(_)
        | ExprKind::Local(_)
        | ExprKind::Global(_)
        | ExprKind::Func(_)
        | ExprKind::Extern(_)
        | ExprKind::Error => {}

        ExprKind::SetLocal(_, value) | ExprKind::SetGlobal(_, value) => f(value),

        ExprKind::If(cond, then, else_) => {
            f(cond);
            f(then);
            f(else_);
        }
        ExprKind::While(cond, body) => {
            f(cond);
            f(body);
        }
        ExprKind::Seq(exprs) => {
            for e in exprs {
                f(e);
            }
        }
        ExprKind::Let(bindings, body) => {
            for (_, init) in bindings {
                f(init);
            }
            f(body);
        }
        ExprKind::LetRec(_, lambda, body) => {
            f(&lambda.body);
            f(body);
        }
        ExprKind::LetWord(_, _, value, body) => {
            f(value);
            f(body);
        }
        ExprKind::Lambda(lambda) => f(&lambda.body),
        ExprKind::Call(callee, args) => {
            f(callee);
            for arg in args {
                f(arg);
            }
        }
        ExprKind::PrimOp(_, args) => {
            for arg in args {
                f(arg);
            }
        }
        ExprKind::BoxNew(expr) => f(expr),
        ExprKind::BoxGet(expr) => {}
        ExprKind::BoxSet(_, value) => f(value),
    }
}

pub fn for_each_child_mut<'a>(expr: &'a mut Expr, mut f: impl FnMut(&'a mut Expr)) {
    match &mut expr.kind {
        ExprKind::Int(_)
        | ExprKind::Nil
        | ExprKind::True
        | ExprKind::Char(_)
        | ExprKind::Local(_)
        | ExprKind::Global(_)
        | ExprKind::Func(_)
        | ExprKind::Extern(_)
        | ExprKind::Error => {}

        ExprKind::SetLocal(_, value) | ExprKind::SetGlobal(_, value) => f(value),

        ExprKind::If(cond, then, else_) => {
            f(cond);
            f(then);
            f(else_);
        }
        ExprKind::While(cond, body) => {
            f(cond);
            f(body);
        }
        ExprKind::Seq(exprs) => {
            for e in exprs {
                f(e);
            }
        }
        ExprKind::Let(bindings, body) => {
            for (_, init) in bindings {
                f(init);
            }
            f(body);
        }
        ExprKind::LetRec(_, lambda, body) => {
            f(&mut lambda.body);
            f(body);
        }
        ExprKind::LetWord(_, _, value, body) => {
            f(value);
            f(body);
        }
        ExprKind::Lambda(lambda) => f(&mut lambda.body),
        ExprKind::Call(callee, args) => {
            f(callee);
            for arg in args {
                f(arg);
            }
        }
        ExprKind::PrimOp(_, args) => {
            for arg in args {
                f(arg);
            }
        }
        ExprKind::BoxNew(expr) => f(expr),
        ExprKind::BoxGet(expr) => {}
        ExprKind::BoxSet(_, value) => f(value),
    }
}
