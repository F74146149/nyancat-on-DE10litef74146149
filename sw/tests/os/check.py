#!/usr/bin/env python3
"""Check the OS (sw/os/core/) on the emulator.

Run from anywhere:  python3 sw/tests/os/check.py [name-filter]

There are two kinds of test:
  <name>.asm    A stand-in for the nyan program: it defines nyan.start.
                The real sw/os/core/os.lisp boots and starts it.
  <name>.lisp   Replaces os.lisp, to test the helpers in sw/os/core/sys.asm
                without the handlers. lib/support.asm is added.

The Lisp part of the OS is in two files. lispc compiles one file, so
task.lisp is added after os.lisp first. "os.lisp" below means both.

Each test is compiled and assembled in the order of docs/os.md 3d:
handlers.asm, bootstrap.asm, the Lisp output, sys.asm, syscall.asm,
make_vector.asm, the test's own assembly, programs.asm (if the test does
not define programs.table itself), hex7seg.asm. It then runs with
`emu --min`, because the CPU is the min profile. lispc is built with the
min-profile feature for the same reason; it goes to build/cargo-min, so
that the lispc in tools/target stays as it is.

The answers are in the header of each test:
    end: halt            the run must end with `halt at ...` (exit 0)
    end: double fault    the run must end with `double fault at ...` (exit 1)
    expect: <line>       this line must be in the emulator's stdout
                         (the number of spaces does not matter)
    max-steps: N         step limit for this test (default 100000)
    with: os.lisp        (.lisp only) put this test after the real os.lisp,
                         to call its functions. main of os.lisp becomes
                         os-main and does not run.

A stand-in can read an OS global variable: `t.os.<name>` is the offset of
<name> from os.globals. This script takes it from the order of the
`(define name ...)` lines in os.lisp.
"""

import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
OS = ROOT / "sw" / "os" / "core"
TOOLS = ROOT / "tools"
RT = TOOLS / "lispc" / "rt"
TARGET = ROOT / "build" / "cargo-min"
ASM_OUT = ROOT / "build" / "asm" / "tests" / "os"
HEX_OUT = ROOT / "build" / "hex" / "tests" / "os"
DEFAULT_STEPS = "100000"
END_CODE = {"halt": 0, "double fault": 1}


def build_tools():
    r = subprocess.run(
        ["cargo", "build", "-q", "-p", "asm", "-p", "emu", "-p", "lispc",
         "--features", "lispc/min-profile", "--target-dir", TARGET],
        cwd=TOOLS, capture_output=True, text=True,
    )
    if r.returncode != 0:
        sys.exit("cargo build failed:\n" + r.stderr)
    return {n: TARGET / "debug" / n for n in ("asm", "emu", "lispc")}


def header(text):
    keys = {"expect": [], "end": [], "max-steps": [], "with": []}
    for line in text.splitlines():
        m = re.match(r"^\s*;\s*(expect|end|max-steps|with):\s*(.*?)\s*$", line)
        if m:
            keys[m.group(1)].append(m.group(2))
    return keys


def norm(line):
    return " ".join(line.split())


def global_offsets(lisp):
    """`.equ` lines with the offset of every global variable of os.lisp."""
    names = re.findall(r"^\(define\s+([^\s()]+)", lisp, re.M)
    return "".join(
        f".equ t.os.{re.sub(r'[^A-Za-z0-9_]', '_', n)}, {4 * i}\n"
        for i, n in enumerate(names)
    )


def join_lisp(paths):
    """Join the files; also return (file name, line) for every line."""
    text, origin = "", []
    for p in paths:
        part = p.read_text().rstrip("\n") + "\n"
        origin += [(p.name, i + 1) for i in range(part.count("\n"))]
        text += part
    return text, origin


def real_lines(message, origin):
    """Change the line numbers of the joined file to those of the real files."""
    def where(n):
        return origin[min(int(n), len(origin)) - 1]

    message = re.sub(r"\bos\.lisp:(\d+)",
                     lambda m: "{}:{}".format(*where(m[1])), message)
    # The number at the left of the source line; it may have a color code.
    return re.sub(r"^( *(?:\x1b\[[0-9;]*m)?)(\d+)(?= │)",
                  lambda m: m[1] + str(where(m[2])[1]).rjust(len(m[2])),
                  message, flags=re.M)


def check_one(path, tools):
    """Return a list of problems; empty means the test passed."""
    keys = header(path.read_text())
    if len(keys["end"]) != 1 or keys["end"][0] not in END_CODE:
        return ["needs exactly one `end: halt` or `end: double fault`"]
    if not keys["expect"]:
        return ["needs an `expect:` line"]

    # The program must be called os.lisp: sys.asm uses the label os.globals.
    out = ASM_OUT / path.stem
    out.mkdir(parents=True, exist_ok=True)
    HEX_OUT.mkdir(parents=True, exist_ok=True)
    parts = [OS / "os.lisp", OS / "task.lisp"]
    if path.suffix == ".lisp":
        parts = [*parts, path] if keys["with"] else [path]
    lisp, origin = join_lisp(parts)
    if keys["with"]:
        lisp = lisp.replace("(define (main)", "(define (os-main)", 1)
    (out / "os.lisp").write_text(lisp)
    (out / "globals.asm").write_text(global_offsets(lisp))
    r = subprocess.run([tools["lispc"], "-o", out / "os.s", out / "os.lisp"],
                       capture_output=True, text=True)
    if r.returncode != 0 or not (out / "os.s").exists():
        return ["lispc failed:\n" + real_lines(r.stdout + r.stderr, origin)]

    if path.suffix == ".lisp":
        own = [HERE / "lib" / "support.asm"]
    else:
        own = [path, out / "globals.asm"]
    # A test can have its own table of programs, for example with two tasks.
    if not re.search(r"^programs\.table:", path.read_text(), re.M):
        own.append(OS / "programs.asm")
    hexfile = HEX_OUT / f"{path.stem}.hex"
    r = subprocess.run(
        [tools["asm"], "-o", hexfile, RT / "handlers.asm", OS / "bootstrap.asm",
         out / "os.s", OS / "sys.asm", RT / "syscall.asm",
         RT / "make_vector.asm", *own,
         RT / "hex7seg.asm"],
        capture_output=True, text=True,
    )
    if r.returncode != 0:
        return ["asm failed:\n" + r.stdout + r.stderr]

    steps = keys["max-steps"][0] if keys["max-steps"] else DEFAULT_STEPS
    r = subprocess.run([tools["emu"], "--min", "--max-steps", steps, hexfile],
                       capture_output=True, text=True)
    lines = r.stdout.splitlines()
    got = {norm(l) for l in lines}
    problems = []
    end = keys["end"][0]
    first = lines[0] if lines else ""
    if not first.startswith(end + " at") or r.returncode != END_CODE[end]:
        problems.append(f"expected `{end} at ...`, "
                        f"got exit {r.returncode}: {first}")
    for e in keys["expect"]:
        if norm(e) not in got:
            problems.append(f"missing line: {e}")
    if problems:
        problems.append("emulator output:\n    "
                        + "\n    ".join(lines + r.stderr.splitlines()))
    return problems


def main():
    pattern = sys.argv[1] if len(sys.argv) > 1 else ""
    files = sorted(p for p in HERE.iterdir()
                   if p.suffix in (".asm", ".lisp") and pattern in p.stem)
    if not files:
        sys.exit(f"no test name contains {pattern!r}")
    tools = build_tools()
    with ThreadPoolExecutor() as pool:
        results = list(pool.map(lambda p: check_one(p, tools), files))
    failed = 0
    for path, problems in zip(files, results):
        print(f"{'FAIL' if problems else 'ok  '} {path.stem}")
        for p in problems:
            print("  " + p)
        failed += bool(problems)
    print(f"\n{len(files) - failed} passed, {failed} failed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
