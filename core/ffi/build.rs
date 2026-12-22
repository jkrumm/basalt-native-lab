//! Compiles the signpost shim on Apple targets.
// The signposts are the C macros of <os/signpost.h>, which Rust cannot call: a small shim is the supported way to emit them.
fn main() {
    println!("cargo:rerun-if-changed=c/signpost.c");
    if std::env::var("CARGO_CFG_TARGET_VENDOR").is_ok_and(|vendor| vendor == "apple") {
        cc::Build::new()
            .file("c/signpost.c")
            .compile("lab_ffi_signpost");
    }
}
