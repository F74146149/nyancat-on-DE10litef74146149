//! 端到端：Lisp 原始碼經過 lispc（parse → HIR → MIR → LIR → emit），
//! `asm::assemble` 組譯，放進模擬器從位址 0 跑到 `halt`，再讀 operand stack 頂端的值。
//! 答案照 docs/lispc/ 和 docs/slm32-v0.2.4.toml 手算，沒有拿 lispc 的輸出當答案。

use emu::machine::Machine;
use emu::run::{Step, step};
use isa::Sysreg;

/// SP 的 reset 值（docs/slm32-v0.2.4.toml「Reset」）。
const STACK_BASE: u32 = 0x0001_0000;
/// 最多跑幾步；超過就當成沒有停下來。
const MAX_STEPS: u32 = 100_000;

/// Lisp 原始碼 → 組合語言。任何一步報錯都讓測試失敗。
fn compile(src: &str) -> String {
    let (ast, errs) = lispc::frontend::parse(src);
    assert!(errs.is_empty(), "parse errors: {errs:?}");
    let tops: Vec<_> = ast.expect("no AST").into_iter().map(|(t, _)| t).collect();
    let (hir, diags) = lispc::backend::lower_to_hir(&tops);
    assert!(diags.is_empty(), "HIR errors: {diags:?}");
    let mir = lispc::backend::lower_to_mir(hir);
    let entry = mir
        .funcs
        .iter()
        .position(|f| f.name == "main")
        .expect("no main");
    let lir = lispc::backend::lower_to_lir(mir).expect("LIR error");
    lispc::codegen::emit(&lir, entry)
}

/// 組合語言 → 機器碼 → 在模擬器上跑到 halt，回傳 stack 頂端的值。
fn run(asm_src: &str) -> u32 {
    let assembled = asm::assemble(&[("e2e.s".to_string(), asm_src.to_string())])
        .unwrap_or_else(|_| panic!("assemble failed:\n{asm_src}"));
    let program: Vec<u32> = assembled
        .hex
        .lines()
        .map(|l| l.split("//").next().unwrap_or("").trim())
        .filter(|l| !l.is_empty())
        .map(|l| u32::from_str_radix(l, 16).expect("bad hex line"))
        .collect();

    let mut m = Machine::new();
    m.mem.write_words(0, &program).expect("program too big");

    // 代替 OS 開機（docs/os.md 3a）：HP、HL 設成 0，ENV 設成 0（NIL）。
    // GB 照 3a 由程式自己設，harness 不設。
    for r in [Sysreg::Hp, Sysreg::Hl, Sysreg::Env] {
        m.reg.write(r, 0);
    }

    for _ in 0..MAX_STEPS {
        let result = step(
            &mut m,
            &mut None::<std::io::Sink>,
            &mut None,
            false,
            &mut 0,
            &mut |_, _| {},
        );
        match result {
            Ok(Step::Continue) => {}
            Ok(Step::Halt) => {
                let sp = m.reg.read(Sysreg::Sp).expect("SP unset");
                // init 的回傳值丟掉了，stack 上只剩 main 的回傳值。
                assert_eq!(
                    sp,
                    STACK_BASE + 4,
                    "stack should hold exactly main's result\n{asm_src}"
                );
                return m.mem.peek_u32(sp - 4).expect("cannot read stack top");
            }
            Ok(_) => panic!("stopped without halt at pc={:#x}\n{asm_src}", m.pc),
            Err(e) => panic!("emulator error at pc={:#x}: {e}\n{asm_src}", m.pc),
        }
    }
    panic!("no halt in {MAX_STEPS} steps\n{asm_src}");
}

fn eval(src: &str) -> u32 {
    run(&compile(src))
}

/// FIXNUM：tag 000，值放在 bit 31–3。
fn fix(n: i32) -> u32 {
    (n << 3) as u32
}

/// SPECIAL：tag 110，`#nil` 是 0，`#t` 是 1。
const NIL: u32 = 0b110;
const TRUE: u32 = (1 << 3) | 0b110;

/// CHAR：tag 100，字元碼放在 bit 31–3。
fn chr(c: char) -> u32 {
    ((c as u32) << 3) | 0b100
}

// ---- 現在會過的 ----

#[test]
fn return_int() {
    assert_eq!(eval("(define (main) 42)"), fix(42));
}

#[test]
fn return_nil() {
    assert_eq!(eval("(define (main) #nil)"), NIL);
}

#[test]
fn return_true() {
    assert_eq!(eval("(define (main) #t)"), TRUE);
}

#[test]
fn add_constants() {
    assert_eq!(eval("(define (main) (+ 1 2))"), fix(3));
}

#[test]
fn sub_to_negative() {
    assert_eq!(eval("(define (main) (- 3 10))"), fix(-7));
}

#[test]
fn nested_arith() {
    assert_eq!(eval("(define (main) (+ (- 10 3) 5))"), fix(12));
}

#[test]
fn add_three_left_to_right() {
    assert_eq!(eval("(define (main) (+ 1 2 3))"), fix(6));
}

#[test]
fn int_16_bit_edges() {
    assert_eq!(eval("(define (main) (+ 32767 -32768))"), fix(-1));
}

#[test]
fn main_is_not_first_function() {
    assert_eq!(eval("(define (f) 1)\n(define (main) 2)"), fix(2));
}

// `<` 的結果是 #t 或 #nil（docs/lispc/codegen.md「內建運算」），
// 所以條件是算出來的值，不是常數。條件存進 slot 之後要再讀出來給 brnil。

#[test]
fn if_computed_true_takes_then() {
    assert_eq!(eval("(define (main) (if (< 1 2) 10 20))"), fix(10));
}

#[test]
fn if_computed_false_takes_else() {
    assert_eq!(eval("(define (main) (if (< 2 1) 10 20))"), fix(20));
}

/// `if` 不在最後一步：結果用 join block 的參數接，再拿去加。
/// 這個函式有 3 個 slot，條件沒 push 的話 brnil 會 pop 到還是 NIL 的最後一個 slot，
/// 一定走 else，得 21。
#[test]
fn if_value_used_by_add() {
    assert_eq!(eval("(define (main) (+ 1 (if (< 1 2) 10 20)))"), fix(11));
}

// ---- lispc 還沒寫到的 ----

#[test]
#[ignore = "LIR 還沒有字元常數（lir/lower.rs 的 Operand::Char）"]
fn return_char() {
    assert_eq!(eval("(define (main) #\\A)"), chr('A'));
}

#[test]
#[ignore = "emit 還沒有 16 位元以外的整數"]
fn int_outside_16_bits() {
    assert_eq!(eval("(define (main) (+ 100000 1))"), fix(100001));
}

#[test]
#[ignore = "LIR 還沒有寫變數（MIR 的 WriteVar）"]
fn let_variable() {
    assert_eq!(eval("(define (main) (let ((a 10)) (- a 3)))"), fix(7));
}

#[test]
#[ignore = "LIR 還沒有 Branch、Jump"]
fn if_picks_branch() {
    assert_eq!(eval("(define (main) (if #nil 1 2))"), fix(2));
}

#[test]
#[ignore = "LIR 還沒有呼叫（main 的最後一步是 TailCall）"]
fn call_function() {
    assert_eq!(
        eval("(define (f a b) (- a b))\n(define (main) (f 10 3))"),
        fix(7)
    );
}

#[test]
#[ignore = "LIR 還沒有讀寫全域變數"]
fn global_set_by_init() {
    assert_eq!(eval("(define x 5)\n(define (main) (+ x 1))"), fix(6));
}
