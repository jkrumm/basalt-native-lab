//! Every method of the surface, on a dataset of five photos the test generates.

#![expect(
    clippy::unwrap_used,
    reason = "the fixture's helpers are test code outside a #[test] function"
)]

use lab_ffi::{Card, Control, Core, CoreError, Screen};
use std::path::Path;
use std::sync::Arc;
use tempfile::TempDir;

const IDS: [&str; 5] = ["p0", "p1", "p2", "p3", "p4"];

fn jpeg(width: u32, height: u32, shade: u8) -> Vec<u8> {
    let mut out = Vec::new();
    let pixels = vec![shade; (width * height * 3) as usize];
    image::codecs::jpeg::JpegEncoder::new(&mut out)
        .encode(&pixels, width, height, image::ExtendedColorType::Rgb8)
        .unwrap();
    out
}

fn write_dataset(dir: &Path) {
    std::fs::create_dir_all(dir.join("images")).unwrap();
    std::fs::create_dir_all(dir.join("reader/chapters")).unwrap();
    let images: Vec<String> = (0u8..)
        .zip(IDS)
        .map(|(i, id)| {
            let bytes = jpeg(400, 300, 40 * i);
            std::fs::write(dir.join(format!("images/{id}.jpg")), &bytes).unwrap();
            format!(
                r#"{{"id":"{id}","url":"https://example.com/{id}.jpg","sha256":"{}","bytes":{},"author":"Author {i}","authorUrl":"https://example.com/a","landingUrl":"https://example.com/l","licence":"https://example.com/by","title":"Photo {i}"}}"#,
                lab_core::dataset::sha256_hex(&bytes),
                bytes.len()
            )
        })
        .collect();
    let manifest = format!(
        r#"{{"count":5,"totalBytes":0,"images":[{}]}}"#,
        images.join(",")
    );
    std::fs::write(dir.join("manifest.json"), manifest).unwrap();
    std::fs::write(
        dir.join("reader/chapters/ch01.md"),
        "# One\n\nfirst words\n",
    )
    .unwrap();
    std::fs::write(dir.join("reader/chapters/ch02.md"), "# Two\n\nmore\n").unwrap();
    std::fs::write(
        dir.join("reader/series.csv"),
        "date,value\n2026-01-01,1.5\n2026-01-02,2\n",
    )
    .unwrap();
}

struct Lab {
    dir: TempDir,
    core: Arc<Core>,
}

fn open(dir: &Path) -> Result<Arc<Core>, CoreError> {
    let path = |name: &str| dir.join(name).to_str().unwrap().to_owned();
    Core::open(path("data/lab.db"), path("dataset"), path("cache"))
}

fn lab() -> Lab {
    let dir = tempfile::tempdir().unwrap();
    write_dataset(&dir.path().join("dataset"));
    let core = open(dir.path()).unwrap();
    Lab { dir, core }
}

fn card(core: &Core, column: u32, id: u32) -> Card {
    core.cards(column)
        .unwrap()
        .into_iter()
        .find(|c| c.id == id)
        .unwrap()
}

#[test]
fn the_catalogue_pages_in_manifest_order() {
    let Lab { core, dir: _dir } = lab();
    assert_eq!(core.catalogue_count().unwrap(), 5);
    let page = core.catalogue_page(1, 3).unwrap();
    assert_eq!(
        page.iter().map(|p| p.id.as_str()).collect::<Vec<_>>(),
        ["p1", "p2", "p3"]
    );
    assert_eq!(core.catalogue_page(4, 10).unwrap().len(), 1);
    let photo = core.photo("p1".into()).unwrap();
    assert_eq!(photo, page[0]);
    assert_eq!(
        (photo.author.as_str(), photo.title.as_str()),
        ("Author 1", "Photo 1")
    );
    assert!(photo.bytes > 0);
    assert!(matches!(
        core.photo("nope".into()),
        Err(CoreError::NotFound(_))
    ));
}

#[test]
fn a_thumbnail_is_a_file_of_the_asked_size_and_is_reused() {
    let Lab { core, dir } = lab();
    let path = core.thumb_path("p2".into(), 100).unwrap();
    assert!(Path::new(&path).starts_with(dir.path().join("cache")));
    let thumb = imageio::decode(&std::fs::read(&path).unwrap()).unwrap();
    assert_eq!((thumb.width, thumb.height), (100, 75));

    // A hit does not read the original.
    std::fs::remove_file(dir.path().join("dataset/images/p2.jpg")).unwrap();
    assert_eq!(core.thumb_path("p2".into(), 100).unwrap(), path);
    assert!(matches!(
        core.thumb_path("p2".into(), 50),
        Err(CoreError::Dataset(_))
    ));
    assert!(matches!(
        core.thumb_path("p1".into(), 0),
        Err(CoreError::Image(_))
    ));
    assert!(matches!(
        core.thumb_path("nope".into(), 50),
        Err(CoreError::NotFound(_))
    ));
}

#[test]
fn board_edits_undo_and_redo() {
    let Lab { core, dir: _dir } = lab();
    let columns = core.columns().unwrap();
    assert_eq!(
        columns.iter().map(|c| c.title.as_str()).collect::<Vec<_>>(),
        ["Backlog", "Todo", "Doing", "Done"]
    );
    let (from, to) = (columns[0].id, columns[2].id);
    let before = core.cards(from).unwrap();
    assert_eq!(before.len(), 200);
    let id = before[3].id;

    core.move_card(id, to, 1).unwrap();
    assert_eq!(core.cards(to).unwrap()[1].id, id);
    core.rename_card(id, "Neu: 日本語".into()).unwrap();
    assert_eq!(card(&core, to, id).title, "Neu: 日本語");
    core.set_card_estimate(id, Some(13)).unwrap();
    assert_eq!(card(&core, to, id).estimate, Some(13));
    core.set_card_estimate(id, None).unwrap();
    assert_eq!(card(&core, to, id).estimate, None);
    let copy = core.duplicate_card(id).unwrap();
    assert_eq!(core.cards(to).unwrap()[2].id, copy);
    core.delete_card(id).unwrap();
    assert_eq!(core.cards(to).unwrap().len(), 201);
    let after = core.cards(to).unwrap();

    for _ in 0..6 {
        assert!(core.undo().unwrap());
    }
    assert!(!core.undo().unwrap());
    assert_eq!(core.cards(from).unwrap(), before);
    for _ in 0..6 {
        assert!(core.redo().unwrap());
    }
    assert!(!core.redo().unwrap());
    assert_eq!(core.cards(to).unwrap(), after);
}

#[test]
fn a_due_date_crosses_the_surface() {
    let Lab { core, dir: _dir } = lab();
    let seeded = core.cards(1).unwrap();
    assert!(seeded.iter().all(|c| c.due.is_some() == (c.id % 5 == 0)));
    core.set_card_due(1, Some("2027-01-05".into())).unwrap();
    assert_eq!(card(&core, 1, 1).due.as_deref(), Some("2027-01-05"));
    core.set_card_due(1, None).unwrap();
    assert_eq!(card(&core, 1, 1).due, None);
    assert!(core.undo().unwrap());
    assert_eq!(card(&core, 1, 1).due.as_deref(), Some("2027-01-05"));
    assert!(matches!(
        core.set_card_due(1, Some("tomorrow".into())),
        Err(CoreError::InvalidDue(_))
    ));
}

#[test]
fn board_errors_name_their_kind() {
    let Lab { core, dir: _dir } = lab();
    assert!(matches!(
        core.set_card_estimate(1, Some(14)),
        Err(CoreError::InvalidEstimate(14))
    ));
    assert!(matches!(
        core.rename_card(9_999, "x".into()),
        Err(CoreError::NotFound(_))
    ));
    assert!(matches!(
        core.move_card(1, 9, 0),
        Err(CoreError::NotFound(_))
    ));
    assert!(core.cards(9).unwrap().is_empty());
}

#[test]
fn the_reader_lists_chapters_and_points() {
    let Lab { core, dir: _dir } = lab();
    let chapters = core.reader_chapters().unwrap();
    assert_eq!(
        chapters
            .iter()
            .map(|c| (c.file.as_str(), c.title.as_str(), c.words))
            .collect::<Vec<_>>(),
        [("ch01.md", "One", 4), ("ch02.md", "Two", 3)]
    );
    let second = core.reader_chapter(1).unwrap();
    assert_eq!(
        (second.title.as_str(), second.text.as_str()),
        ("Two", "# Two\n\nmore\n")
    );
    assert!(matches!(
        core.reader_chapter(2),
        Err(CoreError::NotFound(_))
    ));
    let series = core.reader_series().unwrap();
    assert_eq!(series.len(), 2);
    assert_eq!(
        (series[1].date.as_str(), series[1].value),
        ("2026-01-02", 2.0)
    );
}

#[test]
fn controls_and_signposts_answer() {
    let Lab { core, dir: _dir } = lab();
    assert!(!core.stall_tick() && !core.input_delay());
    core.set_control(Some(Control::Stall));
    assert_eq!((0..60).filter(|_| core.stall_tick()).count(), 1);
    core.set_control(Some(Control::InputDelay));
    assert!(core.input_delay());
    core.set_control(None);
    assert!(!core.stall_tick() && !core.input_delay());

    for screen in [Screen::Photos, Screen::Board, Screen::Reader, Screen::Theme] {
        core.signpost_ready(screen);
    }
    core.signpost_presented();
}

#[test]
fn a_reopened_database_keeps_its_edits() {
    let Lab { core, dir } = lab();
    core.rename_card(1, "kept".into()).unwrap();
    drop(core);
    let core = open(dir.path()).unwrap();
    assert_eq!(core.cards(1).unwrap()[0].title, "kept");
    assert!(core.undo().unwrap());
}

#[test]
fn a_database_seeded_from_another_manifest_does_not_open() {
    let Lab { core, dir } = lab();
    drop(core);
    std::fs::write(
        dir.path().join("dataset/manifest.json"),
        r#"{"count":0,"totalBytes":0,"images":[]}"#,
    )
    .unwrap();
    let error = open(dir.path()).err().unwrap();
    assert!(matches!(error, CoreError::Dataset(_)));
    assert!(
        error.to_string().contains("is seeded from manifest"),
        "{error}"
    );
}

#[test]
fn an_empty_database_without_a_manifest_does_not_open() {
    let dir = tempfile::tempdir().unwrap();
    let error = open(dir.path()).err().unwrap();
    assert!(matches!(error, CoreError::Dataset(_)));
    assert!(error.to_string().contains("manifest.json"), "{error}");
}
