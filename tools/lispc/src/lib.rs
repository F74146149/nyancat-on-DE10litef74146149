use std::{fmt::Display, num::ParseIntError};

pub mod backend;
pub mod codegen;
pub mod frontend;

use backend::Diag;
use chumsky::error::Rich;

#[derive(Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Debug)]
#[repr(transparent)]
pub struct I29(i32);

impl I29 {
    pub const BITS: u32 = 29;
    pub const MIN: i64 = -(1 << 28);
    pub const MAX: i64 = (1 << 28) - 1;

    pub const fn new(n: i64) -> Option<Self> {
        if n >= Self::MIN && n <= Self::MAX {
            Some(Self(n as i32))
        } else {
            None
        }
    }

    pub const fn wrapping_new(n: i32) -> Self {
        Self((n << 3) >> 3)
    }

    pub const fn get(self) -> i32 {
        self.0
    }

    pub const fn checked_add(self, rhs: Self) -> Option<Self> {
        Self::new((self.0 + rhs.0) as i64)
    }

    pub const fn wrapping_add(self, rhs: Self) -> Self {
        Self::wrapping_new(self.0.wrapping_add(rhs.0))
    }

    pub fn checked_mul(self, rhs: Self) -> Option<Self> {
        self.0.checked_mul(rhs.0).and_then(|v| Self::new(v as i64))
    }

    pub fn parse(src: impl AsRef<str>) -> Result<I29, String> {
        let src = src.as_ref();
        let number = src.parse().map_err(|e: ParseIntError| e.to_string())?;
        match Self::new(number) {
            Some(v) => Ok(v),
            None => Err(String::from(
                "number too large or too small to fit in 29 bits",
            )),
        }
    }
}

impl Display for I29 {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}", self.0)
    }
}

pub fn compile(filename: &str, src: &str) -> Result<String, Vec<Diag>> {
    let (ast, errs) = frontend::parse(src);
    if !errs.is_empty() {
        return Err(errs);
    }
    let ast = ast.unwrap_or(vec![]);
    let tops: Vec<_> = ast.into_iter().map(|(t, _)| t).collect();
    let (hir, diags) = backend::lower_to_hir(&tops);
    if !diags.is_empty() {
        return Err(diags);
    }
    let mir = backend::lower_to_mir(hir);
    let Some(entry) = mir.funcs.iter().position(|f| f.name == "main") else {
        return Err(vec![Rich::custom(
            chumsky::span::SimpleSpan::from(0..0),
            format!("there is no `main` function defined in {}", filename),
        )]);
    };

    let lir = backend::lower_to_lir(mir).map_err(|e| vec![e])?;
    Ok(codegen::emit(filename, &lir, entry))
}

