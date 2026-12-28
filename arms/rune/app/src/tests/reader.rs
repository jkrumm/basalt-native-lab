//! SPEC R1 to R6 on headless trees of the Mac shell.

use lab_rune::{Screen, State, reader::BOOK, view};
use rune::{ElementInfo, Env, Ime, Runtime, TouchPhase};

fn runtime() -> Runtime<State> {
    let mut state = State::default();
    state.phone = false;
    state.screen = Screen::Reader;
    let mut rt = Runtime::new(state, view, (1280.0, 800.0), Env::new(false, 2.0));
    settle(&mut rt, 0.0);
    rt
}

/// Frames until a jump, its measured rows and its spring have come to rest.
fn settle(rt: &mut Runtime<State>, from: f64) {
    for i in 0..90 {
        rt.frame(from + f64::from(i) / 30.0);
    }
}

fn press(rt: &mut Runtime<State>, key: &str, t: f64) {
    let (x, y) = rt.find(key).unwrap_or_else(|| panic!("no {key}"));
    rt.pointer_down(x, y);
    rt.pointer_up(x, y);
    settle(rt, t);
}

fn element(elements: &[ElementInfo], key: &str) -> Option<[f32; 4]> {
    elements
        .iter()
        .find(|e| e.key.as_deref() == Some(key))
        .map(|e| e.rect)
}

#[test]
fn reader_mounts_few_blocks() {
    let mut rt = runtime();
    assert!(BOOK.blocks.len() > 1000, "{} blocks", BOOK.blocks.len());
    // The chart's 365 hover bands are the kit's, not the corpus's.
    let text = |rt: &Runtime<State>| {
        rt.elements()
            .iter()
            .filter(|e| !e.path.contains("/chart-row"))
            .count()
    };
    let top = text(&rt);
    assert!(top < 300, "{top} elements beside the chart at the top");
    let last = BOOK.toc.len() - 1;
    rt.update(|_, tx| tx.scroll_key_to(BOOK.blocks[BOOK.toc[last].block].key.as_str(), 0.0));
    settle(&mut rt, 10.0);
    let all = rt.elements().len();
    assert!(
        element(&rt.elements(), "chart-row").is_none(),
        "the chart is still mounted"
    );
    assert!(all < 300, "{all} elements deep in the corpus");
}

#[test]
fn reader_toc_jumps() {
    let mut rt = runtime();
    let entry = 8;
    let block = BOOK.blocks[BOOK.toc[entry].block].key.clone();
    assert!(element(&rt.elements(), &block).is_none(), "already mounted");
    press(&mut rt, &format!("t{entry}"), 10.0);
    let elements = rt.elements();
    let scroll = element(&elements, "reader-scroll").expect("scroll");
    let row = element(&elements, &block).expect("the heading is mounted");
    assert!(
        (row[1] - scroll[1]).abs() < 4.0,
        "row {row:?}, scroll {scroll:?}"
    );
}

#[test]
fn reader_find_counts() {
    let mut rt = runtime();
    rt.update(|_, tx| tx.focus("reader-scroll", false));
    rt.update(|s, _| s.reader.finding = true);
    settle(&mut rt, 10.0);
    press(&mut rt, "find-field", 20.0);
    rt.ime(Ime::Commit("ownership".into()));
    settle(&mut rt, 30.0);
    let found = rt.state.reader.matches();
    let words: usize = BOOK
        .blocks
        .iter()
        .map(|b| b.source.to_lowercase().matches("ownership").count())
        .sum();
    assert!(found > 50 && found <= words, "{found} matches of {words}");
    let count = |rt: &Runtime<State>| {
        rt.elements()
            .iter()
            .find(|e| e.key.as_deref() == Some("find-count"))
            .and_then(|e| e.text.clone())
    };
    assert_eq!(count(&rt), Some(format!("1 of {found}")));
    press(&mut rt, "find-next", 40.0);
    assert_eq!(count(&rt), Some(format!("2 of {found}")));
    press(&mut rt, "find-previous", 50.0);
    press(&mut rt, "find-previous", 60.0);
    assert_eq!(count(&rt), Some(format!("{found} of {found}")));
    let current = rt.state.reader.current_block().expect("a current match");
    assert!(element(&rt.elements(), &BOOK.blocks[current].key).is_some());
}

#[test]
fn reader_chart_has_365_points() {
    let rt = runtime();
    assert_eq!(BOOK.series.len(), 365);
    let bands = rt
        .elements()
        .iter()
        .filter(|e| {
            e.key
                .as_deref()
                .is_some_and(|k| k.starts_with("series-band-"))
        })
        .count();
    assert_eq!(bands, 365);
}

/// R4: one drag selects from a paragraph into the next block.
#[test]
fn reader_selection_spans_blocks() {
    let mut rt = runtime();
    let elements = rt.elements();
    let line = |start: &str| {
        elements
            .iter()
            .find(|e| e.text.as_deref().is_some_and(|t| t.starts_with(start)))
            .unwrap_or_else(|| panic!("no text {start:?}"))
            .rect
    };
    let from = line("Welcome to");
    let to = line("Rust is ideal");
    rt.pointer_down(from[0] + 2.0, from[1] + 4.0);
    rt.pointer_move(to[0] + to[2] / 2.0, to[1] + 4.0);
    rt.pointer_up(to[0] + to[2] / 2.0, to[1] + 4.0);
    settle(&mut rt, 10.0);
    let selected = rt.selection().expect("a selection");
    let text = selected.text();
    assert!(text.contains("Welcome to"), "{text}");
    assert!(text.contains("Who Rust Is For"), "{text}");
    assert!(text.contains("Rust is ideal"), "{text}");
}

/// R3 on the iPhone: a finger dragged along the chart reads the day above it.
#[test]
fn reader_chart_follows_a_finger() {
    let mut state = State::default();
    state.phone = true;
    state.screen = Screen::Reader;
    let mut rt = Runtime::new(state, view, (393.0, 852.0), Env::new(false, 2.0));
    settle(&mut rt, 0.0);
    let plot = element(&rt.elements(), "series-plot").expect("plot");
    let y = plot[1] + plot[3] / 2.0;
    let mut t = 10.0;
    for (at, day) in [(0.0, 0), (0.5, 182), (1.0, 364)] {
        let x = plot[0] + (plot[2] - 1.0) * at + 0.5;
        rt.touch(1, TouchPhase::Started, plot[0] + plot[2] / 3.0, y, t);
        rt.frame(t);
        rt.touch(1, TouchPhase::Moved, x, y, t + 0.1);
        rt.frame(t + 0.1);
        rt.touch(1, TouchPhase::Ended, x, y, t + 0.2);
        let read = rt.state.reader.hover.expect("a day under the finger");
        assert!(read.abs_diff(day) <= 1, "day {read} at {at}");
        t += 10.0;
        settle(&mut rt, t);
        t += 10.0;
    }
}

/// R6 on the iPhone: the contents are a sheet, and a row closes it and jumps.
#[test]
fn reader_phone_contents_sheet_jumps() {
    let mut state = State::default();
    state.phone = true;
    state.screen = Screen::Reader;
    let mut rt = Runtime::new(state, view, (393.0, 852.0), Env::new(false, 2.0));
    settle(&mut rt, 0.0);
    press(&mut rt, "contents-open", 10.0);
    press(&mut rt, "t3", 20.0);
    assert!(!rt.state.sheet.is_open());
    let block = &BOOK.blocks[BOOK.toc[3].block].key;
    assert!(element(&rt.elements(), block).is_some());
}

/// s11's drag: with the Reader at its end, the arm files' paragraph points select one paragraph whole.
#[test]
fn reader_targets_select_a_paragraph() {
    // The Mac's points take the last paragraph, the iPhone's the one about modules.
    for (phone, arm, (w, h), first, last) in [
        (
            false,
            include_str!("../../../arm.toml"),
            (1280.0, 800.0),
            "In the next chapter",
            "in your neatly organized code.",
        ),
        (
            true,
            include_str!("../../../arm-ios.toml"),
            (393.0, 852.0),
            "Rust lets you split a package",
            "by adding the pub keyword.",
        ),
    ] {
        let point = |name: &str| {
            let line = arm
                .lines()
                .find_map(|l| l.strip_prefix(name)?.strip_prefix(" = ["))
                .unwrap_or_else(|| panic!("no {name}"));
            let mut at = line
                .trim_end_matches(']')
                .split(", ")
                .map(|n| n.parse::<f32>().expect("a fraction"));
            (at.next().expect("x") * w, at.next().expect("y") * h)
        };
        let mut state = State::default();
        state.phone = phone;
        state.screen = Screen::Reader;
        let mut rt = Runtime::new(state, view, (w, h), Env::new(false, 2.0));
        if phone {
            rt.set_safe_area([59.0, 0.0, 34.0, 0.0]);
        }
        settle(&mut rt, 0.0);
        for i in 1..4 {
            rt.update(|_, tx| tx.scroll_to_bottom_instant("reader-scroll"));
            settle(&mut rt, 10.0 * f64::from(i));
        }
        let (start, end) = (
            point("reader.paragraph.start"),
            point("reader.paragraph.end"),
        );
        rt.pointer_down(start.0, start.1);
        rt.pointer_move(end.0, end.1);
        rt.pointer_up(end.0, end.1);
        settle(&mut rt, 50.0);
        let selected = rt.selection().expect("a selection").text().to_owned();
        assert!(selected.starts_with(first), "{selected}");
        assert!(selected.ends_with(last), "{selected}");
    }
}
