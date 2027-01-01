#!/usr/bin/env python3
"""Build the two versions of the matrix multiplication and compare them.

Run from anywhere:
  python3 sw/tests/bench/bench.py          build, check in the emulator
  python3 sw/tests/bench/bench.py --rtl    also count clock cycles with tb_cpu

"after" is matmul.lisp as it is: `*` becomes `fxmul`. "before" calls the
software multiplication of mul.asm in its place. The rest is the same text.

The programs for the board are build/hex/bench/before.hex and after.hex.
The checks use short versions: with 1 repeat and with 0 repeats, so the
difference is one matrix product without the setup and the checksum. tb_cpu
is slow, so --rtl computes only the first row and multiplies by 16. Every row
uses all of B once, and only the elements of B change the work, so all rows
cost the same.

The expected checksum is computed here in Python, not taken from a run.
"""
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
TOOLS = ROOT / "tools"
RT = TOOLS / "lispc" / "rt"
TARGET = ROOT / "build" / "cargo-min"
ASM_OUT = ROOT / "build" / "asm" / "bench"
HEX_OUT = ROOT / "build" / "hex" / "bench"
SIM_OUT = ROOT / "sim" / "out" / "bench"
MAX_STEPS = 10_000_000
CLOCK_HZ = 25_000_000
CLOCK_PS = 10_000           # one clock in tb_cpu
MAX_SIM_NS = 50_000_000     # 5 million clocks
VERSIONS = ("before", "after")
REPEAT = 256                # on the board; the same number as in matmul.lisp

MASK = (1 << 29) - 1


def xorshift(s):
    """rt.xorshift on a signed 29-bit number."""
    u = s & MASK
    u ^= (u << 13) & MASK
    u ^= u >> 9
    u ^= (u << 6) & MASK
    return u - (1 << 29) if u >> 28 else u


def expected_checksum(rows):
    s = 1
    elements = []
    for _ in range(512):
        s = xorshift(s)
        elements.append((s & 255) - 128)
    a, b = elements[:256], elements[256:]
    c = [sum(a[16 * i + k] * b[16 * k + j] for k in range(16))
         for i in range(rows) for j in range(16)] + [0] * (256 - 16 * rows)
    acc = 1
    for x in c:
        acc = xorshift(acc) ^ x
    return acc


def replace_once(text, old, new):
    if text.count(old) != 1:
        sys.exit(f"matmul.lisp must have exactly one `{old}`")
    return text.replace(old, new)


def run(cmd, **kw):
    return subprocess.run([str(c) for c in cmd], capture_output=True,
                          text=True, **kw)


def build(tools, version, repeat, rows, name):
    text = (HERE / "matmul.lisp").read_text()
    if version == "before":
        text = replace_once(text, "(* (vector-ref", "(mul (vector-ref")
    text = replace_once(text, f"(define repeat {REPEAT})",
                        f"(define repeat {repeat})")
    text = replace_once(text, "(define rows 16)", f"(define rows {rows})")
    out = ASM_OUT / name
    out.mkdir(parents=True, exist_ok=True)
    HEX_OUT.mkdir(parents=True, exist_ok=True)
    (out / "matmul.lisp").write_text(text)     # its name is the label prefix
    r = run([tools / "lispc", "-o", out / "matmul.asm", out / "matmul.lisp"])
    if r.returncode != 0:
        sys.exit("lispc failed:\n" + r.stdout + r.stderr)
    # The version for the old CPU must not use fxmul, and the other one must.
    has_fxmul = re.search(r"^\s*fxmul\b", (out / "matmul.asm").read_text(),
                          re.M) is not None
    if has_fxmul != (version == "after"):
        sys.exit(f"{name}: unexpected use of fxmul: {has_fxmul}")
    hexfile = HEX_OUT / f"{name}.hex"
    r = run([tools / "asm", "-o", hexfile, RT / "handlers.asm",
             HERE / "boot.asm", out / "matmul.asm", HERE / "mul.asm",
             RT / "make_vector.asm", RT / "math.asm", RT / "hex7seg.asm"])
    if r.returncode != 0:
        sys.exit("asm failed:\n" + r.stdout + r.stderr)
    return hexfile


def tagged(checksum):
    """The checksum as the 32-bit word on the stack."""
    return checksum << 3 & 0xFFFFFFFF


def emulate(tools, name):
    """Run it with emu --min; return (instructions, word on the stack top)."""
    trace = SIM_OUT / f"{name}.emu"
    r = run([tools / "emu", "--min", "--max-steps", MAX_STEPS,
             "--trace", trace, HEX_OUT / f"{name}.hex"])
    if r.returncode != 0 or not r.stdout.startswith("halt at"):
        sys.exit(f"{name}: did not halt in the emulator\n{r.stdout}{r.stderr}")
    with trace.open() as f:
        count = sum(1 for _ in f)
    stack = re.search(r"^stack\s+(.*)$", r.stdout, re.M).group(1)
    if not re.search(r"^cause\s+-$", r.stdout, re.M):
        sys.exit(f"{name}: a trap happened\n{r.stdout}")
    return count, int(stack.split()[-1], 16)


def simulate(tools, name):
    """Run it on the RTL with tb_cpu; return (clock cycles, stack top)."""
    r = run(["vvp", "-n", "sim/out/tb_cpu/tb_cpu.vvp",
             f"+HEX={(HEX_OUT / (name + '.hex')).relative_to(ROOT)}",
             f"+TRACE={(SIM_OUT / (name + '.rtl')).relative_to(ROOT)}",
             f"+MAX_STEPS={MAX_SIM_NS}"], cwd=ROOT)
    end = re.search(r"\$finish called at (\d+)", r.stdout)
    tos = re.search(r"\btos=([0-9a-f]{8})", r.stdout)
    if not end or not tos:
        sys.exit(f"{name}: tb_cpu did not finish\n{r.stdout}{r.stderr}")
    return int(end.group(1)) // CLOCK_PS, int(tos.group(1), 16)


def main():
    rtl = sys.argv[1:] == ["--rtl"]
    if sys.argv[1:] and not rtl:
        sys.exit(__doc__)
    r = run(["cargo", "build", "-q", "-p", "asm", "-p", "emu", "-p", "lispc",
             "--features", "lispc/min-profile", "--target-dir", TARGET],
            cwd=TOOLS)
    if r.returncode != 0:
        sys.exit("cargo build failed:\n" + r.stderr)
    if rtl:
        r = run(["just", "sim", "tb_cpu"], cwd=ROOT)
        if r.returncode != 0:
            sys.exit("cannot build tb_cpu:\n" + r.stdout + r.stderr)
    tools = TARGET / "debug"
    SIM_OUT.mkdir(parents=True, exist_ok=True)

    print("The displays must show "
          f"{expected_checksum(16) & 0xFFFFFF:06X} on the board.\n")
    for v in VERSIONS:
        build(tools, v, REPEAT, 16, v)
    measure(tools, emulate, "instructions", 16)
    if rtl:
        measure(tools, simulate, "clock cycles", 1)


def measure(tools, tool, unit, rows):
    """Print the cost of one 16 x 16 product in both versions."""
    want = tagged(expected_checksum(rows))
    names = [f"{v}_{n}" for v in VERSIONS for n in (0, 1)]
    for name in names:
        version, n = name.split("_")
        build(tools, version, n, rows, name)
    with ThreadPoolExecutor(4) as pool:
        got = dict(zip(names, pool.map(lambda n: tool(tools, n), names)))
    cost = {}
    for v in VERSIONS:
        if got[f"{v}_1"][1] != want:
            sys.exit(f"{v}: wrong checksum {got[f'{v}_1'][1]:#010x}, "
                     f"expected {want:#010x}")
        cost[v] = (got[f"{v}_1"][0] - got[f"{v}_0"][0]) * 16 // rows
        line = f"{v:7}{cost[v]:>11,} {unit} for one 16 x 16 product"
        if tool is simulate:
            seconds = cost[v] * REPEAT / CLOCK_HZ
            line += f"; {REPEAT} on the board: {seconds:.1f} s"
        print(line)
    print(f"        before / after = {cost['before'] / cost['after']:.2f}\n")


if __name__ == "__main__":
    main()
