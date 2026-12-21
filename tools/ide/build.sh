#!/usr/bin/env bash
# Builds the SLM32 IDE.
#   tools/ide/build.sh          -> tools/ide/web/ide.wasm (serve tools/ide/web/ over http)
#   tools/ide/build.sh --single -> also tools/ide/dist/slm32-ide.html, one file
#                                  with everything inside; opens from file://
#   tools/ide/build.sh --site   -> also tools/ide/site/ide/, the files the
#                                  Cloudflare Worker serves (wrangler.toml)
# Needs cargo and rustc with the wasm32-unknown-unknown target (the nix dev
# shell has it), and python3 for --single.
set -euo pipefail
cd "$(dirname "$0")"

cargo build --manifest-path ../Cargo.toml -p ide --target wasm32-unknown-unknown --release
cp ../target/wasm32-unknown-unknown/release/ide.wasm web/ide.wasm
echo "built web/ide.wasm ($(wc -c < web/ide.wasm | tr -d ' ') bytes)"

if [ "${1:-}" = "--site" ]; then
    rm -rf site
    mkdir -p site/ide
    cp -R web/index.html web/style.css web/blocks.js web/ide.js web/ide.wasm web/examples site/ide/
    echo "built site/ide/ ($(ls site/ide | tr '\n' ' '))"
fi

if [ "${1:-}" = "--single" ]; then
    mkdir -p dist
    python3 - <<'EOF'
import base64, json, pathlib
web = pathlib.Path("web")
html = (web / "index.html").read_text()
css = (web / "style.css").read_text()
blocks = (web / "blocks.js").read_text()
js = (web / "ide.js").read_text()
wasm = base64.b64encode((web / "ide.wasm").read_bytes()).decode()
examples = {p.name: p.read_text() for p in sorted((web / "examples").iterdir()) if p.is_file()}
def script(src):
    return "<script>\n" + src.replace("</script", "<\\/script") + "</script>"
for tag in ['<link rel="stylesheet" href="style.css">', '<script src="blocks.js"></script>', '<script src="ide.js"></script>']:
    assert tag in html, tag
html = html.replace('<link rel="stylesheet" href="style.css">', "<style>\n" + css + "</style>")
html = html.replace('<script src="blocks.js"></script>', script(blocks))
inline = (
    "<script>window.IDE_WASM_BASE64 = " + json.dumps(wasm) + ";\n"
    "window.IDE_EXAMPLES = " + json.dumps(examples).replace("</", "<\\/") + ";</script>\n"
    + script(js)
)
html = html.replace('<script src="ide.js"></script>', inline)
pathlib.Path("dist/slm32-ide.html").write_text(html)
print(f"built dist/slm32-ide.html ({len(html)} bytes)")
EOF
fi
