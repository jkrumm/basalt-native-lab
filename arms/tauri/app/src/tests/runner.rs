//! Tests of `runner`.

use super::*;

#[test]
fn no_runner_is_no_run() {
    assert_eq!(program(None), None);
    assert_eq!(program(Some(OsString::new())), None);
    assert!(start(None, "tauri-cef").is_none());
}

#[test]
fn the_runner_is_started_with_the_arm_id() {
    let dir = tempfile::tempdir().unwrap();
    let out = dir.path().join("arm.txt");
    let script = dir.path().join("runner.sh");
    std::fs::write(
        &script,
        format!("#!/bin/sh\nprintf %s \"$LAB_ARM\" > '{}'\n", out.display()),
    )
    .unwrap();
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        std::fs::set_permissions(&script, std::fs::Permissions::from_mode(0o755)).unwrap();
    }
    let mut child = start(Some(script.into_os_string()), "tauri-wry")
        .unwrap()
        .unwrap();
    child.wait().unwrap();
    assert_eq!(std::fs::read_to_string(out).unwrap(), "tauri-wry");
}

#[test]
fn a_missing_program_is_an_error_not_a_panic() {
    let result = start(Some(OsString::from("/nonexistent/runner")), "x").unwrap();
    assert!(result.is_err());
}
