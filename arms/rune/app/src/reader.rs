//! SPEC R1 to R6 on the pinned Rune rev: the chart, then every chapter of the corpus as one virtual list with a row
//! per top-level Markdown block (rune-kit's `Markdown`, which highlights the fences with rune-highlights), one text
//! selection across the rows, find in the document and a table of contents from the headings.

use std::{
    borrow::Cow,
    cell::Cell,
    ops::Range,
    path::{Path, PathBuf},
    sync::LazyLock,
};

use lab_core::reader::{self, SeriesPoint};
use rune::{Cx, Drag, El, GrowthSpec, TextEdit, Tx, col, row, text, text_input};
use rune_kit_core::{Kit, LineChart, Markdown, MarkdownStyle, markdown};
use rune_markdown::{Event, Options, Parser, Tag};

use crate::{State, theme};

/// The text column: a comfortable measure on a wide window.
const MEASURE: f32 = 720.0;
pub const TOC_WIDTH: f32 = 240.0;
/// The key of the chart's plot inside rune-kit's `LineChart`, which maps a finger to a day.
const PLOT: &str = "series-plot";

/// One row of the text: a top-level Markdown block with the link definitions it uses.
pub struct Block {
    pub key: String,
    pub source: String,
    pub heading: Option<u8>,
}

/// A table-of-contents entry: a heading of level 1 to 3 and the block it starts.
pub struct Heading {
    key: String,
    pub level: u8,
    pub title: String,
    pub block: usize,
}

#[derive(Default)]
pub struct Book {
    pub blocks: Vec<Block>,
    pub toc: Vec<Heading>,
    pub series: Vec<SeriesPoint>,
    /// Why the corpus did not load; the Reader shows it instead of an empty page.
    pub error: Option<String>,
}

impl Book {
    pub(crate) fn read(dir: &Path) -> Self {
        load(dir).unwrap_or_else(|e| {
            let error = format!("The Reader could not load {}: {e}", dir.display());
            eprintln!("lab: {error}");
            Book {
                error: Some(error),
                ..Book::default()
            }
        })
    }
}

/// The corpus, read once when the Reader is first drawn.
pub static BOOK: LazyLock<Book> = LazyLock::new(|| Book::read(&dir()));

/// The bundle's copy (scripts/rune-mac.sh, rune-ios.sh), else the repository's.
fn dir() -> PathBuf {
    let exe = std::env::current_exe().unwrap_or_default();
    let beside = exe.parent().unwrap_or(Path::new("."));
    [beside.join("../Resources/reader"), beside.join("reader")]
        .into_iter()
        .find(|d| d.is_dir())
        .unwrap_or_else(|| Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../dataset/reader"))
}

fn load(dir: &Path) -> lab_core::Result<Book> {
    let mut book = Book {
        series: reader::series(dir)?,
        ..Book::default()
    };
    for chapter in reader::chapters(dir)? {
        add_chapter(&mut book, &chapter.text);
    }
    Ok(book)
}

fn options() -> Options {
    Options::ENABLE_TABLES | Options::ENABLE_STRIKETHROUGH | Options::ENABLE_TASKLISTS
}

fn add_chapter(book: &mut Book, chapter: &str) {
    // Reference links resolve per parsed source: each block takes the definitions it names.
    let definitions: Vec<(String, &str)> = chapter
        .lines()
        .filter_map(|line| {
            let (label, _) = line.strip_prefix('[')?.split_once("]:")?;
            Some((format!("[{}]", label.to_lowercase()), line))
        })
        .collect();
    let mut depth = 0usize;
    let mut title: Option<(u8, String)> = None;
    for (event, range) in Parser::new_ext(chapter, options()).into_offset_iter() {
        let top = depth == 0;
        match &event {
            Event::Start(tag) => {
                if top {
                    push_block(book, &chapter[range], &definitions);
                    if let Tag::Heading { level, .. } = tag {
                        title = Some((*level as u8, String::new()));
                    }
                }
                depth += 1;
            }
            Event::End(_) => {
                depth -= 1;
                if depth == 0
                    && let Some((level, title)) = title.take()
                {
                    let block = book.blocks.len() - 1;
                    book.blocks[block].heading = Some(level);
                    if level <= 3 {
                        book.toc.push(Heading {
                            key: format!("t{}", book.toc.len()),
                            level,
                            title,
                            block,
                        });
                    }
                }
            }
            Event::Text(t) | Event::Code(t) => {
                if let Some((_, title)) = &mut title {
                    title.push_str(t);
                }
            }
            Event::Rule if top => push_block(book, &chapter[range], &definitions),
            _ => {}
        }
    }
}

fn push_block(book: &mut Book, source: &str, definitions: &[(String, &str)]) {
    let mut source = plain_fence(source.trim_end()).into_owned();
    let lower = source.to_lowercase();
    let used: Vec<&str> = definitions
        .iter()
        .filter(|(label, _)| lower.contains(label.as_str()))
        .map(|(_, line)| *line)
        .collect();
    if !used.is_empty() {
        source.push_str("\n\n");
        source.push_str(&used.join("\n"));
    }
    book.blocks.push(Block {
        key: format!("b{}", book.blocks.len()),
        source,
        heading: None,
    });
}

/// mdBook's fence attributes (`rust,ignore`) cut to the language, which the highlighter knows; a quoted block's too.
fn plain_fence(block: &str) -> Cow<'_, str> {
    fn language(line: &str) -> &str {
        match line.split_once(',') {
            Some((language, _)) if line.trim_start_matches(['>', ' ']).starts_with("```") => {
                language
            }
            _ => line,
        }
    }
    if block.lines().all(|line| language(line) == line) {
        return Cow::Borrowed(block);
    }
    Cow::Owned(block.lines().map(language).collect::<Vec<_>>().join("\n"))
}

/// A match of the query: its block and the source ranges it covers there.
struct Hit {
    block: usize,
    ranges: Vec<Range<usize>>,
}

pub struct Reader {
    /// The day under the pointer or finger.
    pub hover: Option<usize>,
    /// The plot's left edge inside the chart and its width, as last laid out.
    plot: Cell<[f32; 2]>,
    pub finding: bool,
    pub query: TextEdit,
    hits: Vec<Hit>,
    current: usize,
    /// The Mac's side list; the iPhone shows the contents in the sheet.
    pub contents: bool,
}

impl Default for Reader {
    fn default() -> Self {
        Self {
            hover: None,
            plot: Cell::default(),
            finding: false,
            query: TextEdit::default(),
            hits: Vec::new(),
            current: 0,
            contents: true,
        }
    }
}

impl Reader {
    pub fn matches(&self) -> usize {
        self.hits.len()
    }

    /// The block of the current match.
    pub fn current_block(&self) -> Option<usize> {
        self.hits.get(self.current).map(|h| h.block)
    }

    fn search(&mut self) {
        let query = &self.query.text;
        self.current = 0;
        self.hits = BOOK
            .blocks
            .iter()
            .enumerate()
            .flat_map(|(block, b)| {
                markdown::find(&b.source, query, markdown::Case::Insensitive)
                    .into_iter()
                    .map(move |ranges| Hit { block, ranges })
            })
            .collect();
    }

    fn highlights(&self, block: usize) -> Vec<(Vec<Range<usize>>, markdown::Highlight)> {
        if !self.finding {
            return Vec::new();
        }
        let first = self.hits.partition_point(|h| h.block < block);
        self.hits[first..]
            .iter()
            .take_while(|h| h.block == block)
            .enumerate()
            .map(|(i, hit)| {
                let paint = if first + i == self.current {
                    markdown::Highlight::current().key("find-current")
                } else {
                    markdown::Highlight::new()
                };
                (hit.ranges.clone(), paint)
            })
            .collect()
    }

    fn count(&self) -> String {
        match (self.query.text.is_empty(), self.hits.len()) {
            (true, _) => String::new(),
            (false, 0) => "No results".to_owned(),
            (false, n) => format!("{} of {n}", self.current + 1),
        }
    }
}

impl State {
    pub(crate) fn open_find(&mut self, tx: &mut Tx) {
        self.react(tx);
        self.reader.finding = true;
        tx.focus("find-field", true);
    }

    fn close_find(&mut self, tx: &mut Tx) {
        self.react(tx);
        self.reader.finding = false;
        tx.blur();
    }

    fn find_changed(&mut self, tx: &mut Tx) {
        self.react(tx);
        self.reader.search();
        self.reveal_match(tx);
    }

    /// The next match, or the previous one, around the ends.
    pub(crate) fn step_match(&mut self, forward: bool, tx: &mut Tx) {
        let n = self.reader.hits.len();
        if self.screen != crate::Screen::Reader || !self.reader.finding || n == 0 {
            return;
        }
        self.react(tx);
        self.reader.current = (self.reader.current + if forward { 1 } else { n - 1 }) % n;
        self.reveal_match(tx);
    }

    fn reveal_match(&self, tx: &mut Tx) {
        if let Some(block) = self.reader.current_block() {
            tx.scroll_center_highlight_in(
                "reader-scroll",
                BOOK.blocks[block].key.as_str(),
                "find-current",
            );
        }
    }

    /// The Mac's side list, or the iPhone's sheet.
    pub(crate) fn toggle_contents(&mut self, tx: &mut Tx) {
        if self.screen != crate::Screen::Reader {
            return;
        }
        if self.phone {
            self.open_sheet(tx);
        } else {
            self.react(tx);
            self.reader.contents = !self.reader.contents;
        }
    }

    fn jump(&mut self, entry: usize, tx: &mut Tx) {
        self.react(tx);
        tx.scroll_key_to(BOOK.blocks[BOOK.toc[entry].block].key.as_str(), 0.0);
        if self.phone {
            let _ = self.sheet.close();
        }
    }

    /// A finger on the chart reads the day above it; the kit's own readout follows the pointer only.
    fn scrub(&mut self, drag: &mut Drag, _: &mut Tx) {
        let [left, width] = self.reader.plot.get();
        let days = BOOK.series.len();
        if width > 0.0 && days > 0 {
            let day = ((drag.x - left) / width * days as f32).floor().max(0.0);
            self.reader.hover = Some((day as usize).min(days - 1));
        }
    }
}

/// The screen: the find bar when open, then the text, with the contents beside it on the Mac.
pub fn view(s: &State, k: &Kit, cx: &mut Cx<State>) -> El {
    if let (Some(chart), Some(plot)) = (cx.layout("chart"), cx.layout(PLOT)) {
        s.reader.plot.set([plot[0] - chart[0], plot[2]]);
    }
    let mut pane = col().key("reader-pane").grow(1.0).min_w(0.0).h_full();
    if s.reader.finding {
        let bar = find_bar(s, k);
        pane = pane.child(if s.phone {
            bar
        } else {
            theme::frosted(s, bar, k.c.layer_01)
        });
    }
    pane = pane.child(document(k));
    let mut screen = row().key("screen-reader").w_full().grow(1.0).min_h(0.0);
    if !s.phone && s.reader.contents {
        screen = screen.child(
            col()
                .key("toc-scroll")
                .scroll(Default::default())
                .w(TOC_WIDTH)
                .h_full()
                .px(8.0)
                .child(contents(k)),
        );
    }
    screen.child(pane)
}

fn document(k: &Kit) -> El {
    if let Some(error) = &BOOK.error {
        return col().key("reader-scroll").w_full().px(16.0).py(16.0).child(
            text(error.clone())
                .key("reader-error")
                .font(k.ty.body)
                .color(k.c.text_muted),
        );
    }
    let style = MarkdownStyle::from_kit(k);
    let kit = k.clone();
    let list = col()
        .key("reader-list")
        .w_full()
        .max_w(MEASURE)
        .growth(GrowthSpec::default())
        .selection_group(true)
        .virtual_rows(
            BOOK.blocks.len() + 1,
            48.0,
            |_: &State, i| match i {
                0 => Cow::Borrowed("chart-row"),
                i => Cow::Borrowed(BOOK.blocks[i - 1].key.as_str()),
            },
            move |s: &State, i| match i {
                0 => chart(s, &kit),
                i => block(s, i - 1, &style),
            },
        );
    col()
        .key("reader-scroll")
        .scroll(Default::default())
        .w_full()
        .grow(1.0)
        .min_h(0.0)
        .px(16.0)
        .items_center()
        .child(list)
}

fn block(s: &State, i: usize, style: &MarkdownStyle) -> El {
    let b = &BOOK.blocks[i];
    let above = match b.heading {
        Some(1) => 32.0,
        Some(_) => 16.0,
        None => 0.0,
    };
    col().w_full().pt(above).pb(12.0).child(
        Markdown::new(&b.source)
            .selectable(true)
            .highlights(s.reader.highlights(i))
            .render(style)
            // One selection for the whole document, not one a block: the list above is the group.
            .selection_group(false),
    )
}

fn chart(s: &State, k: &Kit) -> El {
    // The iPhone's readout always shows a day (the latest until touched), so the plot never moves under a finger.
    let hovered = s
        .reader
        .hover
        .or_else(|| s.phone.then(|| BOOK.series.len().saturating_sub(1)));
    let mut chart = LineChart::new("series")
        .label(format!(
            "Line chart of the daily series, {} days",
            BOOK.series.len()
        ))
        .labels(BOOK.series.iter().map(|p| p.date.as_str()))
        .series(
            "Value",
            BOOK.series
                .iter()
                .map(|p| p.value as f32)
                .collect::<Vec<_>>(),
        )
        .range(0.0, 200.0)
        .height(if s.phone { 160.0 } else { 220.0 })
        .max_x_labels(if s.phone { 4 } else { 8 })
        .hovered(hovered);
    // The kit's hover bands would take the finger's press, so only the Mac has them.
    if !s.phone {
        chart = chart.on_hover(|s: &mut State, day| s.reader.hover = day);
    }
    // The virtual list keys the row's root itself, so the dragged element is its child.
    col().w_full().py(16.0).child(
        col()
            .key("chart")
            .w_full()
            .touch_drag_axis(true)
            .on_drag(State::scrub)
            .child(chart.build(k)),
    )
}

fn contents(k: &Kit) -> El {
    let kit = k.clone();
    col()
        .key("toc")
        .w_full()
        .growth(GrowthSpec::default())
        .virtual_rows(
            BOOK.toc.len(),
            28.0,
            |_: &State, i| Cow::Borrowed(BOOK.toc[i].key.as_str()),
            move |_: &State, i| {
                let h = &BOOK.toc[i];
                row()
                    .role("button")
                    .label(h.title.clone())
                    .focusable(true)
                    .w_full()
                    .min_h(28.0)
                    .pl(8.0 + 12.0 * f32::from(h.level - 1))
                    .center_y()
                    .on_press(move |s: &mut State, tx: &mut Tx| s.jump(i, tx))
                    .child(
                        text(h.title.clone())
                            .font(if h.level == 1 {
                                kit.ty.small_medium
                            } else {
                                kit.ty.small
                            })
                            .color(if h.level == 3 {
                                kit.c.text_muted
                            } else {
                                kit.c.text_base
                            })
                            .single_line()
                            .grow(1.0)
                            .min_w(0.0),
                    )
            },
        )
}

/// The contents inside the iPhone's sheet, whose body scrolls.
pub fn sheet_contents(k: &Kit) -> El {
    contents(k)
}

fn find_bar(s: &State, k: &Kit) -> El {
    let step = |key: &'static str, title: &'static str, label: &'static str| {
        crate::shell::button(k, key, title.to_owned()).label(label)
    };
    row()
        .key("find-bar")
        .w_full()
        .px(16.0)
        .py(8.0)
        .gap(8.0)
        .center_y()
        .on_escape(State::close_find)
        .child(
            crate::shell::field(
                k,
                text_input(&s.reader.query, k.ty.body)
                    .single_line()
                    .key("find-field")
                    .label("Find in document")
                    .color(k.c.text_base)
                    .placeholder("Find", k.c.text_faint)
                    .on_edit(|s: &mut State| &mut s.reader.query)
                    .on_input_change(State::find_changed)
                    .on_submit(|s: &mut State, tx: &mut Tx| s.step_match(true, tx)),
            )
            .grow(1.0),
        )
        .child(
            text(s.reader.count())
                .key("find-count")
                .font(k.ty.small)
                .color(k.c.text_muted)
                .single_line(),
        )
        .child(
            step("find-previous", "‹", "Previous match")
                .on_press(|s: &mut State, tx: &mut Tx| s.step_match(false, tx)),
        )
        .child(
            step("find-next", "›", "Next match")
                .on_press(|s: &mut State, tx: &mut Tx| s.step_match(true, tx)),
        )
        .child(step("find-done", "Done", "Close find").on_press(State::close_find))
}
