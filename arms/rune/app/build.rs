fn main() {
    println!("cargo:rerun-if-changed=src/lab.c");
    if std::env::var("CARGO_CFG_TARGET_VENDOR").as_deref() == Ok("apple") {
        cc::Build::new().file("src/lab.c").compile("lab_port");
    }
}
