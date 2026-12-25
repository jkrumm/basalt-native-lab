//! Tests of `state`.

use super::*;

const ONE_PHOTO: &str = r#"{"count":1,"totalBytes":1,"images":[{"id":"p1","url":"u","sha256":"ab","bytes":1,"author":"a","authorUrl":"u","landingUrl":"u","licence":"CC","title":"t"}]}"#;

fn lab_in(dir: &Path, port: Port) -> Lab {
    Lab::open(Engine::Wry, port, dir).expect("open")
}

#[test]
fn each_arm_has_its_own_data_dir() {
    let home = Path::new("/h");
    assert_eq!(data_dir(home, Engine::Cef), Path::new("/h/arms/tauri-cef"));
    assert_eq!(data_dir(home, Engine::Wry), Path::new("/h/arms/tauri-wry"));
}

#[test]
fn the_manifest_is_beside_the_images() {
    let home = Path::new("/h");
    assert_eq!(
        manifest_path(home, None),
        Path::new("/h/dataset/manifest.json")
    );
    assert_eq!(
        manifest_path(home, Some(Path::new("/v/lab/images"))),
        Path::new("/v/lab/manifest.json")
    );
}

#[test]
fn an_opened_lab_is_empty_and_counts_zero() {
    let home = tempfile::tempdir().unwrap();
    let lab = lab_in(home.path(), Port::default());
    assert_eq!(
        lab.counts().unwrap(),
        Counts {
            photos: 0,
            cards: 0
        }
    );
}

#[test]
fn an_empty_lab_is_seeded_from_the_lab_homes_manifest_again_after_a_reset() {
    let home = tempfile::tempdir().unwrap();
    fs::create_dir_all(home.path().join("dataset")).unwrap();
    fs::write(home.path().join("dataset").join("manifest.json"), ONE_PHOTO).unwrap();
    assert_eq!(
        lab_in(home.path(), Port::default())
            .counts()
            .unwrap()
            .photos,
        1
    );
    let reset = Port {
        reset: true,
        ..Port::default()
    };
    assert_eq!(lab_in(home.path(), reset).counts().unwrap().photos, 1);
}

#[test]
fn reset_wipes_the_database_and_the_thumbnails() {
    let home = tempfile::tempdir().unwrap();
    let data = data_dir(home.path(), Engine::Wry);
    let manifest = home.path().join("manifest.json");
    fs::write(&manifest, ONE_PHOTO).unwrap();
    {
        fs::create_dir_all(&data).unwrap();
        let mut db = lab_core::Db::open(&db_path(&data)).unwrap();
        lab_core::seed(&mut db, &manifest).unwrap();
        let thumb = data.join("thumbs").join("ab");
        fs::create_dir_all(&thumb).unwrap();
        fs::write(thumb.join("ab-64.jpg"), b"x").unwrap();
    }
    let before = lab_in(home.path(), Port::default());
    assert_eq!(before.counts().unwrap().photos, 1);
    drop(before);
    let after = lab_in(
        home.path(),
        Port {
            reset: true,
            ..Port::default()
        },
    );
    assert_eq!(
        after.counts().unwrap(),
        Counts {
            photos: 0,
            cards: 0
        }
    );
    assert!(!data.join("thumbs").join("ab").exists());
}

#[test]
fn reset_empties_the_web_data_directory_of_the_bundle_only() {
    let home = tempfile::tempdir().unwrap();
    let library = home.path().join("Library");
    let mine = [
        "WebKit/x.lab/WebsiteData/db",
        "Caches/x.lab/cef/Default/Cache",
        "HTTPStorages/x.lab/httpstorages.sqlite",
        "HTTPStorages/x.lab.binarycookies",
    ];
    let other = library.join("Caches/x.lab.hello/keep");
    for file in mine.iter().map(|f| library.join(f)).chain([other.clone()]) {
        fs::create_dir_all(file.parent().unwrap()).unwrap();
        fs::write(file, b"x").unwrap();
    }
    wipe_web(Some(home.path()), "x.lab").unwrap();
    for gone in [
        "WebKit/x.lab",
        "Caches/x.lab",
        "HTTPStorages/x.lab",
        "HTTPStorages/x.lab.binarycookies",
    ] {
        assert!(!library.join(gone).exists(), "{gone}");
    }
    assert!(other.exists());
    // Nothing there is nothing to do; no identifier and no home are refused.
    wipe_web(Some(home.path()), "x.lab").unwrap();
    assert!(wipe_web(Some(home.path()), "").is_err());
    assert!(wipe_web(None::<&Path>, "x.lab").is_err());
}

#[test]
fn the_stall_control_asks_for_40_ms_on_every_60th_frame_and_only_when_asked() {
    let home = tempfile::tempdir().unwrap();
    let off = lab_in(home.path(), Port::default());
    assert!((0..120).all(|_| off.stall_ms() == 0));
    let on = lab_in(
        home.path(),
        Port {
            control: Some(Control::Stall),
            ..Port::default()
        },
    );
    let asked: Vec<usize> = (1..=180)
        .filter(|_| on.stall_ms() == 40)
        .map(|_| 1)
        .collect();
    assert_eq!(asked.len(), 3);
}

#[test]
fn the_input_delay_control_is_50_ms_when_asked() {
    let home = tempfile::tempdir().unwrap();
    assert_eq!(lab_in(home.path(), Port::default()).input_delay_ms(), 0);
    let on = lab_in(
        home.path(),
        Port {
            control: Some(Control::InputDelay),
            ..Port::default()
        },
    );
    assert_eq!(on.input_delay_ms(), 50);
}

#[test]
fn the_ballast_control_holds_200_mib() {
    let home = tempfile::tempdir().unwrap();
    let on = lab_in(
        home.path(),
        Port {
            control: Some(Control::Ballast),
            ..Port::default()
        },
    );
    assert_eq!(
        on._ballast.as_ref().map(Ballast::len),
        Some(controls::BALLAST_BYTES)
    );
}
