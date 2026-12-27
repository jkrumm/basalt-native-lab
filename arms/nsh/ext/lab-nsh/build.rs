//! Compiles core/ffi's signpost shim, so every arm emits the same two events (PROTOCOL.md section 4), and the port's own C.
use std::path::PathBuf;

fn main() {
    // nsh may build a generated copy of this manifest; `nsh-source-dir` then names the real crate folder.
    let manifest = std::env::var("CARGO_MANIFEST_DIR").unwrap();
    println!("cargo:rerun-if-changed=nsh-source-dir");
    let dir = std::fs::read_to_string(format!("{manifest}/nsh-source-dir"))
        .map_or_else(|_| PathBuf::from(&manifest), |d| PathBuf::from(d.trim()));
    let sources = [
        dir.join("../../../../core/ffi/c/signpost.c"),
        dir.join("src/port.c"),
    ];
    for source in &sources {
        println!("cargo:rerun-if-changed={}", source.display());
    }
    if std::env::var("CARGO_CFG_TARGET_VENDOR").is_ok_and(|vendor| vendor == "apple") {
        cc::Build::new().files(&sources).compile("lab_nsh_port");
        println!("cargo:rustc-link-lib=framework=UserNotifications");
    }
}
