//! The corpus as the Reader draws it: sections of blocks, the code's highlighting and the find in it. Exact's Markdown
//! `text` takes inline Markdown well, draws no table and takes decorations by offset into the formatted string, so each
//! piece here is one block's inline Markdown beside the string it formats to.

/// A run of a piece's formatted string, in UTF-16 units. `name` is a `decoration` of the page.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Span {
    /// `kw`, `ty`, `fun`, `str`, `num` or `com`.
    pub name: &'static str,
    /// First unit.
    pub start: usize,
    /// Unit after the last.
    pub end: usize,
}

/// One `text` of the page.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Piece {
    /// Its number in the document.
    pub id: usize,
    /// Inline Markdown, links reduced to their words; for code, the code itself.
    pub md: String,
    /// The string as it reads on screen.
    pub plain: String,
    /// The highlighting of a code piece.
    pub spans: Vec<Span>,
}

/// What a block is drawn as.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Kind {
    /// A heading.
    Heading,
    /// A paragraph.
    Paragraph,
    /// A list item, or a further paragraph of one (then without a marker).
    Item,
    /// A fenced code block.
    Code,
    /// The header row of a table.
    Head,
    /// A row of a table.
    Row,
}

impl Kind {
    /// The name the page switches on.
    pub fn name(self) -> &'static str {
        match self {
            Kind::Heading => "heading",
            Kind::Paragraph => "paragraph",
            Kind::Item => "item",
            Kind::Code => "code",
            Kind::Head => "head",
            Kind::Row => "row",
        }
    }
}

/// One block: a paragraph, a heading, a list item, a code fence or a table row.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Block {
    /// What it is.
    pub kind: Kind,
    /// Whether it stands in a block quote.
    pub quote: bool,
    /// A heading's level, or a list item's depth from 0.
    pub level: usize,
    /// A list item's bullet or number; empty otherwise.
    pub marker: String,
    /// One piece, or a table row's cells.
    pub pieces: Vec<Piece>,
}

/// The blocks under one heading of level 1 or 2; a long one is cut again at level 3. It is one row of the page's list.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Section {
    /// The row's key.
    pub key: String,
    /// The level of the heading that opens it.
    pub level: usize,
    /// That heading, as it reads.
    pub title: String,
    /// In order.
    pub blocks: Vec<Block>,
}

/// Where a find landed.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Hit {
    /// Index of the section.
    pub section: usize,
    /// Index of the block in it.
    pub block: usize,
    /// The piece's number.
    pub piece: usize,
    /// First unit of the match in the piece's string.
    pub start: usize,
    /// Unit after the last.
    pub end: usize,
}

/// A find: how many matches the document holds, and the one asked for.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Found {
    /// Matches in the whole document.
    pub count: usize,
    /// The number of `hit`, from 0.
    pub index: usize,
    /// None without a match.
    pub hit: Option<Hit>,
}

/// Above this many words a section is cut at its level 3 headings.
const LONG_SECTION: usize = 2000;

/// The sections of the chapters, in book order.
pub fn sections<'a>(chapters: impl IntoIterator<Item = &'a str>) -> Vec<Section> {
    let mut sections: Vec<Section> = Vec::new();
    let mut piece = 0;
    for chapter in chapters {
        let mut words = 0;
        let mut first = true;
        for mut block in blocks(chapter) {
            let heading = (block.kind == Kind::Heading && !block.quote).then_some(block.level);
            let opens = first
                || matches!(heading, Some(1 | 2))
                || (heading == Some(3) && words > LONG_SECTION / 2);
            first = false;
            for p in &mut block.pieces {
                p.id = piece;
                piece += 1;
                words += p.plain.split_whitespace().count();
            }
            if opens {
                words = 0;
                sections.push(Section {
                    key: format!("s{}", sections.len()),
                    level: heading.unwrap_or(1),
                    title: block
                        .pieces
                        .first()
                        .map(|p| p.plain.clone())
                        .unwrap_or_default(),
                    blocks: Vec::new(),
                });
            }
            if let Some(section) = sections.last_mut() {
                section.blocks.push(block);
            }
        }
    }
    sections
}

/// The match `index` of `query`, ignoring case; `index` wraps at both ends.
pub fn find(sections: &[Section], query: &str, index: i64) -> Found {
    let needle: Vec<char> = query.chars().map(fold).collect();
    let mut hits = Vec::new();
    if !needle.is_empty() {
        for (s, section) in sections.iter().enumerate() {
            for (b, block) in section.blocks.iter().enumerate() {
                for piece in &block.pieces {
                    for (start, end) in matches(&piece.plain, &needle) {
                        hits.push(Hit {
                            section: s,
                            block: b,
                            piece: piece.id,
                            start,
                            end,
                        });
                    }
                }
            }
        }
    }
    let count = hits.len();
    let index = if count == 0 {
        0
    } else {
        index.rem_euclid(count as i64) as usize
    };
    Found {
        count,
        index,
        hit: hits.get(index).copied(),
    }
}

fn fold(c: char) -> char {
    c.to_lowercase().next().unwrap_or(c)
}

/// The ranges of `needle` in `text`, without overlaps, in UTF-16 units.
fn matches(text: &str, needle: &[char]) -> Vec<(usize, usize)> {
    let chars: Vec<char> = text.chars().collect();
    let mut found = Vec::new();
    let (mut at, mut units) = (0, 0);
    while at + needle.len() <= chars.len() {
        let here = &chars[at..at + needle.len()];
        if here.iter().zip(needle).all(|(a, b)| fold(*a) == *b) {
            let length: usize = here.iter().map(|c| c.len_utf16()).sum();
            found.push((units, units + length));
            units += length;
            at += needle.len();
        } else {
            units += chars[at].len_utf16();
            at += 1;
        }
    }
    found
}

/// A fence line's indent (spaces and quote marks) and what follows the backticks.
fn fence(line: &str) -> Option<(&str, &str)> {
    let rest = line.trim_start_matches([' ', '>']);
    let info = rest.strip_prefix("```")?;
    Some((&line[..line.len() - rest.len()], info))
}

fn heading(line: &str) -> Option<(usize, &str)> {
    let rest = line.trim_start_matches('#');
    let level = line.len() - rest.len();
    let title = rest.strip_prefix(' ')?;
    (1..=6).contains(&level).then(|| (level, title.trim()))
}

/// A list item's indent, marker and text.
fn item(line: &str) -> Option<(usize, String, &str)> {
    let rest = line.trim_start_matches(' ');
    let indent = line.len() - rest.len();
    if let Some(text) = ["- ", "* ", "+ "].iter().find_map(|m| rest.strip_prefix(m)) {
        return Some((indent, "•".to_owned(), text.trim_start()));
    }
    let digits = rest.len() - rest.trim_start_matches(|c: char| c.is_ascii_digit()).len();
    let text = rest[digits..].strip_prefix(". ")?;
    (1..=3)
        .contains(&digits)
        .then(|| (indent, rest[..=digits].to_owned(), text.trim_start()))
}

/// `[label]: address` on a line of its own.
fn definition(line: &str) -> Option<&str> {
    let (label, address) = line.strip_prefix('[')?.split_once("]:")?;
    (!address.trim().is_empty()).then_some(label)
}

fn label_of(text: &str) -> String {
    text.split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .to_lowercase()
}

/// The blocks of one chapter. Its link definitions hold in the whole chapter and are no blocks.
pub fn blocks(chapter: &str) -> Vec<Block> {
    let mut labels = Vec::new();
    let mut lines = Vec::new();
    let mut fenced = false;
    for line in chapter.lines() {
        if fence(line).is_some() {
            fenced = !fenced;
        }
        match definition(line) {
            Some(label) if !fenced => labels.push(label_of(label)),
            _ => lines.push(line),
        }
    }
    let mut blocks = Vec::new();
    parse(&lines, &labels, false, &mut blocks);
    blocks
}

/// What is being gathered, until a line ends it.
struct Open {
    kind: Kind,
    level: usize,
    marker: String,
    text: String,
}

fn piece(md: String, plain: String, spans: Vec<Span>) -> Piece {
    Piece {
        id: 0,
        md,
        plain,
        spans,
    }
}

fn inline(source: &str, labels: &[String]) -> Piece {
    let md = unlinked(source, labels);
    let plain = formatted(&md);
    piece(md, plain, Vec::new())
}

fn close(open: &mut Option<Open>, labels: &[String], quote: bool, blocks: &mut Vec<Block>) {
    if let Some(open) = open.take() {
        blocks.push(Block {
            kind: open.kind,
            quote,
            level: open.level,
            marker: open.marker,
            pieces: vec![inline(&open.text, labels)],
        });
    }
}

fn parse(lines: &[&str], labels: &[String], quote: bool, blocks: &mut Vec<Block>) {
    let mut open: Option<Open> = None;
    // The indents of the items a following line can belong to.
    let mut items: Vec<usize> = Vec::new();
    let mut at = 0;
    while let Some(&line) = lines.get(at) {
        at += 1;
        if let Some((indent, info)) = fence(line) {
            close(&mut open, labels, quote, blocks);
            let mut code = Vec::new();
            while let Some(&next) = lines.get(at) {
                at += 1;
                if fence(next).is_some() {
                    break;
                }
                code.push(
                    next.strip_prefix(indent)
                        .unwrap_or_else(|| next.trim_start_matches(['>'])),
                );
            }
            let code = code.join("\n");
            // mdBook writes `rust,ignore`; the highlighter knows `rust`.
            let language = info.split([',', ' ']).next().unwrap_or_default();
            let spans = highlight::spans(language, &code);
            blocks.push(Block {
                kind: Kind::Code,
                quote: quote || indent.contains('>'),
                level: 0,
                marker: String::new(),
                pieces: vec![piece(code.clone(), code, spans)],
            });
        } else if line.trim().is_empty() {
            close(&mut open, labels, quote, blocks);
        } else if line.starts_with('>') {
            close(&mut open, labels, quote, blocks);
            let mut inner = Vec::new();
            at -= 1;
            while let Some(&next) = lines.get(at) {
                let Some(rest) = next.strip_prefix('>') else {
                    break;
                };
                inner.push(rest.strip_prefix(' ').unwrap_or(rest));
                at += 1;
            }
            parse(&inner, labels, true, blocks);
            items.clear();
        } else if let Some((level, title)) = heading(line) {
            close(&mut open, labels, quote, blocks);
            blocks.push(Block {
                kind: Kind::Heading,
                quote,
                level,
                marker: String::new(),
                pieces: vec![inline(title, labels)],
            });
            items.clear();
        } else if line.starts_with('|') {
            close(&mut open, labels, quote, blocks);
            at -= 1;
            let mut kind = Kind::Head;
            while let Some(&next) = lines.get(at).filter(|l| l.starts_with('|')) {
                at += 1;
                if next.chars().all(|c| "|-: ".contains(c)) {
                    continue;
                }
                let cells = next.trim().trim_matches('|').split('|');
                blocks.push(Block {
                    kind,
                    quote,
                    level: 0,
                    marker: String::new(),
                    pieces: cells.map(|c| inline(c.trim(), labels)).collect(),
                });
                kind = Kind::Row;
            }
            items.clear();
        } else if let Some((indent, marker, text)) = item(line) {
            close(&mut open, labels, quote, blocks);
            items.retain(|&i| i < indent);
            items.push(indent);
            open = Some(Open {
                kind: Kind::Item,
                level: items.len() - 1,
                marker,
                text: text.to_owned(),
            });
        } else if let Some(open) = &mut open {
            open.text.push(' ');
            open.text.push_str(line.trim());
        } else {
            let indent = line.len() - line.trim_start().len();
            items.retain(|&i| i < indent);
            open = Some(Open {
                kind: if items.is_empty() {
                    Kind::Paragraph
                } else {
                    Kind::Item
                },
                level: items.len().saturating_sub(1),
                marker: String::new(),
                text: line.trim().to_owned(),
            });
        }
    }
    close(&mut open, labels, quote, blocks);
}

/// The index after the code span that opens at `at`, if one closes.
fn code_span(chars: &[char], at: usize) -> Option<(usize, usize)> {
    let ticks = chars[at..].iter().take_while(|&&c| c == '`').count();
    let mut end = at + ticks;
    while end < chars.len() {
        let run = chars[end..].iter().take_while(|&&c| c == '`').count();
        if run == ticks {
            return Some((ticks, end + run));
        }
        end += run.max(1);
    }
    None
}

/// The index of the bracket that closes the one at `at`, with brackets in code spans left out.
fn closing(chars: &[char], at: usize, open: char, close: char) -> Option<usize> {
    let mut depth = 0;
    let mut i = at;
    while i < chars.len() {
        match chars[i] {
            '\\' => i += 1,
            '`' => {
                if let Some((_, end)) = code_span(chars, i) {
                    i = end;
                    continue;
                }
            }
            c if c == open => depth += 1,
            c if c == close => {
                depth -= 1;
                if depth == 0 {
                    return Some(i);
                }
            }
            _ => {}
        }
        i += 1;
    }
    None
}

/// The source with every link reduced to its words: Apple's hosts draw a link as its words, and Exact's Markdown knows
/// no reference links.
fn unlinked(source: &str, labels: &[String]) -> String {
    let chars: Vec<char> = source.chars().collect();
    let mut out = String::new();
    let mut i = 0;
    while i < chars.len() {
        match chars[i] {
            '\\' => {
                out.extend(chars[i..].iter().take(2));
                i += 2;
                continue;
            }
            '`' => {
                if let Some((_, end)) = code_span(&chars, i) {
                    out.extend(&chars[i..end]);
                    i = end;
                    continue;
                }
            }
            '[' => {
                if let Some(end) = closing(&chars, i, '[', ']') {
                    let words: String = chars[i + 1..end].iter().collect();
                    let after = match chars.get(end + 1) {
                        Some('(') => closing(&chars, end + 1, '(', ')').map(|e| e + 1),
                        Some('[') => closing(&chars, end + 1, '[', ']').map(|e| e + 1),
                        _ => labels.contains(&label_of(&words)).then_some(end + 1),
                    };
                    if let Some(after) = after {
                        out.push_str(&unlinked(&words, labels));
                        i = after;
                        continue;
                    }
                }
            }
            _ => {}
        }
        out.push(chars[i]);
        i += 1;
    }
    out
}

/// The character reference at the start of `chars` and its length, for the few the book writes.
fn reference(chars: &[char]) -> Option<(char, usize)> {
    [
        ("&quot;", '"'),
        ("&amp;", '&'),
        ("&lt;", '<'),
        ("&gt;", '>'),
    ]
    .into_iter()
    .find_map(|(name, c)| {
        chars
            .iter()
            .take(name.len())
            .copied()
            .eq(name.chars())
            .then_some((c, name.len()))
    })
}

/// What inline Markdown reads as: code spans bare, emphasis and strikethrough marks gone, escapes resolved.
fn formatted(md: &str) -> String {
    let chars: Vec<char> = md.chars().collect();
    // Each character of the result, and for a delimiter the run that may remove it.
    let mut out: Vec<char> = Vec::new();
    let mut openers: Vec<(char, usize, usize)> = Vec::new();
    let mut gone: Vec<bool> = Vec::new();
    let mut i = 0;
    while i < chars.len() {
        let c = chars[i];
        match c {
            '\\' if chars.get(i + 1).is_some_and(char::is_ascii_punctuation) => {
                out.push(chars[i + 1]);
                gone.push(false);
                i += 2;
            }
            '`' => {
                let (from, to, next) = match code_span(&chars, i) {
                    Some((ticks, end)) => (i + ticks, end - ticks, end),
                    None => (i, i + 1, i + 1),
                };
                let mut inner = &chars[from..to];
                if inner.len() > 2 && inner.first() == Some(&' ') && inner.last() == Some(&' ') {
                    inner = &inner[1..inner.len() - 1];
                }
                out.extend(inner);
                gone.resize(out.len(), false);
                i = next;
            }
            '&' if reference(&chars[i..]).is_some() => {
                if let Some((decoded, length)) = reference(&chars[i..]) {
                    out.push(decoded);
                    gone.push(false);
                    i += length;
                }
            }
            '<' if ["<http://", "<https://"]
                .iter()
                .any(|p| chars[i..].iter().take(p.len()).copied().eq(p.chars())) =>
            {
                let end = chars[i..].iter().position(|&c| c == '>');
                match end {
                    Some(end) => {
                        out.extend(&chars[i + 1..i + end]);
                        i += end + 1;
                    }
                    None => {
                        out.push(c);
                        i += 1;
                    }
                }
                gone.resize(out.len(), false);
            }
            '*' | '_' | '~' => {
                let run = chars[i..].iter().take_while(|&&x| x == c).count();
                let before = i.checked_sub(1).map(|b| chars[b]);
                let after = chars.get(i + run).copied();
                let space = |x: Option<char>| x.is_none_or(char::is_whitespace);
                let mark = |x: Option<char>| {
                    x.is_some_and(|x| x.is_ascii_punctuation() || "“”‘’—".contains(x))
                };
                let left = !space(after) && (!mark(after) || space(before) || mark(before));
                let right = !space(before) && (!mark(before) || space(after) || mark(after));
                let opens = left && (c != '_' || !right || mark(before));
                let closes = right && (c != '_' || !left || mark(after));
                let start = out.len();
                out.extend(&chars[i..i + run]);
                gone.resize(out.len(), false);
                if c != '~' || run == 2 {
                    // One run can close several openers, as the `***` after `**a *b` does.
                    let mut left_over = run;
                    while closes && left_over > 0 {
                        let Some(found) = openers.iter().rposition(|o| o.0 == c) else {
                            break;
                        };
                        let (_, from, length) = openers[found];
                        let used = length.min(left_over);
                        let closed = start + run - left_over;
                        gone[from + length - used..from + length].fill(true);
                        gone[closed..closed + used].fill(true);
                        openers.truncate(found);
                        if length > used {
                            openers.push((c, from, length - used));
                        }
                        left_over -= used;
                    }
                    if opens && left_over > 0 {
                        openers.push((c, start + run - left_over, left_over));
                    }
                }
                i += run;
            }
            _ => {
                out.push(c);
                gone.push(false);
                i += 1;
            }
        }
    }
    out.into_iter()
        .zip(gone)
        .filter_map(|(c, gone)| (!gone).then_some(c))
        .collect()
}

mod highlight;
