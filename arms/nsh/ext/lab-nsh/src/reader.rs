//! The reader's corpus: the chapters of the book and the series of its chart.

use lab_core::reader;
use nsh_core::prelude::*;

use crate::library::{Open, message, narrow, with_open};

/// A chapter of the reader, without its text.
#[derive(Debug, Clone, PartialEq, Eq, JsObject)]
pub struct ChapterInfo {
    /// File name; the names sort in book order.
    pub file: String,
    /// Text of the first heading.
    pub title: String,
    /// Words by the `wc -w` rule.
    pub words: u32,
}

/// A chapter of the reader.
#[derive(Debug, Clone, PartialEq, Eq, JsObject)]
pub struct Chapter {
    /// Text of the first heading.
    pub title: String,
    /// The Markdown.
    pub text: String,
}

/// One day of the reader's series.
#[derive(Debug, Clone, PartialEq, JsObject)]
pub struct SeriesPoint {
    /// ISO date.
    pub date: String,
    /// The day's value.
    pub value: f64,
}

fn corpus(open: &Open) -> Result<&[reader::Chapter], String> {
    if let Some(corpus) = open.chapters.get() {
        return Ok(corpus);
    }
    let corpus = reader::chapters(&open.dataset_dir.join("reader")).map_err(message)?;
    Ok(open.chapters.get_or_init(|| corpus))
}

fn chapters(open: &Open) -> Result<Vec<ChapterInfo>, String> {
    corpus(open)?
        .iter()
        .map(|c| {
            Ok(ChapterInfo {
                file: c.file.clone(),
                title: c.title.clone(),
                words: narrow(c.words)?,
            })
        })
        .collect()
}

fn chapter(open: &Open, index: u32) -> Result<Chapter, String> {
    let chapter = corpus(open)?
        .get(index as usize)
        .ok_or_else(|| format!("chapter {index} not found"))?;
    Ok(Chapter {
        title: chapter.title.clone(),
        text: chapter.text.clone(),
    })
}

/// The reader's corpus.
#[module]
pub struct Reader;

#[module]
impl Reader {
    /// The reader's chapters in book order, without their text.
    pub async fn reader_chapters() -> Result<Vec<ChapterInfo>, String> {
        with_open(chapters).await
    }

    /// The chapter at `index` of `readerChapters`.
    pub async fn reader_chapter(index: u32) -> Result<Chapter, String> {
        with_open(move |open| chapter(open, index)).await
    }

    /// The daily points of the reader's chart.
    pub async fn reader_series() -> Result<Vec<SeriesPoint>, String> {
        with_open(|open| {
            let points = reader::series(&open.dataset_dir.join("reader")).map_err(message)?;
            Ok(points
                .into_iter()
                .map(|p| SeriesPoint {
                    date: p.date,
                    value: p.value,
                })
                .collect())
        })
        .await
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::library::fixture::write_dataset;
    use std::path::Path;

    #[test]
    fn reader_has_30_chapters() {
        let dir = tempfile::tempdir().unwrap();
        let dataset = dir.path().join("dataset");
        write_dataset(&dataset);
        let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../../dataset/reader");
        std::os::unix::fs::symlink(repo, dataset.join("reader")).unwrap();
        let open = Open::new(
            &dir.path().join("lab.sqlite"),
            &dataset,
            &dir.path().join("cache"),
        )
        .unwrap();
        assert_eq!(chapters(&open).unwrap().len(), 30);
        assert_eq!(chapter(&open, 0).unwrap().title, "Introduction");
        assert!(chapter(&open, 30).is_err());
    }
}
