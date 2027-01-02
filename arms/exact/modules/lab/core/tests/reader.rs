//! The Reader's blocks, highlighting and find, on samples and on the real corpus.

#![expect(clippy::expect_used, reason = "a test fails by panicking")]

use exact_lab::{Kind, Section, blocks, find, sections};

fn corpus() -> Vec<Section> {
    let dir = tempfile::tempdir().expect("a folder");
    lab_corpus::write(dir.path()).expect("the corpus is written");
    let chapters = lab_core::reader::chapters(dir.path()).expect("the chapters read");
    sections(chapters.iter().map(|c| c.text.as_str()))
}

#[test]
fn a_block_keeps_its_inline_marks_and_loses_its_links() {
    let parsed = blocks(
        "## A [`title`][t]\n\nSee the [long\nname][t], *it* and `v[0]` or [t].\n\n[t]: https://example.org\n",
    );
    assert_eq!(parsed.len(), 2);
    assert_eq!(parsed[0].pieces[0].md, "A `title`");
    assert_eq!(parsed[0].pieces[0].plain, "A title");
    assert_eq!(
        parsed[1].pieces[0].md,
        "See the long name, *it* and `v[0]` or t."
    );
    assert_eq!(
        parsed[1].pieces[0].plain,
        "See the long name, it and v[0] or t."
    );
}

#[test]
fn lists_quotes_tables_and_fences_are_blocks() {
    let parsed = blocks(
        "- one\n  still one\n  - two\n\n1. three\n\n> said\n>\n> - so\n\n| a | b |\n| - | - |\n| 1 | 2 |\n\n```rust,ignore\nlet a = \"x\"; // y\n```\n",
    );
    let kinds: Vec<_> = parsed.iter().map(|b| (b.kind, b.quote, b.level)).collect();
    assert_eq!(
        kinds,
        [
            (Kind::Item, false, 0),
            (Kind::Item, false, 1),
            (Kind::Item, false, 0),
            (Kind::Paragraph, true, 0),
            (Kind::Item, true, 0),
            (Kind::Head, false, 0),
            (Kind::Row, false, 0),
            (Kind::Code, false, 0),
        ]
    );
    assert_eq!(parsed[0].pieces[0].plain, "one still one");
    assert_eq!(parsed[2].marker, "1.");
    assert_eq!(parsed[6].pieces[1].plain, "2");
    let spans: Vec<_> = parsed[7].pieces[0]
        .spans
        .iter()
        .map(|s| (s.name, s.start, s.end))
        .collect();
    assert_eq!(spans, [("kw", 0, 3), ("str", 8, 11), ("com", 13, 17)]);
}

#[test]
fn typescript_is_highlighted() {
    let parsed = blocks("```ts\nconst n: number = parse('😀', 42)\n```\n");
    let names: Vec<_> = parsed[0].pieces[0]
        .spans
        .iter()
        .map(|s| (s.name, s.start, s.end))
        .collect();
    // The emoji is two UTF-16 units.
    assert_eq!(
        names,
        [
            ("kw", 0, 5),
            ("kw", 9, 15),
            ("fun", 18, 23),
            ("str", 24, 28),
            ("num", 30, 32)
        ]
    );
}

#[test]
fn find_counts_ignores_case_and_wraps() {
    let document = sections(["## One\n\nRust and rust.\n\n## Two\n\nRUST\n"]);
    let first = find(&document, "rust", 0);
    assert_eq!(first.count, 3);
    let last = find(&document, "rust", -1);
    assert_eq!(last.index, 2);
    assert_eq!(
        last.hit.map(|h| (h.section, h.block, h.start, h.end)),
        Some((1, 1, 0, 4))
    );
    assert_eq!(find(&document, "rust", 3).hit, first.hit);
    assert_eq!(find(&document, "", 0).count, 0);
    assert_eq!(find(&document, "absent", 5).hit, None);
}

#[test]
fn the_corpus_becomes_rows_with_headings_code_lists_quotes_and_tables() {
    let document = corpus();
    assert!(document.len() > 50, "{}", document.len());
    let all: Vec<_> = document.iter().flat_map(|s| &s.blocks).collect();
    for kind in [
        Kind::Heading,
        Kind::Paragraph,
        Kind::Item,
        Kind::Code,
        Kind::Head,
        Kind::Row,
    ] {
        assert!(all.iter().any(|b| b.kind == kind), "{kind:?}");
    }
    assert!(all.iter().any(|b| b.quote));
    assert!(
        all.iter()
            .flat_map(|b| &b.pieces)
            .any(|p| !p.spans.is_empty())
    );
    // Apple's text layout declines a longer string.
    assert!(
        all.iter()
            .flat_map(|b| &b.pieces)
            .all(|p| p.plain.encode_utf16().count() < 10_000)
    );
    let words: usize = all
        .iter()
        .flat_map(|b| &b.pieces)
        .map(|p| p.plain.split_whitespace().count())
        .sum();
    assert!(words > 45_000, "{words}");
    assert!(find(&document, "ownership", 0).count > 50);
}

#[test]
fn the_series_is_a_year() {
    let dir = tempfile::tempdir().expect("a folder");
    lab_corpus::write(dir.path()).expect("the corpus is written");
    assert_eq!(
        lab_core::reader::series(dir.path())
            .expect("the series reads")
            .len(),
        365
    );
}
