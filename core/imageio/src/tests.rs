#![allow(clippy::unwrap_used, clippy::expect_used)]

use super::*;
use crate::cache::{Cache, CacheError};
use std::sync::atomic::{AtomicUsize, Ordering};

type ThumbFn = fn(&[u8], u32) -> Result<Rgb8Image>;

/// Every backend this target has: the default one and the portable one (the same on non-Apple targets).
const BACKENDS: [(&str, ThumbFn); 2] = [("default", thumbnail), ("portable", portable::thumbnail)];

fn encode(img: &image::RgbImage) -> Vec<u8> {
    let mut out = Vec::new();
    image::codecs::jpeg::JpegEncoder::new_with_quality(&mut out, 95)
        .encode(
            img.as_raw(),
            img.width(),
            img.height(),
            image::ExtendedColorType::Rgb8,
        )
        .expect("encode fixture");
    out
}

/// A `w`x`h` JPEG: left half red, right half blue, top rows a green bar: asymmetric on both axes so any flip or
/// rotation shows.
fn fixture(w: u32, h: u32) -> Vec<u8> {
    let mut img = image::RgbImage::new(w, h);
    for (x, y, px) in img.enumerate_pixels_mut() {
        *px = if y < h / 4 {
            image::Rgb(GREEN)
        } else if x < w / 2 {
            image::Rgb(RED)
        } else {
            image::Rgb(BLUE)
        };
    }
    encode(&img)
}

/// A smooth, photo-like fixture: gradients with a little texture, so two resamplers agree up to rounding.
fn smooth_fixture(w: u32, h: u32) -> Vec<u8> {
    let mut img = image::RgbImage::new(w, h);
    for (x, y, px) in img.enumerate_pixels_mut() {
        let texture = ((x / 7 + y / 5) % 9) as u8 * 3;
        *px = image::Rgb([
            (x * 255 / w) as u8,
            (y * 255 / h) as u8,
            ((x + y) * 255 / (w + h)) as u8 / 2 + texture,
        ]);
    }
    encode(&img)
}

/// `jpeg` with a minimal EXIF APP1 (IFD0: Orientation only) inserted after SOI.
fn with_orientation(jpeg: &[u8], orientation: u16) -> Vec<u8> {
    let mut tiff = Vec::new();
    tiff.extend_from_slice(b"II");
    tiff.extend_from_slice(&42u16.to_le_bytes());
    tiff.extend_from_slice(&8u32.to_le_bytes());
    tiff.extend_from_slice(&1u16.to_le_bytes());
    tiff.extend_from_slice(&0x0112u16.to_le_bytes());
    tiff.extend_from_slice(&3u16.to_le_bytes());
    tiff.extend_from_slice(&1u32.to_le_bytes());
    tiff.extend_from_slice(&orientation.to_le_bytes());
    tiff.extend_from_slice(&[0, 0]);
    tiff.extend_from_slice(&0u32.to_le_bytes());
    let mut payload = b"Exif\0\0".to_vec();
    payload.extend_from_slice(&tiff);

    let seg_len = u16::try_from(payload.len() + 2).unwrap();
    let mut out = jpeg[..2].to_vec();
    out.extend_from_slice(&[0xFF, 0xE1]);
    out.extend_from_slice(&seg_len.to_be_bytes());
    out.extend_from_slice(&payload);
    out.extend_from_slice(&jpeg[2..]);
    out
}

fn px(img: &Rgb8Image, x: u32, y: u32) -> [u8; 3] {
    let i = ((y * img.width + x) * 3) as usize;
    [img.rgb[i], img.rgb[i + 1], img.rgb[i + 2]]
}

fn near(a: [u8; 3], b: [u8; 3]) -> bool {
    a.iter().zip(b).all(|(a, b)| a.abs_diff(b) <= 24)
}

const RED: [u8; 3] = [220, 20, 20];
const BLUE: [u8; 3] = [20, 20, 220];
const GREEN: [u8; 3] = [0, 200, 0];

// -------------------------------------------------------------------------------------------------
// Thumbnails, per backend.
// -------------------------------------------------------------------------------------------------

#[test]
fn decode_returns_the_raster_packed_rgb8_top_row_first() {
    for decode in [decode, portable::decode] {
        let img = decode(&fixture(64, 40)).expect("decode");
        assert_eq!((img.width, img.height), (64, 40));
        assert_eq!(img.rgb.len(), 64 * 40 * 3);
        assert!(near(px(&img, 32, 2), GREEN), "{:?}", px(&img, 32, 2));
        assert!(near(px(&img, 8, 30), RED), "{:?}", px(&img, 8, 30));
        assert!(near(px(&img, 56, 30), BLUE), "{:?}", px(&img, 56, 30));
    }
}

#[test]
fn decode_ignores_exif_orientation() {
    for decode in [decode, portable::decode] {
        let img = decode(&with_orientation(&fixture(64, 40), 6)).expect("decode");
        assert_eq!((img.width, img.height), (64, 40));
        assert!(near(px(&img, 8, 30), RED));
    }
}

#[test]
fn thumbnail_scales_the_long_edge_and_keeps_aspect() {
    for (name, thumb) in BACKENDS {
        let img = thumb(&fixture(400, 200), 100).expect("thumbnail");
        assert_eq!((img.width, img.height), (100, 50), "{name}");
        assert_eq!(img.rgb.len(), 100 * 50 * 3, "{name}");
        assert!(near(px(&img, 10, 40), RED), "{name}");
        assert!(near(px(&img, 90, 40), BLUE), "{name}");
    }
}

#[test]
fn thumbnail_never_upscales() {
    for (name, thumb) in BACKENDS {
        let img = thumb(&fixture(100, 60), 2048).expect("thumbnail");
        assert_eq!((img.width, img.height), (100, 60), "{name}");
    }
}

#[test]
fn thumbnail_applies_exif_orientation() {
    // Orientation 6 (rotate 90 CW for display): the raster's top (green) ends up on the right, its left (red) on top.
    for (name, thumb) in BACKENDS {
        let img = thumb(&with_orientation(&fixture(64, 40), 6), 320).expect("thumbnail");
        assert_eq!((img.width, img.height), (40, 64), "{name}");
        assert!(
            near(px(&img, 38, 32), GREEN),
            "{name} {:?}",
            px(&img, 38, 32)
        );
        assert!(near(px(&img, 10, 8), RED), "{name} {:?}", px(&img, 10, 8));
        assert!(
            near(px(&img, 10, 56), BLUE),
            "{name} {:?}",
            px(&img, 10, 56)
        );
    }
}

#[test]
fn every_orientation_gives_the_exif_display_frame() {
    // Where the raster's top-left corner (green) appears on screen, per orientation: 1 top-left, 2 top-right,
    // 3 bottom-right, 4 bottom-left, 5 left-top, 6 right-top, 7 right-bottom, 8 left-bottom.
    let jpeg = fixture(64, 40);
    for (o, corner) in [
        (1u16, (0, 0)),
        (2, (1, 0)),
        (3, (1, 1)),
        (4, (0, 1)),
        (5, (0, 0)),
        (6, (1, 0)),
        (7, (1, 1)),
        (8, (0, 1)),
    ] {
        let img = portable::thumbnail(&with_orientation(&jpeg, o), 320).expect("thumbnail");
        let (w, h) = if o >= 5 { (40, 64) } else { (64, 40) };
        assert_eq!((img.width, img.height), (w, h), "orientation {o}");
        let x = if corner.0 == 0 { 2 } else { w - 3 };
        let y = if corner.1 == 0 { 2 } else { h - 3 };
        assert!(
            near(px(&img, x, y), GREEN),
            "orientation {o}: {:?}",
            px(&img, x, y)
        );
    }
}

#[test]
fn thumbnail_rgba_is_the_rgb_thumbnail_with_opaque_alpha() {
    let jpeg = smooth_fixture(400, 300);
    let rgb = thumbnail(&jpeg, 100).expect("rgb");
    let rgba = thumbnail_rgba(&jpeg, 100).expect("rgba");
    assert_eq!((rgba.width, rgba.height), (rgb.width, rgb.height));
    assert_eq!(rgba.rgba.len(), rgb.rgb.len() / 3 * 4);
    for (a, c) in rgba
        .rgba
        .as_chunks::<4>()
        .0
        .iter()
        .zip(rgb.rgb.as_chunks::<3>().0)
    {
        assert_eq!(&a[..3], c);
        assert_eq!(a[3], 255);
    }
}

#[test]
fn the_backends_agree_on_a_1600x1200_fixture() {
    let jpeg = smooth_fixture(1600, 1200);
    for edge in [320, 640] {
        let a = thumbnail(&jpeg, edge).expect("default");
        let b = portable::thumbnail(&jpeg, edge).expect("portable");
        assert_eq!((a.width, a.height), (b.width, b.height), "edge {edge}");
        let mut sum = [0u64; 3];
        for (pa, pb) in a
            .rgb
            .as_chunks::<3>()
            .0
            .iter()
            .zip(b.rgb.as_chunks::<3>().0)
        {
            for c in 0..3 {
                sum[c] += u64::from(pa[c].abs_diff(pb[c]));
            }
        }
        let pixels = u64::from(a.width) * u64::from(a.height);
        for (c, s) in sum.iter().enumerate() {
            let mean = *s as f64 / pixels as f64;
            assert!(
                mean <= 8.0,
                "edge {edge} channel {c}: mean abs diff {mean:.2} (backend {BACKEND})"
            );
        }
    }
}

// -------------------------------------------------------------------------------------------------
// Malformed input: an `Err`, never a crash.
// -------------------------------------------------------------------------------------------------

#[test]
fn empty_input_is_an_error() {
    assert!(decode(&[]).is_err());
    for (_, thumb) in BACKENDS {
        assert!(thumb(&[], 320).is_err());
    }
}

#[test]
fn garbage_is_an_error() {
    let garbage: Vec<u8> = (0..4096u32)
        .map(|i| (i.wrapping_mul(2_654_435_761) >> 24) as u8)
        .collect();
    assert!(decode(&garbage).is_err());
    assert!(decode(b"not an image").is_err());
    for (_, thumb) in BACKENDS {
        assert!(thumb(&garbage, 320).is_err());
    }
}

#[test]
fn a_bare_jpeg_header_is_an_error() {
    let jpeg = fixture(64, 40);
    for cut in [2, 4, 20] {
        assert!(decode(&jpeg[..cut]).is_err(), "cut at {cut}");
        for (name, thumb) in BACKENDS {
            assert!(thumb(&jpeg[..cut], 320).is_err(), "{name} cut at {cut}");
        }
    }
}

/// A JPEG cut off mid-scan decodes, grey below the cut, on both backends (ImageIO treats the data as final;
/// `zune-jpeg` is equally lenient). For a thumbnail a partly grey picture is more useful than none, so this pins
/// parity, not an error.
#[test]
fn a_truncated_jpeg_decodes_at_full_size_on_both_backends() {
    let jpeg = fixture(640, 400);
    let half = &jpeg[..jpeg.len() / 2];
    for (name, thumb) in BACKENDS {
        let img = thumb(half, 320).expect("thumbnail");
        assert_eq!((img.width, img.height), (320, 200), "{name}");
    }
}

#[test]
fn zero_max_edge_is_an_error() {
    for (_, thumb) in BACKENDS {
        assert!(matches!(thumb(&fixture(8, 8), 0), Err(Error::ZeroMaxEdge)));
    }
}

#[test]
fn a_malformed_exif_block_means_upright() {
    let jpeg = fixture(64, 40);
    let mut bad = with_orientation(&jpeg, 6);
    // Point IFD0 far outside the block.
    bad[2 + 4 + 6 + 4..2 + 4 + 6 + 8].copy_from_slice(&0xFFFF_0000u32.to_le_bytes());
    let img = portable::thumbnail(&bad, 320).expect("thumbnail");
    assert_eq!((img.width, img.height), (64, 40));
    let out_of_range = portable::thumbnail(&with_orientation(&jpeg, 9), 320).expect("thumbnail");
    assert_eq!((out_of_range.width, out_of_range.height), (64, 40));
}

// -------------------------------------------------------------------------------------------------
// Threads and leaks.
// -------------------------------------------------------------------------------------------------

#[test]
fn concurrent_calls_from_many_threads_agree() {
    let jpeg = fixture(800, 600);
    let reference = thumbnail(&jpeg, 200).expect("reference");
    std::thread::scope(|s| {
        for _ in 0..8 {
            s.spawn(|| {
                for _ in 0..10 {
                    assert_eq!(thumbnail(&jpeg, 200).expect("thumbnail"), reference);
                }
            });
        }
    });
}

/// Resident set size of this process in KiB, via `ps` (no `unsafe` needed for a test).
fn rss_kib() -> u64 {
    let out = std::process::Command::new("ps")
        .args(["-o", "rss=", "-p", &std::process::id().to_string()])
        .output()
        .expect("run ps");
    String::from_utf8(out.stdout)
        .expect("ps output is ASCII")
        .trim()
        .parse()
        .expect("ps rss is a number")
}

#[test]
fn a_thousand_thumbnails_do_not_grow_the_process() {
    // Runs on a test-harness thread, which, like a rayon worker, has no autorelease pool of its own. Per call this
    // allocates a ~1 MB source copy, the decoded image and the bitmap; a leak of any of them over 1000 calls is
    // hundreds of MB.
    let jpeg = fixture(1600, 1200);
    for _ in 0..50 {
        thumbnail(&jpeg, 320).expect("warm-up");
        thumbnail_rgba(&jpeg, 320).expect("warm-up");
        decode(&jpeg).expect("warm-up");
    }
    let before = rss_kib();
    for _ in 0..500 {
        let img = thumbnail(&jpeg, 320).expect("thumbnail");
        assert_eq!(img.width, 320);
    }
    for _ in 0..500 {
        let img = thumbnail_rgba(&jpeg, 320).expect("thumbnail_rgba");
        assert_eq!((img.width, img.rgba.len()), (320, 320 * 240 * 4));
    }
    for _ in 0..100 {
        let img = decode(&jpeg).expect("decode");
        assert_eq!(img.width, 1600);
    }
    let after = rss_kib();
    let grown_mib = after.saturating_sub(before) / 1024;
    assert!(
        grown_mib < 32,
        "RSS grew {grown_mib} MiB over 1000 thumbnails + 100 decodes ({before} -> {after} KiB)"
    );
}

// -------------------------------------------------------------------------------------------------
// The cache.
// -------------------------------------------------------------------------------------------------

fn loads(jpeg: &[u8], count: &AtomicUsize) -> impl FnOnce() -> std::io::Result<Vec<u8>> {
    let jpeg = jpeg.to_vec();
    move || {
        count.fetch_add(1, Ordering::SeqCst);
        Ok(jpeg)
    }
}

#[test]
fn a_second_thumb_path_returns_the_same_path_and_loads_once() {
    let dir = tempfile::tempdir().unwrap();
    let cache = Cache::open(dir.path(), 1 << 30).unwrap();
    let jpeg = smooth_fixture(1600, 1200);
    let count = AtomicUsize::new(0);

    let first = cache
        .thumb_path("abcdef0123", 320, loads(&jpeg, &count))
        .unwrap();
    let second = cache
        .thumb_path("abcdef0123", 320, loads(&jpeg, &count))
        .unwrap();
    assert_eq!(first, second);
    assert_eq!(count.load(Ordering::SeqCst), 1);
    assert_eq!(first, dir.path().join("ab").join("abcdef0123-320.jpg"));

    let cached = std::fs::read(&first).unwrap();
    let img = image::load_from_memory_with_format(&cached, image::ImageFormat::Jpeg).unwrap();
    assert_eq!((img.width(), img.height()), (320, 240));
    assert_eq!(cache.used_bytes(), cached.len() as u64);

    // Another edge is another file and loads again.
    let other = cache
        .thumb_path("abcdef0123", 160, loads(&jpeg, &count))
        .unwrap();
    assert_ne!(other, first);
    assert_eq!(count.load(Ordering::SeqCst), 2);
}

#[test]
fn a_hit_reads_no_source_even_after_reopening() {
    let dir = tempfile::tempdir().unwrap();
    let jpeg = fixture(400, 300);
    let path = {
        let cache = Cache::open(dir.path(), 1 << 30).unwrap();
        cache
            .thumb_path("00ff00ff", 100, || Ok(jpeg.clone()))
            .unwrap()
    };
    let cache = Cache::open(dir.path(), 1 << 30).unwrap();
    assert!(cache.used_bytes() > 0);
    let again = cache
        .thumb_path("00ff00ff", 100, || panic!("a hit must not load the source"))
        .unwrap();
    assert_eq!(path, again);
}

#[test]
fn concurrent_callers_of_one_key_decode_once() {
    let dir = tempfile::tempdir().unwrap();
    let cache = Cache::open(dir.path(), 1 << 30).unwrap();
    let jpeg = smooth_fixture(1600, 1200);
    let count = AtomicUsize::new(0);
    let paths: Vec<_> = std::thread::scope(|s| {
        let handles: Vec<_> = (0..8)
            .map(|_| {
                s.spawn(|| {
                    cache
                        .thumb_path("deadbeef", 320, loads(&jpeg, &count))
                        .unwrap()
                })
            })
            .collect();
        handles.into_iter().map(|h| h.join().unwrap()).collect()
    });
    assert!(paths.windows(2).all(|w| w[0] == w[1]));
    assert_eq!(count.load(Ordering::SeqCst), 1);
}

#[test]
fn the_oldest_files_are_evicted_above_the_cap() {
    let dir = tempfile::tempdir().unwrap();
    let jpeg = smooth_fixture(800, 600);
    // Size of one thumbnail, measured in a scratch cache.
    let probe = tempfile::tempdir().unwrap();
    let one = std::fs::metadata(
        Cache::open(probe.path(), 1 << 30)
            .unwrap()
            .thumb_path("aa11", 200, || Ok(jpeg.clone()))
            .unwrap(),
    )
    .unwrap()
    .len();

    // Room for two files, not three.
    let cache = Cache::open(dir.path(), one * 2 + one / 2).unwrap();
    let mut paths = Vec::new();
    for key in ["aa11", "bb22", "cc33"] {
        paths.push(cache.thumb_path(key, 200, || Ok(jpeg.clone())).unwrap());
        // Distinct modification times, whatever the filesystem's timestamp resolution.
        std::thread::sleep(std::time::Duration::from_millis(20));
    }
    assert!(!paths[0].exists(), "the oldest is evicted");
    assert!(paths[1].exists() && paths[2].exists());
    assert!(cache.used_bytes() <= one * 2 + one / 2);
}

#[test]
fn eviction_frees_a_batch_so_a_full_cache_is_not_rescanned_on_every_miss() {
    let dir = tempfile::tempdir().unwrap();
    let jpeg = smooth_fixture(800, 600);
    let probe = tempfile::tempdir().unwrap();
    let one = std::fs::metadata(
        Cache::open(probe.path(), 1 << 30)
            .unwrap()
            .thumb_path("aa11", 200, || Ok(jpeg.clone()))
            .unwrap(),
    )
    .unwrap()
    .len();

    // Room for ten files; the eleventh triggers a sweep that leaves at most nine (90 %), so the twelfth does not.
    let cache = Cache::open(dir.path(), one * 10 + one / 2).unwrap();
    for n in 0..11 {
        cache
            .thumb_path(&format!("k{n:02}"), 200, || Ok(jpeg.clone()))
            .unwrap();
        std::thread::sleep(std::time::Duration::from_millis(20));
    }
    assert!(
        cache.used_bytes() <= one * 9,
        "{} > {}",
        cache.used_bytes(),
        one * 9
    );
}

#[test]
fn the_file_just_written_survives_a_cap_smaller_than_itself() {
    let dir = tempfile::tempdir().unwrap();
    let cache = Cache::open(dir.path(), 1).unwrap();
    let path = cache
        .thumb_path("aa11", 100, || Ok(fixture(400, 300)))
        .unwrap();
    assert!(path.exists());
}

#[test]
fn wipe_removes_every_thumbnail() {
    let dir = tempfile::tempdir().unwrap();
    let cache = Cache::open(dir.path(), 1 << 30).unwrap();
    let path = cache
        .thumb_path("aa11", 100, || Ok(fixture(400, 300)))
        .unwrap();
    cache.wipe().unwrap();
    assert!(!path.exists());
    assert_eq!(cache.used_bytes(), 0);
    let count = AtomicUsize::new(0);
    cache
        .thumb_path("aa11", 100, loads(&fixture(400, 300), &count))
        .unwrap();
    assert_eq!(count.load(Ordering::SeqCst), 1);
}

#[test]
fn leftover_temp_files_are_removed_on_open() {
    let dir = tempfile::tempdir().unwrap();
    std::fs::create_dir_all(dir.path().join("aa")).unwrap();
    let stale = dir.path().join("aa").join(".aa11-100.1.0.tmp");
    std::fs::write(&stale, b"half").unwrap();
    let cache = Cache::open(dir.path(), 1 << 30).unwrap();
    assert!(!stale.exists());
    assert_eq!(cache.used_bytes(), 0);
}

#[test]
fn bad_keys_and_failing_loads_are_errors_and_leave_nothing_behind() {
    let dir = tempfile::tempdir().unwrap();
    let cache = Cache::open(dir.path(), 1 << 30).unwrap();
    for key in ["", "a", "../etc/passwd", "ab/cd", "ab cd"] {
        assert!(matches!(
            cache.thumb_path(key, 100, || panic!("must not load")),
            Err(CacheError::BadKey(_))
        ));
    }
    assert!(matches!(
        cache.thumb_path("aa11", 0, || panic!("must not load")),
        Err(CacheError::ZeroEdge)
    ));
    assert!(matches!(
        cache.thumb_path("aa11", 100, || Err(std::io::Error::other("gone"))),
        Err(CacheError::Load(_))
    ));
    assert!(matches!(
        cache.thumb_path("aa11", 100, || Ok(b"not an image".to_vec())),
        Err(CacheError::Image(_))
    ));
    assert!(!dir.path().join("aa").join("aa11-100.jpg").exists());
    assert_eq!(cache.used_bytes(), 0);
}
