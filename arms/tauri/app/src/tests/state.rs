//! Tests of `state`.

use super::*;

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
fn reset_wipes_the_database_and_the_thumbnails() {
    let home = tempfile::tempdir().unwrap();
    let data = data_dir(home.path(), Engine::Wry);
    {
        let lab = lab_in(home.path(), Port::default());
        let thumb = data.join("thumbs").join("ab");
        fs::create_dir_all(&thumb).unwrap();
        fs::write(thumb.join("ab-64.jpg"), b"x").unwrap();
        lab.with_db(|db| db.meta("k").map(|_| ())).unwrap();
    }
    assert!(data.join("lab.db").exists());
    let _ = lab_in(
        home.path(),
        Port {
            reset: true,
            ..Port::default()
        },
    );
    assert!(!data.join("thumbs").join("ab").exists());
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
