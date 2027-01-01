#!/usr/bin/env python3
"""Check the CPU instruction test programs against the emulator.

Run from anywhere:  python3 sw/tests/cpu/check.py [name-filter]

For each sw/tests/cpu/*.asm:
  1. Assemble it to build/hex/tests/cpu/<name>.hex with tools/asm.
  2. Run `emu --min` on it (the CPU is the min profile, plus the
     instructions in HW_OPT).
  3. Compare with the answers written in the file's header:
       ; end: halt            the run must end with `halt at ...` (exit 0)
       ; end: double fault    the run must end with `double fault at ...` (exit 1)
       ; expect: <line>       this line must be in the emulator's stdout
                              (spaces do not matter, so `stack 0x8` style
                              lines can be lined up any way)
       ; max-steps: N         step limit for this test (default 100000)
       ; tests: a, b          the instructions this test is about
       ; batch: 2             this test may use batch-2 instructions

The checker also makes sure the tests stay inside batch 1 (spec.md,
"CPU 的指令分兩批做"):
  - only tests with `; batch: 2` use batch-2 instructions: a CPU with
    only batch 1 raises UNIMPL on them, but the emulator runs them;
  - only tests named unimpl_* use [opt] instructions, except HW_OPT;
    unimpl_* tests do not use HW_OPT;
  - every batch-1 and HW_OPT instruction is named in some test's `; tests:` line.

The batch-1 list comes from docs/slm32-v0.2.4.toml: every instruction
that is not an alias, not [opt], and not in BATCH2 below.
"""

import os
import re
import subprocess
import sys
import tomllib
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SPEC = ROOT / "docs" / "slm32-v0.2.4.toml"
# CPU_TEST_TOOLS can point at another copy of tools/, for example a clean
# checkout, when the working tree's tools/ does not build.
TOOLS = Path(os.environ.get("CPU_TEST_TOOLS", ROOT / "tools"))
OUT = ROOT / "build" / "hex" / "tests" / "cpu"
DEFAULT_STEPS = 100_000

# spec.md, "CPU 的指令分兩批做": the 18 instructions only Lisp programs use.
BATCH2 = {
    "cons", "car", "cdr", "rplaca", "rplacd", "alloc", "allocv",
    "objref", "objset", "objlen", "objtype",
    "makeenv", "makeclosure", "closureenv", "closurecode",
    "ldenv", "stenv", "callc",
}

# The [opt] instructions that the CPU implements in hardware (after tag v1).
# `emu --min` runs the same ones.
HW_OPT = {"fxmul"}


def load_spec():
    with SPEC.open("rb") as f:
        spec = tomllib.load(f)
    alias = {}
    opt = set()
    real = set()
    for ins in spec["instructions"]:
        name = ins["name"]
        if "alias_of" in ins:
            alias[name] = ins["alias_of"]
            continue
        real.add(name)
        if ins.get("opt"):
            opt.add(name)
    missing = BATCH2 - real
    if missing:
        sys.exit(f"BATCH2 names not in the spec: {sorted(missing)}")
    batch1 = real - opt - BATCH2
    return alias, opt, batch1


LABEL = re.compile(r"^[A-Za-z_.][A-Za-z0-9_.]*:")


def mnemonics(text):
    """The instruction names used in an .asm file, lower case."""
    found = set()
    for line in text.splitlines():
        line = line.split(";", 1)[0].strip()
        m = LABEL.match(line)
        if m:
            line = line[m.end():].strip()
        if not line or line.startswith("."):
            continue
        found.add(line.split()[0].lower())
    return found


def header(text):
    """The `; key: value` lines of an .asm file."""
    keys = {"expect": [], "end": [], "max-steps": [], "tests": [], "batch": []}
    for line in text.splitlines():
        m = re.match(r"^\s*;\s*(expect|end|max-steps|tests|batch):\s*(.*?)\s*$", line)
        if m:
            keys[m.group(1)].append(m.group(2))
    return keys


def norm(line):
    return " ".join(line.split())


def build_tools():
    r = subprocess.run(
        ["cargo", "build", "-q", "-p", "asm", "-p", "emu"],
        cwd=TOOLS, capture_output=True, text=True,
    )
    if r.returncode != 0:
        sys.exit("cargo build failed:\n" + r.stderr)
    return TOOLS / "target" / "debug" / "asm", TOOLS / "target" / "debug" / "emu"


def check_one(path, asm, emu, alias, opt):
    """Return a list of problems; empty means the test passed."""
    text = path.read_text()
    keys = header(text)
    problems = []

    used = {alias.get(m, m) for m in mnemonics(text)}
    if keys["batch"] not in ([], ["2"]):
        problems.append("`; batch:` can only be 2, once")
    if used & BATCH2 and keys["batch"] != ["2"]:
        problems.append("uses batch-2 instructions without `; batch: 2`: "
                        f"{sorted(used & BATCH2)}")
    if used & (opt - HW_OPT) and not path.stem.startswith("unimpl"):
        problems.append(f"uses [opt] instructions: {sorted(used & (opt - HW_OPT))}")
    if used & HW_OPT and path.stem.startswith("unimpl"):
        problems.append(f"the CPU implements {sorted(used & HW_OPT)}, not UNIMPL")

    if len(keys["end"]) != 1 or keys["end"][0] not in ("halt", "double fault"):
        problems.append("needs exactly one `; end: halt` or `; end: double fault`")
        return problems
    if not keys["tests"]:
        problems.append("needs a `; tests:` line")

    OUT.mkdir(parents=True, exist_ok=True)
    hexfile = OUT / f"{path.stem}.hex"
    r = subprocess.run([asm, "-o", hexfile, path], capture_output=True, text=True)
    if r.returncode != 0:
        problems.append("asm failed:\n" + r.stdout + r.stderr)
        return problems

    steps = keys["max-steps"][0] if keys["max-steps"] else str(DEFAULT_STEPS)
    r = subprocess.run(
        [emu, "--min", "--max-steps", steps, hexfile],
        capture_output=True, text=True,
    )
    lines = r.stdout.splitlines()
    got = {norm(l) for l in lines}
    end_line = next((l for l in lines if not l.startswith("out ")), "")

    end = keys["end"][0]
    want_code = 0 if end == "halt" else 1
    if not end_line.startswith(end + " at") or r.returncode != want_code:
        problems.append(f"expected `{end} at ...` with exit {want_code}, "
                        f"got exit {r.returncode}: {end_line}")
    for e in keys["expect"]:
        if norm(e) not in got:
            problems.append(f"missing line: {e}")
    if problems:
        problems.append("emulator stdout:\n    " + "\n    ".join(lines))
    return problems


def main():
    alias, opt, batch1 = load_spec()
    pattern = sys.argv[1] if len(sys.argv) > 1 else ""
    files = sorted(p for p in HERE.glob("*.asm") if pattern in p.stem)
    asm, emu = build_tools()

    failed = 0
    covered = set()
    for path in files:
        for t in header(path.read_text())["tests"]:
            covered |= {alias.get(n.strip(), n.strip()) for n in t.split(",")}
        problems = check_one(path, asm, emu, alias, opt)
        if problems:
            failed += 1
            print(f"FAIL {path.stem}")
            for p in problems:
                print("  " + p)
        else:
            print(f"ok   {path.stem}")

    print(f"\n{len(files) - failed} passed, {failed} failed")
    if not pattern:
        left = sorted((batch1 | HW_OPT) - covered)
        if left:
            failed += 1
            print(f"instructions with no test: {', '.join(left)}")
        else:
            print(f"all {len(batch1)} batch-1 instructions and {', '.join(sorted(HW_OPT))} have a test")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
