//! Rune has no PDF view: PDFKit through `objc2-pdf-kit` renders the page to an image Rune shows. Quick Look's preview
//! panel is built in (`Tx::quick_look_path`); it opens a window, which a locked console cannot show.

use objc2::AnyThread;
use objc2_app_kit::{NSBitmapImageFileType, NSBitmapImageRep};
use objc2_foundation::{NSDictionary, NSSize, NSString, NSURL};
use objc2_pdf_kit::{PDFDisplayBox, PDFDocument};
use rune::{El, ImageCache, Waker, col, el};

pub fn setup(state: &mut crate::State, waker: Waker) {
    let image = ImageCache::new(waker).file(render(), 300.0, 2.0);
    if let Err(error) = image.wait() {
        crate::say(&format!("Rune could not decode the rendered page: {error:?}"));
    }
    state.pdf = Some(image);
}

/// Renders page 1 to a PNG beside the build and returns its path.
fn render() -> std::path::PathBuf {
    let path = NSString::from_str(&crate::fixture("page.pdf").to_string_lossy());
    let url = NSURL::fileURLWithPath(&path);
    // SAFETY: a file URL of a PDF; PDFKit returns nil for anything it cannot read.
    let document = unsafe { PDFDocument::initWithURL(PDFDocument::alloc(), &url) }.expect("open pdf");
    // SAFETY: the fixture has one page.
    let page = unsafe { document.pageAtIndex(0) }.expect("first page");
    // SAFETY: plain getters and a thumbnail of a positive size.
    let (pages, text, thumb) = unsafe {
        (
            document.pageCount(),
            page.string().map(|s| s.to_string()).unwrap_or_default(),
            page.thumbnailOfSize_forBox(NSSize::new(300.0, 200.0), PDFDisplayBox::MediaBox),
        )
    };
    crate::say(&format!("PDFKit through objc2: {pages} page, text: {}", text.trim()));
    let tiff = thumb.TIFFRepresentation().expect("tiff");
    let rep = NSBitmapImageRep::imageRepWithData(&tiff).expect("bitmap");
    // SAFETY: PNG takes no properties.
    let png = unsafe { rep.representationUsingType_properties(NSBitmapImageFileType::PNG, &NSDictionary::new()) }
        .expect("png");
    let out = std::env::temp_dir().join("basalt-probe-rune-page.png");
    std::fs::write(&out, png.to_vec()).expect("write page png");
    out
}

pub fn view(s: &crate::State) -> El {
    let root = col().center();
    match &s.pdf {
        Some(image) => root.child(el().key("pdf").size(300.0, 200.0).pixels(&image.pixels())),
        None => root,
    }
}
