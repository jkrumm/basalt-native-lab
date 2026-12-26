//! The signposts and log lines of the port: calls into the C shim of `signpost.c`.
#![allow(unsafe_code)]

/// A signpost of the port.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Signpost {
    /// `lab.ready`: the first frame of a screen with its content.
    Ready,
    /// `lab.presented`: the frame that holds the reaction to the last input.
    Presented,
    /// `lab.stall`: the stall control forced a stall. The shell's own, the page cannot send it.
    Stall,
}

impl Signpost {
    /// The name the page sends: `ready` or `presented`.
    pub fn parse(name: &str) -> Option<Self> {
        match name {
            "ready" => Some(Self::Ready),
            "presented" => Some(Self::Presented),
            _ => None,
        }
    }
}

#[cfg(target_os = "macos")]
mod ffi {
    unsafe extern "C" {
        pub fn lab_signpost_init();
        pub fn lab_signpost_ready();
        pub fn lab_signpost_presented();
        pub fn lab_signpost_stall();
        pub fn lab_log_line(line: *const std::ffi::c_char);
    }
}

#[cfg(target_os = "macos")]
fn init() {
    static INIT: std::sync::Once = std::sync::Once::new();
    // SAFETY: the shim's functions only call os_log and os_signpost; init runs once, before any other.
    INIT.call_once(|| unsafe { ffi::lab_signpost_init() });
}

/// Writes `line` to the unified log of the lab and to standard output.
pub fn log_line(line: &str) {
    println!("{line}");
    #[cfg(target_os = "macos")]
    if let Ok(text) = std::ffi::CString::new(line) {
        init();
        // SAFETY: `text` is a NUL-terminated string that outlives the call, and the log handle exists.
        unsafe { ffi::lab_log_line(text.as_ptr()) };
    }
}

/// Emits `signpost`; a no-op off macOS.
pub fn emit(signpost: Signpost) {
    #[cfg(target_os = "macos")]
    {
        init();
        match signpost {
            // SAFETY: as above, the log handle exists after `INIT`.
            Signpost::Ready => unsafe { ffi::lab_signpost_ready() },
            // SAFETY: as above.
            Signpost::Presented => unsafe { ffi::lab_signpost_presented() },
            // SAFETY: as above.
            Signpost::Stall => unsafe { ffi::lab_signpost_stall() },
        }
    }
    #[cfg(not(target_os = "macos"))]
    let _ = signpost;
}

#[cfg(test)]
#[path = "tests/signpost.rs"]
mod tests;
