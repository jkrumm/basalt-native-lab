//! The reader corpus: chapters of the Markdown book and the daily series for the chart, both read from
//! `dataset/reader/`.

use crate::error::{Error, Result};
use serde::Serialize;
use std::path::Path;

/// One chapter file.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Chapter {
    /// File name under `chapters/`; the names sort in book order.
    pub file: String,
    /// Text of the first heading.
    pub title: String,
    /// Words by the `wc -w` rule (split on whitespace).
    pub words: usize,
    /// The Markdown.
    pub text: String,
}

/// One day of `series.csv`.
#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct SeriesPoint {
    /// ISO date.
    pub date: String,
    /// The day's value.
    pub value: f64,
}

/// Words of `text` as `wc -w` counts them.
pub fn word_count(text: &str) -> usize {
    text.split_whitespace().count()
}

fn bad(path: &Path, reason: impl Into<String>) -> Error {
    Error::Reader {
        path: path.to_path_buf(),
        reason: reason.into(),
    }
}

/// The chapters under `dir/chapters`, in file-name order.
pub fn chapters(dir: &Path) -> Result<Vec<Chapter>> {
    let chapters_dir = dir.join("chapters");
    let mut files: Vec<_> = std::fs::read_dir(&chapters_dir)?
        .collect::<std::io::Result<Vec<_>>>()?
        .into_iter()
        .map(|e| e.path())
        .filter(|p| p.extension().is_some_and(|e| e == "md"))
        .collect();
    files.sort();
    if files.is_empty() {
        return Err(bad(&chapters_dir, "no chapters"));
    }
    files
        .into_iter()
        .map(|path| {
            let text = std::fs::read_to_string(&path)?;
            let title = text
                .lines()
                .find(|l| l.starts_with('#'))
                .map(|l| l.trim_start_matches('#').trim().to_string())
                .ok_or_else(|| bad(&path, "no heading"))?;
            let file = path
                .file_name()
                .map_or_else(String::new, |n| n.to_string_lossy().into_owned());
            Ok(Chapter {
                file,
                title,
                words: word_count(&text),
                text,
            })
        })
        .collect()
}

/// Total words over every chapter.
pub fn reader_words(dir: &Path) -> Result<usize> {
    Ok(chapters(dir)?.iter().map(|c| c.words).sum())
}

/// The rows of `dir/series.csv` (header `date,value`).
pub fn series(dir: &Path) -> Result<Vec<SeriesPoint>> {
    let path = dir.join("series.csv");
    let text = std::fs::read_to_string(&path)?;
    let mut lines = text.lines();
    if lines.next() != Some("date,value") {
        return Err(bad(&path, "header is not date,value"));
    }
    lines
        .enumerate()
        .map(|(i, line)| {
            let (date, value) = line
                .split_once(',')
                .ok_or_else(|| bad(&path, format!("row {} has no comma", i + 1)))?;
            let value = value
                .parse()
                .map_err(|_| bad(&path, format!("row {} has no number", i + 1)))?;
            Ok(SeriesPoint {
                date: date.to_string(),
                value,
            })
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    fn corpus() -> PathBuf {
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../dataset/reader")
    }

    #[test]
    fn the_corpus_is_about_50_000_words_in_book_order() {
        let chapters = chapters(&corpus()).unwrap();
        let words: usize = chapters.iter().map(|c| c.words).sum();
        assert!((45_000..=55_000).contains(&words), "{words} words");
        assert!(chapters.windows(2).all(|w| w[0].file < w[1].file));
        assert_eq!(chapters[0].title, "Introduction");
    }

    #[test]
    fn the_series_is_365_contiguous_days() {
        let points = series(&corpus()).unwrap();
        assert_eq!(points.len(), 365);
        assert_eq!(points[0].date, "2026-01-01");
        assert_eq!(points[364].date, "2026-12-31");
        assert!(points.iter().all(|p| p.value.is_finite()));
    }

    #[test]
    fn word_count_follows_wc() {
        assert_eq!(word_count("  one two\nthree\t four  "), 4);
    }

    #[test]
    fn a_malformed_series_is_an_error() {
        let dir = tempfile::tempdir().unwrap();
        std::fs::write(dir.path().join("series.csv"), "date,value\n2026-01-01,x\n").unwrap();
        assert!(matches!(series(dir.path()), Err(Error::Reader { .. })));
    }
}
