//! 執行檔：程式名怎麼從檔名來、哪些檔名要報錯。
//! 規則照 docs/lispc/interop.md「需要 assembler 配合的事」和 docs/lispc/README.md 的決策清單：
//! - 程式名是檔名第一個 `.` 前面那段，不含資料夾：`bad.lisp` 的程式名是 `bad`，每個 label 前面加 `bad.`。
//! - 程式名不符合規則（ASCII 英文字母、數字、`_`，不能用數字開頭）時 compiler 報錯。
//!
//! 檢查檔名的程式在 `main.rs`，不在函式庫的 `lispc::compile` 裡，所以這裡直接跑 `lispc` 執行檔。

use std::path::{Path, PathBuf};
use std::process::{Command, Output};

/// 有全域變數（`.globals`、`.init`）和放不進 `pushi` 的整數（常數池 `.k`），
/// 讓 compiler 產生的每一種 label 都出現。
const SRC: &str = "(define g 100000)\n(define (main) (+ g 1))\n";

/// 每個測試一個空資料夾，放在 Cargo 給測試用的暫存區。
fn fresh_dir(test: &str) -> PathBuf {
    let dir = Path::new(env!("CARGO_TARGET_TMPDIR"))
        .join("lispc-cli")
        .join(test);
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    dir
}

/// 在 `dir` 裡寫一個叫 `rel` 的原始檔（可以帶子資料夾），用 lispc 編到 `dir/out.s`。
fn run_lispc(dir: &Path, rel: &str) -> (Output, PathBuf) {
    let src = dir.join(rel);
    std::fs::create_dir_all(src.parent().unwrap()).unwrap();
    std::fs::write(&src, SRC).unwrap();
    let out = dir.join("out.s");
    let output = Command::new(env!("CARGO_BIN_EXE_lispc"))
        .arg(&src)
        .arg("-o")
        .arg(&out)
        .output()
        .expect("cannot run lispc");
    (output, out)
}

/// 編譯應該成功：回傳輸出的組合語言。
fn compile_ok(test: &str, rel: &str) -> String {
    let dir = fresh_dir(test);
    let (output, out) = run_lispc(&dir, rel);
    assert!(
        output.status.success(),
        "{rel}: lispc failed\n{}",
        String::from_utf8_lossy(&output.stderr)
    );
    std::fs::read_to_string(out).expect("no output file")
}

/// 編譯應該失敗：結束碼不是 0、stderr 有訊息、沒有產生輸出檔。不比訊息的文字。
fn compile_rejected(test: &str, rel: &str) {
    let dir = fresh_dir(test);
    let (output, out) = run_lispc(&dir, rel);
    assert!(
        !output.status.success(),
        "{rel}: lispc should reject this filename, but it succeeded"
    );
    assert!(!output.stderr.is_empty(), "{rel}: no error message");
    assert!(
        !out.exists(),
        "{rel}: output file written despite the error"
    );
}

/// 輸出裡定義的 label（`名字:` 自己一行，emit 的寫法）。
fn labels(asm: &str) -> Vec<&str> {
    asm.lines()
        .filter_map(|l| l.trim().strip_suffix(':'))
        .collect()
}

/// 程式名是 `name`：有 `name.start`，每個 label 都以 `name.` 開頭，組譯得過。
fn assert_program_name(asm: &str, name: &str) {
    let labels = labels(asm);
    assert!(
        labels.contains(&format!("{name}.start").as_str()),
        "no `{name}.start` label\n{asm}"
    );
    for l in &labels {
        assert!(
            l.starts_with(&format!("{name}.")),
            "label `{l}` does not start with `{name}.`\n{asm}"
        );
    }
    asm::assemble(&[("out.s".to_string(), asm.to_string())])
        .unwrap_or_else(|_| panic!("output does not assemble\n{asm}"));
}

// ---- 程式名：檔名去掉 `.lisp` ----

#[test]
fn name_strips_lisp_extension() {
    let asm = compile_ok("name_strips_lisp_extension", "bad.lisp");
    assert_program_name(&asm, "bad");
    assert!(!asm.contains(".lisp"), "`.lisp` left in the output\n{asm}");
}

/// 每一種 compiler 產生的 label 都有前綴：起始、設定初始值的函式、函式、block、全域區、常數池。
/// 名字照 interop.md、codegen.md（2026-12-20 依實作改的那幾條）。
#[test]
fn every_label_kind_has_prefix() {
    let asm = compile_ok("every_label_kind_has_prefix", "bad.lisp");
    let labels = labels(&asm);
    for want in [
        "bad.start",
        "bad.init",
        "bad.init.b0",
        "bad.globals",
        "bad.k0",
    ] {
        assert!(labels.contains(&want), "no `{want}` label\n{asm}");
    }
    // main 是唯一的函式，編號 0：`bad.fn0`，和它開頭的 block `bad.fn0.b0`
    for want in ["bad.fn0", "bad.fn0.b0"] {
        assert!(labels.contains(&want), "no `{want}` label\n{asm}");
    }
}

/// 程式名只看檔名，不看資料夾。
#[test]
fn name_ignores_directory() {
    let asm = compile_ok("name_ignores_directory", "sub/dir/bad.lisp");
    assert_program_name(&asm, "bad");
    assert!(
        !asm.contains("sub") && !asm.contains("dir"),
        "directory leaked\n{asm}"
    );
}

/// label 分大小寫（assembler.md），程式名照檔名的大小寫，不轉換。
#[test]
fn name_keeps_case() {
    let asm = compile_ok("name_keeps_case", "Bad.lisp");
    assert_program_name(&asm, "Bad");
}

/// 數字、`_` 可以用，只要不是第一個字。
#[test]
fn name_with_underscore_and_digit() {
    let asm = compile_ok("name_with_underscore_and_digit", "prog_2.lisp");
    assert_program_name(&asm, "prog_2");
}

/// 程式名是第一個 `.` 前面那段：`a.b.lisp` 是 `a`，`.b` 不進 label。
#[test]
fn name_stops_at_first_dot() {
    let asm = compile_ok("name_stops_at_first_dot", "a.b.lisp");
    assert_program_name(&asm, "a");
    assert!(!asm.contains("a.b."), "`.b` left in the labels\n{asm}");
}

/// `_` 開頭可以：規則只禁止數字開頭。
#[test]
fn name_starting_with_underscore() {
    let asm = compile_ok("name_starting_with_underscore", "_x.lisp");
    assert_program_name(&asm, "_x");
}

// ---- 檔名不符合 label 的規則：報錯 ----

#[test]
fn reject_dash() {
    compile_rejected("reject_dash", "my-prog.lisp");
}

#[test]
fn reject_leading_digit() {
    compile_rejected("reject_leading_digit", "1st.lisp");
}

#[test]
fn reject_only_digit() {
    compile_rejected("reject_only_digit", "0.lisp");
}

#[test]
fn reject_space() {
    compile_rejected("reject_space", "my prog.lisp");
}

/// Lisp 名字常見、但 label 不能用的字元（interop.md 舉的 `?`、`!`）。
#[test]
fn reject_question_mark() {
    compile_rejected("reject_question_mark", "empty?.lisp");
}

#[test]
fn reject_bang() {
    compile_rejected("reject_bang", "set!.lisp");
}

/// 「英文字母」只有 ASCII。
#[test]
fn reject_non_ascii() {
    compile_rejected("reject_non_ascii", "貓.lisp");
}
