//! The Theme screen (SPEC T1 to T6): the settings, how they reach the Kit, and the preview of the set they pick.

use std::rc::Rc;

use rune::{Color, ColorScheme, Cx, El, SystemMaterial, TextStyle, Tx, col, row, text};
use rune_kit_core::{Kit, KitEnv, Menu, SegmentedControl};

use crate::{State, kit};

/// T1.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Scheme {
    #[default]
    System,
    Light,
    Dark,
}

impl Scheme {
    fn next(self) -> Self {
        match self {
            Scheme::System => Scheme::Light,
            Scheme::Light => Scheme::Dark,
            Scheme::Dark => Scheme::System,
        }
    }

    pub fn title(self) -> &'static str {
        match self {
            Scheme::System => "Auto",
            Scheme::Light => "Light",
            Scheme::Dark => "Dark",
        }
    }
}

/// T2.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Contrast {
    #[default]
    System,
    On,
    Off,
}

impl Contrast {
    fn next(self) -> Self {
        match self {
            Contrast::System => Contrast::On,
            Contrast::On => Contrast::Off,
            Contrast::Off => Contrast::System,
        }
    }
}

/// T5.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Density {
    Compact,
    #[default]
    Regular,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Settings {
    pub scheme: Scheme,
    pub contrast: Contrast,
    /// One of [`kit::ACCENTS`].
    pub accent: &'static str,
    /// T4: a material on navigation and floating controls, else solid fills.
    pub glass: bool,
    pub density: Density,
}

impl Default for Settings {
    fn default() -> Self {
        Self {
            scheme: Scheme::default(),
            contrast: Contrast::default(),
            accent: kit::ACCENTS[0],
            glass: true,
            density: Density::default(),
        }
    }
}

impl Settings {
    /// The window's environment with the forced scheme and contrast in it.
    fn env(&self, mut env: KitEnv) -> KitEnv {
        match self.scheme {
            Scheme::System => {}
            Scheme::Light => env.dark = false,
            Scheme::Dark => env.dark = true,
        }
        match self.contrast {
            Contrast::System => {}
            Contrast::On => env.increased_contrast = true,
            Contrast::Off => env.increased_contrast = false,
        }
        env
    }
}

impl State {
    /// The Kit of the settings in a window's environment.
    pub fn kit(&self, env: KitEnv) -> Rc<Kit> {
        self.kit_theme.kit(&self.settings.env(env))
    }

    /// One change of the settings, live in the whole app (T3).
    pub fn set_theme(&mut self, tx: &mut Tx, change: impl FnOnce(&mut Settings)) {
        self.react(tx);
        let before = self.settings;
        change(&mut self.settings);
        let now = self.settings;
        if (now.accent, now.density) != (before.accent, before.density) {
            self.kit_theme = kit::theme(now.accent, now.density);
        }
        // The Mac's native chrome follows; iOS has no override, so the view resolves the theme from the state too.
        if now.scheme != before.scheme {
            tx.set_color_scheme(match now.scheme {
                Scheme::System => ColorScheme::System,
                Scheme::Light => ColorScheme::Light,
                Scheme::Dark => ColorScheme::Dark,
            });
        }
    }

    pub(crate) fn cycle_scheme(&mut self, tx: &mut Tx) {
        self.set_theme(tx, |t| t.scheme = t.scheme.next());
    }

    pub(crate) fn cycle_contrast(&mut self, tx: &mut Tx) {
        self.set_theme(tx, |t| t.contrast = t.contrast.next());
    }

    pub(crate) fn next_accent(&mut self, tx: &mut Tx) {
        self.set_theme(tx, |t| {
            let at = kit::ACCENTS.iter().position(|a| *a == t.accent);
            t.accent = kit::ACCENTS[at.map_or(0, |i| (i + 1) % kit::ACCENTS.len())];
        });
    }

    pub(crate) fn toggle_glass(&mut self, tx: &mut Tx) {
        self.set_theme(tx, |t| t.glass = !t.glass);
    }

    pub(crate) fn toggle_density(&mut self, tx: &mut Tx) {
        self.set_theme(tx, |t| {
            t.density = match t.density {
                Density::Compact => Density::Regular,
                Density::Regular => Density::Compact,
            };
        });
    }
}

/// T4 for a bar or a floating control. The Mac puts Liquid Glass behind it (no ancestor may paint under it); Rune has
/// none on iOS, so the iPhone frosts what Rune drew behind it.
///
/// Rune draws no fill on an element with a native material, so the tint goes on the child, over the glass. Without it
/// the bar takes its shade from whatever is behind the window: near black over a dark desktop, under dark text.
pub fn surface(s: &State, el: El, tint: Color) -> El {
    if s.settings.glass && !s.phone {
        col()
            .system_material(SystemMaterial::Glass)
            .child(el.fill(tint.alpha(TINT)))
    } else {
        frosted(s, el, tint)
    }
}

/// The glass no system material reaches, which shows only what is behind the window: a blur of what Rune drew behind
/// the element (anomalyco/rune#12047). Solid with glass off.
pub fn frosted(s: &State, el: El, tint: Color) -> El {
    if s.settings.glass {
        el.backdrop_blur(BLUR).fill(tint.alpha(TINT))
    } else {
        el.fill(tint)
    }
}

/// [`frosted`] for a Mac menu, whose surface the kit builds.
pub(crate) fn frosted_menu(s: &State, k: &Kit, menu: Menu) -> Menu {
    if s.settings.glass && !s.phone {
        menu.backdrop_blur(BLUR)
            .surface_fill(k.c.layer_01.alpha(TINT))
    } else {
        menu
    }
}

const BLUR: f32 = 24.0;
const TINT: f32 = 0.6;

/// The settings (T1 to T5) over the preview of the set they pick (T6).
pub fn screen(s: &State, k: &Kit, cx: &mut Cx<State>) -> El {
    let env = s.settings.env(KitEnv::of(cx));
    let body = col().key("screen-theme").w_full().grow(1.0).min_h(0.0);
    let pad = kit::controls(k).padding_x;
    if s.phone && k.text_scale() > STACK_SCALE {
        // Large text: each label stands over its control, and the panel scrolls with the preview instead of floating
        // over more of the screen than it leaves.
        let panel = controls(s, k, &env, true).fill(k.c.layer_01).radius(14.0);
        body.child(preview(s, k, &env, pad, Some(panel)))
    } else if s.phone {
        // The preview scrolls under the floating panel, so the frosted fill has something to frost.
        let width = cx.window_size().0 - 2.0 * pad;
        let height = 5.0 * kit::controls(k).height + 6.0 * pad;
        let panel = surface(s, controls(s, k, &env, false), k.c.layer_01)
            .absolute(pad, pad)
            .w(width)
            .radius(14.0);
        body.child(preview(s, k, &env, height + 2.0 * pad, None))
            .child(panel)
    } else {
        // A band the width of the detail: a material shows what is behind the window, so no fill may surround it.
        body.child(surface(s, controls(s, k, &env, false), k.c.layer_01).w_full())
            .child(preview(s, k, &env, pad, None))
    }
}

/// Above this text scale a label and its segments no longer share an iPhone's width.
pub(crate) const STACK_SCALE: f32 = 1.3;

fn controls(s: &State, k: &Kit, env: &KitEnv, stacked: bool) -> El {
    let t = s.settings;
    let pad = kit::controls(k).padding_x;
    let labelled = |name: &'static str, control: El| {
        if stacked {
            return col()
                .gap(4.0)
                .child(text(name).font(k.ty.body).color(k.c.text_muted))
                .child(control);
        }
        row()
            .h(kit::controls(k).height)
            .gap(pad)
            .center_y()
            .child(
                text(name)
                    .w(k.text_size(64.0))
                    .font(k.ty.body)
                    .color(k.c.text_muted),
            )
            .child(control)
    };
    let mut accents = row().gap(pad).center_y();
    for accent in kit::ACCENTS {
        let selected = t.accent == accent;
        let fill = kit::color(
            &kit::set(env.dark, env.increased_contrast, accent),
            "brand.brand-fill",
        );
        let mut swatch = row()
            .key(format!("accent-{accent}"))
            .role("button")
            .label(format!("Accent {accent}"))
            .a11y_selected(selected)
            // The Mac adapter drops `selected` on a button.
            .a11y_value(if selected { "selected" } else { "not selected" })
            .focusable(true)
            .w(24.0)
            .h(24.0)
            .radius(12.0)
            .fill(fill)
            .on_press(move |s: &mut State, tx: &mut Tx| s.set_theme(tx, |t| t.accent = accent));
        if selected {
            swatch = swatch.border(2.0, k.c.text_base);
        }
        accents = accents.child(swatch);
    }
    col()
        .key("theme-controls")
        .padding(pad)
        .gap(pad)
        .child(labelled(
            "Scheme",
            segments(
                k,
                "scheme",
                &[
                    ("light", Scheme::Light),
                    ("dark", Scheme::Dark),
                    ("system", Scheme::System),
                ],
                t.scheme,
                |t, v| t.scheme = v,
            ),
        ))
        .child(labelled(
            "Contrast",
            segments(
                k,
                "contrast",
                &[
                    ("on", Contrast::On),
                    ("off", Contrast::Off),
                    ("system", Contrast::System),
                ],
                t.contrast,
                |t, v| t.contrast = v,
            ),
        ))
        .child(labelled("Accent", accents))
        .child(labelled(
            "Glass",
            segments(
                k,
                "glass",
                &[("on", true), ("solid", false)],
                t.glass,
                |t, v| t.glass = v,
            ),
        ))
        .child(labelled(
            "Density",
            segments(
                k,
                "density",
                &[("compact", Density::Compact), ("regular", Density::Regular)],
                t.density,
                |t, v| t.density = v,
            ),
        ))
}

/// A segmented control over the values of one setting; segment `x` of `name` is keyed `name-x`.
fn segments<V: Copy + PartialEq + 'static, const N: usize>(
    k: &Kit,
    name: &'static str,
    options: &[(&'static str, V); N],
    current: V,
    set: fn(&mut Settings, V),
) -> El {
    let labels = options.map(|(id, _)| {
        let mut chars = id.chars();
        chars
            .next()
            .map(|c| c.to_uppercase().collect::<String>() + chars.as_str())
            .unwrap_or_default()
    });
    let selected = options.iter().position(|(_, v)| *v == current);
    // The toolbar's scheme button is keyed `scheme`.
    let mut control = SegmentedControl::new(&labels, selected)
        .key(format!("{name}-setting"))
        .label(name);
    for (i, (id, _)) in options.iter().enumerate() {
        control = control.segment_key(i, format!("{name}-{id}"));
    }
    let values = *options;
    control
        .on_pick(move |s: &mut State, i, tx: &mut Tx| s.set_theme(tx, |t| set(t, values[i].1)))
        .build(k)
}

/// T6: a swatch of every colour role of the set on show, then the type scale.
fn preview(s: &State, k: &Kit, env: &KitEnv, top: f32, lead: Option<El>) -> El {
    let set = kit::set(env.dark, env.increased_contrast, s.settings.accent);
    let pad = kit::controls(k).padding_x;
    let heading = |title: &str| {
        text(title.to_owned())
            .font(k.ty.body_medium)
            .color(k.c.text_base)
    };
    let mut swatches = row().w_full().flex_wrap().gap(pad);
    // The presets are not roles of their own: the picked one already stands in the brand's roles.
    for id in set.roles.keys().filter(|id| !id.starts_with("accent.")) {
        swatches = swatches.child(
            row()
                .key(format!("role-{id}"))
                .w(k.text_size(164.0))
                .h(kit::controls(k).height)
                .gap(8.0)
                .center_y()
                .child(
                    row()
                        .key(format!("swatch-{id}"))
                        .w(24.0)
                        .h(24.0)
                        .radius(6.0)
                        .border(1.0, k.c.border_base)
                        .fill(kit::color(&set, id)),
                )
                .child(text(id.clone()).font(k.ty.small).color(k.c.text_base)),
        );
    }
    let mut scale = col().w_full().gap(pad);
    for name in ["micro", "xs", "sm", "md", "base", "lg", "display"] {
        let size = kit::points(&set, &format!("text.{name}.size"));
        scale = scale.child(
            text(format!("{name} {size}: The quick brown fox"))
                .key(format!("type-{name}"))
                .font(k.text(TextStyle::new(size, 400.0)))
                .color(k.c.text_base),
        );
    }
    col()
        .key("theme-preview")
        .scroll(Default::default())
        .w_full()
        .grow(1.0)
        .min_h(0.0)
        .fill(k.c.page)
        .child(
            col()
                .w_full()
                .px(pad)
                .pt(top)
                .pb(pad)
                .gap(pad)
                .children(lead)
                .child(heading("Colour roles"))
                .child(swatches)
                .child(heading("Type scale"))
                .child(scale),
        )
}
