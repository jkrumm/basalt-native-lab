//! The thumbnails of one window of cells. A row of a Contract list cannot ask for its own, so the page asks for every
//! cell it shows at once and is told of each as it is decoded.

use std::sync::{Arc, Mutex, PoisonError};

use crate::{Lab, Pool};

/// The file of one photo's thumbnail.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Thumbnail {
    /// The photo.
    pub id: String,
    /// Its `app:/data/` name.
    pub path: String,
}

/// Everything known of one window: the thumbnails so far, and the latest decode that failed.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Window {
    /// In the order they became known.
    pub thumbnails: Vec<Thumbnail>,
    /// The core's message of a photo that has none.
    pub error: Option<String>,
}

impl Lab {
    /// Tells `send` the window of the photos `ids` (joined by `|`) at `pixel_size`: at once what was decoded before,
    /// so a cell that stayed keeps its picture, then again after each decode on `pool`. The pool takes the last id
    /// first. Nothing more is decoded once `closed` answers true.
    pub fn thumbnail_window(
        self: &Arc<Self>,
        pool: &Pool,
        ids: &str,
        pixel_size: i64,
        closed: impl Fn() -> bool + Send + Sync + 'static,
        send: impl Fn(Window) + Send + Sync + 'static,
    ) {
        let mut window = Window::default();
        let mut missing = Vec::new();
        for id in ids.split('|').filter(|id| !id.is_empty()) {
            match self.named(id, pixel_size) {
                Some(path) => window.thumbnails.push(Thumbnail {
                    id: id.to_owned(),
                    path,
                }),
                None => missing.push(id.to_owned()),
            }
        }
        send(window.clone());
        let window = Arc::new(Mutex::new(window));
        let closed = Arc::new(closed);
        let send = Arc::new(send);
        for id in missing {
            let (lab, window) = (Arc::clone(self), Arc::clone(&window));
            let (closed, send) = (Arc::clone(&closed), Arc::clone(&send));
            pool.submit(move || {
                if closed() {
                    return;
                }
                let path = lab.thumb_path(&id, pixel_size);
                // Held while sending, so a later window never arrives before an earlier one.
                let mut window = window.lock().unwrap_or_else(PoisonError::into_inner);
                match path {
                    Ok(path) => window.thumbnails.push(Thumbnail { id, path }),
                    Err(e) => window.error = Some(e),
                }
                send(window.clone());
            });
        }
    }
}
