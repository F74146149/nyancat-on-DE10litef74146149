//! Lisp files in the IDE: the program name a file gets, and turning
//! `lispc::compile`'s errors into something the page can show.
//!
//! The compiler is used as a library, the same way the `lispc` command uses
//! it: `lispc::compile(program_name, source)`. Nothing here decides how Lisp
//! is parsed or compiled.

use std::path::Path;

use ariadne::{Config, IndexType, Label, Report, ReportKind, Source};
use serde_json::{Value, json};

/// The program name `lispc` gives a file: the part of the file name before
/// the first `.`, as the `lispc` command takes it (`Path::file_prefix`).
/// Every label in the output starts with it (`foo.start`, `foo.fn0`), so it
/// has to be a valid label: `[A-Za-z_][A-Za-z0-9_]*`, the check the command
/// makes before it compiles.
pub fn program_name(file: &str) -> Result<String, String> {
    let prefix = Path::new(file)
        .file_prefix()
        .map(|p| p.to_string_lossy().into_owned())
        .unwrap_or_default();
    let valid = !prefix.is_empty()
        && prefix
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '_')
        && !prefix.starts_with(|c: char| c.is_ascii_digit());
    if valid {
        Ok(prefix)
    } else {
        Err(format!(
            "{file}: the file name before the first `.` must start with a letter or `_` \
             and have only letters, digits and `_` (it becomes the program's label prefix)"
        ))
    }
}

/// Line and column (both from 1, the column in characters) of byte `offset`
/// in `src`. Characters, not bytes, so a Chinese comment earlier on the line
/// does not move the column.
pub fn line_col(src: &str, offset: usize) -> (usize, usize) {
    let mut offset = offset.min(src.len());
    while !src.is_char_boundary(offset) {
        offset -= 1;
    }
    let before = &src[..offset];
    let line = before.matches('\n').count() + 1;
    let line_start = before.rfind('\n').map_or(0, |i| i + 1);
    let col = before[line_start..].chars().count() + 1;
    (line, col)
}

/// `lispc::compile` on one file. `Ok` is the assembly text; `Err` is the
/// diagnostics as the page shows them: `{"text","file","line","col"}`, where
/// `text` is the same report the `lispc` command prints, without colors.
pub fn compile(file: &str, src: &str) -> Result<String, Vec<Value>> {
    let name = program_name(file)
        .map_err(|e| vec![json!({ "text": e, "file": file, "line": null, "col": null })])?;
    lispc::compile(&name, src).map_err(|errs| {
        errs.iter()
            .map(|e| {
                let span = e.span().into_range();
                let (line, col) = line_col(src, span.start);
                json!({
                    "text": report(file, src, e.to_string(), e.reason().to_string(), span, e.contexts()
                        .map(|(label, s)| (label.to_string(), s.into_range()))
                        .collect()),
                    "file": file,
                    "line": line,
                    "col": col,
                })
            })
            .collect()
    })
}

/// The ariadne report the `lispc` command prints for one error (see
/// tools/lispc/src/main.rs), as plain text.
fn report(
    file: &str,
    src: &str,
    message: String,
    reason: String,
    span: std::ops::Range<usize>,
    contexts: Vec<(String, std::ops::Range<usize>)>,
) -> String {
    let mut r = Report::build(ReportKind::Error, (file, span.clone()))
        .with_config(
            Config::new()
                .with_index_type(IndexType::Byte)
                .with_color(false),
        )
        .with_message(&message)
        .with_label(Label::new((file, span)).with_message(reason));
    for (label, ctx) in contexts {
        r = r.with_label(
            Label::new((file, ctx)).with_message(format!("while parsing this {label}")),
        );
    }
    let mut out = Vec::new();
    match r.finish().write((file, Source::from(src)), &mut out) {
        Ok(()) => String::from_utf8_lossy(&out).into_owned(),
        Err(_) => message,
    }
}
