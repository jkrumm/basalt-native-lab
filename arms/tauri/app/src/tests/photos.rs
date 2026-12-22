//! Tests of `photos`.

use super::*;

const MANIFEST: &str = r#"{"count":2,"totalBytes":2,"images":[
 {"id":"aa","url":"https://example.com/a.jpg","sha256":"aa","bytes":1,"author":"Ada","authorUrl":"https://example.com/ada","landingUrl":"https://example.com/photo/a","licence":"https://creativecommons.org/licenses/by/2.0/","title":"First"},
 {"id":"bb","url":"https://example.com/b.jpg","sha256":"bb","bytes":1,"author":"Bo","authorUrl":"https://example.com/bo","landingUrl":"https://example.com/photo/b","licence":"https://creativecommons.org/licenses/by/2.0/","title":"Second"}]}"#;

fn seeded(dir: &std::path::Path) -> Db {
    let manifest = dir.join("manifest.json");
    std::fs::write(&manifest, MANIFEST).unwrap();
    let mut db = Db::open(&dir.join("lab.db")).unwrap();
    lab_core::seed(&mut db, &manifest).unwrap();
    db
}

#[test]
fn the_index_is_every_id_in_display_order_and_info_is_one_photo() {
    let dir = tempfile::tempdir().unwrap();
    let db = seeded(dir.path());
    assert_eq!(index(&db).unwrap(), ["aa", "bb"]);
    let second = info(&db, "bb").unwrap();
    assert_eq!(second.author, "Bo");
    assert_eq!(second.landing_url, "https://example.com/photo/b");
    assert!(info(&db, "zz").is_err());
}

#[test]
fn only_web_addresses_reach_the_system_opener() {
    assert!(is_web_url("https://example.com/p"));
    assert!(!is_web_url("file:///etc/passwd"));
    assert!(!is_web_url("-a Calculator"));
}
