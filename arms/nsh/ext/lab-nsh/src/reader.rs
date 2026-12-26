//! The reader's corpus: the chapters of the book and the series of its chart.

use std::path::{Path, PathBuf};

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

/// The corpus the packaged app ships (scripts/nsh-build.sh puts it into the bundle), else the dataset directory's.
pub(crate) fn corpus_dir(dataset: &Path) -> PathBuf {
    let bundled = std::env::current_exe().ok().and_then(|exe| {
        let dir = exe.parent()?;
        let resources = if cfg!(target_os = "macos") {
            dir.parent()?.join("Resources")
        } else {
            dir.to_path_buf()
        };
        Some(resources.join("reader"))
    });
    match bundled {
        Some(reader) if reader.is_dir() => reader,
        _ => dataset.join("reader"),
    }
}

fn corpus(open: &Open) -> Result<&[reader::Chapter], String> {
    if let Some(corpus) = open.chapters.get() {
        return Ok(corpus);
    }
    let corpus = reader::chapters(&open.reader).map_err(message)?;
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
            let points = reader::series(&open.reader).map_err(message)?;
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
    use crate::library::fixture::{reopen, write_dataset};

    #[test]
    fn reader_has_30_chapters() {
        let dir = tempfile::tempdir().unwrap();
        let dataset = dir.path().join("dataset");
        write_dataset(&dataset);
        let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../../dataset/reader");
        std::os::unix::fs::symlink(repo, dataset.join("reader")).unwrap();
        let open = reopen(dir.path());
        assert_eq!(chapters(&open).unwrap().len(), 30);
        assert_eq!(chapter(&open, 0).unwrap().title, "Introduction");
        assert!(chapter(&open, 30).is_err());
    }
}
