//! Tests of Lisp in the IDE: the `build` request (lispc, then the assembler)
//! and loading a Lisp program with the registers the OS would set.
//! What the compiler outputs is lispc's, checked by tools/lispc/tests; these
//! check what the IDE adds around it: the program name, where errors point,
//! the build order, the register presets, and that the examples run.

use serde_json::{Value, json};

fn call(req: Value) -> Value {
    let answer: Value = serde_json::from_str(&ide::handle(&req.to_string())).unwrap();
    assert!(answer.get("error").is_none(), "{req} -> {answer}");
    answer
}

fn build(files: Value) -> Value {
    call(json!({ "cmd": "build", "files": files }))
}

/// The registers a Lisp program needs without an OS (docs/os.md 3a), with
/// a heap in main memory when `heap` is set; the page sends the same.
fn lisp_regs(heap: bool) -> Value {
    if heap {
        json!({ "hp": 0x1_4000, "hl": 0x1_8000, "env": 0 })
    } else {
        json!({ "hp": 0, "hl": 0, "env": 0 })
    }
}

fn load(built: &Value, regs: Value) -> Value {
    assert_eq!(built["ok"], true, "{built}");
    call(json!({
        "cmd": "load", "words": built["words"], "labels": built["labels"], "min": false, "regs": regs,
    }))
}

fn run(max: u64) -> Value {
    call(json!({ "cmd": "run", "max": max, "until": null }))
}

/// Builds and runs one Lisp file until it stops; the final state.
fn run_lisp(name: &str, text: &str, heap: bool) -> Value {
    let built = build(json!([{ "name": name, "text": text }]));
    load(&built, lisp_regs(heap));
    let r = run(200_000);
    assert_eq!(r["pause"], "stopped", "did not stop: {}", r["state"]["pc"]);
    r["state"].clone()
}

const SUM: &str = include_str!("../web/examples/sum.lisp");
const LISTS: &str = include_str!("../web/examples/lists.lisp");
const BOARD: &str = include_str!("../web/examples/board.lisp");
const STRIPES: &str = include_str!("../web/examples/stripes.lisp");

/// sum.lisp halts in `sum.start` with main's value, 55, on top of stack.
#[test]
fn sum_example_returns_55() {
    let st = run_lisp("sum.lisp", SUM, false);
    assert_eq!(st["stopped"]["kind"], "halt");
    assert_eq!(st["status"]["in_trap"], false);
    assert_eq!(st["top"]["desc"], "fix 55");
}

/// The build answer has the compiler's output, and its labels start with
/// the program name the file gives (`sum.start`).
#[test]
fn build_returns_generated_asm_and_labels() {
    let built = build(json!([{ "name": "sum.lisp", "text": SUM }]));
    assert_eq!(built["ok"], true, "{built}");
    assert_eq!(built["lisp"], true);
    let generated = &built["generated"][0];
    assert_eq!(generated["file"], "sum.lisp");
    assert_eq!(generated["name"], "sum.lisp.s");
    assert!(generated["asm"].as_str().unwrap().contains("sum.start:"));
    assert!(built["labels"]["sum.start"].is_u64());
}

/// lists.lisp allocates with `cons`: with the heap set it returns 55, and
/// with HP = HL = 0 it traps (HEAP_FULL) and halts in the trap table.
#[test]
fn lists_example_needs_the_heap() {
    let st = run_lisp("lists.lisp", LISTS, true);
    assert_eq!(st["status"]["in_trap"], false);
    assert_eq!(st["top"]["desc"], "fix 55");

    let st = run_lisp("lists.lisp", LISTS, false);
    assert_eq!(st["stopped"]["kind"], "halt");
    assert_eq!(st["status"]["in_trap"], true);
    assert_eq!(st["cause_name"], "heap_full");
}

/// `regs` on `load` sets the registers before the first step.
#[test]
fn load_sets_regs() {
    let built = build(json!([{ "name": "sum.lisp", "text": SUM }]));
    let loaded = load(&built, lisp_regs(true));
    let regs = loaded["state"]["regs"].as_array().unwrap();
    let reg = |name: &str| regs.iter().find(|r| r["name"] == name).unwrap()["value"].clone();
    assert_eq!(reg("hp"), 0x1_4000);
    assert_eq!(reg("hl"), 0x1_8000);
    assert_eq!(reg("env"), 0);
    // Not given: left unset, as after reset.
    assert_eq!(reg("gb"), Value::Null);
}

/// A register name that is not a system register is an error.
#[test]
fn load_rejects_unknown_reg() {
    let built = build(json!([{ "name": "sum.lisp", "text": SUM }]));
    let answer: Value = serde_json::from_str(&ide::handle(
        &json!({ "cmd": "load", "words": built["words"], "labels": built["labels"], "regs": { "pc": 4 } })
            .to_string(),
    ))
    .unwrap();
    assert!(answer["error"].as_str().unwrap().contains("pc"), "{answer}");
}

/// board.lisp writes LEDR and HEX0 with `mem-set!`; after a while LEDR has
/// counted up and HEX0 has exactly one segment lit (bit = 0).
#[test]
fn board_example_writes_leds_and_hex() {
    let built = build(json!([{ "name": "board.lisp", "text": BOARD }]));
    load(&built, lisp_regs(false));
    let r = run(20_000);
    assert_eq!(r["pause"], "budget", "{}", r["state"]["stopped"]);
    let io = &r["state"]["io"];
    assert!(io["led"].as_u64().unwrap() > 0, "{io}");
    let hex0 = io["hex"][0].as_u64().unwrap();
    assert_eq!(
        (hex0 & 0x7F).count_ones(),
        6,
        "one of 7 segments lit: {hex0:#x}"
    );
}

/// stripes.lisp draws and swaps frames without stopping.
#[test]
fn stripes_example_swaps_frames() {
    let built = build(json!([{ "name": "stripes.lisp", "text": STRIPES }]));
    load(&built, lisp_regs(false));
    let r = run(1_000_000);
    assert_eq!(r["pause"], "budget", "{}", r["state"]["stopped"]);
    assert!(r["state"]["frames_shown"].as_u64().unwrap() >= 2);
}

/// A parse error points at the right line and column, counted in
/// characters: the Chinese comment above it does not move them.
#[test]
fn compile_error_place() {
    let text = "; 中文註解\n(define (main)\n  （+ 1 2))\n";
    let built = build(json!([{ "name": "bad.lisp", "text": text }]));
    assert_eq!(built["ok"], false);
    assert_eq!(built["stage"], "compile");
    let d = &built["diagnostics"][0];
    assert_eq!(d["file"], "bad.lisp");
    assert_eq!(d["line"], 3, "{d}");
    assert_eq!(d["col"], 3, "{d}");
    assert!(d["text"].as_str().unwrap().contains("bad.lisp"), "{d}");
}

/// A program without `main` is reported, pointing at the start.
#[test]
fn no_main_is_reported() {
    let built = build(json!([{ "name": "nomain.lisp", "text": "(define (f) 1)\n" }]));
    assert_eq!(built["ok"], false);
    let d = &built["diagnostics"][0];
    assert!(d["text"].as_str().unwrap().contains("main"), "{d}");
    assert_eq!(d["line"], 1);
}

/// The file name becomes the label prefix, so a name lispc would refuse is
/// refused here too, before compiling.
#[test]
fn bad_program_name() {
    for name in ["my-prog.lisp", "1st.lisp", ".lisp"] {
        let built = build(json!([{ "name": name, "text": SUM }]));
        assert_eq!(built["ok"], false, "{name}");
        assert!(
            built["diagnostics"][0]["text"]
                .as_str()
                .unwrap()
                .contains("file name"),
            "{name}: {built}"
        );
    }
    assert_eq!(ide::lisp::program_name("a_b2.blocks").unwrap(), "a_b2");
}

/// Two Lisp files cannot be built together: both start at address 0.
#[test]
fn only_one_lisp_program() {
    let built = build(json!([
        { "name": "a.lisp", "text": SUM },
        { "name": "b.lisp", "text": SUM },
    ]));
    assert_eq!(built["ok"], false);
    assert!(
        built["diagnostics"][0]["text"]
            .as_str()
            .unwrap()
            .contains("only one Lisp")
    );
}

/// An `extern` label in an assembly file builds with the Lisp file, even
/// when the assembly file comes first in the list: the Lisp output (with
/// the reset jump) goes first.
#[test]
fn extern_in_assembly_file() {
    let lisp = "(extern (twice x) lib.twice)\n(define (main) (twice 21))\n";
    // twice(x) = x + x, by the calling rules in docs/lispc/interop.md.
    let asm = "lib.twice:\n        ldarg 0\n        ldarg 0\n        fxadd\n        ret\n";
    let built = build(json!([
        { "name": "lib.asm", "text": asm },
        { "name": "main.lisp", "text": lisp },
    ]));
    load(&built, lisp_regs(false));
    let r = run(10_000);
    assert_eq!(
        r["state"]["status"]["in_trap"], false,
        "{}",
        r["state"]["cause_name"]
    );
    assert_eq!(r["state"]["top"]["desc"], "fix 42");
}

/// An `extern` label nobody defines is an assembler error, after compiling.
#[test]
fn missing_extern_label_is_an_assembler_error() {
    let lisp = "(extern (f x) nowhere.f)\n(define (main) (f 1))\n";
    let built = build(json!([{ "name": "main.lisp", "text": lisp }]));
    assert_eq!(built["ok"], false);
    assert_eq!(built["stage"], "assemble");
    assert_eq!(built["generated"][0]["name"], "main.lisp.s");
}

/// `lang` overrides the extension: a .blocks file's generated Lisp is
/// sent under the .blocks name.
#[test]
fn lang_field_picks_lisp() {
    let built = build(json!([{ "name": "demo.blocks", "lang": "lisp", "text": SUM }]));
    assert_eq!(built["ok"], true, "{built}");
    assert!(built["labels"]["demo.start"].is_u64());
}

/// Assembly-only builds work as `assemble` does.
#[test]
fn assembly_only_build() {
    let built = build(json!([{ "name": "t.asm", "text": "        pushi 7\n        halt\n" }]));
    assert_eq!(built["ok"], true, "{built}");
    assert_eq!(built["lisp"], false);
    assert_eq!(built["generated"], json!([]));
}
