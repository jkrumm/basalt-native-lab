//! What the Board page reads in one call, and the ranked matches of its palette (B4).

use std::sync::atomic::Ordering;

use lab_core::board::{Card, Column};

use crate::Lab;

/// The commands the Mac's palette offers beside the cards: the id the page dispatches and the title it shows.
const COMMANDS: [(&str, &str); 9] = [
    ("undo", "Undo"),
    ("redo", "Redo"),
    ("duplicate", "Duplicate Card"),
    ("delete", "Delete Card"),
    ("edit", "Edit Title"),
    ("photos", "Show Photos"),
    ("reader", "Show Reader"),
    ("theme", "Show Theme"),
    ("scheme", "Toggle Color Scheme"),
];

/// One column with its cards, top to bottom.
pub type ColumnCards = (Column, Vec<Card>);

/// One match of the palette.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PaletteHit {
    /// A command's id, or empty for a card.
    pub command: &'static str,
    /// The card's id, 0 for a command.
    pub card: i64,
    /// The card's column id, 0 for a command.
    pub column: i64,
    /// The command's or the card's title.
    pub title: String,
    /// The card's column title, or "Command".
    pub context: String,
}

/// Higher is better, and more matched words always beat fewer; `None` when no word matches. A word matches as a run of
/// letters or in order with gaps.
fn score(query: &str, text: &str) -> Option<usize> {
    let text: Vec<char> = text.to_lowercase().chars().collect();
    let scores: Vec<usize> = query
        .to_lowercase()
        .split_whitespace()
        .filter_map(|word| score_word(&word.chars().collect::<Vec<_>>(), &text))
        .collect();
    (!scores.is_empty()).then(|| scores.len() * 1000 + scores.iter().sum::<usize>())
}

fn score_word(word: &[char], text: &[char]) -> Option<usize> {
    let starts_word = |i: usize| i == 0 || text.get(i - 1) == Some(&' ');
    let runs = || {
        text.windows(word.len())
            .enumerate()
            .filter_map(|(i, run)| (run == word).then_some(i))
    };
    if let Some(at) = runs().find(|&i| starts_word(i)).or_else(|| runs().next()) {
        return Some(word.len() * 4 + if starts_word(at) { 4 } else { 0 });
    }
    let mut score = 0;
    let mut next = word.iter().peekable();
    for (i, c) in text.iter().enumerate() {
        if next.next_if(|&w| w == c).is_some() {
            score += if starts_word(i) { 2 } else { 1 };
        }
    }
    next.peek().is_none().then_some(score)
}

impl Lab {
    /// Every column with its cards, and a number that every change of the board moves.
    pub fn board(&self) -> Result<(u64, Vec<ColumnCards>), String> {
        let revision = self.revision.load(Ordering::Acquire);
        let columns = self
            .columns()?
            .into_iter()
            .map(|column| Ok((self.cards(column.id)?, column)))
            .map(|read: Result<_, String>| read.map(|(cards, column)| (column, cards)))
            .collect::<Result<_, _>>()?;
        Ok((revision, columns))
    }

    /// The best `limit` matches of `query` among the commands (when asked for) and the cards. An empty query lists the
    /// commands.
    pub fn search(
        &self,
        query: &str,
        limit: usize,
        commands: bool,
    ) -> Result<Vec<PaletteHit>, String> {
        let offered = COMMANDS
            .iter()
            .filter(|_| commands)
            .map(|&(command, title)| PaletteHit {
                command,
                card: 0,
                column: 0,
                title: title.to_owned(),
                context: "Command".to_owned(),
            });
        if query.trim().is_empty() {
            return Ok(offered.take(limit).collect());
        }
        let (_, columns) = self.board()?;
        let cards = columns.into_iter().flat_map(|(column, cards)| {
            cards.into_iter().map(move |card| PaletteHit {
                command: "",
                card: card.id,
                column: card.column_id,
                title: card.title,
                context: column.title.clone(),
            })
        });
        let mut hits: Vec<(usize, PaletteHit)> = offered
            .chain(cards)
            .filter_map(|hit| score(query, &hit.title).map(|score| (score, hit)))
            .collect();
        // Stable: equal scores keep the commands first and the cards in board order.
        hits.sort_by_key(|(score, _)| std::cmp::Reverse(*score));
        Ok(hits.into_iter().take(limit).map(|(_, hit)| hit).collect())
    }
}
