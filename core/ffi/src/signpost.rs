//! The two signposts of the port. The only hand-written FFI of the crate: two calls into the C shim of `c/signpost.c`.
#![allow(unsafe_code)]

use crate::Screen;

#[cfg(target_vendor = "apple")]
mod shim {
    use std::ffi::c_char;

    unsafe extern "C" {
        pub fn lab_ffi_signpost_ready(screen: *const c_char);
        pub fn lab_ffi_signpost_presented();
    }
}

/// Emits `lab.ready` with the screen's name as its message; a no-op off Apple platforms.
pub fn ready(screen: Screen) {
    #[cfg(target_vendor = "apple")]
    {
        let name = match screen {
            Screen::Photos => c"photos",
            Screen::Board => c"board",
            Screen::Reader => c"reader",
            Screen::Theme => c"theme",
        };
        // SAFETY: `name` is a static NUL-terminated string; the shim only reads it and is safe on any thread.
        unsafe { shim::lab_ffi_signpost_ready(name.as_ptr()) }
    }
    #[cfg(not(target_vendor = "apple"))]
    let _ = screen;
}

/// Emits `lab.presented`; a no-op off Apple platforms.
pub fn presented() {
    #[cfg(target_vendor = "apple")]
    // SAFETY: the shim takes no arguments and is safe on any thread.
    unsafe {
        shim::lab_ffi_signpost_presented()
    }
}
