//! SPEC R1 and R3: the reader corpus and the chart's series, read by lab-core. The files are the bundle's resources
//! (`reader/` in both tauri.conf.json), so an installed app needs no repo; `LAB_READER` points elsewhere.

use std::path::PathBuf;

use lab_core::reader::{self, Chapter, SeriesPoint};
use tauri::{AppHandle, Manager, path::BaseDirectory};

fn dir(app: &AppHandle) -> Result<PathBuf, String> {
    match std::env::var_os("LAB_READER") {
        Some(dir) => Ok(dir.into()),
        None => app
            .path()
            .resolve("reader", BaseDirectory::Resource)
            .map_err(|e| e.to_string()),
    }
}

/// Every chapter in book order. Off the main thread: the corpus is 30 files.
#[tauri::command(async)]
pub fn reader_chapters(app: AppHandle) -> Result<Vec<Chapter>, String> {
    reader::chapters(&dir(&app)?).map_err(|e| e.to_string())
}

/// The daily points of the chart.
#[tauri::command(async)]
pub fn reader_series(app: AppHandle) -> Result<Vec<SeriesPoint>, String> {
    reader::series(&dir(&app)?).map_err(|e| e.to_string())
}
