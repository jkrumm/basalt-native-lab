//! core/theme's `ThemeSet` mapped onto Rune's Kit: the token roles fill the palette entries the shell draws with, the
//! rest keep what Rune derives from canvas, ink and the default accent.

use rune::Color;
use rune_kit_core::{Kit, KitEnv, KitTheme, PaletteSeed};
use theme::{Contrast, Scheme, ThemeFile, ThemeSet};

/// The set for an appearance.
pub fn set(dark: bool, increased_contrast: bool) -> ThemeSet {
    let scheme = if dark { Scheme::Dark } else { Scheme::Light };
    let contrast = if increased_contrast {
        Contrast::Increased
    } else {
        Contrast::Standard
    };
    let file = ThemeFile::embedded()
        .expect("themes.json is built by make tokens and tested by core/theme");
    file.pick(scheme, contrast)
        .expect("core/theme tests that all four sets exist")
        .clone()
}

pub fn color(set: &ThemeSet, role: &str) -> Color {
    set.role(role)
        .and_then(rune::hex)
        .expect("the role is in every set, core/theme tests it")
}

fn kit(set: &ThemeSet) -> Kit {
    let role = |id| color(set, id);
    let mut k = Kit::from_palette(PaletteSeed {
        bg: role("surface.canvas"),
        fg: role("ink.ink"),
        accent: role("brand.brand"),
    });
    k.c.page = role("surface.canvas");
    k.c.bg_base = role("surface.canvas");
    k.c.bg_deep = role("surface.inset");
    k.c.layer_01 = role("surface.card");
    k.c.layer_02 = role("surface.raised");
    k.c.text_base = role("ink.ink");
    k.c.text_muted = role("ink.ink-muted");
    k.c.text_faint = role("ink.ink-faint");
    k.c.text_accent = role("brand.brand");
    k.c.icon_base = role("ink.ink");
    k.c.icon_muted = role("ink.ink-muted");
    k.c.bg_accent = role("brand.brand-fill");
    k.c.icon_accent = role("brand.brand");
    k
}

/// A theme that follows the window's appearance and contrast; a forced scheme overrides the appearance.
pub fn theme() -> KitTheme {
    KitTheme::new(|env: &KitEnv| kit(&set(env.dark, env.increased_contrast)))
}
