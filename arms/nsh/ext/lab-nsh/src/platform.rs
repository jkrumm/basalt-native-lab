//! What only the platform knows. Reads views, never changes them.

#[cfg(target_vendor = "apple")]
mod shim {
    use std::ffi::c_char;

    unsafe extern "C" {
        pub fn lab_ffi_signpost_ready(screen: *const c_char);
        pub fn lab_ffi_signpost_presented();
    }
}

pub fn ready() {
    eprintln!("lab: lab.ready posted");
    #[cfg(target_vendor = "apple")]
    // SAFETY: a static NUL-terminated string the shim only reads; safe on any thread.
    unsafe {
        shim::lab_ffi_signpost_ready(c"photos".as_ptr());
    }
}

pub fn presented() {
    eprintln!("lab: lab.presented posted");
    #[cfg(target_vendor = "apple")]
    // SAFETY: no arguments, safe on any thread.
    unsafe {
        shim::lab_ffi_signpost_presented();
    }
}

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

#[cfg(not(any(target_os = "macos", target_os = "ios")))]
pub fn view_dump() -> String {
    "view dump: Apple platforms only".to_owned()
}

#[cfg(target_os = "ios")]
pub fn view_dump() -> String {
    use objc2::{class, msg_send, rc::Retained, runtime::AnyObject};
    use objc2_foundation::NSArray;

    let mut out = "== views\n".to_owned();
    // SAFETY: UIApplication's getters, on the main thread; `windows` is deprecated and still answers.
    let windows: Retained<NSArray<AnyObject>> = unsafe {
        let app: Retained<AnyObject> = msg_send![class!(UIApplication), sharedApplication];
        msg_send![&*app, windows]
    };
    for window in windows.iter() {
        ui_views(&window, 0, &mut 60, &mut out);
    }
    out
}

/// One line per UIView with its superclass and, for an accessibility element, its label.
#[cfg(target_os = "ios")]
fn ui_views(view: &objc2::runtime::AnyObject, depth: usize, left: &mut usize, out: &mut String) {
    use objc2::{msg_send, rc::Retained, runtime::AnyObject};
    use objc2_foundation::{NSArray, NSString};

    if *left == 0 {
        return;
    }
    *left -= 1;
    let class = view.class();
    // SAFETY: UIView and UIAccessibility getters, on the main thread.
    let (element, label, children): (
        bool,
        Option<Retained<NSString>>,
        Retained<NSArray<AnyObject>>,
    ) = unsafe {
        (
            msg_send![view, isAccessibilityElement],
            msg_send![view, accessibilityLabel],
            msg_send![view, subviews],
        )
    };
    let label = label
        .filter(|_| element)
        .map(|l| format!(" \"{l}\""))
        .unwrap_or_default();
    let base = class.superclass().map(|c| c.name().to_string_lossy());
    out.push_str(&format!(
        "{}{} : {}{label}\n",
        "  ".repeat(depth),
        class.name().to_string_lossy(),
        base.unwrap_or_default()
    ));
    for child in children.iter() {
        ui_views(&child, depth + 1, left, out);
    }
}

#[cfg(target_os = "macos")]
pub fn view_dump() -> String {
    use objc2::{MainThreadMarker, runtime::AnyObject};
    use objc2_app_kit::NSApplication;

    let Some(mtm) = MainThreadMarker::new() else {
        return "view dump: not on the main thread".to_owned();
    };
    let mut out = String::new();
    for window in NSApplication::sharedApplication(mtm).windows() {
        let Some(content) = window.contentView() else {
            continue;
        };
        out.push_str("== views\n");
        views(&content, 0, &mut 90, &mut out);
        out.push_str("== accessibility\n");
        let window: &AnyObject = window.as_ref();
        accessibility(window, 0, &mut out);
    }
    out
}

/// One line per view with its superclass, at most `left` of them, so a list does not flood the dump.
#[cfg(target_os = "macos")]
fn views(view: &objc2_app_kit::NSView, depth: usize, left: &mut usize, out: &mut String) {
    if *left == 0 {
        return;
    }
    *left -= 1;
    let class = objc2::runtime::AnyObject::class(view.as_ref());
    let base = class.superclass().map(|c| c.name().to_string_lossy());
    out.push_str(&format!(
        "{}{} : {}\n",
        "  ".repeat(depth),
        class.name().to_string_lossy(),
        base.unwrap_or_default()
    ));
    for child in view.subviews() {
        views(&child, depth + 1, left, out);
    }
}

/// The NSAccessibility tree as the app itself answers it: role and label, title or value.
#[cfg(target_os = "macos")]
fn accessibility(node: &objc2::runtime::AnyObject, depth: usize, out: &mut String) {
    use objc2::{msg_send, rc::Retained, runtime::AnyObject, sel};
    use objc2_foundation::{NSArray, NSString};

    let text = |selector: objc2::runtime::Sel| -> Option<String> {
        // SAFETY: each selector is an NSAccessibility getter returning an object, asked only when implemented.
        unsafe {
            let known: bool = msg_send![node, respondsToSelector: selector];
            if !known {
                return None;
            }
            let value: Option<Retained<AnyObject>> = msg_send![node, performSelector: selector];
            let value = value?;
            let string = value.downcast::<NSString>().ok()?.to_string();
            (!string.is_empty()).then_some(string)
        }
    };
    let role = text(sel!(accessibilityRole)).unwrap_or_else(|| "?".to_owned());
    let name = [
        sel!(accessibilityLabel),
        sel!(accessibilityTitle),
        sel!(accessibilityValue),
    ]
    .into_iter()
    .find_map(text);
    if depth < 12 {
        out.push_str(&format!(
            "{}{role} {}\n",
            "  ".repeat(depth),
            name.as_deref().unwrap_or("")
        ));
    }
    // SAFETY: the NSAccessibility children getter returns an array or nil.
    let children: Option<Retained<NSArray<AnyObject>>> = unsafe {
        let known: bool = msg_send![node, respondsToSelector: sel!(accessibilityChildren)];
        if known {
            msg_send![node, accessibilityChildren]
        } else {
            None
        }
    };
    for (i, child) in children.iter().flat_map(|c| c.iter()).enumerate() {
        if i < 6 {
            accessibility(&child, depth + 1, out);
        }
    }
}
