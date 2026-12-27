//! Decodes the P3 fixture with Rune's image cache and reads back the gamut it kept.

use rune::{El, ImageCache, Waker, col, el};

pub fn setup(state: &mut crate::State, waker: Waker) {
    let image = ImageCache::new(waker).file(crate::fixture("p3.png"), 64.0, 1.0);
    let waited = image.wait();
    let pixels = image.pixels();
    crate::say(&format!("decode: {}", if waited.is_ok() { "ok" } else { "failed" }));
    crate::say(&format!("stored gamut: {:?}", pixels.gamut()));
    // `frame_rgba` reads in the stored gamut; `to_rgba` clamps to sRGB and `with_rgba` reads no mip chain.
    match image.frame_rgba(0) {
        Some(frame) => {
            let at = |x: u32| {
                let i = ((frame.height / 2 * frame.width + x) * 4) as usize;
                format!("{} {} {}", frame.rgba[i], frame.rgba[i + 1], frame.rgba[i + 2])
            };
            let (left, right) = (at(frame.width / 4), at(frame.width * 3 / 4));
            crate::say(&format!("read in {:?}: P3 red {left}; sRGB red {right}", frame.gamut));
        }
        None => crate::say("stored pixels: not readable"),
    }
    state.image = Some(image);
}

pub fn view(s: &crate::State) -> El {
    let root = col().center();
    match &s.image {
        Some(image) => root.child(el().key("p3").size(128.0, 64.0).pixels(&image.pixels())),
        None => root,
    }
}
