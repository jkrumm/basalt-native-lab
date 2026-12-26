//! One string with emoji, right-to-left and CJK at a large size, in Rune's own text stack.

use rune::{Color, El, col, text, tok::TextStyle};

pub fn view() -> El {
    col().center().fill(Color::WHITE).child(text("Grüße 👩‍👩‍👧 שלום مرحبا 日本語").font(TextStyle::new(28.0, 400.0)).color(Color::BLACK))
}
