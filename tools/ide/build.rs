//! Finds the Lisp runtime, `tools/lispc/rt/*.asm`, and puts every file in the
//! wasm (`$OUT_DIR/rt_files.rs`, used by src/rt.rs). A new file there needs no
//! change here: it is picked up on the next build.

use std::{env, fs, path::Path};

fn main() {
    let manifest = env::var("CARGO_MANIFEST_DIR").unwrap();
    let dir = Path::new(&manifest).join("../lispc/rt");
    println!("cargo:rerun-if-changed={}", dir.display());

    let mut files: Vec<_> = fs::read_dir(&dir)
        .map(|it| {
            it.filter_map(|e| e.ok().map(|e| e.path()))
                .filter(|p| p.extension().is_some_and(|x| x == "asm"))
                .collect()
        })
        .unwrap_or_default();
    files.sort();

    let mut out = String::from("pub const FILES: &[(&str, &str)] = &[\n");
    for path in &files {
        println!("cargo:rerun-if-changed={}", path.display());
        let name = path.file_name().unwrap().to_string_lossy();
        let abs = fs::canonicalize(path).unwrap();
        out += &format!(
            "    ({:?}, include_str!({:?})),\n",
            format!("rt/{name}"),
            abs
        );
    }
    out += "];\n";
    fs::write(
        Path::new(&env::var("OUT_DIR").unwrap()).join("rt_files.rs"),
        out,
    )
    .unwrap();
}
