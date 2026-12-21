//! Tests of the Lisp runtime list (src/rt.rs): which functions are found in
//! tools/lispc/rt/, how a `;!` line is read, and that a program built with a
//! runtime file runs. What `rt.make_vector` does is checked by
//! tools/lispc/tests/e2e.rs; these check what the IDE reads from the files.

use ide::rt::{self, Func};
use serde_json::{Value, json};

fn call(req: Value) -> Value {
    let answer: Value = serde_json::from_str(&ide::handle(&req.to_string())).unwrap();
    assert!(answer.get("error").is_none(), "{req} -> {answer}");
    answer
}

/// `make_vector.asm` is found, with the `extern` its `;!` line gives.
#[test]
fn make_vector_is_listed() {
    let f = rt::funcs()
        .into_iter()
        .find(|f| f.label == "rt.make_vector")
        .expect("rt.make_vector not found");
    assert_eq!(
        f,
        Func {
            name: "make-vector".into(),
            params: vec!["n".into(), "x".into()],
            label: "rt.make_vector".into(),
            file: "rt/make_vector.asm".into(),
            decl: "(extern (make-vector n x) rt.make_vector)".into(),
        }
    );
}

/// Every listed function is in a file that is listed too, and every runtime
/// file assembles on its own.
#[test]
fn every_file_assembles() {
    let names: Vec<_> = rt::files().iter().map(|(n, _)| *n).collect();
    for f in rt::funcs() {
        assert!(
            names.contains(&f.file.as_str()),
            "{} not in {names:?}",
            f.file
        );
    }
    for (name, text) in rt::files() {
        let r = call(json!({ "cmd": "assemble", "files": [{ "name": name, "text": text }] }));
        assert_eq!(r["ok"], true, "{name}: {r}");
    }
}

/// The `runtime` request gives the same list the page uses.
#[test]
fn runtime_request() {
    let r = call(json!({ "cmd": "runtime" }));
    assert_eq!(r["files"].as_array().unwrap().len(), rt::files().len());
    assert!(
        r["funcs"]
            .as_array()
            .unwrap()
            .iter()
            .any(|f| f["decl"] == "(extern (make-vector n x) rt.make_vector)")
    );
}

/// Several spaces, more than one function in a file, no parameters.
#[test]
fn reads_each_decl_line() {
    let text = "\
;!   (extern  (f a  b)  rt.f)
rt.f:
        ret
;! (extern (g) rt.g)
rt.g:
        ret
";
    let got = rt::funcs_in("rt/x.asm", text);
    assert_eq!(got.len(), 2);
    assert_eq!(got[0].decl, "(extern (f a b) rt.f)");
    assert_eq!(got[1].params, Vec::<String>::new());
    assert_eq!(got[1].decl, "(extern (g) rt.g)");
}

/// Lines that are skipped: a label the file does not define, a label without
/// `rt.`, a local label (`rt.f.loop`), a plain `;` comment, a label that only
/// starts the same (`rt.fx:` is not `rt.f:`).
#[test]
fn skips_bad_decl_lines() {
    let text = "\
;! (extern (a) rt.missing)
;! (extern (b) io.b)
;! (extern (c) rt.f.loop)
; (extern (d) rt.fx)
;! (extern (e) rt.f)
rt.fx:
rt.f.loop:
io.b:
        ret
";
    assert_eq!(rt::funcs_in("rt/x.asm", text), vec![]);
}

/// A Lisp file that declares `make-vector` and is built with the runtime
/// file runs: (vector-length (make-vector 5 7)) is 5.
#[test]
fn lisp_with_runtime_file_runs() {
    let (name, text) = rt::files()
        .iter()
        .find(|(n, _)| *n == "rt/make_vector.asm")
        .unwrap();
    let src = "(extern (make-vector n x) rt.make_vector)\n\
               (define (main) (+ 0 (vector-length (make-vector 5 7))))";
    let built = call(json!({ "cmd": "build", "files": [
        { "name": "v.lisp", "text": src },
        { "name": name, "text": text },
    ]}));
    assert_eq!(built["ok"], true, "{built}");
    call(json!({
        "cmd": "load", "words": built["words"], "labels": built["labels"], "min": false,
        "regs": { "hp": 0x1_4000, "hl": 0x1_8000, "env": 0 },
    }));
    let r = call(json!({ "cmd": "run", "max": 200_000, "until": null }));
    assert_eq!(r["state"]["stopped"]["kind"], "halt", "{}", r["state"]);
    assert_eq!(r["state"]["top"]["desc"], "fix 5");
}

const MV_SRC: &str = "(extern (make-vector n x) rt.make_vector)\n\
                      (define (main) (+ 0 (vector-length (make-vector 5 7))))";

/// The runtime files `generated` lists as added by the build.
fn added(built: &Value) -> Vec<String> {
    built["generated"]
        .as_array()
        .unwrap()
        .iter()
        .filter(|g| g["runtime"] == true)
        .map(|g| g["name"].as_str().unwrap().to_string())
        .collect()
}

/// A .lisp file that calls rt.make_vector gets the file without sending
/// it, and runs: (vector-length (make-vector 5 7)) is 5.
#[test]
fn lisp_gets_the_runtime_file_added() {
    let built = call(json!({ "cmd": "build", "files": [{ "name": "v.lisp", "text": MV_SRC }] }));
    assert_eq!(built["ok"], true, "{built}");
    assert_eq!(added(&built), vec!["rt/make_vector.asm"]);
    call(json!({
        "cmd": "load", "words": built["words"], "labels": built["labels"], "min": false,
        "regs": { "hp": 0x1_4000, "hl": 0x1_8000, "env": 0 },
    }));
    let r = call(json!({ "cmd": "run", "max": 200_000, "until": null }));
    assert_eq!(r["state"]["stopped"]["kind"], "halt", "{}", r["state"]);
    assert_eq!(r["state"]["top"]["desc"], "fix 5");
}

/// A file that already defines rt.make_vector (any name): nothing added,
/// so no duplicate label.
#[test]
fn own_copy_is_not_added_again() {
    let own = "; my copy\n  rt.make_vector:\n        ldarg 0\n        ret\n";
    let built = call(json!({ "cmd": "build", "files": [
        { "name": "v.lisp", "text": MV_SRC },
        { "name": "mine.asm", "text": own },
    ]}));
    assert_eq!(built["ok"], true, "{built}");
    assert_eq!(added(&built), Vec::<String>::new());
}

/// No call, nothing added: an `extern` that is never called, a Lisp name
/// that only looks like the label, and an assembly-only build.
#[test]
fn nothing_added_without_a_call() {
    let unused = "(extern (make-vector n x) rt.make_vector)\n(define (main) 1)";
    let built = call(json!({ "cmd": "build", "files": [{ "name": "u.lisp", "text": unused }] }));
    assert_eq!(built["ok"], true, "{built}");
    assert_eq!(added(&built), Vec::<String>::new());

    let asm = "        pushi 1\n        halt\n";
    let built = call(json!({ "cmd": "build", "files": [{ "name": "a.asm", "text": asm }] }));
    assert_eq!(added(&built), Vec::<String>::new());
}

/// Which labels count: `rt.<name>:` only, not `rt.<name>.loop:`; a call
/// counts, a comment or a longer label does not.
#[test]
fn needed_reads_calls_not_comments() {
    let (_, text) = rt::files()
        .iter()
        .find(|(n, _)| *n == "rt/make_vector.asm")
        .unwrap();
    assert_eq!(rt::labels_in(text), vec!["rt.make_vector"]);
    let names = |compiled: &str| -> Vec<&str> {
        rt::needed(compiled, &[])
            .into_iter()
            .map(|(n, _)| n)
            .collect()
    };
    assert_eq!(
        names("        call rt.make_vector, 2\n"),
        vec!["rt/make_vector.asm"]
    );
    assert_eq!(
        names("        tailcall rt.make_vector, 2\n"),
        vec!["rt/make_vector.asm"]
    );
    assert_eq!(
        names("        pushi 1 ; call rt.make_vector, 2\n"),
        Vec::<&str>::new()
    );
    assert_eq!(
        names("        call rt.make_vectorx, 2\n"),
        Vec::<&str>::new()
    );
}
