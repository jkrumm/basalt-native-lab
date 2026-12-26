//! What the probe app cannot do in TSX: the keychain and Quick Look bindings, the fixtures and the proof file.

use std::{io::Write, sync::mpsc, time::Duration};

use base64::Engine as _;
use nsh_core::prelude::*;
use security_framework::passwords::{delete_generic_password, get_generic_password, set_generic_password};

const PDF: &[u8] = include_bytes!("../../../../fixtures/files/page.pdf");
const CLIP: &[u8] = include_bytes!("../../../../fixtures/files/clip.mp4");

#[native_module("probe-nsh")]
fn native(registry: &mut Registry) {
    registry.module::<Probe>();
}

/// The probe's native half.
#[module]
pub struct Probe;

/// Runs `work` off the UI thread; a task that did not finish is an error of its own.
async fn off_thread(work: impl FnOnce() -> Result<String, String> + Send + 'static) -> Result<String, String> {
    blocking(work).await.map_err(|e| e.to_string())?
}

fn fixture(name: &str, bytes: &[u8]) -> String {
    let path = std::env::temp_dir().join(name);
    if let Err(error) = std::fs::write(&path, bytes) {
        eprintln!("PROOF fixture {name} failed: {error}");
    }
    path.to_string_lossy().into_owned()
}

#[module]
impl Probe {
    /// The item named by the packaged Mac app's first argument, else empty.
    pub fn item() -> String {
        std::env::args().nth(1).filter(|a| !a.starts_with('-')).unwrap_or_default()
    }

    /// Prints a result and appends it to `$TMPDIR/basalt-probe-nsh.txt`.
    pub fn say(line: String) {
        println!("PROOF {line}");
        let path = std::env::temp_dir().join("basalt-probe-nsh.txt");
        let written = std::fs::OpenOptions::new().create(true).append(true).open(path).and_then(|mut f| writeln!(f, "{line}"));
        if let Err(error) = written {
            eprintln!("PROOF not written: {error}");
        }
    }

    /// The PDF fixture, written out for the share sheet.
    pub fn pdf_path() -> String {
        fixture("page.pdf", PDF)
    }

    /// The PDF fixture for a data URL.
    pub fn pdf_base64() -> String {
        base64::engine::general_purpose::STANDARD.encode(PDF)
    }

    /// One generic password, written, read back and deleted.
    pub async fn keychain() -> Result<String, String> {
        off_thread(|| {
            let service = "basalt-probe-nsh";
            let set = set_generic_password(service, "probe", b"round-trip");
            let got = get_generic_password(service, "probe").map(|v| String::from_utf8_lossy(&v).into_owned());
            let del = delete_generic_password(service, "probe");
            Ok(format!("set {set:?}, get {got:?}, delete {del:?}"))
        })
        .await
    }

    /// A Quick Look thumbnail of the clip fixture.
    pub async fn quick_look() -> Result<String, String> {
        let path = fixture("clip.mp4", CLIP);
        off_thread(move || thumbnail(&path)).await
    }

    /// Renders page 1 of the PDF fixture with PDFKit (macOS) into `$TMPDIR/basalt-probe-nsh-pdf.png`.
    pub async fn pdf_page() -> Result<String, String> {
        let path = fixture("page.pdf", PDF);
        off_thread(move || render_pdf(&path)).await
    }

    /// The titles of the app's visible windows, as AppKit lists them.
    pub async fn windows() -> Result<String, String> {
        platform_windows().await
    }
}

#[cfg(target_os = "macos")]
async fn platform_windows() -> Result<String, String> {
    let (send, receive) = mpsc::channel();
    nsh_core::prelude::run_on_main_thread(move || {
        let Some(main) = objc2::MainThreadMarker::new() else { return };
        let mut listed: Vec<String> = objc2_app_kit::NSApplication::sharedApplication(main)
            .windows()
            .iter()
            .filter(|w| w.isVisible())
            .map(|w| format!("{} [{}] {}x{}", w.title(), w.class().name().to_string_lossy(), w.frame().size.width, w.frame().size.height))
            .collect();
        listed.sort();
        let _ = send.send(listed.join(", "));
    });
    off_thread(move || receive.recv_timeout(Duration::from_secs(5)).map(|l| format!("visible windows: {l}")).map_err(|e| e.to_string())).await
}

#[cfg(not(target_os = "macos"))]
async fn platform_windows() -> Result<String, String> {
    Err("the iPhone has one window here".into())
}

#[cfg(target_os = "macos")]
fn render_pdf(path: &str) -> Result<String, String> {
    use objc2::AnyThread;
    use objc2_app_kit::{NSBitmapImageFileType, NSBitmapImageRep};
    use objc2_foundation::{NSDictionary, NSSize, NSString, NSURL};
    use objc2_pdf_kit::{PDFDisplayBox, PDFDocument};

    let url = NSURL::fileURLWithPath(&NSString::from_str(path));
    // SAFETY: a file URL; PDFKit returns nil for anything it cannot read.
    let document = unsafe { PDFDocument::initWithURL(PDFDocument::alloc(), &url) }.ok_or("cannot open the PDF")?;
    // SAFETY: a plain index; nil past the end.
    let page = unsafe { document.pageAtIndex(0) }.ok_or("the PDF has no page")?;
    // SAFETY: a getter and a thumbnail of a positive size.
    let (text, thumb) = unsafe {
        (
            page.string().map(|s| s.to_string()).unwrap_or_default(),
            page.thumbnailOfSize_forBox(NSSize::new(300.0, 200.0), PDFDisplayBox::MediaBox),
        )
    };
    let tiff = thumb.TIFFRepresentation().ok_or("no TIFF")?;
    let rep = NSBitmapImageRep::imageRepWithData(&tiff).ok_or("no bitmap")?;
    // SAFETY: PNG takes no properties.
    let png = unsafe { rep.representationUsingType_properties(NSBitmapImageFileType::PNG, &NSDictionary::new()) }
        .ok_or("no PNG")?;
    let out = std::env::temp_dir().join("basalt-probe-nsh-pdf.png");
    std::fs::write(out, png.to_vec()).map_err(|e| e.to_string())?;
    Ok(format!("PDFKit through objc2 rendered the page, text: {}", text.trim()))
}

#[cfg(not(target_os = "macos"))]
fn render_pdf(_: &str) -> Result<String, String> {
    Err("bound for macOS only in this probe".into())
}

fn thumbnail(path: &str) -> Result<String, String> {
    use block2::RcBlock;
    use objc2::AnyThread;
    use objc2_core_graphics::CGImage;
    use objc2_foundation::{NSError, NSSize, NSString, NSURL};
    use objc2_quick_look_thumbnailing::{
        QLThumbnailGenerationRequest, QLThumbnailGenerationRequestRepresentationTypes, QLThumbnailGenerator,
        QLThumbnailRepresentation,
    };

    let url = NSURL::fileURLWithPath(&NSString::from_str(path));
    // SAFETY: a file URL, a positive size and scale, and a declared representation type.
    let request = unsafe {
        QLThumbnailGenerationRequest::initWithFileAtURL_size_scale_representationTypes(
            QLThumbnailGenerationRequest::alloc(),
            &url,
            NSSize::new(160.0, 96.0),
            1.0,
            QLThumbnailGenerationRequestRepresentationTypes::Thumbnail,
        )
    };
    let (send, receive) = mpsc::channel();
    let done = RcBlock::new(move |result: *mut QLThumbnailRepresentation, error: *mut NSError| {
        // SAFETY: the framework passes a valid object or null, for both arguments.
        let (result, error) = unsafe { (result.as_ref(), error.as_ref()) };
        let answer = match result {
            Some(result) => {
                // SAFETY: a representation always carries its image.
                let image = unsafe { result.CGImage() };
                Ok(format!("Quick Look thumbnail of clip.mp4: {}x{}", CGImage::width(Some(&image)), CGImage::height(Some(&image))))
            }
            None => Err(format!("{error:?}")),
        };
        let _ = send.send(answer);
    });
    // SAFETY: the block owns what it captures; RcBlock keeps it alive past the call.
    unsafe { QLThumbnailGenerator::sharedGenerator().generateBestRepresentationForRequest_completionHandler(&request, &done) };
    receive.recv_timeout(Duration::from_secs(20)).map_err(|e| e.to_string())?
}
