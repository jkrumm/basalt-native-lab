//! The Board screen (SPEC.md B1-B7): four virtualised columns, drag and drop, inline edit, context menu, the palette
//! or search sheet, and undo. Every change is one core board operation; the columns are reloaded after it.

use std::{borrow::Cow, cmp::Reverse, collections::BTreeSet};

use lab_core::{
    Db,
    board::{self, Card, Column},
};
use rune::{
    Cx, El, GrowthSpec, Key, KeyEvent, PointerPress, ScrollSnapAlign, ScrollSnapType, TextEdit,
    TextStyle, Tx, col, row, text, text_input,
};
use rune_kit_core::{
    Kit, Menu, MenuItem, Sheet, SheetDesktopPresentation, SheetDetent, SheetState,
};

use crate::{Screen, State, actions, motion::SELECTION_SPRING, theme};

/// A card with its gap, fixed so a column virtualises without measuring.
pub const ROW: f32 = 64.0;
const CARD: f32 = 56.0;

/// What the stacked card adds for its title's second line and the estimate under it.
const STACKED: f32 = 22.0;

/// Large text on the iPhone: beside the estimate a title has room for a few letters, so it takes two lines of the
/// card's whole width and the estimate moves under it.
fn stacked(phone: bool, scale: f32) -> bool {
    phone && scale > theme::STACK_SCALE
}

/// A card grows with its text; the gap under it does not.
fn card_height(phone: bool, scale: f32) -> f32 {
    let extra = if stacked(phone, scale) { STACKED } else { 0.0 };
    (CARD + extra) * scale
}

fn row_height(phone: bool, scale: f32) -> f32 {
    card_height(phone, scale) + ROW - CARD
}
/// Palette rows at most.
const RESULTS: usize = 20;
const PALETTE_WIDTH: f32 = 480.0;

/// A column header's height on the Mac; the iPhone's is its menu button's 44 pt (A11).
const HEADER: f32 = 36.0;

/// A card being dragged.
#[derive(Debug, Clone, Copy)]
struct CardDrag(i64);

/// What the palette can pick.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Pick {
    Card(i64),
    /// An action of [`actions::ACTIONS`] by id.
    Command(&'static str),
}

pub struct BoardState {
    pub columns: Vec<Column>,
    /// The cards of each column, in the order of `columns`.
    pub cards: Vec<Vec<Card>>,
    pub selected: Option<i64>,
    pub editing: Option<i64>,
    pub draft: TextEdit,
    /// The open editor holds the estimate, not the title (C1).
    pub editing_estimate: bool,
    /// The columns shown by estimate, highest first (C1): a view, the core keeps its positions.
    pub sorted: BTreeSet<usize>,
    /// The column whose menu is open.
    pub column_menu: Option<usize>,
    /// The card whose context menu is open, and where.
    pub menu: Option<(i64, PointerPress)>,
    /// The Mac's palette; the iPhone's search is `sheet`.
    pub palette: bool,
    pub sheet: SheetState,
    pub query: TextEdit,
    pub highlight: usize,
    /// The iPhone's page: two columns each.
    pub page: usize,
    /// Why the last Board change was not saved; it stays until a change is saved.
    pub error: Option<String>,
}

impl Default for BoardState {
    fn default() -> Self {
        Self {
            columns: Vec::new(),
            cards: Vec::new(),
            selected: None,
            editing: None,
            draft: TextEdit::default(),
            editing_estimate: false,
            sorted: BTreeSet::new(),
            column_menu: None,
            menu: None,
            palette: false,
            sheet: crate::sheet_state(),
            query: TextEdit::default(),
            highlight: 0,
            page: 0,
            error: None,
        }
    }
}

impl BoardState {
    /// The column index and row of a card.
    pub fn locate(&self, id: i64) -> Option<(usize, usize)> {
        self.cards
            .iter()
            .enumerate()
            .find_map(|(c, cards)| cards.iter().position(|x| x.id == id).map(|r| (c, r)))
    }

    pub fn card(&self, id: i64) -> Option<&Card> {
        self.locate(id).map(|(c, r)| &self.cards[c][r])
    }

    pub fn searching(&self) -> bool {
        self.palette || self.sheet.is_open()
    }
}

/// How well `query` matches `text`: every word must be a subsequence, ignoring case. Higher is better: matches that
/// run together and matches at a word's start score more. `None` when a word does not match.
pub fn score(query: &str, text: &str) -> Option<i32> {
    let text: Vec<char> = text.to_lowercase().chars().collect();
    let mut total = 0;
    for word in query.to_lowercase().split_whitespace() {
        total += word_score(word, &text)?;
    }
    Some(total)
}

fn word_score(word: &str, text: &[char]) -> Option<i32> {
    let first = word.chars().next()?;
    // The best greedy run over every place the word's first letter occurs.
    (0..text.len())
        .filter(|&start| text[start] == first)
        .filter_map(|start| {
            let mut at = start;
            let mut points = if start == 0 || !text[start - 1].is_alphanumeric() {
                8
            } else {
                0
            };
            for c in word.chars().skip(1) {
                let next = at + 1 + text[at + 1..].iter().position(|&t| t == c)?;
                points += if next == at + 1 {
                    4
                } else {
                    -((next - at).min(4) as i32)
                };
                at = next;
            }
            Some(points)
        })
        .max()
}

/// The palette's rows for the query: commands and cards, best first.
pub fn results(s: &State) -> Vec<(Pick, String)> {
    let query = s.board.query.text.as_str();
    let commands = actions::ACTIONS
        .iter()
        .filter(|a| !s.phone && a.id != "board.palette")
        .map(|a| (Pick::Command(a.id), a.title.to_owned()));
    let cards = s
        .board
        .cards
        .iter()
        .flatten()
        .map(|c| (Pick::Card(c.id), c.title.clone()));
    let mut found: Vec<(i32, Pick, String)> = commands
        .chain(cards)
        .filter_map(|(pick, title)| score(query, &title).map(|n| (n, pick, title)))
        .collect();
    // Stable, so equal scores keep the order above.
    found.sort_by_key(|(n, _, _)| -n);
    found
        .into_iter()
        .take(RESULTS)
        .map(|(_, pick, title)| (pick, title))
        .collect()
}

impl State {
    /// Reads the columns from the core.
    pub(crate) fn load_board(&mut self) {
        let Some(db) = &self.db else { return };
        let loaded = board::columns(db).and_then(|columns| {
            let cards = columns
                .iter()
                .map(|c| board::cards(db, c.id))
                .collect::<lab_core::Result<Vec<_>>>()?;
            Ok((columns, cards))
        });
        match loaded {
            Ok((columns, mut cards)) => {
                for &c in &self.board.sorted {
                    // Stable; a card without an estimate comes last.
                    if let Some(cards) = cards.get_mut(c) {
                        cards.sort_by_key(|x| Reverse(x.estimate));
                    }
                }
                self.board.columns = columns;
                self.board.cards = cards;
            }
            Err(e) => eprintln!("lab: board: {e}"),
        }
        // The menu bar extra shows the card count: every Board change reloads it here.
        match board::count_cards(db) {
            Ok(cards) => {
                self.counts.cards = cards;
                #[cfg(target_os = "macos")]
                crate::mac::sync_tray(self.counts);
            }
            Err(e) => eprintln!("lab: board: {e}"),
        }
    }

    /// One core operation, then the columns again (B7).
    fn board_change<T>(
        &mut self,
        tx: &mut Tx,
        change: impl FnOnce(&mut Db) -> lab_core::Result<T>,
    ) -> Option<T> {
        self.react(tx);
        let done = match change(self.db.as_mut()?) {
            Ok(done) => {
                self.board.error = None;
                Some(done)
            }
            Err(e) => {
                eprintln!("lab: board: {e}");
                self.board.error = Some(format!("The Board could not save the change: {e}"));
                None
            }
        };
        self.load_board();
        done
    }

    pub(crate) fn press_card(&mut self, id: i64, tx: &mut Tx) {
        if self.board.editing == Some(id) {
            return;
        }
        self.commit_edit(tx);
        // A tap on the selected card edits it (B3 on the iPhone, which has no double click or Return).
        if self.phone && self.board.selected == Some(id) {
            self.begin_edit(id, tx);
        } else {
            self.select_card(id, tx);
        }
    }

    pub(crate) fn select_card(&mut self, id: i64, tx: &mut Tx) {
        self.react(tx);
        self.board.selected = Some(id);
    }

    pub(crate) fn begin_edit(&mut self, id: i64, tx: &mut Tx) {
        let Some(title) = self.board.card(id).map(|c| c.title.clone()) else {
            return;
        };
        self.react(tx);
        self.board.selected = Some(id);
        self.board.editing = Some(id);
        self.board.editing_estimate = false;
        self.board.draft = TextEdit::new(title);
        tx.focus("card-edit", false);
    }

    /// The same editor on the badge's number (C1).
    pub(crate) fn begin_estimate(&mut self, id: i64, tx: &mut Tx) {
        self.commit_edit(tx);
        let Some(card) = self.board.card(id) else {
            return;
        };
        let draft = card.estimate.map_or_else(String::new, |e| e.to_string());
        self.react(tx);
        self.board.selected = Some(id);
        self.board.editing = Some(id);
        self.board.editing_estimate = true;
        self.board.draft = TextEdit::new(draft);
        tx.focus("estimate-edit", false);
    }

    /// Writes a number clamped to 0 to 13, or clears an emptied estimate; anything else changes nothing.
    fn commit_estimate(&mut self, id: i64, tx: &mut Tx) {
        let text = self.board.draft.text.trim();
        let number = text
            .parse::<i64>()
            .ok()
            .map(|n| n.clamp(0, i64::from(board::MAX_ESTIMATE)) as u8);
        let unchanged = self.board.card(id).is_some_and(|c| c.estimate == number);
        if unchanged || (number.is_none() && !text.is_empty()) {
            self.react(tx);
        } else {
            self.board_change(tx, |db| board::set_estimate(db, id, number));
        }
    }

    fn toggle_sort(&mut self, c: usize, tx: &mut Tx) {
        self.commit_edit(tx);
        if !self.board.sorted.remove(&c) {
            self.board.sorted.insert(c);
        }
        self.react(tx);
        self.load_board();
    }

    /// Ends an edit and writes the title if it changed; an empty one is dropped.
    pub(crate) fn commit_edit(&mut self, tx: &mut Tx) {
        let Some(id) = self.board.editing.take() else {
            return;
        };
        if self.board.editing_estimate {
            self.commit_estimate(id, tx);
            return;
        }
        let title = self.board.draft.text.trim().to_owned();
        if title.is_empty() || self.board.card(id).is_some_and(|c| c.title == title) {
            self.react(tx);
        } else {
            self.board_change(tx, |db| board::rename_card(db, id, &title));
        }
    }

    fn cancel_edit(&mut self, tx: &mut Tx) {
        self.react(tx);
        self.board.editing = None;
        tx.focus("board", false);
    }

    /// Moves a card before the card now at `row` of column `to`.
    pub(crate) fn move_card(&mut self, id: i64, to: usize, row: usize, tx: &mut Tx) {
        let Some(column) = self.board.columns.get(to).map(|c| c.id) else {
            return;
        };
        // `row` counts what is shown, which a sorted column orders differently from the core's positions.
        let cards = &self.board.cards[to];
        let row = cards.get(row).map_or(cards.len(), |x| x.position as usize);
        let row = match self.board.card(id) {
            // The core removes the card first, so a row below it shifts up by one.
            Some(x) if x.column_id == column && (x.position as usize) < row => row - 1,
            _ => row,
        };
        self.board.selected = Some(id);
        // A move onto its own place saves nothing, so a refused write's message stays.
        if self
            .board
            .card(id)
            .is_some_and(|x| x.column_id == column && x.position as usize == row)
        {
            self.react(tx);
            return;
        }
        self.board_change(tx, |db| board::move_card(db, id, column, row));
    }

    fn move_to_end(&mut self, id: i64, to: usize, tx: &mut Tx) {
        let end = self.board.cards.get(to).map_or(0, Vec::len);
        self.move_card(id, to, end, tx);
    }

    /// The keyboard alternative to dragging (B2): one row up or down, or one column left or right.
    pub(crate) fn nudge(&mut self, columns: isize, rows: isize, tx: &mut Tx) {
        let Some(id) = self.board.selected.filter(|_| self.board_keys()) else {
            return;
        };
        let Some((c, r)) = self.board.locate(id) else {
            return;
        };
        let to = c
            .saturating_add_signed(columns)
            .min(self.board.cards.len() - 1);
        // Left of the first column and right of the last there is nowhere to go.
        if columns != 0 && to == c {
            return;
        }
        let row = if to != c {
            r.min(self.board.cards[to].len())
        } else if rows > 0 {
            // Before the card two below, which is after the next one.
            (r + 2).min(self.board.cards[c].len())
        } else {
            r.saturating_sub(1)
        };
        self.move_card(id, to, row, tx);
        self.reveal(id, tx);
    }

    /// The board takes the Mac's card shortcuts: it is on screen and no field has the keyboard.
    pub(crate) fn board_keys(&self) -> bool {
        self.screen == Screen::Board
            && self.board.editing.is_none()
            && !self.board.searching()
            && !self.search_focused
    }

    pub(crate) fn edit_selected(&mut self, tx: &mut Tx) {
        if let Some(id) = self.board.selected.filter(|_| self.board_keys()) {
            self.begin_edit(id, tx);
        }
    }

    pub(crate) fn duplicate(&mut self, id: i64, tx: &mut Tx) {
        if let Some(copy) = self.board_change(tx, |db| board::duplicate_card(db, id)) {
            self.board.selected = Some(copy);
        }
    }

    pub(crate) fn delete(&mut self, id: i64, tx: &mut Tx) {
        // The selection moves to the card that takes the deleted one's place.
        let at = self.board.locate(id);
        self.board_change(tx, |db| board::delete_card(db, id));
        self.board.selected = at.and_then(|(c, r)| {
            let cards = &self.board.cards[c];
            cards.get(r).or_else(|| cards.last()).map(|x| x.id)
        });
    }

    pub(crate) fn estimate_selected(&mut self, tx: &mut Tx) {
        if let Some(id) = self.board.selected.filter(|_| self.board_keys()) {
            self.begin_estimate(id, tx);
        }
    }

    /// The menu's "Sort by Estimate" is the column menu's, on the selected card's column.
    pub(crate) fn sort_selected(&mut self, tx: &mut Tx) {
        let Some(id) = self.board.selected.filter(|_| self.board_keys()) else {
            return;
        };
        if let Some((c, _)) = self.board.locate(id) {
            self.toggle_sort(c, tx);
        }
    }

    pub(crate) fn duplicate_selected(&mut self, tx: &mut Tx) {
        if let Some(id) = self.board.selected.filter(|_| self.board_keys()) {
            self.duplicate(id, tx);
        }
    }

    pub(crate) fn delete_selected(&mut self, tx: &mut Tx) {
        if let Some(id) = self.board.selected.filter(|_| self.board_keys()) {
            self.delete(id, tx);
        }
    }

    pub(crate) fn undo(&mut self, tx: &mut Tx) {
        if self.board_keys() {
            self.history_step(tx, board::undo);
        }
    }

    pub(crate) fn redo(&mut self, tx: &mut Tx) {
        if self.board_keys() {
            self.history_step(tx, board::redo);
        }
    }

    /// Undo and redo with no history save nothing, so a refused write's message stays.
    fn history_step(&mut self, tx: &mut Tx, step: fn(&mut Db) -> lab_core::Result<bool>) {
        let shown = self.board.error.clone();
        if self.board_change(tx, step) == Some(false) {
            self.board.error = shown;
        }
    }

    fn open_menu(&mut self, id: i64, at: PointerPress, tx: &mut Tx) {
        self.commit_edit(tx);
        self.select_card(id, tx);
        self.board.menu = Some((id, at));
    }

    /// Cmd-K: the palette on the Mac, the search sheet on the iPhone (B4).
    pub(crate) fn open_search(&mut self, tx: &mut Tx) {
        self.navigate(Screen::Board, tx);
        self.commit_edit(tx);
        self.board.menu = None;
        self.board.query = TextEdit::default();
        self.board.highlight = 0;
        if self.phone {
            let _ = self.board.sheet.open_at(SheetDetent::Large);
        } else {
            self.board.palette = true;
        }
        tx.focus("palette-field", false);
    }

    fn close_search(&mut self, tx: &mut Tx) {
        self.react(tx);
        self.board.palette = false;
        let _ = self.board.sheet.close();
        tx.focus("board", false);
    }

    pub(crate) fn pick(&mut self, pick: Pick, tx: &mut Tx) {
        self.close_search(tx);
        match pick {
            Pick::Card(id) => {
                self.board.selected = Some(id);
                self.reveal(id, tx);
            }
            Pick::Command(id) => {
                if let Some(action) = actions::ACTIONS.iter().find(|a| a.id == id) {
                    (action.run)(self, tx);
                }
            }
        }
    }

    fn pick_highlighted(&mut self, tx: &mut Tx) {
        let found = results(self);
        if let Some((pick, _)) = found.get(self.board.highlight.min(found.len().saturating_sub(1)))
        {
            self.pick(*pick, tx);
        }
    }

    /// Scrolls a card into view.
    fn reveal(&mut self, id: i64, tx: &mut Tx) {
        let Some((c, r)) = self.board.locate(id) else {
            return;
        };
        if self.phone && self.board.page != c / 2 {
            self.show_page(c / 2, tx);
        }
        tx.scroll_to_instant(
            column_scroll_key(c),
            0.0,
            (r.saturating_sub(2) as f32) * row_height(self.phone, self.text_scale.get()),
        );
    }

    fn show_page(&mut self, page: usize, tx: &mut Tx) {
        self.react(tx);
        self.board.page = page;
        // A page is two columns, one window wide.
        tx.scroll_to_x("board-pager", page as f32 * self.width.get());
    }
}

fn column_scroll_key(c: usize) -> String {
    format!("column-{c}-scroll")
}

fn palette_key(s: &mut State, ev: &KeyEvent, tx: &mut Tx) -> bool {
    match ev.key {
        Key::Down => {
            s.board.highlight = (s.board.highlight + 1).min(results(s).len().saturating_sub(1))
        }
        Key::Up => s.board.highlight = s.board.highlight.saturating_sub(1),
        Key::Escape => s.close_search(tx),
        Key::Enter => s.pick_highlighted(tx),
        _ => return false,
    }
    s.react(tx);
    true
}

/// Keys of the board while no field has the keyboard.
fn board_key(s: &mut State, ev: &KeyEvent, tx: &mut Tx) -> bool {
    if ev.mods.cmd || ev.mods.alt || !s.board_keys() {
        return false;
    }
    let step = match ev.key {
        Key::Enter => {
            s.edit_selected(tx);
            return true;
        }
        Key::Backspace | Key::Delete => {
            s.delete_selected(tx);
            return true;
        }
        Key::Up => (0, -1),
        Key::Down => (0, 1),
        Key::Left => (-1, 0),
        Key::Right => (1, 0),
        _ => return false,
    };
    let (c, r) = s
        .board
        .selected
        .and_then(|id| s.board.locate(id))
        .unwrap_or((0, 0));
    let c = c
        .saturating_add_signed(step.0)
        .min(s.board.cards.len().saturating_sub(1));
    let Some(cards) = s.board.cards.get(c) else {
        return false;
    };
    let r = r
        .saturating_add_signed(step.1)
        .min(cards.len().saturating_sub(1));
    if let Some(id) = cards.get(r).map(|x| x.id) {
        s.select_card(id, tx);
        s.reveal(id, tx);
    }
    true
}

/// The screen: four columns side by side on the Mac; on the iPhone two to a page under a chip row, as the other
/// iPhone arms show them.
pub fn body(s: &State, k: &Kit) -> El {
    let root = col()
        .key("board")
        .focusable(true)
        .on_key(board_key)
        .w_full()
        .grow(1.0)
        .min_h(0.0);
    let columns = (0..s.board.columns.len()).map(|c| column(s, k, c));
    // A change the core refused: the Board says why, as the Reader says why its corpus did not load.
    let root = match &s.board.error {
        Some(error) => root.child(
            text(error.clone())
                .key("board-error")
                .w_full()
                .px(16.0)
                .py(8.0)
                .font(k.ty.body)
                .color(k.c.text_muted),
        ),
        None => root,
    };
    if s.phone {
        let chips = (0..s.board.columns.len()).map(|c| chip(s, k, c));
        root.child(
            row()
                .key("chips")
                .w_full()
                .px(16.0)
                .py(8.0)
                .gap(8.0)
                .children(chips),
        )
        .child(
            row()
                .key("board-pager")
                .scroll_x()
                .scroll_snap_type(ScrollSnapType::x_mandatory())
                .on_scroll_snap(|s: &mut State, key: Option<&str>| {
                    if let Some(c) = key
                        .and_then(|k| k.strip_prefix("column-"))
                        .and_then(|k| k.parse::<usize>().ok())
                    {
                        s.board.page = c / 2;
                    }
                })
                .w_full()
                .grow(1.0)
                .min_h(0.0)
                .children(columns.enumerate().map(|(i, c)| {
                    let c = c.w(s.width.get() / 2.0);
                    if i % 2 == 0 {
                        c.scroll_snap_align(ScrollSnapAlign::Start)
                    } else {
                        c
                    }
                })),
        )
        .child(
            row()
                .key("board-toolbar")
                .w_full()
                .px(16.0)
                .py(8.0)
                .gap(8.0)
                .child(
                    tool(k, "board-search", "Search")
                        .grow(1.0)
                        .on_press(|s: &mut State, tx: &mut Tx| s.open_search(tx)),
                )
                .child(
                    tool(k, "board-undo", "Undo").on_press(|s: &mut State, tx: &mut Tx| s.undo(tx)),
                )
                .child(
                    tool(k, "board-redo", "Redo").on_press(|s: &mut State, tx: &mut Tx| s.redo(tx)),
                ),
        )
    } else {
        root.child(
            row()
                .w_full()
                .grow(1.0)
                .min_h(0.0)
                .px(8.0)
                .children(columns.map(|c| c.grow(1.0).flex_basis(0.0).min_w(0.0))),
        )
    }
}

fn tool(k: &Kit, key: &'static str, label: &'static str) -> El {
    row()
        .key(key)
        .role("button")
        .label(label)
        .h(44.0)
        .px(16.0)
        .center()
        .radius(8.0)
        .fill(k.c.layer_01)
        .child(text(label).font(k.ty.small_medium).color(k.c.text_base))
}

/// A column's chip: shows its page, and takes a dropped card (one finger cannot scroll a pager and drag).
fn chip(s: &State, k: &Kit, c: usize) -> El {
    let selected = s.board.page == c / 2;
    let title = s.board.columns[c].title.clone();
    row()
        .key(format!("chip-{c}"))
        .role("tab")
        .label(title.clone())
        .a11y_selected(selected)
        .grow(1.0)
        .h(44.0)
        .center()
        .radius(22.0)
        .motion(SELECTION_SPRING)
        .fill(if selected {
            k.c.bg_accent
        } else {
            k.c.layer_01
        })
        .on_press(move |s: &mut State, tx: &mut Tx| s.show_page(c / 2, tx))
        .on_payload_drop_as(move |s: &mut State, drag: &CardDrag, _, tx: &mut Tx| {
            s.move_to_end(drag.0, c, tx)
        })
        .child(text(title).font(k.ty.small_medium).color(if selected {
            k.c.page
        } else {
            k.c.text_base
        }))
}

fn column(s: &State, k: &Kit, c: usize) -> El {
    let cards = &s.board.cards[c];
    let colors = Colors {
        fill: k.c.layer_01,
        ink: k.c.text_base,
        muted: k.c.text_muted,
        page: k.c.page,
        accent: k.c.text_accent,
    };
    let (title_style, label_style) = (k.ty.body, k.ty.small);
    let scale = k.text_scale();
    let stacked = stacked(s.phone, scale);
    let (card_h, row_h) = (card_height(s.phone, scale), row_height(s.phone, scale));
    let list = col().w_full().growth(GrowthSpec::default()).virtual_rows(
        cards.len(),
        row_h,
        move |s: &State, i| Cow::Owned(format!("card-{}", s.board.cards[c][i].id)),
        move |s: &State, i| {
            let card = &s.board.cards[c][i];
            let id = card.id;
            let selected = s.board.selected == Some(id);
            let editing = s.board.editing == Some(id);
            let title = if editing && !s.board.editing_estimate {
                editor(s, id, false, title_style, colors.ink)
                    .label("Card title")
                    .w_full()
                    .min_w(0.0)
            } else {
                let title = text(card.title.clone()).font(title_style).color(colors.ink);
                if stacked {
                    title.max_lines(2)
                } else {
                    title.truncate()
                }
            };
            let label = text(card.label.clone())
                .font(label_style)
                .color(colors.muted);
            let estimate = badge(s, card, editing, label_style, scale, colors);
            let face = if stacked {
                col().justify_center().child(title).child(
                    row()
                        .w_full()
                        .gap(8.0)
                        .center_y()
                        .child(label.truncate().grow(1.0).min_w(0.0))
                        .child(estimate),
                )
            } else {
                row()
                    .gap(8.0)
                    .center_y()
                    .child(col().grow(1.0).min_w(0.0).child(title).child(label))
                    .child(estimate)
            };
            let face = face
                .w_full()
                .h(card_h)
                .pl(12.0)
                .pr(6.0)
                .radius(8.0)
                .fill(colors.fill);
            col()
                .w_full()
                .h(row_h)
                .pb(row_h - card_h)
                .px(4.0)
                .child(
                    face.border(2.0, colors.accent.alpha(if selected { 1.0 } else { 0.0 }))
                        .motion(SELECTION_SPRING),
                )
                .role("button")
                .label(card.title.clone())
                .a11y_selected(selected)
                .on_press(move |s: &mut State, tx: &mut Tx| s.press_card(id, tx))
                .on_double_press(move |s: &mut State, tx: &mut Tx| s.begin_edit(id, tx))
                .on_secondary_press(move |s: &mut State, at, tx: &mut Tx| s.open_menu(id, at, tx))
                .drag_payload(CardDrag(id))
                .on_payload_drop_as(move |s: &mut State, drag: &CardDrag, point, tx: &mut Tx| {
                    if drag.0 == id {
                        // Lifted and let go in place: a long press on the iPhone, so the context menu (B5).
                        if s.phone {
                            s.open_menu(id, point.window(), tx);
                        }
                    } else if let Some((to, row)) = s.board.locate(id) {
                        s.move_card(drag.0, to, row + usize::from(point.y > row_h / 2.0), tx);
                    }
                })
        },
    );
    let column = &s.board.columns[c];
    // The menu button's height: at least 24 pt on the Mac and 44 on the iPhone (A11).
    let hit = if s.phone { 44.0 } else { 24.0 };
    col()
        .key(format!("column-{c}"))
        // The labelled container above its cards (spec/a11y.md A7).
        .role("group")
        .label(column.title.clone())
        .h_full()
        .min_h(0.0)
        .px(4.0)
        .on_payload_drop_as(move |s: &mut State, drag: &CardDrag, _, tx: &mut Tx| {
            s.move_to_end(drag.0, c, tx)
        })
        .child(
            row()
                .w_full()
                .px(8.0)
                .py((HEADER - hit).max(0.0) / 2.0)
                .gap(8.0)
                .center_y()
                .child(
                    text(column.title.clone())
                        .font(k.ty.body_medium)
                        .color(k.c.text_base),
                )
                .child(
                    text(cards.len().to_string())
                        .font(k.ty.small)
                        .color(k.c.text_faint),
                )
                .child(row().grow(1.0))
                .child(
                    column_menu(c, &column.title)
                        .open(s.board.column_menu == Some(c))
                        .trigger(
                            row()
                                .role("button")
                                .label(format!("{} column menu", column.title))
                                .w(44.0)
                                .h(hit)
                                .center()
                                .on_press(move |s: &mut State, tx: &mut Tx| {
                                    s.commit_edit(tx);
                                    s.board.column_menu = Some(c);
                                    s.react(tx);
                                })
                                .child(text("⋯").font(k.ty.body_medium).color(k.c.text_muted)),
                        )
                        .build_trigger(k),
                ),
        )
        .child(
            col()
                .key(column_scroll_key(c))
                .scroll(Default::default())
                .w_full()
                .grow(1.0)
                .min_h(0.0)
                .child(list),
        )
}

/// The inline editor of a card's title (B3) or estimate (C1): Return or a lost focus saves, Escape drops.
fn editor(s: &State, id: i64, estimate: bool, style: TextStyle, ink: rune::Color) -> El {
    text_input(&s.board.draft, style)
        .key(if estimate {
            "estimate-edit"
        } else {
            "card-edit"
        })
        .color(ink)
        .on_edit(|s: &mut State| &mut s.board.draft)
        .on_submit(|s: &mut State, tx: &mut Tx| {
            s.commit_edit(tx);
            tx.focus("board", false);
        })
        // A typed character is a reaction: key-to-screen waits for its lab.presented.
        .on_input_change(|s: &mut State, tx: &mut Tx| s.react(tx))
        .on_escape(|s: &mut State, tx: &mut Tx| s.cancel_edit(tx))
        .on_focus_change(move |s: &mut State, focused, tx: &mut Tx| {
            // The other editor of this card may have taken over: its edit is not this one's to end.
            if !focused && s.board.editing == Some(id) && s.board.editing_estimate == estimate {
                s.commit_edit(tx);
            }
        })
}

/// The estimate on a card (C1), a dash for none; a press edits it.
fn badge(
    s: &State,
    card: &Card,
    editing: bool,
    style: TextStyle,
    scale: f32,
    colors: Colors,
) -> El {
    let id = card.id;
    let side = (28.0 * scale).max(44.0);
    let slot = row().key(format!("estimate-{id}")).w(side).h(side).center();
    if editing && s.board.editing_estimate {
        return slot.child(
            editor(s, id, true, style, colors.ink)
                .single_line()
                .label("Estimate")
                .w(32.0 * scale),
        );
    }
    let number = card.estimate.map(|e| e.to_string());
    slot.role("button")
        .label(
            number
                .as_ref()
                .map_or_else(|| "No estimate".to_owned(), |n| format!("Estimate {n}")),
        )
        .on_press(move |s: &mut State, tx: &mut Tx| s.begin_estimate(id, tx))
        .child(
            row()
                .w(28.0 * scale)
                .h(22.0 * scale)
                .center()
                .radius(11.0)
                .fill(colors.page)
                .child(
                    text(number.unwrap_or_else(|| "–".to_owned()))
                        .font(style)
                        .color(colors.muted),
                ),
        )
}

/// The trigger of a column's menu; [`overlays`] mounts the menu itself under the same key.
fn column_menu(c: usize, title: &str) -> Menu {
    Menu::new(format!("column-menu-{c}")).label(format!("{title} column"))
}

#[derive(Clone, Copy)]
struct Colors {
    fill: rune::Color,
    ink: rune::Color,
    muted: rune::Color,
    page: rune::Color,
    accent: rune::Color,
}

fn search_input(s: &State, k: &Kit) -> El {
    row()
        .h(k.text_size(36.0))
        .w_full()
        .px(12.0)
        .radius(8.0)
        .fill(k.c.layer_01)
        .center_y()
        .child(
            text_input(&s.board.query, k.ty.body)
                .single_line()
                .key("palette-field")
                .label("Search cards and commands")
                .color(k.c.text_base)
                .placeholder("Search cards and commands", k.c.text_faint)
                .on_edit(|s: &mut State| {
                    s.board.highlight = 0;
                    &mut s.board.query
                })
                .on_submit(|s: &mut State, tx: &mut Tx| s.pick_highlighted(tx))
                .on_input_change(|s: &mut State, tx: &mut Tx| s.react(tx))
                .grow(1.0)
                .min_w(0.0),
        )
}

fn result_list(s: &State, k: &Kit) -> El {
    let rows = results(s)
        .into_iter()
        .enumerate()
        .map(|(i, (pick, title))| {
            let kind = match pick {
                Pick::Card(id) => s
                    .board
                    .locate(id)
                    .map_or("", |(c, _)| s.board.columns[c].title.as_str())
                    .to_owned(),
                Pick::Command(_) => "Command".to_owned(),
            };
            row()
                .key(format!("result-{i}"))
                .role("button")
                .label(title.clone())
                .a11y_selected(i == s.board.highlight)
                .w_full()
                .h(if s.phone { 44.0 } else { 28.0 })
                .px(12.0)
                .gap(8.0)
                .center_y()
                .radius(6.0)
                .fill(if i == s.board.highlight && !s.phone {
                    k.c.layer_01
                } else {
                    k.c.layer_02
                })
                .on_press(move |s: &mut State, tx: &mut Tx| s.pick(pick, tx))
                .child(
                    text(title)
                        .font(k.ty.body)
                        .color(k.c.text_base)
                        .truncate()
                        .grow(1.0)
                        .min_w(0.0),
                )
                .child(text(kind).font(k.ty.small).color(k.c.text_faint))
        });
    col().key("results").w_full().children(rows)
}

/// The context menu, the palette and the search sheet, above the screen.
pub fn overlays(s: &State, k: &Kit, cx: &mut Cx<State>, layer: &mut Vec<El>) {
    if let Some((id, at)) = s.board.menu {
        let mut menu = Menu::new("card-menu")
            .label("Card")
            .open(true)
            .at(at.x, at.y)
            .on_close(|s: &mut State| s.board.menu = None);
        let from = s.board.locate(id).map(|(c, _)| c);
        for (c, column) in s
            .board
            .columns
            .iter()
            .enumerate()
            .filter(|(c, _)| Some(*c) != from)
        {
            menu = menu.item(
                MenuItem::new(format!("Move to {}", column.title))
                    .key(format!("menu-move-{c}"))
                    .on_select_tx(move |s: &mut State, tx: &mut Tx| {
                        s.board.menu = None;
                        s.move_to_end(id, c, tx);
                    }),
            );
        }
        menu = menu
            .separator()
            .item(
                MenuItem::new("Duplicate")
                    .key("menu-duplicate")
                    .on_select_tx(move |s: &mut State, tx: &mut Tx| {
                        s.board.menu = None;
                        s.duplicate(id, tx);
                    }),
            )
            .item(
                MenuItem::new("Delete")
                    .key("menu-delete")
                    .danger(true)
                    .on_select_tx(move |s: &mut State, tx: &mut Tx| {
                        s.board.menu = None;
                        s.delete(id, tx);
                    }),
            );
        theme::frosted_menu(s, k, menu).build_overlay(k, layer);
    }
    if let Some(c) = s.board.column_menu
        && let Some(column) = s.board.columns.get(c)
    {
        theme::frosted_menu(s, k, column_menu(c, &column.title))
            .open(true)
            .on_close(|s: &mut State| s.board.column_menu = None)
            .item(
                MenuItem::new("Sort by estimate")
                    .key("menu-sort-estimate")
                    .checked(s.board.sorted.contains(&c))
                    .on_select_tx(move |s: &mut State, tx: &mut Tx| {
                        s.board.column_menu = None;
                        s.toggle_sort(c, tx);
                    }),
            )
            .build_overlay(k, layer);
    }
    if s.board.palette {
        layer.push(
            col()
                .key("palette-scrim")
                .absolute(0.0, 0.0)
                .w_full()
                .h_full()
                .items_center()
                .pt(80.0)
                .modal_tx(true, |s: &mut State, tx: &mut Tx| s.close_search(tx))
                .child({
                    let palette = col()
                        .key("palette")
                        .role("dialog")
                        .label("Command palette")
                        .on_key_preview(palette_key)
                        .w(PALETTE_WIDTH)
                        .px(8.0)
                        .py(8.0)
                        .gap(8.0)
                        .radius(12.0)
                        .border(1.0, k.c.layer_01)
                        .child(search_input(s, k))
                        .child(result_list(s, k));
                    theme::frosted(s, palette, k.c.layer_02)
                }),
        );
    }
    if s.phone {
        Sheet::new("search", &s.board.sheet)
            .title("Search".to_owned())
            .desktop_presentation(SheetDesktopPresentation::Sheet)
            .bind(|s: &mut State| &mut s.board.sheet)
            .on_detent(|s: &mut State, detent: SheetDetent, tx: &mut Tx| {
                let _ = s.board.sheet.set_detent(detent);
                s.react(tx);
            })
            .child(
                col()
                    .w_full()
                    .gap(8.0)
                    .child(search_input(s, k))
                    .child(result_list(s, k)),
            )
            .motion(SELECTION_SPRING)
            .build(k, cx, layer);
    }
}

/// The data of a headless scene: the seeded board in memory.
pub fn demo(s: &mut State) {
    match Db::open_in_memory().and_then(|mut db| board::seed(&mut db).map(|()| db)) {
        Ok(db) => s.db = Some(db),
        Err(e) => eprintln!("lab: board: {e}"),
    }
    s.screen = Screen::Board;
    s.load_board();
}
