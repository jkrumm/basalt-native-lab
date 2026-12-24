//! Compiles core/ffi's signpost shim, so every arm emits the same two events (PROTOCOL.md section 4).
use std::path::PathBuf;

fn main() {
    // nsh may build a generated copy of this manifest; `nsh-source-dir` then names the real crate folder.
    let manifest = std::env::var("CARGO_MANIFEST_DIR").unwrap();
    let dir = std::fs::read_to_string(format!("{manifest}/nsh-source-dir"))
        .map_or_else(|_| PathBuf::from(&manifest), |d| PathBuf::from(d.trim()));
    let shim = dir.join("../../../../../core/ffi/c/signpost.c");
    println!("cargo:rerun-if-changed={}", shim.display());
    if std::env::var("CARGO_CFG_TARGET_VENDOR").is_ok_and(|vendor| vendor == "apple") {
        cc::Build::new().file(shim).compile("lab_nsh_signpost");
    }
}
