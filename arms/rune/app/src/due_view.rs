//! Due dates on screen (C2): the date control opened from a card, the "Due" screen and the pending notifications that
//! follow every change.

use std::{borrow::Cow, rc::Rc};

use lab_core::board;
use rune::{Cx, El, GrowthSpec, Key, KeyEvent, NativeView, Tx, col, el, row, text};
use rune_kit_core::Kit;

use crate::{
    Screen, State,
    due::{self, Day, Group, Notifier, Now},
    port::sys,
    theme,
};

/// A row of the "Due" screen, a group's heading or a card.
const LINE: f32 = 44.0;

/// The open date control of one card.
pub struct Picker {
    pub card: i64,
    /// What "Set" writes where no system control is hosted (headless).
    pub draft: Day,
    view: NativeView,
    attached: bool,
}

#[derive(Default)]
pub struct DueState {
    pub picker: Option<Picker>,
    /// The clock of a test; the system's when unset.
    pub now: Option<Now>,
    pub notifier: Option<Box<dyn Notifier>>,
    /// The next sync asks for permission: a date was just set.
    ask: bool,
}

impl State {
    pub(crate) fn now(&self) -> Now {
        self.due.now.unwrap_or_else(sys::local_now)
    }

    /// Opens the platform's date control on a card.
    pub(crate) fn open_due(&mut self, id: i64, tx: &mut Tx) {
        self.commit_edit(tx);
        let Some(card) = self.board.card(id) else {
            return;
        };
        let draft = card
            .due
            .as_deref()
            .and_then(Day::parse)
            .unwrap_or_else(|| self.now().day);
        self.react(tx);
        self.board.selected = Some(id);
        self.due.picker = Some(Picker {
            card: id,
            draft,
            view: NativeView::new(),
            attached: false,
        });
        tx.focus("date-picker", false);
    }

    fn close_due(&mut self, tx: &mut Tx) {
        self.react(tx);
        self.due.picker = None;
        tx.focus("board", false);
    }

    fn set_picked(&mut self, tx: &mut Tx) {
        let Some(picker) = &self.due.picker else {
            return;
        };
        let (id, day) = (
            picker.card,
            sys::picked(&picker.view).unwrap_or(picker.draft),
        );
        self.close_due(tx);
        self.set_due(id, Some(day), tx);
    }

    fn clear_picked(&mut self, tx: &mut Tx) {
        let Some(id) = self.due.picker.as_ref().map(|p| p.card) else {
            return;
        };
        self.close_due(tx);
        self.set_due(id, None, tx);
    }

    /// One core operation; setting a date is what asks for permission.
    pub(crate) fn set_due(&mut self, id: i64, day: Option<Day>, tx: &mut Tx) {
        let due = day.map(Day::iso);
        if self.board.card(id).is_none_or(|c| c.due == due) {
            return;
        }
        self.due.ask = due.is_some();
        self.board_change(tx, |db| board::set_card_due(db, id, due.as_deref()));
    }

    /// Makes the pending notifications those of the cards as loaded.
    pub(crate) fn sync_due(&mut self) {
        let now = self.now();
        let pending = due::reminders(self.board.cards.iter().flatten(), now);
        let ask = std::mem::take(&mut self.due.ask);
        if let Some(notifier) = &mut self.due.notifier {
            notifier.sync(&pending, ask);
        }
    }

    /// The Board with that card selected and in view. The reveal waits for the commit, which builds the lists, and
    /// finds a row the virtual list has not mounted.
    pub(crate) fn open_due_card(&mut self, id: i64, tx: &mut Tx) {
        self.board.selected = Some(id);
        self.navigate(Screen::Board, tx);
        let Some((c, _)) = self.board.locate(id) else {
            return;
        };
        if self.phone {
            self.show_page(c / 2, tx);
        }
        tx.scroll_into_view(format!("card-{id}"));
    }

    /// Every frame: the system control goes into its view once that is in the window.
    pub(crate) fn poll_due(&mut self, tx: &mut Tx) {
        let Some(picker) = &mut self.due.picker else {
            return;
        };
        if !picker.attached && picker.view.in_window() {
            picker.attached = sys::attach_picker(&picker.view, picker.draft);
        }
        // Headless runs have no window to wait for.
        if !picker.attached && cfg!(not(test)) {
            tx.wake_after(std::time::Duration::from_millis(16));
        }
    }
}

fn picker_key(s: &mut State, ev: &KeyEvent, tx: &mut Tx) -> bool {
    match ev.key {
        Key::Escape => s.close_due(tx),
        Key::Enter => s.set_picked(tx),
        _ => return false,
    }
    true
}

/// The date control over the Board, with what it writes.
pub fn overlay(s: &State, k: &Kit, layer: &mut Vec<El>) {
    let Some(picker) = &s.due.picker else {
        return;
    };
    // The system's inline calendar on the iPhone, the graphical one on the Mac.
    let (w, h) = if s.phone {
        (320.0, 340.0)
    } else {
        (139.0, 148.0)
    };
    let height = if s.phone { 44.0 } else { 28.0 };
    let button = |key: &'static str, label: &'static str| {
        row()
            .key(key)
            .role("button")
            .label(label)
            .focusable(true)
            .h(height)
            .px(16.0)
            .center()
            .radius(8.0)
            .fill(k.c.layer_01)
            .child(text(label).font(k.ty.small_medium).color(k.c.text_base))
    };
    let title = s
        .board
        .card(picker.card)
        .map_or_else(String::new, |c| c.title.clone());
    let dialog = col()
        .key("date-picker")
        .role("dialog")
        .label("Due date")
        .focusable(true)
        .on_key_preview(picker_key)
        .w(w + 32.0)
        .px(16.0)
        .py(16.0)
        .gap(12.0)
        .items_center()
        .radius(12.0)
        .border(1.0, k.c.layer_01)
        .child(
            text(title)
                .font(k.ty.body_medium)
                .color(k.c.text_base)
                .truncate()
                .w_full(),
        )
        .child(
            el().key("date-control")
                .size(w, h)
                .native_view(&picker.view),
        )
        .child(
            row()
                .gap(8.0)
                .child(
                    button("due-set", "Set")
                        .on_press(|s: &mut State, tx: &mut Tx| s.set_picked(tx)),
                )
                .child(
                    button("due-clear", "Clear")
                        .on_press(|s: &mut State, tx: &mut Tx| s.clear_picked(tx)),
                )
                .child(
                    button("due-cancel", "Cancel")
                        .on_press(|s: &mut State, tx: &mut Tx| s.close_due(tx)),
                ),
        );
    layer.push(
        col()
            .key("date-scrim")
            .absolute(0.0, 0.0)
            .w_full()
            .h_full()
            .items_center()
            .pt(if s.phone { 120.0 } else { 80.0 })
            .modal_tx(true, |s: &mut State, tx: &mut Tx| s.close_due(tx))
            .child(theme::frosted(s, dialog, k.c.layer_02)),
    );
}

#[derive(Clone)]
enum Line {
    Heading(Group),
    Card {
        id: i64,
        title: String,
        date: String,
        column: String,
        overdue: bool,
    },
}

fn lines(s: &State) -> Vec<Line> {
    let today = s.now().day;
    let mut out = Vec::new();
    for (group, cards) in due::grouped(s.board.cards.iter().flatten(), today) {
        out.push(Line::Heading(group));
        out.extend(cards.into_iter().map(|d| {
            Line::Card {
                id: d.card.id,
                title: d.card.title.clone(),
                date: d.due.short(),
                column: s
                    .board
                    .columns
                    .iter()
                    .find(|c| c.id == d.card.column_id)
                    .map_or_else(String::new, |c| c.title.clone()),
                overdue: group == Group::Overdue,
            }
        }));
    }
    out
}

/// The "Due" screen.
pub fn screen(s: &State, k: &Kit, _cx: &mut Cx<State>) -> El {
    let root = col().key("screen-due").w_full().grow(1.0).min_h(0.0);
    let lines = Rc::new(lines(s));
    if lines.is_empty() {
        return root.child(
            col().w_full().grow(1.0).center().child(
                text("No card has a due date")
                    .key("due-empty")
                    .font(k.ty.body)
                    .color(k.c.text_muted),
            ),
        );
    }
    let (ink, muted, danger, fill) = (k.c.text_base, k.c.text_muted, k.c.danger.fg, k.c.layer_01);
    let (body, small, heading) = (k.ty.body, k.ty.small, k.ty.body_medium);
    let keys = Rc::clone(&lines);
    let list = col().w_full().growth(GrowthSpec::default()).virtual_rows(
        lines.len(),
        LINE,
        move |_: &State, i| match &keys[i] {
            Line::Heading(group) => Cow::Owned(format!("due-group-{}", group.title())),
            Line::Card { id, .. } => Cow::Owned(format!("due-row-{id}")),
        },
        move |_: &State, i| match lines[i].clone() {
            Line::Heading(group) => row()
                .w_full()
                .h(LINE)
                .px(4.0)
                .items_end()
                .pb(8.0)
                .role("heading")
                .label(group.title())
                .child(text(group.title()).font(heading).color(ink)),
            Line::Card {
                id,
                title,
                date,
                column,
                overdue,
            } => col()
                .w_full()
                .h(LINE)
                .pb(4.0)
                .child(
                    row()
                        .w_full()
                        .h(LINE - 4.0)
                        .px(12.0)
                        .gap(12.0)
                        .center_y()
                        .radius(8.0)
                        .fill(fill)
                        .child(
                            text(title.clone())
                                .font(body)
                                .color(ink)
                                .truncate()
                                .grow(1.0)
                                .min_w(0.0),
                        )
                        .child(text(column).font(small).color(muted))
                        .child(text(date.clone()).font(small).color(if overdue {
                            danger
                        } else {
                            muted
                        })),
                )
                .role("button")
                .label(format!("{title}, due {date}"))
                .focusable(true)
                .on_press(move |s: &mut State, tx: &mut Tx| s.open_due_card(id, tx)),
        },
    );
    root.child(
        col()
            .key("due-scroll")
            .scroll(Default::default())
            .w_full()
            .grow(1.0)
            .min_h(0.0)
            .px(16.0)
            .child(list),
    )
}
