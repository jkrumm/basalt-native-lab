//! The FFI: the only module in the crate allowed to write `unsafe`; it exists on macOS and iOS only.
//!
//! Every CoreFoundation / CoreGraphics object here is held as a `CFRetained`, so it is
//! released exactly once when it goes out of scope — including on every early `?`
//! return. Nothing created here outlives the call: the source bytes are *copied* into
//! the `CFData` (so ImageIO never holds a pointer into caller memory), and the pixels
//! are copied out of the bitmap context's own buffer while the context is still alive.
//!
//! ImageIO is Objective-C inside and may autorelease temporaries. The callers of this
//! crate are rayon workers and tokio blocking threads, which never drain an autorelease
//! pool, so each operation runs inside its own [`autoreleasepool`] — anything
//! autoreleased would otherwise live as long as the thread. Measured on macOS 26 these
//! calls autorelease nothing that shows in RSS (the leak test in `tests.rs` passes with
//! the pool removed, and fails at +93 MiB if the source is leaked instead); the pool is
//! insurance against an OS update changing that, at the cost of one push/pop per call.

#![allow(unsafe_code)]

use crate::{Error, Result, Rgb8Image};
use objc2::rc::autoreleasepool;
use objc2_core_foundation::{
    CFBoolean, CFData, CFDictionary, CFNumber, CFRetained, CFString, CFType, CGPoint, CGRect,
    CGSize,
};
use objc2_core_graphics::{
    CGBitmapContextCreate, CGBitmapContextGetBytesPerRow, CGBitmapContextGetData,
    CGBitmapContextGetHeight, CGBitmapContextGetWidth, CGBlendMode, CGColorSpace, CGContext,
    CGImage, CGImageAlphaInfo, kCGColorSpaceSRGB,
};
use objc2_image_io::{
    CGImageSource, CGImageSourceStatus, kCGImageSourceCreateThumbnailFromImageAlways,
    kCGImageSourceCreateThumbnailWithTransform, kCGImageSourceThumbnailMaxPixelSize,
};

/// See [`crate::thumbnail`]. `max_edge` is already known to be non-zero.
pub(crate) fn thumbnail(bytes: &[u8], max_edge: u32) -> Result<Rgb8Image> {
    autoreleasepool(|_| {
        let source = open(bytes)?;

        // SAFETY: these are immutable `CFStringRef` constants exported by ImageIO.framework
        // (which the objc2-image-io bindings link), initialised by the loader before
        // `main` and never written; reading them is a plain load of a valid `&CFString`.
        let always = unsafe { kCGImageSourceCreateThumbnailFromImageAlways };
        // SAFETY: as above.
        let transform = unsafe { kCGImageSourceCreateThumbnailWithTransform };
        // SAFETY: as above.
        let max_size = unsafe { kCGImageSourceThumbnailMaxPixelSize };

        let yes: &CFType = CFBoolean::new(true).as_ref();
        let max_px = CFNumber::new_i64(i64::from(max_edge));
        let options = CFDictionary::<CFString, CFType>::from_slices(
            &[always, transform, max_size],
            &[yes, yes, max_px.as_ref()],
        );

        // SAFETY: the binding's contract is that `options`' generics are the types ImageIO
        // expects: its thumbnail keys are `CFString`s and their values `CFBoolean` /
        // `CFNumber`, which is what the dictionary holds (typed `CFString -> CFType`).
        // Index 0 exists: `open` checked the source has at least one complete image.
        let image = unsafe { source.thumbnail_at_index(0, Some(options.as_ref())) }
            .ok_or_else(decode_failed)?;
        read_back(&image)
    })
}

/// See [`crate::decode`].
pub(crate) fn decode(bytes: &[u8]) -> Result<Rgb8Image> {
    autoreleasepool(|_| {
        let source = open(bytes)?;
        // SAFETY: no options dictionary is passed, so there are no generics to get wrong;
        // index 0 exists (checked by `open`).
        let image = unsafe { source.image_at_index(0, None) }.ok_or_else(decode_failed)?;
        read_back(&image)
    })
}

fn decode_failed() -> Error {
    Error::Decode("ImageIO could not decode the image".into())
}

/// An image source over a private copy of `bytes`, with a complete first image.
fn open(bytes: &[u8]) -> Result<CFRetained<CGImageSource>> {
    let data = CFData::from_bytes(bytes);
    // SAFETY: `data` is a valid, retained `CFData` that the source retains for itself
    // (ImageIO takes its own reference); no options dictionary, so no generics.
    let source = unsafe { CGImageSource::with_data(&data, None) }.ok_or(Error::NotAnImage)?;
    // SAFETY: `source` is a valid, retained `CGImageSource`.
    let count = unsafe { source.count() };
    if count == 0 {
        return Err(Error::NotAnImage);
    }
    // SAFETY: `source` is valid and index 0 < `count`.
    let status = unsafe { source.status_at_index(0) };
    match status {
        CGImageSourceStatus::StatusComplete => Ok(source),
        CGImageSourceStatus::StatusIncomplete | CGImageSourceStatus::StatusUnexpectedEOF => {
            Err(Error::Incomplete)
        }
        _ => Err(Error::NotAnImage),
    }
}

/// Draws `image` 1:1 into an sRGB RGBX8 bitmap context and copies it out as packed RGB8.
fn read_back(image: &CGImage) -> Result<Rgb8Image> {
    let w = CGImage::width(Some(image));
    let h = CGImage::height(Some(image));
    let (Ok(width), Ok(height)) = (u32::try_from(w), u32::try_from(h)) else {
        return Err(Error::Readback("dimensions do not fit in u32"));
    };
    if w == 0 || h == 0 {
        return Err(Error::Readback("zero-sized image"));
    }
    let rgb_len = w
        .checked_mul(h)
        .and_then(|px| px.checked_mul(3))
        .ok_or(Error::Readback("dimensions overflow"))?;

    // SAFETY: an immutable `CFStringRef` constant exported by CoreGraphics, as above.
    let srgb_name = unsafe { kCGColorSpaceSRGB };
    let srgb =
        CGColorSpace::with_name(Some(srgb_name)).ok_or(Error::Readback("no sRGB colour space"))?;

    // 8 bits per component, four components (R, G, B, unused) in that byte order —
    // `NoneSkipLast` with the default (big-endian) byte order. `data` null and
    // `bytes_per_row` 0 let CoreGraphics allocate and own the buffer and choose the
    // stride; both are read back below rather than assumed.
    // SAFETY: `data` is null, which the binding documents as allowed (CoreGraphics then
    // allocates a buffer that lives exactly as long as the context). `srgb` is a valid
    // RGB colour space, and 8 bpc + `NoneSkipLast` is one of CoreGraphics' documented
    // supported bitmap formats for an RGB space.
    let ctx = unsafe {
        CGBitmapContextCreate(
            std::ptr::null_mut(),
            w,
            h,
            8,
            0,
            Some(&srgb),
            CGImageAlphaInfo::NoneSkipLast.0,
        )
    }
    .ok_or(Error::Readback("could not create the bitmap context"))?;

    CGContext::set_blend_mode(Some(&ctx), CGBlendMode::Copy);
    let rect = CGRect::new(CGPoint::new(0.0, 0.0), CGSize::new(w as f64, h as f64));
    CGContext::draw_image(Some(&ctx), rect, Some(image));

    let stride = CGBitmapContextGetBytesPerRow(Some(&ctx));
    let data = CGBitmapContextGetData(Some(&ctx)).cast::<u8>().cast_const();
    if data.is_null()
        || CGBitmapContextGetWidth(Some(&ctx)) != w
        || CGBitmapContextGetHeight(Some(&ctx)) != h
        || stride < w * 4
    {
        return Err(Error::Readback("unexpected bitmap context layout"));
    }
    let len = stride
        .checked_mul(h)
        .ok_or(Error::Readback("dimensions overflow"))?;
    // SAFETY: `data` is the non-null buffer CoreGraphics allocated for `ctx`, which is
    // `stride * h` bytes (its documented size for a context it allocates: bytes-per-row
    // times height, both read back from the context itself, and checked above to cover
    // `w` RGBX pixels per row). `ctx` is alive and not drawn into again until after the
    // slice's last use (the copy below), so the bytes are initialised and not mutated
    // while borrowed. `len` fits in `isize`: CoreGraphics could allocate it.
    let rgbx = unsafe { std::slice::from_raw_parts(data, len) };

    let mut rgb = Vec::with_capacity(rgb_len);
    for row in rgbx.chunks_exact(stride) {
        for px in row[..w * 4].as_chunks::<4>().0 {
            rgb.extend_from_slice(&px[..3]);
        }
    }
    drop(ctx);

    Ok(Rgb8Image { width, height, rgb })
}
