//! The portable backend, compiled on every OS: `zune-jpeg` decodes, `image`'s triangle filter resizes, EXIF Orientation
//! is materialised afterwards. JPEG only. It is the backend off Apple platforms and the baseline the ImageIO backend is
//! tested against.

use crate::orient::{read_orientation, to_display};
use crate::{Error, Result, Rgb8Image, Rgba8Image};
use zune_core::bytestream::ZCursor;
use zune_core::colorspace::ColorSpace;
use zune_core::options::DecoderOptions;
use zune_jpeg::JpegDecoder;

/// Decodes `bytes` at full size, in raster frame (EXIF Orientation not applied).
pub fn decode(bytes: &[u8]) -> Result<Rgb8Image> {
    if !bytes.starts_with(&[0xFF, 0xD8]) {
        return Err(Error::NotAnImage);
    }
    let options = DecoderOptions::default().jpeg_set_out_colorspace(ColorSpace::RGB);
    let mut decoder = JpegDecoder::new_with_options(ZCursor::new(bytes), options);
    decoder
        .decode_headers()
        .map_err(|e| Error::Decode(e.to_string()))?;
    let (w, h) = decoder
        .dimensions()
        .ok_or_else(|| Error::Decode("no dimensions after the headers".into()))?;
    let size = decoder
        .output_buffer_size()
        .ok_or_else(|| Error::Decode("no output size after the headers".into()))?;
    let (Ok(width), Ok(height)) = (u32::try_from(w), u32::try_from(h)) else {
        return Err(Error::Readback("dimensions do not fit in u32"));
    };
    if width == 0 || height == 0 {
        return Err(Error::Readback("zero-sized image"));
    }
    let mut rgb = vec![0u8; size];
    decoder
        .decode_into(&mut rgb)
        .map_err(|e| Error::Decode(e.to_string()))?;
    if rgb.len() != w * h * 3 {
        return Err(Error::Readback(
            "decoded buffer does not match the dimensions",
        ));
    }
    Ok(Rgb8Image { width, height, rgb })
}

/// [`crate::thumbnail`] on the portable backend.
pub fn thumbnail(bytes: &[u8], max_edge: u32) -> Result<Rgb8Image> {
    if max_edge == 0 {
        return Err(Error::ZeroMaxEdge);
    }
    let orientation = read_orientation(bytes);
    let raster = decode(bytes)?;
    // Resize in raster frame, where the buffer is smallest after the resize, then reorient the small result.
    Ok(to_display(resize_long_edge(raster, max_edge)?, orientation))
}

/// [`crate::thumbnail_rgba`] on the portable backend.
pub fn thumbnail_rgba(bytes: &[u8], max_edge: u32) -> Result<Rgba8Image> {
    thumbnail(bytes, max_edge).map(|img| img.to_rgba())
}

/// Scales so the longer edge is `long_edge`, keeping aspect, never upscaling.
fn resize_long_edge(img: Rgb8Image, long_edge: u32) -> Result<Rgb8Image> {
    let Rgb8Image { width, height, rgb } = img;
    let longest = width.max(height);
    if longest <= long_edge {
        return Ok(Rgb8Image { width, height, rgb });
    }
    let scale = f64::from(long_edge) / f64::from(longest);
    let new_w = ((f64::from(width) * scale).round() as u32).max(1);
    let new_h = ((f64::from(height) * scale).round() as u32).max(1);
    let buf = image::RgbImage::from_raw(width, height, rgb).ok_or(Error::Readback(
        "decoded buffer does not match the dimensions",
    ))?;
    let resized =
        image::imageops::resize(&buf, new_w, new_h, image::imageops::FilterType::Triangle);
    Ok(Rgb8Image {
        width: new_w,
        height: new_h,
        rgb: resized.into_raw(),
    })
}
