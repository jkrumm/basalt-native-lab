//! Provenance: copied from an earlier private project of the owner (its ImageIO module, commit 81fe83e9, 2026-12) and extended here.
//!
//! `imageio`: display-size JPEG thumbnails behind a safe API.
//!
//! - [`thumbnail`] and [`thumbnail_rgba`]: the longer edge at most `max_edge`, never upscaled, EXIF Orientation
//!   applied, so the result is in *display* frame. sRGB; the RGBA form has alpha 255.
//! - [`decode`]: the full raster, in *raster* frame (Orientation not applied).
//! - [`cache::Cache`]: thumbnails on disk, content-addressed, handed out as file paths.
//!
//! The default backend is ImageIO (`CGImageSourceCreateThumbnailAtIndex`) on macOS and iOS: the JPEG decoder skips the
//! DCT work it does not need and the result is colour-managed to sRGB. [`portable`] (`zune-jpeg` plus a triangle
//! resize) is compiled on every OS: it is the backend elsewhere and the baseline the ImageIO backend is tested against.
//!
//! `unsafe` is allowed only in the private `ffi` module, which exists only on macOS and iOS. Everything exported is
//! safe to call from any thread with any bytes.

pub mod cache;
mod orient;
pub mod portable;

#[cfg(any(target_os = "macos", target_os = "ios"))]
mod ffi;

#[cfg(test)]
mod tests;

use std::fmt;

/// The backend [`thumbnail`] and [`decode`] use on this target: `"imageio"` or `"portable"`.
pub const BACKEND: &str = if cfg!(any(target_os = "macos", target_os = "ios")) {
    "imageio"
} else {
    "portable"
};

/// An owned RGB8 raster: row-major, tightly packed, `width * height * 3` bytes, sRGB.
#[derive(Clone, PartialEq, Eq)]
pub struct Rgb8Image {
    /// Width in pixels.
    pub width: u32,
    /// Height in pixels.
    pub height: u32,
    /// Row-major RGB8 pixels, no row padding.
    pub rgb: Vec<u8>,
}

impl Rgb8Image {
    /// The same pixels with an opaque alpha channel.
    pub fn to_rgba(&self) -> Rgba8Image {
        let mut rgba = Vec::with_capacity(self.rgb.len() / 3 * 4);
        for px in self.rgb.as_chunks::<3>().0 {
            rgba.extend_from_slice(px);
            rgba.push(255);
        }
        Rgba8Image {
            width: self.width,
            height: self.height,
            rgba,
        }
    }
}

impl fmt::Debug for Rgb8Image {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("Rgb8Image")
            .field("width", &self.width)
            .field("height", &self.height)
            .field("rgb_len", &self.rgb.len())
            .finish()
    }
}

/// An owned RGBA8 raster: row-major, tightly packed, `width * height * 4` bytes, sRGB, alpha always 255.
#[derive(Clone, PartialEq, Eq)]
pub struct Rgba8Image {
    /// Width in pixels.
    pub width: u32,
    /// Height in pixels.
    pub height: u32,
    /// Row-major RGBA8 pixels, no row padding.
    pub rgba: Vec<u8>,
}

impl fmt::Debug for Rgba8Image {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("Rgba8Image")
            .field("width", &self.width)
            .field("height", &self.height)
            .field("rgba_len", &self.rgba.len())
            .finish()
    }
}

/// Why no pixels could be produced.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    /// The bytes are not an image the backend can read.
    #[error("not an image the backend can read")]
    NotAnImage,
    /// The container is recognised but its image data is incomplete.
    #[error("the image data is incomplete")]
    Incomplete,
    /// The image is recognised but could not be decoded.
    #[error("could not decode the image: {0}")]
    Decode(String),
    /// Reading the decoded image back as RGB8 failed.
    #[error("could not read the decoded image back as RGB8: {0}")]
    Readback(&'static str),
    /// `max_edge` was zero.
    #[error("max_edge must be at least 1")]
    ZeroMaxEdge,
}

/// `Result` with [`Error`] as the default error type.
pub type Result<T, E = Error> = std::result::Result<T, E>;

/// Decodes `bytes` scaled so the longer edge is at most `max_edge` (never upscaled), with EXIF Orientation applied:
/// the display frame.
pub fn thumbnail(bytes: &[u8], max_edge: u32) -> Result<Rgb8Image> {
    if max_edge == 0 {
        return Err(Error::ZeroMaxEdge);
    }
    #[cfg(any(target_os = "macos", target_os = "ios"))]
    {
        ffi::thumbnail(bytes, max_edge)
    }
    #[cfg(not(any(target_os = "macos", target_os = "ios")))]
    {
        portable::thumbnail(bytes, max_edge)
    }
}

/// [`thumbnail`] as RGBA8 with alpha 255.
pub fn thumbnail_rgba(bytes: &[u8], max_edge: u32) -> Result<Rgba8Image> {
    thumbnail(bytes, max_edge).map(|img| img.to_rgba())
}

/// Decodes `bytes` at full size, in raster frame (EXIF Orientation not applied).
pub fn decode(bytes: &[u8]) -> Result<Rgb8Image> {
    #[cfg(any(target_os = "macos", target_os = "ios"))]
    {
        ffi::decode(bytes)
    }
    #[cfg(not(any(target_os = "macos", target_os = "ios")))]
    {
        portable::decode(bytes)
    }
}
