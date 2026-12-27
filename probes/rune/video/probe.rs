//! `rune::Player` with `El::video`.

use rune::{El, Player, SurfaceFit, col, el};

pub fn player() -> Player {
    let player = Player::new(crate::fixture("clip.mp4").to_string_lossy().into_owned().into());
    player.play();
    player
}

pub fn view(s: &crate::State) -> El {
    let root = col().center();
    match &s.video {
        Some(player) => root.child(el().key("video").size(320.0, 192.0).video(player, SurfaceFit::Fit)),
        None => root,
    }
}
