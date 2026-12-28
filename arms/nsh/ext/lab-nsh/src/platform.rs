//! What only the platform does: the signposts, the continuous clock, the footprint, the App Group and the frame clock.
//! The crate's only `unsafe`. Off Apple platforms (headless tests on Linux) the calls answer nothing.

#[cfg(target_vendor = "apple")]
mod shim {
    use std::ffi::c_char;

    unsafe extern "C" {
        pub fn lab_ffi_signpost_ready(screen: *const c_char);
        pub safe fn lab_ffi_signpost_presented();
        #[cfg_attr(
            not(feature = "core"),
            expect(dead_code, reason = "the twin has no controls")
        )]
        pub safe fn lab_signpost_stall();
        pub safe fn lab_now_ms() -> f64;
        pub safe fn lab_process_start_ms() -> f64;
        pub safe fn lab_footprint_mib() -> f64;
    }
}

pub fn signpost_ready(screen: &std::ffi::CStr) {
    #[cfg(target_vendor = "apple")]
    // SAFETY: a NUL-terminated string the shim only reads during the call; safe on any thread.
    unsafe {
        shim::lab_ffi_signpost_ready(screen.as_ptr());
    }
    #[cfg(not(target_vendor = "apple"))]
    let _ = screen;
}

pub fn signpost_presented() {
    #[cfg(target_vendor = "apple")]
    shim::lab_ffi_signpost_presented();
}

#[cfg(feature = "core")]
pub fn signpost_stall() {
    #[cfg(target_vendor = "apple")]
    shim::lab_signpost_stall();
}

/// Holds each typed key back by `hold` before the focused text field draws it. The field draws a character before its
/// `onChangeText` reaches JS, so a hold in JS holds the state and not the picture. Installed once, on the main thread.
#[cfg(target_os = "macos")]
pub fn hold_typed_keys(hold: std::time::Duration) {
    use objc2_app_kit::NSEvent;
    let block = block2::RcBlock::new(move |event: std::ptr::NonNull<NSEvent>| {
        // SAFETY: AppKit passes the event it dispatches, alive for the call of this handler.
        if is_typing(unsafe { event.as_ref() }) {
            std::thread::sleep(hold);
        }
        event.as_ptr()
    });
    // SAFETY: the handler returns the event unchanged and the monitor is kept for the life of the process.
    let monitor = unsafe {
        NSEvent::addLocalMonitorForEventsMatchingMask_handler(
            objc2_app_kit::NSEventMask::KeyDown,
            &block,
        )
    };
    std::mem::forget(monitor);
}

/// Whether a key press types text: no command or control key, and the key window's first responder is a text editor.
#[cfg(target_os = "macos")]
fn is_typing(event: &objc2_app_kit::NSEvent) -> bool {
    use objc2::ClassType;
    use objc2_app_kit::{NSApplication, NSEventModifierFlags, NSText};
    use objc2_foundation::NSObjectProtocol;
    if event
        .modifierFlags()
        .intersects(NSEventModifierFlags::Command | NSEventModifierFlags::Control)
    {
        return false;
    }
    let Some(mtm) = objc2::MainThreadMarker::new() else {
        return false;
    };
    NSApplication::sharedApplication(mtm)
        .keyWindow()
        .and_then(|window| window.firstResponder())
        .is_some_and(|responder| responder.isKindOfClass(NSText::class()))
}

#[cfg(not(target_os = "macos"))]
pub fn hold_typed_keys(_hold: std::time::Duration) {}

/// Milliseconds of `mach_continuous_time`, the clock of every stamp; 0 off Apple platforms.
pub fn now_ms() -> f64 {
    #[cfg(target_vendor = "apple")]
    return shim::lab_now_ms();
    #[cfg(not(target_vendor = "apple"))]
    0.0
}

pub fn process_start_ms() -> Option<f64> {
    #[cfg(target_vendor = "apple")]
    return Some(shim::lab_process_start_ms()).filter(|t| *t >= 0.0);
    #[cfg(not(target_vendor = "apple"))]
    None
}

pub fn footprint_mib() -> Option<f64> {
    #[cfg(target_vendor = "apple")]
    return Some(shim::lab_footprint_mib()).filter(|m| *m >= 0.0);
    #[cfg(not(target_vendor = "apple"))]
    None
}

/// The container of the App Group the iPhone arms share the photos through; none without the entitlement.
#[cfg(target_os = "ios")]
pub fn group_container() -> Option<std::path::PathBuf> {
    use objc2_foundation::{NSFileManager, NSString};
    let group = NSString::from_str("group.com.jkrumm.basaltlab");
    let url = NSFileManager::defaultManager()
        .containerURLForSecurityApplicationGroupIdentifier(&group)?;
    Some(url.path()?.to_string().into())
}

#[cfg(not(target_os = "ios"))]
pub fn group_container() -> Option<std::path::PathBuf> {
    None
}

/// Whether the system asks for increased contrast. On the main thread.
#[cfg(target_os = "macos")]
pub fn increased_contrast() -> bool {
    objc2_app_kit::NSWorkspace::sharedWorkspace().accessibilityDisplayShouldIncreaseContrast()
}

#[cfg(target_os = "ios")]
pub fn increased_contrast() -> bool {
    #[link(name = "UIKit", kind = "framework")]
    unsafe extern "C" {
        fn UIAccessibilityDarkerSystemColorsEnabled() -> bool;
    }
    // SAFETY: a UIKit getter without arguments, called on the main thread.
    unsafe { UIAccessibilityDarkerSystemColorsEnabled() }
}

#[cfg(not(target_vendor = "apple"))]
pub fn increased_contrast() -> bool {
    false
}

pub use clock::after_next_frame;
#[cfg(feature = "core")]
pub use clock::every_frame;

/// Runs blocks on the main thread's `CADisplayLink`. The link rests while nothing waits for it.
#[cfg(any(target_os = "macos", target_os = "ios"))]
mod clock {
    use std::cell::RefCell;

    use objc2::{
        define_class, msg_send,
        rc::Retained,
        runtime::{AnyObject, NSObject},
        sel,
    };
    use objc2_foundation::{NSRunLoop, NSRunLoopCommonModes};

    type EveryFrame = Box<dyn FnMut()>;

    #[derive(Default)]
    struct Clock {
        link: Option<Retained<AnyObject>>,
        pending: Vec<Box<dyn FnOnce()>>,
        every: Option<EveryFrame>,
    }

    thread_local! {
        static CLOCK: RefCell<Clock> = RefCell::default();
    }

    define_class!(
        // SAFETY: NSObject has no subclassing requirements and the class has no Drop.
        #[unsafe(super(NSObject))]
        #[name = "LabFrameClock"]
        struct Target;

        impl Target {
            #[unsafe(method(tick:))]
            fn tick(&self, _link: &AnyObject) {
                tick();
            }
        }
    );

    /// Runs `block` on the tick after the current transaction, the frame that shows what was just mounted. Without a display
    /// it never runs: nothing was presented.
    pub fn after_next_frame(block: impl FnOnce() + 'static) {
        with_link(|clock| clock.pending.push(Box::new(block)));
    }

    /// Runs `block` on every frame from now on.
    #[cfg(feature = "core")]
    pub fn every_frame(block: impl FnMut() + 'static) {
        with_link(|clock| clock.every = Some(Box::new(block)));
    }

    fn with_link(change: impl FnOnce(&mut Clock)) {
        CLOCK.with_borrow_mut(|clock| {
            if clock.link.is_none() {
                clock.link = start();
            }
            if clock.link.is_none() {
                eprintln!("lab: no display, so no frame to wait for");
                return;
            }
            change(clock);
            pause(clock, false);
        });
    }

    fn tick() {
        // The blocks run outside the borrow: one may ask for the next frame.
        let (due, every) =
            CLOCK.with_borrow_mut(|c| (std::mem::take(&mut c.pending), c.every.take()));
        let every = every.map(|mut block| {
            block();
            block
        });
        for block in due {
            block();
        }
        CLOCK.with_borrow_mut(|clock| {
            clock.every = every;
            let rests = clock.pending.is_empty() && clock.every.is_none();
            pause(clock, rests);
        });
    }

    fn pause(clock: &Clock, paused: bool) {
        if let Some(link) = &clock.link {
            // SAFETY: CADisplayLink's setter, on the main thread.
            unsafe { msg_send![&**link, setPaused: paused] }
        }
    }

    fn start() -> Option<Retained<AnyObject>> {
        // SAFETY: a plain NSObject init.
        let target: Retained<Target> = unsafe { msg_send![Target::class_(), new] };
        let link = display_link(&target)?;
        // SAFETY: the main run loop, on the main thread; common modes keep it running while a view tracks.
        unsafe {
            let _: () = msg_send![&*link, addToRunLoop: &*NSRunLoop::mainRunLoop(), forMode: NSRunLoopCommonModes];
        }
        Some(link)
    }

    impl Target {
        fn class_() -> &'static objc2::runtime::AnyClass {
            <Self as objc2::ClassType>::class()
        }
    }

    #[cfg(target_os = "macos")]
    fn display_link(target: &Target) -> Option<Retained<AnyObject>> {
        let screen = objc2_app_kit::NSScreen::mainScreen(objc2::MainThreadMarker::new()?)?;
        // SAFETY: `tick:` takes the link, as the selector requires; the link retains its target.
        unsafe { msg_send![&*screen, displayLinkWithTarget: target, selector: sel!(tick:)] }
    }

    #[cfg(target_os = "ios")]
    fn display_link(target: &Target) -> Option<Retained<AnyObject>> {
        // SAFETY: `tick:` takes the link, as the selector requires; the link retains its target.
        unsafe {
            msg_send![objc2::class!(CADisplayLink), displayLinkWithTarget: target, selector: sel!(tick:)]
        }
    }
}

#[cfg(not(any(target_os = "macos", target_os = "ios")))]
mod clock {
    pub fn after_next_frame(_block: impl FnOnce() + 'static) {}

    #[cfg(feature = "core")]
    pub fn every_frame(_block: impl FnMut() + 'static) {}
}
