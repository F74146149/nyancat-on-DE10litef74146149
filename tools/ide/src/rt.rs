//! The Lisp runtime the blocks can call: the files in `tools/lispc/rt/`,
//! found when the IDE is built (build.rs).
//!
//! A function is listed when its file has a line
//! `;! (extern (name a b ...) rt.label)` and defines `rt.label:` (see
//! tools/lispc/rt/README.md). The line is the `extern` a Lisp program
//! writes, so the blocks copy it as it is.

use serde_json::{Value, json};

mod files {
    include!(concat!(env!("OUT_DIR"), "/rt_files.rs"));
}

/// Every runtime file as `(name, text)`; `name` is `rt/<file>.asm`.
pub fn files() -> &'static [(&'static str, &'static str)] {
    files::FILES
}

/// One runtime function.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Func {
    /// The Lisp name in the `extern`, e.g. `make-vector`.
    pub name: String,
    /// Its parameter names.
    pub params: Vec<String>,
    /// The assembly label, e.g. `rt.make_vector`.
    pub label: String,
    /// The file it is in, e.g. `rt/make_vector.asm`.
    pub file: String,
    /// The `extern` line, e.g. `(extern (make-vector n x) rt.make_vector)`.
    pub decl: String,
}

/// The functions in all runtime files, in file order.
pub fn funcs() -> Vec<Func> {
    files()
        .iter()
        .flat_map(|(file, text)| funcs_in(file, text))
        .collect()
}

/// The functions declared in one file. A `;!` line that is not an `extern`
/// of an `rt.` label the file defines is skipped.
pub fn funcs_in(file: &str, text: &str) -> Vec<Func> {
    text.lines()
        .filter_map(|line| line.trim_start().strip_prefix(";!"))
        .filter_map(|decl| parse_decl(decl.trim()))
        .filter(|(_, _, label)| defines(text, label))
        .map(|(name, params, label)| Func {
            decl: format!(
                "(extern ({}) {label})",
                [name.as_str()]
                    .into_iter()
                    .chain(params.iter().map(String::as_str))
                    .collect::<Vec<_>>()
                    .join(" ")
            ),
            name,
            params,
            label,
            file: file.to_string(),
        })
        .collect()
}

/// `(extern (name a b) rt.label)` → `(name, [a, b], rt.label)`.
fn parse_decl(decl: &str) -> Option<(String, Vec<String>, String)> {
    let inner = decl.strip_prefix("(extern")?.strip_suffix(')')?.trim();
    let inner = inner.strip_prefix('(')?;
    let (sig, label) = inner.split_once(')')?;
    let label = label.trim();
    let mut words = sig.split_whitespace().map(str::to_string);
    let name = words.next()?;
    let params: Vec<String> = words.collect();
    let ok_label = label.strip_prefix("rt.").is_some_and(|rest| {
        !rest.is_empty() && rest.chars().all(|c| c.is_ascii_alphanumeric() || c == '_')
    });
    ok_label.then(|| (name, params, label.to_string()))
}

/// Whether `text` has a line starting with `label:`.
fn defines(text: &str, label: &str) -> bool {
    text.lines().any(|l| {
        l.trim_start()
            .strip_prefix(label)
            .is_some_and(|rest| rest.starts_with(':'))
    })
}

/// The `runtime` answer: `{"files":[{"name","text"}],"funcs":[{"name","params","label","file","decl"}]}`.
pub fn answer() -> Value {
    let files: Vec<Value> = files()
        .iter()
        .map(|(name, text)| json!({ "name": name, "text": text }))
        .collect();
    let funcs: Vec<Value> = funcs()
        .into_iter()
        .map(|f| json!({ "name": f.name, "params": f.params, "label": f.label, "file": f.file, "decl": f.decl }))
        .collect();
    json!({ "files": files, "funcs": funcs })
}
