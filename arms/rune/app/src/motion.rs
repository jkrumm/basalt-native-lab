//! SPEC SH6 and SH7: the one spring, the screen change and the id that ties a thumbnail to the viewer's image.

use rune::{Anim, El, Spring, Transition};

/// SH6: SwiftUI's `.spring(response: 0.35, dampingFraction: 0.85)`, for selection, screen changes and sheet snaps.
pub const SELECTION_SPRING: Spring = Spring::from_response(0.35, 0.85);

/// What a selection or a new screen fades in (and, for a ring, out) with.
pub fn fade(el: El, exit: impl Into<Anim>) -> El {
    el.transition(Transition::opacity())
        .transition_motion(SELECTION_SPRING, exit)
}

/// SH7: the grid thumbnail and the viewer image of one photo fly into each other. The viewer is drawn on the same
/// frame it opens, so the pair leaves and mounts in one commit.
/// The column count is part of the id, so a grid that reflows (the info panel, a narrower window) sends no thumbnail
/// flying.
pub fn shared_photo(el: El, columns: usize, photo: &str) -> El {
    el.matched(format!("photo:{columns}:{photo}"))
        .matched_motion(SELECTION_SPRING)
}
