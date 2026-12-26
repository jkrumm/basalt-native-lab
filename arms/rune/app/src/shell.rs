//! The shell of SPEC.md: on the Mac a sidebar and a toolbar (SH1, SH2), on the iPhone a top bar and a tab bar with a
//! sheet (SH1, SH2, SH5). Rune bridges no system sidebar, toolbar, tab bar or sheet, so each is drawn here.

use std::borrow::Cow;

use rune::{Anim, Cx, El, GrowthSpec, Shortcut, Tx, col, el, row, text, text_input};
use rune_kit_core::{
    Kit, Sheet, SheetDesktopPresentation, SheetDetent, Sidebar, SidebarRow, Toolbar,
};

use crate::{
    Screen, State, actions, board, due_view, kit, motion, motion::SELECTION_SPRING, photos, reader,
    theme,
};

pub const SIDEBAR_WIDTH: f32 = 200.0;
/// Room for the traffic lights above the first sidebar row, the toolbar's height.
pub const TOOLBAR_HEIGHT: f32 = 48.0;
pub const PHONE_BAR: f32 = 44.0;
const TAB_HEIGHT: f32 = 52.0;
/// Long enough that the 20 s fling of s04 (up to 6,000 pt/s) never reaches the end: a stall after it moves nothing.
const PLACEHOLDER_ROWS: usize = 2000;
const PLACEHOLDER_ROW: f32 = 64.0;

pub fn mac(s: &State, k: &Kit, cx: &mut Cx<State>) -> El {
    let mut sidebar = Sidebar::new()
        .label("Screens")
        .header_padding(TOOLBAR_HEIGHT, 8.0)
        .header(el());
    for screen in Screen::ALL {
        sidebar = sidebar.child(
            SidebarRow::new(screen.title())
                .selected(s.screen == screen)
                .on_select(move |s: &mut State, tx: &mut Tx| s.navigate(screen, tx))
                .build(k)
                .key(screen.nav_key())
                .motion(SELECTION_SPRING),
        );
    }
    let mut toolbar = Toolbar::new().title(s.screen.title());
    if s.screen == Screen::Photos && !s.hello {
        for button in photos::buttons(s, k) {
            toolbar = toolbar.trailing(button);
        }
    }
    let toolbar = toolbar
        .trailing(search_field(s, k).w(220.0))
        .trailing(scheme_button(s, k))
        .build(k);
    let toolbar = theme::surface(s, toolbar, k.c.page);
    // Only the bars stand over the window's material: the Theme screen fills around its own.
    let mut content = col()
        .key("content")
        .w_full()
        .grow(1.0)
        .min_h(0.0)
        .child(screen_body(s, k, cx));
    if s.screen != Screen::Theme || s.hello {
        content = content.fill(k.c.page);
    }
    let mut layer = Vec::new();
    if s.screen == Screen::Board && !s.hello {
        board::overlays(s, k, cx, &mut layer);
    }
    row()
        .key("window")
        .w_full()
        .h_full()
        .child(theme::surface(
            s,
            col()
                .key("sidebar-pane")
                .w(SIDEBAR_WIDTH)
                .h_full()
                .child(sidebar.build(k)),
            k.c.layer_01,
        ))
        .child(
            col()
                .key("detail")
                .grow(1.0)
                .min_w(0.0)
                .h_full()
                .child(toolbar)
                .child(content),
        )
        .children(layer)
}

pub fn phone(s: &State, k: &Kit, cx: &mut Cx<State>) -> El {
    let [top, _, bottom, _] = cx.safe_area();
    let on_photos = s.screen == Screen::Photos && !s.hello;
    // The iPhone's viewer is full screen: its bar, the photo and the strip, over the tabs.
    if on_photos && s.photos.viewing {
        let bar = row()
            .key("viewer-bar")
            .w_full()
            .h(PHONE_BAR)
            .px(16.0)
            .gap(8.0)
            .center_y()
            .children(photos::buttons(s, k));
        let bar = theme::surface(s, bar, k.c.page);
        let body = photos::screen(s, k, cx);
        let mut layer = Vec::new();
        details_sheet(s, k, cx, &mut layer);
        return col()
            .key("window")
            .w_full()
            .h_full()
            .pt(top)
            .pb(bottom)
            .fill(k.c.page)
            .child(bar)
            .child(body)
            .children(layer);
    }
    let bar = col()
        .key("navbar")
        .w_full()
        .pt(top)
        .child(
            row()
                .h(PHONE_BAR)
                .w_full()
                .px(16.0)
                .gap(8.0)
                .center()
                .child(
                    text(s.screen.title())
                        .key("navbar-title")
                        .font(k.ty.body_medium)
                        .color(k.c.text_base),
                )
                .children(if on_photos {
                    photos::buttons(s, k)
                } else {
                    Vec::new()
                }),
        )
        .child(
            row()
                .w_full()
                .px(16.0)
                .pb(8.0)
                .gap(8.0)
                .child(search_field(s, k).grow(1.0))
                .child(scheme_button(s, k)),
        );
    let bar = theme::surface(s, bar, k.c.page);
    let tabs = row()
        .key("tabbar")
        .role("tablist")
        .label("Screens")
        .w_full()
        .pb(bottom)
        .children(Screen::ALL.map(|screen| tab(s, k, screen)));
    let tabs = theme::surface(s, tabs, k.c.layer_01);
    let mut body = col()
        .key("detail")
        .w_full()
        .grow(1.0)
        .min_h(0.0)
        .child(screen_body(s, k, cx));
    let on_board = s.screen == Screen::Board && !s.hello;
    if !s.hello && s.screen == Screen::Reader {
        body = body.child(reader_buttons(k));
    }
    let mut layer = Vec::new();
    details_sheet(s, k, cx, &mut layer);
    if on_board {
        board::overlays(s, k, cx, &mut layer);
    }
    col()
        .key("window")
        // A hardware keyboard: the iPhone has no menu, so Cmd-K is read here (harness/ios-runner plays s10 with it).
        .on_key_preview(|s: &mut State, ev, tx: &mut Tx| {
            if s.hello {
                return false;
            }
            if ev.is_command('k') {
                s.open_search(tx);
                return true;
            }
            // The card shortcuts of the action table; without one allowed, the key stays with the view under it.
            let action = actions::card_actions().map(|(a, _)| a).find(|a| {
                a.shortcut
                    .parse::<Shortcut>()
                    .is_ok_and(|k| k.matches_key(ev))
            });
            match action {
                Some(action) if action.enabled(s) => {
                    (action.run)(s, tx);
                    true
                }
                _ => false,
            }
        })
        .w_full()
        .h_full()
        .fill(k.c.page)
        .child(bar)
        .child(body)
        .child(tabs)
        .children(layer)
}

fn tab(s: &State, k: &Kit, screen: Screen) -> El {
    let selected = s.screen == screen;
    col()
        .key(screen.nav_key())
        .motion(SELECTION_SPRING)
        .role("tab")
        .label(screen.title())
        .a11y_selected(selected)
        .focusable(true)
        .grow(1.0)
        .h(TAB_HEIGHT)
        .center()
        .on_press(move |s: &mut State, tx: &mut Tx| s.navigate(screen, tx))
        .child(
            text(screen.title())
                .font(if selected {
                    k.ty.small_medium
                } else {
                    k.ty.small
                })
                .color(if selected {
                    k.c.text_accent
                } else {
                    k.c.text_muted
                }),
        )
}

/// The box around a single-line text input.
pub fn field(k: &Kit, input: El) -> El {
    row()
        .h(kit::controls(k).height)
        .min_w(0.0)
        .px(kit::controls(k).padding_x)
        .radius(8.0)
        .fill(k.c.layer_01)
        .center_y()
        .child(input.grow(1.0).min_w(0.0))
}

fn search_field(s: &State, k: &Kit) -> El {
    field(
        k,
        text_input(&s.search, k.ty.body)
            .single_line()
            .key("search")
            .label("Search")
            .color(k.c.text_base)
            .placeholder("Search", k.c.text_faint)
            .on_edit(|s: &mut State| &mut s.search)
            .on_focus_change(|s: &mut State, focused, _: &mut Tx| s.search_focused = focused),
    )
}

pub fn button(k: &Kit, key: &'static str, label: String) -> El {
    row()
        .key(key)
        .role("button")
        .label(label.clone())
        .focusable(true)
        .h(kit::controls(k).height)
        .px(kit::controls(k).padding_x)
        .center()
        .radius(8.0)
        .fill(k.c.layer_01)
        .child(text(label).font(k.ty.small_medium).color(k.c.text_base))
}

fn scheme_button(s: &State, k: &Kit) -> El {
    button(k, "scheme", s.settings.scheme.title().to_owned())
        .label(format!("Scheme: {}", s.settings.scheme.title()))
        .on_press(|s: &mut State, tx: &mut Tx| s.cycle_scheme(tx))
}

fn reader_buttons(k: &Kit) -> El {
    row()
        .w_full()
        .px(16.0)
        .py(8.0)
        .gap(8.0)
        .child(
            button(k, "find-open", "Find".to_owned())
                .h(44.0)
                .grow(1.0)
                .on_press(|s: &mut State, tx: &mut Tx| s.open_find(tx)),
        )
        .child(
            button(k, "contents-open", "Contents".to_owned())
                .h(44.0)
                .grow(1.0)
                .on_press(|s: &mut State, tx: &mut Tx| s.open_sheet(tx)),
        )
}

/// SH5: a sheet with a medium (half height) and a large (full under the safe area) detent. Screen rows put their
/// details in it.
fn details_sheet(s: &State, k: &Kit, cx: &mut Cx<State>, layer: &mut Vec<El>) {
    let (title, body) = match s.screen {
        Screen::Reader if !s.hello => ("Contents".to_owned(), reader::sheet_contents(k)),
        screen => (
            format!("{} details", screen.title()),
            if screen == Screen::Photos && !s.photos.items.is_empty() {
                photos::info(s, k)
            } else {
                text("Nothing selected yet.")
                    .key("details-body")
                    .font(k.ty.body)
                    .color(k.c.text_muted)
            },
        ),
    };
    Sheet::new("details", &s.sheet)
        .title(title)
        .desktop_presentation(SheetDesktopPresentation::Sheet)
        .bind(|s: &mut State| &mut s.sheet)
        .on_detent(|s: &mut State, detent: SheetDetent, tx: &mut Tx| {
            let _ = s.sheet.set_detent(detent);
            s.react(tx);
        })
        .child(body)
        .motion(SELECTION_SPRING)
        .build(k, cx, layer);
}

/// The screen, fading in on a change (SH6). The one left goes at once: two screens' lists are never both mounted.
fn screen_body(s: &State, k: &Kit, cx: &mut Cx<State>) -> El {
    motion::fade(screen_content(s, k, cx), Anim::INSTANT)
}

/// The screen's placeholder: its name and a scrolling list of empty rows, so a fling moves something. The hello twin
/// draws nothing in it.
fn screen_content(s: &State, k: &Kit, cx: &mut Cx<State>) -> El {
    let screen = s.screen;
    if screen == Screen::Photos && !s.hello {
        return photos::screen(s, k, cx);
    }
    if screen == Screen::Reader && !s.hello {
        return reader::view(s, k, cx);
    }
    if screen == Screen::Theme && !s.hello {
        return theme::screen(s, k, cx);
    }
    if screen == Screen::Due && !s.hello {
        return due_view::screen(s, k, cx);
    }
    let mut body = col()
        .key(match screen {
            Screen::Photos => "screen-photos",
            Screen::Board => "screen-board",
            Screen::Reader => "screen-reader",
            Screen::Theme => "screen-theme",
            Screen::Due => "screen-due",
        })
        .w_full()
        .grow(1.0)
        .min_h(0.0);
    if s.hello {
        return body;
    }
    if screen == Screen::Board {
        return body.child(board::body(s, k));
    }
    let (fill, ink) = (k.c.layer_01, k.c.text_faint);
    let style = k.ty.small;
    let list = col().w_full().growth(GrowthSpec::default()).virtual_rows(
        PLACEHOLDER_ROWS,
        PLACEHOLDER_ROW,
        |_: &State, i| Cow::Owned(format!("placeholder-{i}")),
        move |_: &State, i| {
            row()
                .w_full()
                .h(PLACEHOLDER_ROW - 8.0)
                .mb(8.0)
                .px(16.0)
                .radius(8.0)
                .center_y()
                .fill(fill)
                .child(
                    text(format!("{} {}", screen.title(), i + 1))
                        .font(style)
                        .color(ink),
                )
        },
    );
    body = body.child(
        col()
            .key("scroll")
            .scroll(Default::default())
            .w_full()
            .grow(1.0)
            .px(16.0)
            .child(list),
    );
    body
}
