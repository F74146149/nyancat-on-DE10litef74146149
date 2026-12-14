#!/usr/bin/env python3
"""tbgen — 從 TOML 規格 + golden CSV 欄位順序產生 CSV 驅動的 Verilog testbench。

用法:
    python3 tbgen.py sim/tb.toml                 # 產生全部
    python3 tbgen.py sim/tb.toml stack_unit      # 只產生指定的 tb
    python3 tbgen.py sim/tb.toml --header        # 印出每個 tb 期望的 CSV header
    python3 tbgen.py sim/tb.toml --stdout alu    # 不寫檔，直接印出

只用標準函式庫 (Python >= 3.11，因為用到 tomllib)。
"""
from __future__ import annotations

import argparse
import ast
import math
import operator
import re
import sys
import tomllib
from dataclasses import dataclass, field
from pathlib import Path

# ───────────────────────── 規格 ─────────────────────────

MODES = ("comb", "seq", "seq_pre")
FMTS = {"h": "%h", "d": "%d", "b": "%b"}

DEFAULTS = {
    "golden_dir": "sim/golden",
    "out_dir": "sim/tb",
    "rtl_dir": None,        # 有設定的話，dut 預設為 <rtl_dir>/<module>.v
    "timescale": "1ns/1ps",
    "period": 10,           # 時脈週期 (comb 模式則是每列的間隔)
    "settle": 1,            # 套用輸入/正緣之後，等多久再檢查
    "clock": "clock",
    "name_width": 64,       # name 欄位最多幾個字元
    "fatal": True,          # 有錯時用 $fatal 結束 (exit code != 0，方便 make/CI)
    "vcd": None,            # 例如 "sim/wave/{module}.vcd"
}


class SpecError(Exception):
    pass


@dataclass
class Col:
    name: str
    width: int | None = None
    fmt: str = "h"
    info: bool = False      # 以 # 開頭：只讀進來、失敗時印出，不驅動也不檢查

    @staticmethod
    def parse(item) -> "Col":
        """欄位語法: "[#]name[:width][:h|d|b]"，或 inline table {name=, width=, fmt=, info=}"""
        if isinstance(item, dict):
            c = Col(item["name"], item.get("width"), item.get("fmt", "h"), item.get("info", False))
        else:
            s = str(item).strip()
            info = s.startswith("#")
            parts = s.lstrip("#").split(":")
            c = Col(parts[0].strip(), info=info)
            for p in parts[1:]:
                p = p.strip()
                if p.isdigit():
                    c.width = int(p)
                elif p in FMTS:
                    c.fmt = p
                else:
                    raise SpecError(f"欄位 {s!r}: 看不懂 {p!r} (要嘛是寬度數字，要嘛是 h/d/b)")
        if c.fmt not in FMTS:
            raise SpecError(f"欄位 {c.name}: fmt 只能是 h/d/b")
        if not re.fullmatch(r"[A-Za-z_]\w*", c.name):
            raise SpecError(f"欄位名稱不合法: {c.name!r}")
        return c


@dataclass
class Port:
    name: str
    direction: str
    width: int


@dataclass
class Tb:
    key: str
    module: str
    mode: str
    csv: str
    out: Path
    inputs: list[Col]
    outputs: list[Col]
    ports: list[Port] | None      # 從 DUT 原始碼解析出來的 port (沒有 dut 就是 None)
    opt: dict
    warnings: list[str] = field(default_factory=list)


# ───────────────────── Verilog port 解析 ─────────────────────

_BINOPS = {
    ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul,
    ast.FloorDiv: operator.floordiv, ast.Div: operator.floordiv, ast.Mod: operator.mod,
    ast.LShift: operator.lshift, ast.RShift: operator.rshift, ast.Pow: operator.pow,
}


def _eval_int(expr: str, params: dict[str, int]) -> int:
    """算 [MSB:LSB] 裡面的常數式子，可以用 parameter 和 $clog2。"""
    src = expr.replace("$clog2", "clog2")
    src = re.sub(r"(\d+)'[sS]?[dD](\d+)", r"\2", src)

    def ev(n):
        if isinstance(n, ast.Expression):
            return ev(n.body)
        if isinstance(n, ast.Constant) and isinstance(n.value, int):
            return n.value
        if isinstance(n, ast.Name):
            if n.id in params:
                return params[n.id]
            raise SpecError(f"不知道 {n.id!r} 的值 (在 {expr!r} 裡)")
        if isinstance(n, ast.BinOp) and type(n.op) in _BINOPS:
            return _BINOPS[type(n.op)](ev(n.left), ev(n.right))
        if isinstance(n, ast.UnaryOp) and isinstance(n.op, ast.USub):
            return -ev(n.operand)
        if isinstance(n, ast.Call) and getattr(n.func, "id", None) == "clog2" and len(n.args) == 1:
            v = ev(n.args[0])
            return 0 if v <= 1 else math.ceil(math.log2(v))
        raise SpecError(f"算不出 {expr!r}")

    return ev(ast.parse(src.strip(), mode="eval"))


def _strip_comments(src: str) -> str:
    src = re.sub(r"/\*.*?\*/", " ", src, flags=re.S)
    return re.sub(r"//[^\n]*", " ", src)


def _balanced(src: str, i: int) -> int:
    """src[i] 是 '('，回傳對應 ')' 的位置。"""
    depth = 0
    for j in range(i, len(src)):
        if src[j] == "(":
            depth += 1
        elif src[j] == ")":
            depth -= 1
            if depth == 0:
                return j
    raise SpecError("括號沒有對上")


def _split_top(s: str, sep: str) -> list[str]:
    out, depth, cur = [], 0, []
    for ch in s:
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        if ch == sep and depth == 0:
            out.append("".join(cur))
            cur = []
        else:
            cur.append(ch)
    out.append("".join(cur))
    return out


_DECL = re.compile(
    r"^\s*(input|output|inout)\b"
    r"((?:\s+(?:wire|reg|logic|signed|unsigned|var)\b)*)\s*"
    r"(\[[^\]]+\])?\s*(.*)$", re.S)


def parse_ports(path: Path, module: str, overrides: dict[str, int]) -> list[Port]:
    src = _strip_comments(path.read_text())
    m = re.search(rf"\bmodule\s+{re.escape(module)}\b", src)
    if not m:
        raise SpecError(f"{path}: 找不到 module {module}")
    end = src.find("endmodule", m.end())
    body = src[m.end(): end if end >= 0 else len(src)]

    params: dict[str, int] = {}
    i = 0
    if body.lstrip().startswith("#"):
        i = body.index("(")
        j = _balanced(body, i)
        _collect_params(body[i + 1: j], params)
        i = j + 1
    i = body.index("(", i)
    j = _balanced(body, i)
    header, rest = body[i + 1: j], body[j + 1:]
    _collect_params(rest, params)       # body 裡的 parameter / localparam
    params.update(overrides)

    order: list[str] = []
    decls: dict[str, Port] = {}

    def width_of(rng: str | None, name: str) -> int:
        if name in overrides:
            return overrides[name]
        if not rng:
            return 1
        msb, lsb = rng.strip("[] ").split(":")
        return abs(_eval_int(msb, params) - _eval_int(lsb, params)) + 1

    # ANSI 寫法: module m (input [3:0] a, b, output c);
    # 非 ANSI 寫法的 header 只有名字: module m (a, b, c);
    ansi = bool(re.search(r"\b(input|output|inout)\b", header))
    cur = None
    for piece in _split_top(header, ","):
        piece = piece.strip()
        if not piece:
            continue
        d = _DECL.match(piece)
        if d:
            cur = (d.group(1), d.group(3))
            name = re.findall(r"[A-Za-z_]\w*", d.group(4))[0]
        else:
            name = re.findall(r"[A-Za-z_]\w*", piece)[-1]
        order.append(name)
        if ansi and cur:
            decls[name] = Port(name, cur[0], width_of(cur[1], name))

    # 非 ANSI 寫法: module m (a, b); input [3:0] a; ...
    for stmt in rest.split(";"):
        d = _DECL.match(stmt)
        if not d:
            continue
        for nm in _split_top(d.group(4), ","):
            ids = re.findall(r"[A-Za-z_]\w*", nm.split("=")[0])
            if ids:
                decls[ids[0]] = Port(ids[0], d.group(1), width_of(d.group(3), ids[0]))

    missing = [n for n in order if n not in decls]
    if missing:
        raise SpecError(f"{path}: 找不到這些 port 的宣告: {', '.join(missing)}")
    return [decls[n] for n in order]


def _collect_params(s: str, params: dict[str, int]) -> None:
    for m in re.finditer(r"\b(?:parameter|localparam)\b([^;]*)", s):
        for assign in _split_top(m.group(1), ","):
            assign = re.sub(r"^\s*(?:parameter|localparam)\b", "", assign)
            a = re.match(r"\s*(?:integer\s+|int\s+|\[[^\]]*\]\s*)?([A-Za-z_]\w*)\s*=\s*(.+)", assign, re.S)
            if a:
                try:
                    params[a.group(1)] = _eval_int(a.group(2).strip().rstrip(")"), params)
                except (SpecError, SyntaxError):
                    pass


# ───────────────────────── 讀規格 ─────────────────────────

def load_spec(path: Path) -> list[Tb]:
    raw = tomllib.loads(path.read_text())
    base = {**DEFAULTS, **raw.get("defaults", {})}
    tbs = []
    for key, t in raw.get("tb", {}).items():
        opt = {**base, **{k: v for k, v in t.items() if k in DEFAULTS}}
        module = t.get("module", key)
        mode = t.get("mode", "comb")
        if mode not in MODES:
            raise SpecError(f"[tb.{key}] mode 要是 {', '.join(MODES)} 其中之一")

        dut = t.get("dut") or (f"{opt['rtl_dir']}/{module}.v" if opt["rtl_dir"] else None)
        ports = None
        if dut:
            dut_path = (path.parent / dut) if not Path(dut).is_absolute() else Path(dut)
            if not dut_path.exists():
                dut_path = Path(dut)
            if dut_path.exists():
                ports = parse_ports(dut_path, module, t.get("widths", {}))
            elif "dut" in t:
                raise SpecError(f"[tb.{key}] 找不到 dut 檔案 {dut}")

        tb = Tb(
            key=key, module=module, mode=mode,
            csv=t.get("csv", f"{opt['golden_dir']}/{module}.csv"),
            out=Path(t.get("out", f"{opt['out_dir']}/tb_{module}.v")),
            inputs=[Col.parse(c) for c in t["inputs"]] if "inputs" in t else [],
            outputs=[Col.parse(c) for c in t["outputs"]] if "outputs" in t else [],
            ports=ports, opt=opt,
        )
        _resolve(tb, t)
        tbs.append(tb)
    return tbs


def _resolve(tb: Tb, t: dict) -> None:
    clk = tb.opt["clock"]
    by_name = {p.name: p for p in tb.ports or []}

    if tb.ports is not None:
        # 沒寫 inputs/outputs 的話，照 DUT 宣告順序
        if "inputs" not in t:
            tb.inputs = [Col(p.name) for p in tb.ports if p.direction == "input"
                         and not (tb.mode != "comb" and p.name == clk)]
        if "outputs" not in t:
            tb.outputs = [Col(p.name) for p in tb.ports if p.direction == "output"]

    for kind, cols in (("input", tb.inputs), ("output", tb.outputs)):
        for c in cols:
            if c.info:
                if c.width is None:
                    raise SpecError(f"[tb.{tb.key}] info 欄位 #{c.name} 要寫寬度，例如 \"#{c.name}:2\"")
                continue
            p = by_name.get(c.name)
            if tb.ports is not None and p is None:
                raise SpecError(f"[tb.{tb.key}] {c.name} 不是 {tb.module} 的 port")
            if p is not None:
                if p.direction != kind:
                    raise SpecError(f"[tb.{tb.key}] {c.name} 在 DUT 裡是 {p.direction}，不是 {kind}")
                if c.width is not None and c.width != p.width:
                    raise SpecError(f"[tb.{tb.key}] {c.name}: 規格寫 {c.width} bit，DUT 是 {p.width} bit")
                c.width = p.width
            if c.width is None:
                raise SpecError(f"[tb.{tb.key}] {c.name} 不知道寬度 (給 dut 檔，或寫成 \"{c.name}:W\")")

    names = [c.name for c in tb.inputs + tb.outputs]
    dup = {n for n in names if names.count(n) > 1}
    if dup:
        raise SpecError(f"[tb.{tb.key}] 欄位重複: {', '.join(sorted(dup))}")
    if tb.mode != "comb" and any(c.name == clk for c in tb.inputs):
        raise SpecError(f"[tb.{tb.key}] {clk} 是時脈，不能放在 inputs")
    if not [c for c in tb.outputs if not c.info]:
        raise SpecError(f"[tb.{tb.key}] 沒有要檢查的 output")

    if tb.ports is not None:
        used = set(names) | ({clk} if tb.mode != "comb" else set())
        for p in tb.ports:
            if p.name in used:
                continue
            if p.direction == "input":
                tb.warnings.append(f"input {p.name} 不在 CSV 裡，固定接 0")
            elif p.direction == "output":
                tb.warnings.append(f"output {p.name} 不在 CSV 裡，不檢查")
        if tb.mode != "comb" and clk not in by_name:
            raise SpecError(f"[tb.{tb.key}] {tb.module} 沒有叫 {clk} 的 port (用 clock = \"...\" 設定)")


def csv_header(tb: Tb) -> list[str]:
    return ([c.name for c in tb.inputs]
            + [c.name if c.info else f"e_{c.name}" for c in tb.outputs] + ["name"])


# ───────────────────────── 產生 Verilog ─────────────────────────

def _decl(kind: str, width: int, names: list[str]) -> str:
    rng = f"[{width - 1}:0] " if width > 1 else ""
    return f"  {kind:<4} {rng:<8}{', '.join(names)};"


def _group_decls(kind: str, items: list[tuple[str, int]]) -> list[str]:
    out, groups = [], {}
    for name, w in items:
        groups.setdefault(w, []).append(name)
    for w, names in groups.items():
        for k in range(0, len(names), 6):
            out.append(_decl(kind, w, names[k:k + 6]))
    return out


def _chunks(xs, n):
    return [xs[i:i + n] for i in range(0, len(xs), n)]


def _line_buf_bytes(tb: Tb) -> int:
    n = 0
    for c in tb.inputs + tb.outputs:
        n += {"h": math.ceil(c.width / 4), "b": c.width, "d": len(str(2 ** c.width - 1))}[c.fmt] + 2
    n = (n + tb.opt["name_width"] + 8) * 2           # 留空間給空白、CRLF
    return max(256, 1 << (n - 1).bit_length())


def generate(tb: Tb) -> str:
    o = tb.opt
    clk, period, settle = o["clock"], o["period"], o["settle"]
    seq = tb.mode != "comb"
    ins = [c for c in tb.inputs if not c.info]
    outs = [c for c in tb.outputs if not c.info]
    infos = [c for c in tb.inputs + tb.outputs if c.info]
    cols = tb.inputs + tb.outputs
    n_fields = len(cols) + 1
    maxw = max(c.width for c in outs)
    sigw = max(len(c.name) for c in outs)

    extra_in = [p for p in (tb.ports or []) if p.direction == "input"
                and p.name not in {c.name for c in ins} and not (seq and p.name == clk)]
    extra_out = [p for p in (tb.ports or []) if p.direction != "input"
                 and p.name not in {c.name for c in outs}]

    L: list[str] = []
    a = L.append
    a(f"// 由 tbgen.py 產生，請改 spec 而不是改這個檔案")
    a(f"// mode: {tb.mode} — " + {
        "comb": "組合電路：套用輸入 → 等 settle → 檢查",
        "seq": "負緣套用輸入 → 正緣 DUT 取樣 → 等 settle → 檢查暫存器結果",
        "seq_pre": "負緣套用輸入 → 等 settle → 檢查 (正緣之前的組合輸出)；下一個正緣才寫入",
    }[tb.mode])
    a(f"// CSV ({tb.csv}) 欄位順序:")
    for chunk in _chunks(csv_header(tb), 8):
        a("//   " + ",".join(chunk))
    for w in tb.warnings:
        a(f"// 注意: {w}")
    a(f"`timescale {o['timescale']}")
    a("")
    a(f"module tb_{tb.module};")

    a("  // DUT 輸入 (CSV 讀到 c_* 之後，在對的時間點才 apply)")
    L += _group_decls("reg", [(c.name, c.width) for c in ins] + [(p.name, p.width) for p in extra_in])
    L += _group_decls("reg", [(f"c_{c.name}", c.width) for c in ins])
    a("  // DUT 輸出")
    L += _group_decls("wire", [(c.name, c.width) for c in outs] + [(p.name, p.width) for p in extra_out])
    a("  // 期望值 (x = 不在乎)")
    L += _group_decls("reg", [(f"e_{c.name}", c.width) for c in outs])
    if infos:
        a("  // 只用來印出的欄位")
        L += _group_decls("reg", [(f"i_{c.name}", c.width) for c in infos])
    a("")
    a(f"  reg [8*{o['name_width']}-1:0] name;")
    a(f"  reg [8*{_line_buf_bytes(tb)}-1:0] line;")
    a("  integer fd, n, lineno, errors, line_bad;")
    a("")
    if seq:
        a(f"  reg {clk} = 0;")
        half = period // 2 if period % 2 == 0 else period / 2
        a(f"  always #{half} {clk} = ~{clk};")
        a("")

    # DUT 實例
    if tb.ports is not None:
        conns = [p.name for p in tb.ports]
    else:
        conns = ([clk] if seq else []) + [c.name for c in ins] + [c.name for c in outs]
    a(f"  {tb.module} u_{tb.module} (")
    a(",\n".join(f"    .{p}({p})" for p in conns))
    a("  );")
    a("")

    # 比對函式
    a("  // want 裡的 x/z bit 視為不在乎")
    a("  function match;")
    a(f"    input [{maxw - 1}:0] got, want;")
    a("    begin")
    a("      match = ((got ^ want) === (want ^ want));")
    a("    end")
    a("  endfunction")
    a("")
    a("  task check;")
    a(f"    input [8*{sigw}-1:0] sig;")
    a(f"    input [{maxw - 1}:0] got, want;")
    a("    begin")
    a("      if (!match(got, want)) begin")
    a("        if (!line_bad)")
    a('          $display("FAIL line %0d (%0s)", lineno, name);')
    a("        line_bad = 1;")
    a('        $display("  %0s: got=%0h expected=%0h", sig, got, want);')
    a("      end")
    a("    end")
    a("  endtask")
    a("")

    a("  task apply_inputs;")
    a("    begin")
    for c in ins:
        a(f"      {c.name} = c_{c.name};")
    if not ins:
        a("      ;")
    a("    end")
    a("  endtask")
    a("")

    a("  task check_outputs;")
    a("    begin")
    a("      line_bad = 0;")
    for c in outs:
        a(f'      check({_q(c.name)}, {c.name}, e_{c.name});')
    a("      if (line_bad) begin")
    a("        errors = errors + 1;")
    pre = "  in  "
    for chunk in _chunks(ins, 5):
        fmt = " ".join(f"{c.name}=%{'b' if c.width == 1 else 'h'}" for c in chunk)
        a(f'        $display("{pre}{fmt}", {", ".join(c.name for c in chunk)});')
        pre = "      "
    for chunk in _chunks(infos, 5):
        fmt = " ".join(f"{c.name}=%h" for c in chunk)
        a(f'        $display("  info {fmt}", {", ".join(f"i_{c.name}" for c in chunk)});')
    a("      end")
    a("    end")
    a("  endtask")
    a("")

    # 主流程
    a("  initial begin")
    for c in ins:
        a(f"    {c.name} = 0;")
    for p in extra_in:
        a(f"    {p.name} = 0;")
    if o["vcd"]:
        a(f'    $dumpfile("{o["vcd"].format(module=tb.module)}");')
        a(f"    $dumpvars(0, tb_{tb.module});")
    a("")
    a(f'    fd = $fopen("{tb.csv}", "r");')
    a("    if (fd == 0) begin")
    if o["fatal"]:
        a(f'      $fatal(1, "cannot open {tb.csv}");')
    else:
        a(f'      $display("cannot open {tb.csv}");')
        a("      $finish;")
    a("    end")
    a("")
    a("    n = $fgets(line, fd);   // 跳過 header")
    a("    lineno = 1;")
    a("    errors = 0;")
    a("")
    a("    while ($fgets(line, fd)) begin")
    a("      lineno = lineno + 1;")
    targets = [f"c_{c.name}" if not c.info else f"i_{c.name}" for c in tb.inputs] + \
              [f"e_{c.name}" if not c.info else f"i_{c.name}" for c in tb.outputs] + ["name"]
    fmt = ",".join(FMTS[c.fmt] for c in cols) + ",%s"
    a("      n = $sscanf(line,")
    a(f'        "{fmt}",')
    tchunks = _chunks(targets, 5)
    for k, chunk in enumerate(tchunks):
        a("        " + ", ".join(chunk) + ("," if k < len(tchunks) - 1 else ");"))
    a("")
    a(f"      if (n == {n_fields}) begin")
    if tb.mode == "comb":
        a("        apply_inputs;")
        a(f"        #{settle};")
        a("        check_outputs;")
        a(f"        #{period - settle};")
    elif tb.mode == "seq":
        a(f"        @(negedge {clk});   // 負緣改輸入，避開正緣的 race")
        a("        apply_inputs;")
        a(f"        @(posedge {clk});   // DUT 在這個正緣取樣")
        a(f"        #{settle};          // 等 non-blocking assignment 更新完")
        a("        check_outputs;")
    else:
        a(f"        @(negedge {clk});")
        a("        apply_inputs;")
        a(f"        #{settle};          // 組合輸出穩定，下一個正緣才寫入")
        a("        check_outputs;")
    a("      end else if (n > 0) begin")
    a(f'        $display("line %0d: parse error, got %0d of {n_fields} fields", lineno, n);')
    a("        errors = errors + 1;")
    a("      end")
    a("    end")
    a("")
    if tb.mode == "seq_pre":
        a(f"    @(posedge {clk});   // 讓最後一列也寫進去")
        a(f"    #{settle};")
    a("    $fclose(fd);")
    if o["fatal"]:
        a("    if (errors != 0)")
        a('      $fatal(1, "done, %0d errors", errors);')
        a('    $display("done, 0 errors");')
    else:
        a('    $display("done, %0d errors", errors);')
    a("    $finish;")
    a("  end")
    a("endmodule")
    return "\n".join(L) + "\n"


def _q(s: str) -> str:
    return '"' + s + '"'


def check_csv(tb: Tb, root: Path) -> None:
    """golden CSV 已經存在的話，檢查 header 欄位數有沒有對上。"""
    p = root / tb.csv
    if not p.exists():
        return
    with p.open() as f:
        head = f.readline().strip()
    got = [h.strip() for h in head.split(",")]
    want = csv_header(tb)
    if len(got) != len(want):
        tb.warnings.append(f"{tb.csv} header 有 {len(got)} 欄，spec 是 {len(want)} 欄")
    elif [g.lower() for g in got] != [w.lower() for w in want]:
        diff = [f"{g}≠{w}" for g, w in zip(got, want) if g.lower() != w.lower()]
        tb.warnings.append(f"{tb.csv} header 名稱不同 (只是提醒): {', '.join(diff[:6])}")


# ───────────────────────── CLI ─────────────────────────

def main() -> int:
    ap = argparse.ArgumentParser(description="CSV 驅動的 Verilog testbench 產生器")
    ap.add_argument("spec", type=Path)
    ap.add_argument("names", nargs="*", help="只產生這些 tb (預設全部)")
    ap.add_argument("--header", action="store_true", help="只印出 CSV header")
    ap.add_argument("--stdout", action="store_true", help="印到 stdout，不寫檔")
    ap.add_argument("--root", type=Path, default=Path("."), help="輸出路徑的基準目錄 (預設 .)")
    args = ap.parse_args()

    try:
        tbs = load_spec(args.spec)
    except (SpecError, KeyError, tomllib.TOMLDecodeError) as e:
        print(f"tbgen: {e}", file=sys.stderr)
        return 1

    if args.names:
        unknown = set(args.names) - {t.key for t in tbs}
        if unknown:
            print(f"tbgen: spec 裡沒有: {', '.join(sorted(unknown))}", file=sys.stderr)
            return 1
        tbs = [t for t in tbs if t.key in args.names]

    for tb in tbs:
        if args.header:
            print(f"# {tb.key}\n" + ",".join(csv_header(tb)))
            continue
        check_csv(tb, args.root)
        text = generate(tb)
        for w in tb.warnings:
            print(f"tbgen: {tb.key}: {w}", file=sys.stderr)
        if args.stdout:
            sys.stdout.write(text)
        else:
            out = args.root / tb.out
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_text(text)
            print(f"wrote {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
