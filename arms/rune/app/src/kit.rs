//! core/theme's `ThemeSet` mapped onto Rune's Kit: the token roles fill the palette entries the shell draws with, the
//! rest keep what Rune derives from canvas, ink and the default accent.

use std::sync::LazyLock;

use ::theme::{Contrast, Scheme, ThemeFile, ThemeSet};
use rune::Color;
use rune_kit_core::{FieldMetrics, Kit, KitEnv, KitTheme, PaletteSeed, SegmentedMetrics};

use crate::theme::Density;

/// The default accent is the set's own brand; the others are the shipped presets.
pub const ACCENTS: [&str; 6] = ["blue", "violet", "rose", "orange", "green", "teal"];

static FILE: LazyLock<ThemeFile> = LazyLock::new(|| {
    ThemeFile::embedded().expect("themes.json is built by make tokens and tested by core/theme")
});

/// The set for an appearance, with an accent preset's roles in the place of the brand's.
pub fn set(dark: bool, increased_contrast: bool, accent: &str) -> ThemeSet {
    let scheme = if dark { Scheme::Dark } else { Scheme::Light };
    let contrast = if increased_contrast {
        Contrast::Increased
    } else {
        Contrast::Standard
    };
    let mut set = FILE
        .pick(scheme, contrast)
        .expect("core/theme tests that all four sets exist")
        .clone();
    let prefix = format!("accent.{accent}.");
    let overrides: Vec<(String, String)> = set
        .roles
        .iter()
        .filter_map(|(id, hex)| Some((base_role(id.strip_prefix(&prefix)?)?, hex.clone())))
        .collect();
    set.roles.extend(overrides);
    set
}

/// The role a preset's entry stands in for.
fn base_role(name: &str) -> Option<String> {
    let group = match name {
        "brand" | "brand-fill" => "brand",
        "info" => "status",
        _ if name.starts_with("chart-") || name.starts_with("seq-") => "viz",
        _ => return None,
    };
    Some(format!("{group}.{name}"))
}

/// The density's control height and padding (T5), as the Kit carries them.
pub fn controls(k: &Kit) -> FieldMetrics {
    k.metrics.field.unwrap_or_else(|| FieldMetrics::kit(k))
}

pub fn color(set: &ThemeSet, role: &str) -> Color {
    set.role(role)
        .and_then(rune::hex)
        .expect("the role is in every set, core/theme tests it")
}

/// A scalar of the set in points.
pub fn points(set: &ThemeSet, id: &str) -> f32 {
    set.scalars
        .get(id)
        .and_then(|s| s.points())
        .expect("the dimension is in every set") as f32
}

fn kit(set: &ThemeSet, density: Density) -> Kit {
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
    // T5: the control height and the padding of the density.
    let (height, padding) = match density {
        Density::Compact => (points(set, "size.ctl-h"), points(set, "space") * 2.0),
        Density::Regular => (points(set, "size.row-h"), points(set, "rhythm.1")),
    };
    k.metrics.field = Some(FieldMetrics {
        height,
        padding_x: padding,
        ..FieldMetrics::kit(&k)
    });
    k.metrics.segmented = Some(SegmentedMetrics {
        height,
        padding_x: padding,
        ..SegmentedMetrics::kit(&k)
    });
    k
}

/// The largest text scale the app draws: `accessibility-large`, 33 points where the default draws 17. Above it the
/// iPhone's two Board columns and chips no longer hold their labels.
pub const MAX_TEXT_SCALE: f32 = 33.0 / 17.0;

/// A theme of one accent and density that follows the appearance, contrast and text size (iOS Dynamic Type; always
/// 1.0 on the Mac) of the environment it is asked for.
pub fn theme(accent: &'static str, density: Density) -> KitTheme {
    KitTheme::new(move |env: &KitEnv| {
        kit(&set(env.dark, env.increased_contrast, accent), density)
            .with_text_scale(env.text_scale.min(MAX_TEXT_SCALE))
    })
}
