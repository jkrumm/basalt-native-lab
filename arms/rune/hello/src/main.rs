//! The floor twin of the Rune arm (PROTOCOL.md section 1): the same shell and port, empty screens, no core.
#![forbid(unsafe_code)]

fn main() {
    lab_rune::start(lab_rune::Variant::Hello);
}
