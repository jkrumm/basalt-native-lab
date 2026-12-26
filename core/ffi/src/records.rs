//! What crosses the bridge by value. Every integer fits 32 bits: React Native turns a 64-bit one into a `bigint`.

use crate::error::{CoreError, Result};
use lab_core::{board, photos, reader};

/// One photo of the catalogue. Its original is `images/<id>.jpg` in the dataset directory.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Photo {
    /// The Open Images id.
    pub id: String,
    /// Where the file comes from.
    pub url: String,
    /// Lower-case hex sha256 of the file.
    pub sha256: String,
    /// Size of the file in bytes.
    pub bytes: u32,
    /// The photographer.
    pub author: String,
    /// The photographer's page.
    pub author_url: String,
    /// The photo's page.
    pub landing_url: String,
    /// The licence URL.
    pub licence: String,
    /// The photo's title.
    pub title: String,
}

/// A board column.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Column {
    /// Column id.
    pub id: u32,
    /// Left-to-right order.
    pub position: u32,
    /// Column title.
    pub title: String,
}

/// A card.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Card {
    /// Card id.
    pub id: u32,
    /// The column it is in.
    pub column_id: u32,
    /// Top-to-bottom order within the column, dense from 0.
    pub position: u32,
    /// Card title.
    pub title: String,
    /// Card body.
    pub body: String,
    /// One of bug, feature, chore, design, docs, research.
    pub label: String,
    /// Creation time, seconds since the Unix epoch.
    pub created: u32,
    /// Estimate 0 to 13, or none.
    pub estimate: Option<u8>,
    /// Due calendar day as `YYYY-MM-DD`, or none.
    pub due: Option<String>,
}

/// A chapter of the reader, without its text.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct ChapterInfo {
    /// File name; the names sort in book order.
    pub file: String,
    /// Text of the first heading.
    pub title: String,
    /// Words by the `wc -w` rule.
    pub words: u32,
}

/// A chapter of the reader.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Chapter {
    /// Text of the first heading.
    pub title: String,
    /// The Markdown.
    pub text: String,
}

/// One day of the reader's series.
#[derive(Debug, Clone, PartialEq, uniffi::Record)]
pub struct SeriesPoint {
    /// ISO date.
    pub date: String,
    /// The day's value.
    pub value: f64,
}

pub(crate) fn narrow<T: TryInto<u32> + Copy + std::fmt::Display>(value: T) -> Result<u32> {
    value
        .try_into()
        .map_err(|_| CoreError::Storage(format!("{value} does not fit 32 bits")))
}

impl TryFrom<photos::Photo> for Photo {
    type Error = CoreError;

    fn try_from(p: photos::Photo) -> Result<Self> {
        Ok(Self {
            bytes: narrow(p.bytes)?,
            id: p.id,
            url: p.url,
            sha256: p.sha256,
            author: p.author,
            author_url: p.author_url,
            landing_url: p.landing_url,
            licence: p.licence,
            title: p.title,
        })
    }
}

impl TryFrom<board::Column> for Column {
    type Error = CoreError;

    fn try_from(c: board::Column) -> Result<Self> {
        Ok(Self {
            id: narrow(c.id)?,
            position: narrow(c.position)?,
            title: c.title,
        })
    }
}

impl TryFrom<board::Card> for Card {
    type Error = CoreError;

    fn try_from(c: board::Card) -> Result<Self> {
        Ok(Self {
            id: narrow(c.id)?,
            column_id: narrow(c.column_id)?,
            position: narrow(c.position)?,
            created: narrow(c.created)?,
            title: c.title,
            body: c.body,
            label: c.label,
            estimate: c.estimate,
            due: c.due,
        })
    }
}

impl TryFrom<&reader::Chapter> for ChapterInfo {
    type Error = CoreError;

    fn try_from(c: &reader::Chapter) -> Result<Self> {
        Ok(Self {
            file: c.file.clone(),
            title: c.title.clone(),
            words: narrow(c.words)?,
        })
    }
}
