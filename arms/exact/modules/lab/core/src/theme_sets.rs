//! The token sets of `core/theme` as lists: Contract has no map type.

use std::collections::{BTreeMap, BTreeSet};

use theme::{Contrast, Scalar, Scheme, ThemeFile};

/// A colour role: a dotted id (`surface.canvas`, or `brand` inside an accent preset) and its `#rrggbb`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Role {
    /// The role's id.
    pub id: String,
    /// The colour.
    pub hex: String,
}

/// A length in points, a duration in seconds or a unitless number.
#[derive(Debug, Clone, PartialEq)]
pub struct Measure {
    /// The token's id, such as `radius.card`.
    pub id: String,
    /// Its value.
    pub value: f64,
}

/// A cubic Bézier easing.
#[derive(Debug, Clone, PartialEq)]
pub struct Easing {
    /// The token's id, such as `ease.standard`.
    pub id: String,
    /// `[x1, y1, x2, y2]`.
    pub points: [f64; 4],
}

/// One token set.
#[derive(Debug, Clone, PartialEq)]
pub struct ThemeSet {
    /// `light`, `dark`, `light-contrast` or `dark-contrast`.
    pub id: String,
    /// The dark appearance.
    pub dark: bool,
    /// The increased-contrast colours.
    pub increased_contrast: bool,
    /// Every colour role, sorted by id.
    pub roles: Vec<Role>,
    /// Every number, sorted by id.
    pub scalars: Vec<Measure>,
    /// Every easing, sorted by id.
    pub easings: Vec<Easing>,
}

/// The roles one accent preset gives one set.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AccentSet {
    /// The set's id.
    pub set: String,
    /// Named without the `accent.<id>.` prefix.
    pub roles: Vec<Role>,
}

/// One accent preset.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AccentPreset {
    /// `violet`, `rose` and so on.
    pub id: String,
    /// Its roles in each token set, in the order of [`sets`].
    pub sets: Vec<AccentSet>,
}

fn roles(map: &BTreeMap<String, String>) -> Vec<Role> {
    map.iter()
        .map(|(id, hex)| Role {
            id: id.clone(),
            hex: hex.clone(),
        })
        .collect()
}

/// Light, dark, light-contrast and dark-contrast.
pub fn sets() -> Result<Vec<ThemeSet>, String> {
    let file = ThemeFile::embedded().map_err(|e| e.to_string())?;
    Ok(file
        .sets
        .into_iter()
        .map(|set| {
            let mut scalars = Vec::new();
            let mut easings = Vec::new();
            for (id, scalar) in &set.scalars {
                let id = id.clone();
                if let Scalar::CubicBezier { value } = scalar {
                    easings.push(Easing { id, points: *value });
                } else if let Some(value) = scalar
                    .points()
                    .or_else(|| scalar.seconds())
                    .or_else(|| scalar.number())
                {
                    scalars.push(Measure { id, value });
                }
            }
            ThemeSet {
                dark: set.scheme == Scheme::Dark,
                increased_contrast: set.contrast == Contrast::Increased,
                roles: roles(&set.roles),
                id: set.id,
                scalars,
                easings,
            }
        })
        .collect())
}

/// The accent presets, sorted by id.
pub fn accents() -> Result<Vec<AccentPreset>, String> {
    let sets = sets()?;
    let split = |role: &Role| {
        let (preset, name) = role.id.strip_prefix("accent.")?.split_once('.')?;
        Some((
            preset.to_owned(),
            Role {
                id: name.to_owned(),
                hex: role.hex.clone(),
            },
        ))
    };
    let ids: BTreeSet<String> = sets
        .iter()
        .flat_map(|set| set.roles.iter().filter_map(|role| Some(split(role)?.0)))
        .collect();
    Ok(ids
        .into_iter()
        .map(|id| AccentPreset {
            sets: sets
                .iter()
                .map(|set| AccentSet {
                    set: set.id.clone(),
                    roles: set
                        .roles
                        .iter()
                        .filter_map(split)
                        .filter_map(|(preset, role)| (preset == id).then_some(role))
                        .collect(),
                })
                .collect(),
            id,
        })
        .collect())
}
