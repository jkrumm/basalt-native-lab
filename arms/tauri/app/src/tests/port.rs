//! Tests of `port`.

use super::*;

#[test]
fn no_arguments_is_the_default_port() {
    assert_eq!(Port::parse(Vec::<String>::new()), Ok(Port::default()));
}

#[test]
fn the_three_flags() {
    let port = Port::parse([
        "--lab-reset",
        "--lab-goto",
        "board",
        "--lab-control",
        "input-delay",
    ])
    .unwrap_or_default();
    assert_eq!(
        port,
        Port {
            reset: true,
            goto: Some(Screen::Board),
            control: Some(Control::InputDelay)
        }
    );
}

#[test]
fn the_equals_form_works() {
    let port = Port::parse(["--lab-goto=reader", "--lab-control=stall"]).unwrap_or_default();
    assert_eq!(port.goto, Some(Screen::Reader));
    assert_eq!(port.control, Some(Control::Stall));
}

#[test]
fn every_screen_and_control_parses() {
    for (name, screen) in [
        ("photos", Screen::Photos),
        ("board", Screen::Board),
        ("reader", Screen::Reader),
        ("theme", Screen::Theme),
        ("due", Screen::Due),
    ] {
        assert_eq!(
            Port::parse(["--lab-goto", name]).map(|p| p.goto),
            Ok(Some(screen))
        );
    }
    for (name, control) in [
        ("stall", Control::Stall),
        ("ballast", Control::Ballast),
        ("input-delay", Control::InputDelay),
    ] {
        assert_eq!(
            Port::parse(["--lab-control", name]).map(|p| p.control),
            Ok(Some(control))
        );
    }
}

#[test]
fn system_arguments_are_ignored() {
    assert_eq!(
        Port::parse(["-psn_0_12345", "--other", "x"]),
        Ok(Port::default())
    );
}

#[test]
fn bad_input_is_named() {
    assert_eq!(
        Port::parse(["--lab-goto"]),
        Err(PortError::MissingValue("--lab-goto"))
    );
    assert_eq!(
        Port::parse(["--lab-goto", "map"]),
        Err(PortError::UnknownScreen("map".into()))
    );
    assert_eq!(
        Port::parse(["--lab-control", "fast"]),
        Err(PortError::UnknownControl("fast".into()))
    );
    assert_eq!(
        Port::parse(["--lab-goto", "board", "--lab-goto=reader"]),
        Err(PortError::Repeated("--lab-goto"))
    );
}

#[test]
fn the_page_sees_lowercase_names() {
    assert_eq!(
        serde_json::to_string(&Screen::Photos).unwrap_or_default(),
        "\"photos\""
    );
    assert_eq!(
        serde_json::to_string(&Control::InputDelay).unwrap_or_default(),
        "\"input-delay\""
    );
}
