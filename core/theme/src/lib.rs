//! The token sets every Rust consumer reads: `ThemeSet` values over `tokens/out/themes.json`, which `make tokens` builds from
//! basalt-ui's DTCG export. The Rune arm maps them onto Rune's Kit; the FFI carries no tokens.

use std::collections::BTreeMap;

use serde::Deserialize;

/// The themes file embedded at build time.
const EMBEDDED: &str = include_str!("../../../tokens/out/themes.json");

/// The file format this crate reads.
pub const VERSION: u32 = 1;

/// Why a themes file could not be read.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    /// The text is not valid themes JSON.
    #[error("themes json: {0}")]
    Json(#[from] serde_json::Error),
    /// The file's version is not the one this crate reads.
    #[error("themes json has version {found}, this crate reads {VERSION}")]
    Version {
        /// The version the file states.
        found: u32,
    },
}

/// Light or dark.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Scheme {
    /// The light appearance.
    Light,
    /// The dark appearance.
    Dark,
}

/// Standard or increased contrast.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Contrast {
    /// The default colours.
    Standard,
    /// The increased-contrast colours.
    Increased,
}

/// A non-colour token, in the unit the export states.
#[derive(Debug, Clone, PartialEq, Deserialize)]
#[serde(tag = "kind", rename_all = "camelCase")]
pub enum Scalar {
    /// A length, `px` or `rem`.
    Dimension {
        /// The number.
        value: f64,
        /// `px` or `rem`.
        unit: String,
    },
    /// A time, `ms` or `s`.
    Duration {
        /// The number.
        value: f64,
        /// `ms` or `s`.
        unit: String,
    },
    /// A unitless number.
    Number {
        /// The number.
        value: f64,
    },
    /// A cubic Bézier easing: x1, y1, x2, y2.
    CubicBezier {
        /// The four control values.
        value: [f64; 4],
    },
}

impl Scalar {
    /// The value in points or pixels, one rem being 16: `Some` for a dimension only.
    pub fn points(&self) -> Option<f64> {
        match self {
            Scalar::Dimension { value, unit } if unit == "rem" => Some(value * 16.0),
            Scalar::Dimension { value, .. } => Some(*value),
            _ => None,
        }
    }

    /// A unitless number, such as the display line height, a multiplier and not points: `Some` for a number only.
    pub fn number(&self) -> Option<f64> {
        match self {
            Scalar::Number { value } => Some(*value),
            _ => None,
        }
    }

    /// The value in seconds: `Some` for a duration.
    pub fn seconds(&self) -> Option<f64> {
        match self {
            Scalar::Duration { value, unit } if unit == "ms" => Some(value / 1000.0),
            Scalar::Duration { value, .. } => Some(*value),
            _ => None,
        }
    }
}

/// One token set: a scheme and a contrast level, its colour roles and the scalars.
#[derive(Debug, Clone, PartialEq, Deserialize)]
pub struct ThemeSet {
    /// `light`, `dark`, `light-contrast` or `dark-contrast`.
    pub id: String,
    /// Light or dark.
    pub scheme: Scheme,
    /// Standard or increased.
    pub contrast: Contrast,
    /// True while the colours are a copy of the base set and not the export's own.
    pub pending: bool,
    /// Colour roles, dotted id to `#rrggbb`: `surface.canvas`, `accent.violet.brand`.
    pub roles: BTreeMap<String, String>,
    /// Non-colour tokens, dotted id to value: `radius.card`, `dur.fast`.
    pub scalars: BTreeMap<String, Scalar>,
}

impl ThemeSet {
    /// The `#rrggbb` of a role.
    pub fn role(&self, id: &str) -> Option<&str> {
        self.roles.get(id).map(String::as_str)
    }

    /// The red, green and blue bytes of a role.
    pub fn rgb(&self, id: &str) -> Option<[u8; 3]> {
        hex_to_rgb(self.role(id)?)
    }
}

/// All the sets of the file.
#[derive(Debug, Clone, PartialEq, Deserialize)]
pub struct ThemeFile {
    /// The format version.
    pub version: u32,
    /// Light, dark, light-contrast, dark-contrast.
    pub sets: Vec<ThemeSet>,
}

impl ThemeFile {
    /// Reads themes JSON.
    pub fn parse(text: &str) -> Result<Self, Error> {
        let file: ThemeFile = serde_json::from_str(text)?;
        if file.version != VERSION {
            return Err(Error::Version {
                found: file.version,
            });
        }
        Ok(file)
    }

    /// The sets this build embeds.
    pub fn embedded() -> Result<Self, Error> {
        Self::parse(EMBEDDED)
    }

    /// One set by id.
    pub fn set(&self, id: &str) -> Option<&ThemeSet> {
        self.sets.iter().find(|s| s.id == id)
    }

    /// The set for a scheme and contrast level.
    pub fn pick(&self, scheme: Scheme, contrast: Contrast) -> Option<&ThemeSet> {
        self.sets
            .iter()
            .find(|s| s.scheme == scheme && s.contrast == contrast)
    }
}

/// Parses `#rrggbb` into bytes.
pub fn hex_to_rgb(hex: &str) -> Option<[u8; 3]> {
    let digits = hex.strip_prefix('#')?;
    if digits.len() != 6 || !digits.is_ascii() {
        return None;
    }
    let byte = |i: usize| u8::from_str_radix(&digits[i..i + 2], 16).ok();
    Some([byte(0)?, byte(2)?, byte(4)?])
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn four_sets_none_pending() {
        let file = ThemeFile::embedded().unwrap();
        let ids: Vec<&str> = file.sets.iter().map(|s| s.id.as_str()).collect();
        assert_eq!(ids, ["light", "dark", "light-contrast", "dark-contrast"]);
        let pending: Vec<&str> = file
            .sets
            .iter()
            .filter(|s| s.pending)
            .map(|s| s.id.as_str())
            .collect();
        assert!(pending.is_empty(), "pending sets: {pending:?}");
    }

    #[test]
    fn pick_finds_each_scheme_and_contrast() {
        let file = ThemeFile::embedded().unwrap();
        let set = file.pick(Scheme::Dark, Contrast::Increased).unwrap();
        assert_eq!(set.id, "dark-contrast");
        assert_eq!(set.scheme, Scheme::Dark);
    }

    #[test]
    fn every_set_holds_the_same_roles_and_valid_hex() {
        let file = ThemeFile::embedded().unwrap();
        let light = file.set("light").unwrap();
        for set in &file.sets {
            assert_eq!(
                set.roles.keys().collect::<Vec<_>>(),
                light.roles.keys().collect::<Vec<_>>(),
                "{}",
                set.id
            );
            for (role, hex) in &set.roles {
                assert!(hex_to_rgb(hex).is_some(), "{} {role} {hex}", set.id);
            }
        }
    }

    #[test]
    fn roles_and_scalars_read() {
        let file = ThemeFile::embedded().unwrap();
        let light = file.set("light").unwrap();
        assert_eq!(light.role("surface.canvas"), Some("#efeff3"));
        assert_eq!(light.rgb("surface.canvas"), Some([0xef, 0xef, 0xf3]));
        assert_eq!(light.scalars["radius.card"].points(), Some(14.0));
        assert_eq!(light.scalars["size.ctl-h"].points(), Some(28.0));
        assert_eq!(light.scalars["dur.fast"].seconds(), Some(0.15));
        assert_eq!(
            light.scalars["text.display.line-height"].number(),
            Some(1.0)
        );
        assert_eq!(light.scalars["text.display.line-height"].points(), None);
        assert!(matches!(
            light.scalars["ease.standard"],
            Scalar::CubicBezier { .. }
        ));
    }

    #[test]
    fn a_foreign_version_is_refused() {
        assert!(matches!(
            ThemeFile::parse(r#"{"version": 2, "sets": []}"#),
            Err(Error::Version { found: 2 })
        ));
    }

    #[test]
    fn bad_hex_is_none() {
        assert_eq!(hex_to_rgb("efeff3"), None);
        assert_eq!(hex_to_rgb("#efeff"), None);
        assert_eq!(hex_to_rgb("#gggggg"), None);
    }
}
