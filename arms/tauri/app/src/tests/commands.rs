//! Tests of `commands`.

use super::*;

#[test]
fn a_scheme_pins_the_window_and_auto_follows_the_system() {
    assert!(matches!(theme_of("light"), Ok(Some(Theme::Light))));
    assert!(matches!(theme_of("dark"), Ok(Some(Theme::Dark))));
    assert!(matches!(theme_of("auto"), Ok(None)));
}

#[test]
fn an_unknown_scheme_is_an_error_not_the_system_theme() {
    assert!(theme_of("sepia").is_err());
}
