//! The reader's corpus (`reader/`), compiled into the Exact arm: a packaged app and an iPhone have no repo beside them.
//! Exact lets a provider read only files that lie inside a crate it names, so this crate sits at `dataset/`: inside
//! `reader/` it would travel into the bundle of every arm that copies that folder.

use std::path::Path;

const SERIES: &str = include_str!("reader/series.csv");

const CHAPTERS: [(&str, &str); 30] = [
    (
        "ch00-00-introduction.md",
        include_str!("reader/chapters/ch00-00-introduction.md"),
    ),
    (
        "ch01-00-getting-started.md",
        include_str!("reader/chapters/ch01-00-getting-started.md"),
    ),
    (
        "ch01-01-installation.md",
        include_str!("reader/chapters/ch01-01-installation.md"),
    ),
    (
        "ch01-02-hello-world.md",
        include_str!("reader/chapters/ch01-02-hello-world.md"),
    ),
    (
        "ch01-03-hello-cargo.md",
        include_str!("reader/chapters/ch01-03-hello-cargo.md"),
    ),
    (
        "ch02-00-guessing-game-tutorial.md",
        include_str!("reader/chapters/ch02-00-guessing-game-tutorial.md"),
    ),
    (
        "ch03-00-common-programming-concepts.md",
        include_str!("reader/chapters/ch03-00-common-programming-concepts.md"),
    ),
    (
        "ch03-01-variables-and-mutability.md",
        include_str!("reader/chapters/ch03-01-variables-and-mutability.md"),
    ),
    (
        "ch03-02-data-types.md",
        include_str!("reader/chapters/ch03-02-data-types.md"),
    ),
    (
        "ch03-03-how-functions-work.md",
        include_str!("reader/chapters/ch03-03-how-functions-work.md"),
    ),
    (
        "ch03-04-comments.md",
        include_str!("reader/chapters/ch03-04-comments.md"),
    ),
    (
        "ch03-05-control-flow.md",
        include_str!("reader/chapters/ch03-05-control-flow.md"),
    ),
    (
        "ch04-00-understanding-ownership.md",
        include_str!("reader/chapters/ch04-00-understanding-ownership.md"),
    ),
    (
        "ch04-01-what-is-ownership.md",
        include_str!("reader/chapters/ch04-01-what-is-ownership.md"),
    ),
    (
        "ch04-02-references-and-borrowing.md",
        include_str!("reader/chapters/ch04-02-references-and-borrowing.md"),
    ),
    (
        "ch04-03-slices.md",
        include_str!("reader/chapters/ch04-03-slices.md"),
    ),
    (
        "ch05-00-structs.md",
        include_str!("reader/chapters/ch05-00-structs.md"),
    ),
    (
        "ch05-01-defining-structs.md",
        include_str!("reader/chapters/ch05-01-defining-structs.md"),
    ),
    (
        "ch05-02-example-structs.md",
        include_str!("reader/chapters/ch05-02-example-structs.md"),
    ),
    (
        "ch05-03-method-syntax.md",
        include_str!("reader/chapters/ch05-03-method-syntax.md"),
    ),
    (
        "ch06-00-enums.md",
        include_str!("reader/chapters/ch06-00-enums.md"),
    ),
    (
        "ch06-01-defining-an-enum.md",
        include_str!("reader/chapters/ch06-01-defining-an-enum.md"),
    ),
    (
        "ch06-02-match.md",
        include_str!("reader/chapters/ch06-02-match.md"),
    ),
    (
        "ch06-03-if-let.md",
        include_str!("reader/chapters/ch06-03-if-let.md"),
    ),
    (
        "ch07-00-managing-growing-projects-with-packages-crates-and-modules.md",
        include_str!(
            "reader/chapters/ch07-00-managing-growing-projects-with-packages-crates-and-modules.md"
        ),
    ),
    (
        "ch07-01-packages-and-crates.md",
        include_str!("reader/chapters/ch07-01-packages-and-crates.md"),
    ),
    (
        "ch07-02-defining-modules-to-control-scope-and-privacy.md",
        include_str!("reader/chapters/ch07-02-defining-modules-to-control-scope-and-privacy.md"),
    ),
    (
        "ch07-03-paths-for-referring-to-an-item-in-the-module-tree.md",
        include_str!(
            "reader/chapters/ch07-03-paths-for-referring-to-an-item-in-the-module-tree.md"
        ),
    ),
    (
        "ch07-04-bringing-paths-into-scope-with-the-use-keyword.md",
        include_str!("reader/chapters/ch07-04-bringing-paths-into-scope-with-the-use-keyword.md"),
    ),
    (
        "ch07-05-separating-modules-into-different-files.md",
        include_str!("reader/chapters/ch07-05-separating-modules-into-different-files.md"),
    ),
];

/// Writes the corpus under `dir`, replacing what an older build left there.
pub fn write(dir: &Path) -> std::io::Result<()> {
    let chapters = dir.join("chapters");
    if chapters.exists() {
        std::fs::remove_dir_all(&chapters)?;
    }
    std::fs::create_dir_all(&chapters)?;
    for (name, text) in CHAPTERS {
        std::fs::write(chapters.join(name), text)?;
    }
    std::fs::write(dir.join("series.csv"), SERIES)
}
