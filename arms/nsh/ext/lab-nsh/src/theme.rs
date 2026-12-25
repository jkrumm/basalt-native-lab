//! The token sets of `core/theme`, embedded at build time: no file is read, so the calls are synchronous.

use std::collections::{BTreeMap, BTreeSet};

use nsh_core::prelude::*;
use theme::{Contrast, Scalar, Scheme, ThemeFile};

use crate::library::message;

/// One token set.
#[derive(Debug, Clone, PartialEq, JsObject)]
pub struct ThemeSet {
    /// `light`, `dark`, `light-contrast` or `dark-contrast`.
    pub id: String,
    /// The dark appearance.
    pub dark: bool,
    /// The increased-contrast colours.
    pub increased_contrast: bool,
    /// Colour roles, dotted id to `#rrggbb`: `surface.canvas`, `accent.violet.brand`.
    pub roles: BTreeMap<String, String>,
    /// Lengths in points (`radius.card`), durations in seconds (`dur.fast`) and unitless numbers.
    pub scalars: BTreeMap<String, f64>,
    /// Cubic Bézier easings, `[x1, y1, x2, y2]`: `ease.standard`.
    pub easings: BTreeMap<String, Vec<f64>>,
}

/// One accent preset: in each set, the roles it gives, named without the `accent.<id>.` prefix.
#[derive(Debug, Clone, PartialEq, JsObject)]
pub struct AccentPreset {
    /// `violet`, `rose` and so on.
    pub id: String,
    /// Set id to role name (`brand`, `chart-1`) to `#rrggbb`.
    pub roles: BTreeMap<String, BTreeMap<String, String>>,
}

fn sets() -> Result<Vec<ThemeSet>, String> {
    let file = ThemeFile::embedded().map_err(message)?;
    Ok(file
        .sets
        .into_iter()
        .map(|set| {
            let mut scalars = BTreeMap::new();
            let mut easings = BTreeMap::new();
            for (name, scalar) in set.scalars {
                if let Scalar::CubicBezier { value } = scalar {
                    easings.insert(name, value.to_vec());
                } else if let Some(value) = scalar
                    .points()
                    .or_else(|| scalar.seconds())
                    .or_else(|| scalar.number())
                {
                    scalars.insert(name, value);
                }
            }
            ThemeSet {
                id: set.id,
                dark: set.scheme == Scheme::Dark,
                increased_contrast: set.contrast == Contrast::Increased,
                roles: set.roles,
                scalars,
                easings,
            }
        })
        .collect())
}

fn accents() -> Result<Vec<AccentPreset>, String> {
    let sets = sets()?;
    let split = |role: &str| {
        let (preset, name) = role.strip_prefix("accent.")?.split_once('.')?;
        Some((preset.to_owned(), name.to_owned()))
    };
    let ids: BTreeSet<String> = sets
        .iter()
        .flat_map(|set| set.roles.keys().filter_map(|role| Some(split(role)?.0)))
        .collect();
    Ok(ids
        .into_iter()
        .map(|id| {
            let roles = sets
                .iter()
                .map(|set| {
                    let own = set.roles.iter().filter_map(|(role, hex)| {
                        let (preset, name) = split(role)?;
                        (preset == id).then(|| (name, hex.clone()))
                    });
                    (set.id.clone(), own.collect())
                })
                .collect();
            AccentPreset { id, roles }
        })
        .collect())
}

/// The design tokens.
#[module]
pub struct Theme;

#[module]
impl Theme {
    /// Light, dark, light-contrast and dark-contrast.
    pub fn sets() -> Result<Vec<ThemeSet>, String> {
        sets()
    }

    /// The accent presets, sorted by id.
    pub fn accents() -> Result<Vec<AccentPreset>, String> {
        accents()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn theme_has_four_sets() {
        let sets = sets().unwrap();
        let ids: Vec<&str> = sets.iter().map(|s| s.id.as_str()).collect();
        assert_eq!(ids, ["light", "dark", "light-contrast", "dark-contrast"]);
        assert_eq!(sets[0].scalars["radius.card"], 14.0);
        assert_eq!(sets[0].easings["ease.standard"].len(), 4);
        let violet = accents()
            .unwrap()
            .into_iter()
            .find(|a| a.id == "violet")
            .unwrap();
        assert_eq!(violet.roles.len(), 4);
        assert_eq!(
            violet.roles["light"]["brand"],
            sets[0].roles["accent.violet.brand"]
        );
    }
}
