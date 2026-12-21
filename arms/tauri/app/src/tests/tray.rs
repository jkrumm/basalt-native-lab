//! Tests of `tray`.

use super::*;

#[test]
fn counts_are_grouped_by_thousands() {
    assert_eq!(grouped(0), "0");
    assert_eq!(grouped(800), "800");
    assert_eq!(grouped(10_000), "10,000");
    assert_eq!(grouped(1_234_567), "1,234,567");
}

#[test]
fn the_tray_lists_photo_and_card_counts() {
    assert_eq!(
        labels(Counts {
            photos: 10_000,
            cards: 800
        }),
        ("10,000 photos".to_owned(), "800 cards".to_owned())
    );
}

#[test]
fn the_glyph_is_a_ring() {
    let rgba = glyph();
    assert_eq!(rgba.len(), 36 * 36 * 4);
    let alpha = |x: usize, y: usize| rgba[(y * 36 + x) * 4 + 3];
    assert_eq!(alpha(0, 0), 0, "the corner is empty");
    assert_eq!(alpha(17, 17), 0, "the middle is empty");
    assert!(alpha(17, 4) > 200, "the band is drawn");
}
