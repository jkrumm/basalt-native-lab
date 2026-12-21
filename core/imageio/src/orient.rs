//! EXIF Orientation: reading it out of a JPEG and materialising it into pixels.

use crate::Rgb8Image;

const EXIF_ID: &[u8] = b"Exif\0\0";
const TAG_ORIENTATION: u16 = 0x0112;

/// EXIF Orientation (IFD0 tag 0x0112) of a JPEG; 1 when absent, malformed or out of range.
pub(crate) fn read_orientation(jpeg: &[u8]) -> u16 {
    exif_payload(jpeg)
        .and_then(orientation_of)
        .filter(|v| (1..=8).contains(v))
        .unwrap_or(1)
}

/// The first APP1 "Exif" payload before the scan, without its identifier.
fn exif_payload(jpeg: &[u8]) -> Option<&[u8]> {
    if !jpeg.starts_with(&[0xFF, 0xD8]) {
        return None;
    }
    let mut i = 2;
    loop {
        // Markers may be preceded by any number of 0xFF fill bytes.
        while *jpeg.get(i)? == 0xFF && *jpeg.get(i + 1)? == 0xFF {
            i += 1;
        }
        if *jpeg.get(i)? != 0xFF {
            return None;
        }
        let marker = *jpeg.get(i + 1)?;
        i += 2;
        match marker {
            // Standalone markers carry no length.
            0x01 | 0xD0..=0xD8 => continue,
            // Start of scan or end of image: no more headers.
            0xD9 | 0xDA => return None,
            _ => {}
        }
        let len = usize::from(u16::from_be_bytes([*jpeg.get(i)?, *jpeg.get(i + 1)?]));
        let body = jpeg.get(i + 2..i.checked_add(len)?)?;
        if marker == 0xE1 && body.starts_with(EXIF_ID) {
            return Some(&body[EXIF_ID.len()..]);
        }
        i += len;
    }
}

/// The Orientation value in IFD0 of a TIFF block. Read as a SHORT whatever the declared type: the value is
/// left-justified in the four-byte field under both byte orders.
fn orientation_of(tiff: &[u8]) -> Option<u16> {
    let big = match tiff.get(..2)? {
        b"MM" => true,
        b"II" => false,
        _ => return None,
    };
    let u16_at = |at: usize| -> Option<u16> {
        let b = [*tiff.get(at)?, *tiff.get(at + 1)?];
        Some(if big {
            u16::from_be_bytes(b)
        } else {
            u16::from_le_bytes(b)
        })
    };
    let u32_at = |at: usize| -> Option<u32> {
        let b = [
            *tiff.get(at)?,
            *tiff.get(at + 1)?,
            *tiff.get(at + 2)?,
            *tiff.get(at + 3)?,
        ];
        Some(if big {
            u32::from_be_bytes(b)
        } else {
            u32::from_le_bytes(b)
        })
    };
    if u16_at(2)? != 42 {
        return None;
    }
    let ifd = usize::try_from(u32_at(4)?).ok()?;
    let count = usize::from(u16_at(ifd)?);
    (0..count).find_map(|n| {
        let entry = ifd.checked_add(2)?.checked_add(n.checked_mul(12)?)?;
        (u16_at(entry)? == TAG_ORIENTATION).then(|| u16_at(entry + 8))?
    })
}

/// Materialises `orientation` into pixels: a raster-frame image in, a display-frame image out. Every one of the
/// eight cases is a permutation of the source pixels, never a resample.
pub(crate) fn to_display(raster: Rgb8Image, orientation: u16) -> Rgb8Image {
    if !(2..=8).contains(&orientation) {
        return raster;
    }
    let (rw, rh) = (raster.width as usize, raster.height as usize);
    let (dw, dh) = if orientation >= 5 { (rh, rw) } else { (rw, rh) };
    let mut rgb = vec![0u8; dw * dh * 3];
    for dy in 0..dh {
        for dx in 0..dw {
            let (sx, sy) = match orientation {
                2 => (rw - 1 - dx, dy),
                3 => (rw - 1 - dx, rh - 1 - dy),
                4 => (dx, rh - 1 - dy),
                5 => (dy, dx),
                6 => (dy, rh - 1 - dx),
                7 => (rw - 1 - dy, rh - 1 - dx),
                _ => (rw - 1 - dy, dx),
            };
            let src = (sy * rw + sx) * 3;
            let dst = (dy * dw + dx) * 3;
            rgb[dst..dst + 3].copy_from_slice(&raster.rgb[src..src + 3]);
        }
    }
    Rgb8Image {
        width: dw as u32,
        height: dh as u32,
        rgb,
    }
}
