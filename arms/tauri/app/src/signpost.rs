//! The two signposts of the port. The only FFI of the crate: three calls into the C shim of `signpost.c`.
#![allow(unsafe_code)]

/// A signpost of the port.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Signpost {
    /// `lab.ready`: the first frame of a screen with its content.
    Ready,
    /// `lab.presented`: the frame that holds the reaction to the last input.
    Presented,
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
    }
}

/// Emits `signpost`; a no-op off macOS.
pub fn emit(signpost: Signpost) {
    #[cfg(target_os = "macos")]
    {
        static INIT: std::sync::Once = std::sync::Once::new();
        // SAFETY: the shim's functions take no arguments and only call os_log and os_signpost; init runs once, before any emit.
        INIT.call_once(|| unsafe { ffi::lab_signpost_init() });
        match signpost {
            // SAFETY: as above, the log handle exists after `INIT`.
            Signpost::Ready => unsafe { ffi::lab_signpost_ready() },
            // SAFETY: as above.
            Signpost::Presented => unsafe { ffi::lab_signpost_presented() },
        }
    }
    #[cfg(not(target_os = "macos"))]
    let _ = signpost;
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_page_names_map_to_the_two_signposts() {
        assert_eq!(Signpost::parse("ready"), Some(Signpost::Ready));
        assert_eq!(Signpost::parse("presented"), Some(Signpost::Presented));
        assert_eq!(Signpost::parse("lab.ready"), None);
    }

    #[test]
    fn emitting_does_not_crash() {
        emit(Signpost::Ready);
        emit(Signpost::Presented);
    }
}
