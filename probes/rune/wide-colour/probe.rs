//! Decodes the P3 fixture with Rune's image cache and reads back the gamut it kept.

use rune::{El, ImageCache, Waker, col, el};

pub fn setup(state: &mut crate::State, waker: Waker) {
    let image = ImageCache::new(waker).file(crate::fixture("p3.png"), 64.0, 1.0);
    let waited = image.wait();
    let pixels = image.pixels();
    crate::say(&format!("decode: {}", if waited.is_ok() { "ok" } else { "failed" }));
    crate::say(&format!("stored gamut: {:?}", pixels.gamut()));
    pixels.with_rgba(|width, _, rgba| {
        let at = |x: u32| {
            let i = ((16 * width + x) * 4) as usize;
            format!("{} {} {}", rgba[i], rgba[i + 1], rgba[i + 2])
        };
        crate::say(&format!("stored P3 red: {}; stored sRGB red: {}", at(width / 4), at(width * 3 / 4)));
    });
    state.image = Some(image);
}

pub fn view(s: &crate::State) -> El {
    let root = col().center();
    match &s.image {
        Some(image) => root.child(el().key("p3").size(128.0, 64.0).pixels(&image.pixels())),
        None => root,
    }
}
