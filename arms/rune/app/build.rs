fn main() {
    println!("cargo:rerun-if-changed=src/lab.c");
    if std::env::var("CARGO_CFG_TARGET_VENDOR").as_deref() == Ok("apple") {
        cc::Build::new().file("src/lab.c").compile("lab_port");
        println!("cargo:rerun-if-changed=src/due.m");
        cc::Build::new()
            .file("src/due.m")
            .flag("-fobjc-arc")
            .compile("lab_due");
        let ui = if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("ios") {
            "UIKit"
        } else {
            "AppKit"
        };
        for framework in ["Foundation", "UserNotifications", ui] {
            println!("cargo:rustc-link-lib=framework={framework}");
        }
    }
}
