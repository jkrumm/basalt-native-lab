//! Compiles the signpost shim on macOS.
// The signposts are the C macros of <os/signpost.h>: a small shim is the supported way to emit them.
fn main() {
    println!("cargo:rerun-if-changed=src/signpost.c");
    if std::env::var("CARGO_CFG_TARGET_OS").is_ok_and(|os| os == "macos") {
        cc::Build::new()
            .file("src/signpost.c")
            .compile("lab_signpost");
    }
}
