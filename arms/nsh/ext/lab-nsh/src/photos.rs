//! The photo catalogue and its thumbnails. Images cross as file paths.

use std::sync::{Arc, LazyLock};

use lab_core::{dataset, photos};
use nsh_core::prelude::*;
use tokio::sync::Semaphore;

use crate::library::{Open, message, narrow, with_open};

/// Thumbnail calls running at once: one per core, the width of the Swift pool arms/swift decodes on
/// (arms/swift/LabMac/Photos/ThumbnailLoader.swift:34, `@concurrent`). Waiting calls are served in call order.
static DECODES: LazyLock<Arc<Semaphore>> = LazyLock::new(|| {
    let cores = std::thread::available_parallelism().map_or(4, usize::from);
    Arc::new(Semaphore::new(cores))
});

/// One photo of the catalogue. Its original is `images/<id>.jpg` in the dataset directory.
#[derive(Debug, Clone, PartialEq, Eq, JsObject)]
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

fn record(p: photos::Photo) -> Result<Photo, String> {
    Ok(Photo {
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

fn page(open: &Open, offset: u32, limit: u32) -> Result<Vec<Photo>, String> {
    photos::page(&open.db(), offset.into(), limit.into())
        .map_err(message)?
        .into_iter()
        .map(record)
        .collect()
}

fn thumb(open: &Open, id: &str, pixel_size: u32) -> Result<String, String> {
    // The database lock ends with this statement: decodes run in parallel.
    let sha256 = photos::get(&open.db(), id).map_err(message)?.sha256;
    let source = dataset::local_path(&open.dataset_dir.join("images"), id);
    let path = open
        .cache
        .thumb_path(&sha256, pixel_size, || std::fs::read(&source))
        .map_err(message)?;
    path.into_os_string()
        .into_string()
        .map_err(|p| format!("{} is not UTF-8", p.display()))
}

/// The photo catalogue.
#[module]
pub struct Photos;

#[module]
impl Photos {
    /// Up to `limit` photos from display position `offset`.
    pub async fn catalogue_page(offset: u32, limit: u32) -> Result<Vec<Photo>, String> {
        with_open(move |open| page(open, offset, limit)).await
    }

    /// Number of photos.
    pub async fn catalogue_count() -> Result<u32, String> {
        with_open(|open| narrow(photos::count(&open.db()).map_err(message)?)).await
    }

    /// The photo with id `id`.
    pub async fn photo(id: String) -> Result<Photo, String> {
        with_open(move |open| record(photos::get(&open.db(), &id).map_err(message)?)).await
    }

    /// The JPEG file of photo `id` whose longer edge is at most `pixelSize` device pixels (never upscaled).
    pub async fn thumb_path(id: String, pixel_size: u32) -> Result<String, String> {
        let permit = DECODES.clone().acquire_owned().await.map_err(message)?;
        with_open(move |open| {
            // Held until the decode ends, also when TSX has stopped waiting.
            let _permit = permit;
            thumb(open, &id, pixel_size)
        })
        .await
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::library::fixture::{IDS, lab};

    #[test]
    fn photos_page_and_thumb() {
        let (_dir, open) = lab();
        let ids: Vec<String> = page(&open, 1, 2)
            .unwrap()
            .into_iter()
            .map(|p| p.id)
            .collect();
        assert_eq!(ids, IDS[1..3]);
        let path = thumb(&open, "p0", 100).unwrap();
        let file = image::open(&path).unwrap();
        assert_eq!((file.width(), file.height()), (100, 75));
        assert_eq!(
            thumb(&open, "nope", 100),
            Err("photo nope not found".to_owned())
        );
    }
}
