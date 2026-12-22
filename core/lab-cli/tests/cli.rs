//! The `lab` binary end to end.
#![expect(clippy::unwrap_used, reason = "helpers of a test file")]

use std::path::{Path, PathBuf};
use std::process::{Command, Output};

fn lab(args: &[&str]) -> Output {
    Command::new(env!("CARGO_BIN_EXE_lab"))
        .args(args)
        .output()
        .unwrap()
}

fn text(o: &Output) -> String {
    String::from_utf8_lossy(&o.stdout).into_owned()
}

fn stat(out: &str, key: &str) -> String {
    out.lines()
        .find_map(|l| l.strip_prefix(key).map(|v| v.trim().to_string()))
        .unwrap_or_default()
}

fn db_arg(dir: &Path, name: &str) -> String {
    dir.join(name).to_string_lossy().into_owned()
}

#[test]
fn seed_then_stats_prints_the_counts_and_a_stable_digest() {
    let dir = tempfile::tempdir().unwrap();
    let mut digests = Vec::new();
    for name in ["a.db", "b.db"] {
        let db = db_arg(dir.path(), name);
        assert!(lab(&["seed", "--db", &db]).status.success());
        let out = text(&lab(&["stats", "--db", &db]));
        assert_eq!(stat(&out, "photos "), "10000");
        assert_eq!(stat(&out, "columns "), "4");
        assert_eq!(stat(&out, "cards "), "800");
        assert_eq!(stat(&out, "series_points "), "365");
        let words: usize = stat(&out, "reader_words ").parse().unwrap();
        assert!((45_000..=55_000).contains(&words));
        digests.push(stat(&out, "board_digest "));
    }
    assert_eq!(digests[0], digests[1]);
    assert_eq!(digests[0].len(), 64);
}

fn tiny_manifest(dir: &Path) -> PathBuf {
    // The sha256 of the five bytes "hello".
    let sha = "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824";
    let path = dir.join("manifest.json");
    let image = format!(
        r#"{{"id":"aa","url":"http://127.0.0.1:9/aa.jpg","sha256":"{sha}","bytes":5,"author":"a","authorUrl":"u","landingUrl":"l","licence":"c","title":"t"}}"#
    );
    std::fs::write(
        &path,
        format!(r#"{{"count":1,"totalBytes":5,"images":[{image}]}}"#),
    )
    .unwrap();
    path
}

#[test]
fn verify_exits_1_and_names_a_file_with_a_wrong_sha256() {
    let dir = tempfile::tempdir().unwrap();
    let images = dir.path().join("images");
    std::fs::create_dir(&images).unwrap();
    let manifest = tiny_manifest(dir.path());
    let (m, d) = (
        manifest.to_string_lossy().into_owned(),
        images.to_string_lossy().into_owned(),
    );

    std::fs::write(images.join("aa.jpg"), b"hello").unwrap();
    assert!(
        lab(&["dataset", "verify", "--manifest", &m, "--dir", &d])
            .status
            .success()
    );

    std::fs::write(images.join("aa.jpg"), b"hellp").unwrap();
    let bad = lab(&["dataset", "verify", "--manifest", &m, "--dir", &d]);
    assert_eq!(bad.status.code(), Some(1));
    assert!(text(&bad).contains("aa: wrong sha256"));

    std::fs::remove_file(images.join("aa.jpg")).unwrap();
    let missing = lab(&["dataset", "verify", "--manifest", &m, "--dir", &d]);
    assert_eq!(missing.status.code(), Some(1));
    assert!(text(&missing).contains("aa: missing"));
}

#[test]
fn fetch_puts_the_manifest_beside_the_images() {
    let dir = tempfile::tempdir().unwrap();
    let manifest = tiny_manifest(dir.path());
    let images = dir.path().join("home").join("images");
    std::fs::create_dir_all(&images).unwrap();
    std::fs::write(images.join("aa.jpg"), b"hello").unwrap();
    let (m, d) = (
        manifest.to_string_lossy().into_owned(),
        images.to_string_lossy().into_owned(),
    );
    assert!(
        lab(&["dataset", "fetch", "--manifest", &m, "--dir", &d])
            .status
            .success()
    );
    assert_eq!(
        std::fs::read(dir.path().join("home").join("manifest.json")).unwrap(),
        std::fs::read(&manifest).unwrap()
    );
}

#[test]
fn stats_of_a_missing_database_fails_and_creates_nothing() {
    let dir = tempfile::tempdir().unwrap();
    let db = db_arg(dir.path(), "typo.db");
    assert_eq!(lab(&["stats", "--db", &db]).status.code(), Some(2));
    assert!(!dir.path().join("typo.db").exists());
}
