//! Tests of `signpost`.

use super::*;

#[test]
fn the_page_names_map_to_their_signposts() {
    assert_eq!(Signpost::parse("ready"), Some(Signpost::Ready));
    assert_eq!(Signpost::parse("presented"), Some(Signpost::Presented));
    assert_eq!(Signpost::parse("lab.ready"), None);
}

#[test]
fn emitting_does_not_crash() {
    emit(Signpost::Ready);
    emit(Signpost::Presented);
    emit(Signpost::Stall);
}
