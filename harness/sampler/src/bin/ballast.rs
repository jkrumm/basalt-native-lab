//! Test helper of the footprint control: prints "ready", then on each stdin line `alloc <MiB>` allocates and touches that much
//! (kept until exit) and prints "done". Exits when stdin closes.
use std::io::{BufRead, Write};

fn main() {
    let mut kept: Vec<Vec<u64>> = Vec::new();
    println!("ready");
    let _ = std::io::stdout().flush();
    for line in std::io::stdin().lock().lines().map_while(Result::ok) {
        let Some(mib) = line
            .strip_prefix("alloc ")
            .and_then(|n| n.trim().parse::<usize>().ok())
        else {
            continue;
        };
        // Distinct words in every page, so the pages are dirty and do not compress to nothing.
        let words = mib * 1024 * 1024 / 8;
        let mut x = 0x9E37_79B9_7F4A_7C15u64;
        kept.push(
            (0..words)
                .map(|_| {
                    x = x
                        .wrapping_mul(6_364_136_223_846_793_005)
                        .wrapping_add(1_442_695_040_888_963_407);
                    x
                })
                .collect(),
        );
        println!("done");
        let _ = std::io::stdout().flush();
    }
}
