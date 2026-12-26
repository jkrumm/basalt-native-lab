//! Quick Look thumbnails through `objc2-quick-look-thumbnailing`.

use block2::RcBlock;
use objc2::{AnyThread, rc::Retained};
use objc2_core_graphics::CGImage;
use objc2_foundation::{NSError, NSSize, NSString, NSURL};
use objc2_quick_look_thumbnailing::{
    QLThumbnailGenerationRequest, QLThumbnailGenerationRequestRepresentationTypes, QLThumbnailGenerator,
    QLThumbnailRepresentation,
};
use tauri::{AppHandle, Manager};

pub fn run(app: AppHandle) {
    let probe = app.state::<super::Probe>();
    let path = probe.fixtures.join("clip.mp4");
    let url = NSURL::fileURLWithPath(&NSString::from_str(&path.to_string_lossy()));
    // SAFETY: a file URL, a positive size and scale, and a declared representation type.
    let request: Retained<QLThumbnailGenerationRequest> = unsafe {
        QLThumbnailGenerationRequest::initWithFileAtURL_size_scale_representationTypes(
            QLThumbnailGenerationRequest::alloc(),
            &url,
            NSSize::new(160.0, 96.0),
            1.0,
            QLThumbnailGenerationRequestRepresentationTypes::Thumbnail,
        )
    };
    let handle = app.clone();
    let done = RcBlock::new(move |result: *mut QLThumbnailRepresentation, error: *mut NSError| {
        let probe = handle.state::<super::Probe>();
        // SAFETY: the framework passes either a valid object or null, for both arguments.
        let (result, error) = unsafe { (result.as_ref(), error.as_ref()) };
        match result {
            Some(result) => {
                // SAFETY: a representation always carries its image.
                let image = unsafe { result.CGImage() };
                probe.say(format!("Quick Look thumbnail of clip.mp4: {}x{}", CGImage::width(Some(&image)), CGImage::height(Some(&image))));
                probe.finish(&handle, 0);
            }
            None => {
                probe.say(format!("Quick Look failed: {error:?}"));
                probe.finish(&handle, 1);
            }
        }
    });
    // SAFETY: the block owns what it captures and outlives the call, as RcBlock copies it.
    unsafe { QLThumbnailGenerator::sharedGenerator().generateBestRepresentationForRequest_completionHandler(&request, &done) };
}
