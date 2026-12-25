//! SPEC P1 and P6: what the Photos screen asks of the catalogue. The index is the ids in display order, once; the
//! manifest carries no pixel dimensions, so none are sent. A source link opens in the system browser and comes from
//! the catalogue, never from the page.

use std::process::Command;

use lab_core::{Db, photos};
use serde::Serialize;
use tauri::State;

use crate::state::Lab;

/// What the info panel shows of one photo.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PhotoInfo {
    /// The photo's title.
    pub title: String,
    /// The photographer.
    pub author: String,
    /// The licence URL.
    pub licence: String,
    /// The photo's page.
    pub landing_url: String,
}

/// Every photo id in display order.
pub fn index(db: &Db) -> lab_core::Result<Vec<String>> {
    Ok(photos::page(db, 0, photos::count(db)?)?
        .into_iter()
        .map(|p| p.id)
        .collect())
}

/// The info of photo `id`.
pub fn info(db: &Db, id: &str) -> lab_core::Result<PhotoInfo> {
    let photo = photos::get(db, id)?;
    Ok(PhotoInfo {
        title: photo.title,
        author: photo.author,
        licence: photo.licence,
        landing_url: photo.landing_url,
    })
}

/// Whether `url` may be handed to the system's opener: a web address, never a file or another scheme.
pub fn is_web_url(url: &str) -> bool {
    url.starts_with("https://") || url.starts_with("http://")
}

/// [`index`] for the page, off the UI thread.
#[tauri::command(async)]
pub fn photos_index(lab: State<'_, Lab>) -> Result<Vec<String>, String> {
    lab.with_db(index).map_err(|e| e.to_string())
}

/// [`info`] for the page.
#[tauri::command]
pub fn photo_info(lab: State<'_, Lab>, id: String) -> Result<PhotoInfo, String> {
    lab.with_db(|db| info(db, &id)).map_err(|e| e.to_string())
}

/// Opens the source page of photo `id` in the system browser.
#[tauri::command]
pub fn photo_open_source(lab: State<'_, Lab>, id: String) -> Result<(), String> {
    let url = lab
        .with_db(|db| info(db, &id))
        .map_err(|e| e.to_string())?
        .landing_url;
    if !is_web_url(&url) {
        return Err(format!("not a web address: {url:?}"));
    }
    Command::new("/usr/bin/open")
        .arg(&url)
        .status()
        .map_err(|e| e.to_string())?;
    Ok(())
}

#[cfg(test)]
#[path = "tests/photos.rs"]
mod tests;
