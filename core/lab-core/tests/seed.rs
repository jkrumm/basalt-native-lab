//! The seed through the public interface, against the real manifest and reader corpus.

use lab_core::{Db, Error, Seeded, board, dataset, photos, seed, stats};
use std::path::PathBuf;

fn dataset_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../dataset")
}

#[test]
fn the_real_manifest_seeds_10000_photos_and_800_cards() {
    let mut db = Db::open_in_memory().unwrap();
    assert_eq!(
        seed(&mut db, &dataset_dir().join("manifest.json")).unwrap(),
        Seeded::Fresh
    );
    let stats = stats(&db, &dataset_dir().join("reader")).unwrap();
    assert_eq!(
        (
            stats.photos,
            stats.columns,
            stats.cards,
            stats.series_points
        ),
        (10_000, 4, 800, 365)
    );
    assert!((45_000..=55_000).contains(&stats.reader_words));

    let first = photos::page(&db, 0, 3).unwrap();
    assert_eq!(first.len(), 3);
    assert_eq!(photos::get(&db, &first[1].id).unwrap(), first[1]);
    assert_eq!(photos::page(&db, 9_999, 10).unwrap().len(), 1);
    assert!(matches!(photos::get(&db, "nope"), Err(Error::NotFound(_))));
}

#[test]
fn a_second_seed_from_the_same_manifest_changes_nothing() {
    let dir = tempfile::tempdir().unwrap();
    let mut db = Db::open(&dir.path().join("lab.db")).unwrap();
    let manifest = dataset_dir().join("manifest.json");
    seed(&mut db, &manifest).unwrap();
    let digest = board::board_digest(&db).unwrap();
    assert_eq!(seed(&mut db, &manifest).unwrap(), Seeded::Unchanged);
    assert_eq!(board::board_digest(&db).unwrap(), digest);
}

#[test]
fn a_manifest_seed_keeps_a_board_seeded_alone() {
    let mut db = Db::open_in_memory().unwrap();
    board::seed(&mut db).unwrap();
    board::rename_card(&mut db, 1, "kept").unwrap();
    assert_eq!(
        seed(&mut db, &dataset_dir().join("manifest.json")).unwrap(),
        Seeded::Fresh
    );
    assert_eq!(board::card(&db, 1).unwrap().title, "kept");
    assert_eq!(board::count_cards(&db).unwrap(), 800);
}

#[test]
fn a_seed_from_another_manifest_is_refused() {
    let dir = tempfile::tempdir().unwrap();
    let other = dir.path().join("other.json");
    let image = r#"{"id":"aa","url":"https://example.com/aa.jpg","sha256":"00","bytes":1,"author":"a","authorUrl":"u","landingUrl":"l","licence":"c","title":"t"}"#;
    std::fs::write(
        &other,
        format!(r#"{{"count":1,"totalBytes":1,"images":[{image}]}}"#),
    )
    .unwrap();

    let mut db = Db::open(&dir.path().join("lab.db")).unwrap();
    seed(&mut db, &dataset_dir().join("manifest.json")).unwrap();
    assert!(matches!(
        seed(&mut db, &other),
        Err(Error::ManifestMismatch { .. })
    ));
    assert_eq!(photos::count(&db).unwrap(), 10_000);

    let mut fresh = Db::open_in_memory().unwrap();
    seed(&mut fresh, &other).unwrap();
    assert_eq!(photos::count(&fresh).unwrap(), 1);
    assert_eq!(board::count_cards(&fresh).unwrap(), 800);
}

#[test]
fn the_dataset_dir_has_a_default() {
    assert!(
        dataset::default_dir().ends_with("images") || std::env::var_os("LAB_DATASET_DIR").is_some()
    );
}
