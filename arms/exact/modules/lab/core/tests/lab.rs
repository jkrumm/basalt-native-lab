//! The five calls the Exact arm's screens stand on, on a temporary database over a generated dataset of five photos.

#![expect(
    clippy::unwrap_used,
    reason = "the fixture's helpers are test code outside a #[test] function"
)]

use exact_lab::{Lab, Paths, Pool, Thumbnail, Window, accents, sets, whole};
use std::path::Path;
use std::sync::Arc;
use std::sync::mpsc::channel;
use tempfile::TempDir;

const IDS: [&str; 5] = ["p0", "p1", "p2", "p3", "p4"];

fn write_dataset(dir: &Path) {
    std::fs::create_dir_all(dir.join("images")).unwrap();
    let images: Vec<String> = (0u8..)
        .zip(IDS)
        .map(|(i, id)| {
            let mut bytes = Vec::new();
            image::codecs::jpeg::JpegEncoder::new(&mut bytes)
                .encode(
                    &[40 * i; 400 * 300 * 3],
                    400,
                    300,
                    image::ExtendedColorType::Rgb8,
                )
                .unwrap();
            std::fs::write(dir.join(format!("images/{id}.jpg")), &bytes).unwrap();
            format!(
                r#"{{"id":"{id}","url":"https://example.com/{id}.jpg","sha256":"{}","bytes":{},"author":"Author","authorUrl":"https://example.com/a","landingUrl":"https://example.com/l","licence":"https://example.com/by","title":"Photo {i}"}}"#,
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
}

fn open(dir: &Path) -> Arc<Lab> {
    let dataset = dir.join("dataset");
    Lab::open(&Paths {
        data: dir.join("data"),
        thumbs: dir.join("thumbs"),
        manifest: dataset.join("manifest.json"),
        images: dataset.join("images"),
    })
    .unwrap()
}

fn lab() -> (TempDir, Arc<Lab>) {
    let dir = tempfile::tempdir().unwrap();
    write_dataset(&dir.path().join("dataset"));
    let lab = open(dir.path());
    (dir, lab)
}

fn ids(lab: &Lab, column: i64) -> Vec<i64> {
    lab.cards(column).unwrap().iter().map(|c| c.id).collect()
}

/// The ids of the first two columns and of the first card of the first.
fn start(lab: &Lab) -> (i64, i64, i64) {
    let columns = lab.columns().unwrap();
    (columns[0].id, columns[1].id, ids(lab, columns[0].id)[0])
}

#[test]
fn photos_page_and_thumb() {
    let (dir, lab) = lab();
    assert_eq!(lab.catalogue_count(), Ok(5));
    let page: Vec<String> = lab
        .catalogue_page(1, 2)
        .unwrap()
        .into_iter()
        .map(|p| p.id)
        .collect();
    assert_eq!(page, IDS[1..3]);
    let path = lab.thumb_path("p0", 100).unwrap();
    let name = path.strip_prefix("app:/data/thumbs/").unwrap();
    let file = image::open(dir.path().join("thumbs").join(name)).unwrap();
    assert_eq!((file.width(), file.height()), (100, 75));
    assert_eq!(
        lab.thumb_path("nope", 100),
        Err("photo nope not found".to_owned())
    );
    assert_eq!(whole(2.0), Ok(2));
    assert_eq!(whole(1.5), Err("1.5 is not a whole number".to_owned()));
    assert_eq!(
        lab.catalogue_page(-1, 2),
        Err("-1 is out of range".to_owned())
    );
}

#[test]
fn a_window_names_the_known_at_once_and_the_rest_as_decoded() {
    let (_dir, lab) = lab();
    let first = lab.thumb_path("p0", 100).unwrap();
    let pool = Pool::new(1).unwrap();
    let (send, sent) = channel();
    lab.thumbnail_window(
        &pool,
        "p0|p1|nope",
        100,
        || false,
        move |window: Window| send.send(window).unwrap(),
    );
    let at_once = sent.recv().unwrap();
    assert_eq!(
        at_once.thumbnails,
        [Thumbnail {
            id: "p0".to_owned(),
            path: first
        }]
    );
    let last = sent.iter().take(2).last().unwrap();
    let ids: Vec<&str> = last.thumbnails.iter().map(|t| t.id.as_str()).collect();
    assert_eq!(ids, ["p0", "p1"]);
    assert_eq!(last.error, Some("photo nope not found".to_owned()));
}

#[test]
fn thumbnails_lie_where_an_image_can_read_them() {
    let paths = Paths::new(Path::new("/support/modules/lab"));
    assert_eq!(paths.thumbs, Path::new("/support/data/thumbs"));
}

#[test]
fn board_move_persists() {
    let (dir, lab) = lab();
    let (from, to, id) = start(&lab);
    lab.move_card(id, to, 0).unwrap();
    drop(lab);
    let lab = open(dir.path());
    assert_eq!(ids(&lab, to)[0], id);
    assert!(!ids(&lab, from).contains(&id));
}

#[test]
fn board_undo_redo() {
    let (_dir, lab) = lab();
    let (from, to, id) = start(&lab);
    let before = ids(&lab, from);
    assert_eq!(lab.undo(), Ok(false));
    lab.move_card(id, to, 0).unwrap();
    assert_eq!(lab.undo(), Ok(true));
    assert_eq!(ids(&lab, from), before);
    assert_eq!(lab.redo(), Ok(true));
    assert_eq!(ids(&lab, to)[0], id);
    assert_eq!(lab.redo(), Ok(false));

    lab.rename_card(id, "Ship the board").unwrap();
    let copy = lab.duplicate_card(id).unwrap();
    let cards = lab.cards(to).unwrap();
    assert_eq!(
        (cards[1].id, cards[1].title.as_str()),
        (copy, "Ship the board")
    );
    lab.delete_card(copy).unwrap();
    assert!(!ids(&lab, to).contains(&copy));
    lab.set_card_estimate(id, 8).unwrap();
    assert_eq!(lab.cards(to).unwrap()[0].estimate, Some(8));
    lab.set_card_estimate(id, -1).unwrap();
    assert_eq!(lab.cards(to).unwrap()[0].estimate, None);
    assert_eq!(
        lab.set_card_estimate(id, 14),
        Err("estimate 14 is outside 0 to 13".to_owned())
    );
}

#[test]
fn board_reads_every_column_and_moves_its_revision() {
    let (_dir, lab) = lab();
    let (from, to, id) = start(&lab);
    let (before, columns) = lab.board().unwrap();
    assert_eq!(columns.len(), 4);
    assert_eq!(columns[0].1.len(), ids(&lab, from).len());
    lab.move_card(id, to, 0).unwrap();
    let (after, columns) = lab.board().unwrap();
    assert!(after > before);
    assert_eq!(columns[1].1[0].id, id);
    assert!(lab.move_card(-1, to, 0).is_err());
    assert_eq!(lab.board().unwrap().0, after);
}

#[test]
fn board_palette_finds_card() {
    let (_dir, lab) = lab();
    let (_from, to, id) = start(&lab);
    lab.move_card(id, to, 0).unwrap();
    lab.rename_card(id, "Zebra crossing").unwrap();
    let first = |query: &str| lab.search(query, 5, true).unwrap().remove(0);
    assert_eq!((first("zebra").card, first("zebra").column), (id, to));
    assert_eq!(first("zbr crs").card, id);
    assert_eq!(first("undo").command, "undo");
    assert_eq!(lab.search("", 20, true).unwrap().len(), 9);
    assert!(lab.search("", 20, false).unwrap().is_empty());
    assert!(lab.search("qqqqqq", 5, true).unwrap().is_empty());
}

#[test]
fn reader_has_30_chapters() {
    let (_dir, lab) = lab();
    let chapters = lab.reader_chapters().unwrap();
    assert_eq!(chapters.len(), 30);
    assert_eq!(chapters[0].title, "Introduction");
    assert_eq!(lab.reader_chapter(0).unwrap().title, "Introduction");
    assert_eq!(
        lab.reader_chapter(30),
        Err("chapter 30 not found".to_owned())
    );
    assert_eq!(lab.reader_series().unwrap().len(), 365);
}

#[test]
fn theme_has_four_sets() {
    let sets = sets().unwrap();
    let ids: Vec<&str> = sets.iter().map(|s| s.id.as_str()).collect();
    assert_eq!(ids, ["light", "dark", "light-contrast", "dark-contrast"]);
    let radius = sets[0].scalars.iter().find(|s| s.id == "radius.card");
    assert_eq!(radius.unwrap().value, 14.0);
    let accents = accents().unwrap();
    let violet = accents.iter().find(|a| a.id == "violet").unwrap();
    assert_eq!(violet.sets.len(), 4);
    let brand = |roles: &[exact_lab::Role], id: &str| {
        roles.iter().find(|r| r.id == id).unwrap().hex.clone()
    };
    assert_eq!(
        brand(&violet.sets[0].roles, "brand"),
        brand(&sets[0].roles, "accent.violet.brand")
    );
}
