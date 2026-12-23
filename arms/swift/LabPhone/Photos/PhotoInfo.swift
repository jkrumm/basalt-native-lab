import LabCore
import SwiftUI

/// P6: who took the photo, under which licence, and where it came from.
struct PhotoInfo: View {
    /// What the detail sheet is opened with.
    struct Item: Identifiable {
        let photo: Photo
        var id: String { photo.id }
    }

    let photo: Photo

    var body: some View {
        Form {
            LabeledContent("Title", value: photo.title)
            LabeledContent("Author") { link(photo.author, photo.authorUrl) }
            LabeledContent("Licence") { link(photo.licence, photo.licence) }
            LabeledContent("Source") { link(photo.landingUrl, photo.landingUrl) }
        }
        .textSelection(.enabled)
    }

    @ViewBuilder private func link(_ title: String, _ address: String) -> some View {
        // Web links only: the manifest is data, and a tap must not open a file or another app.
        if let url = URL(string: address), ["http", "https"].contains(url.scheme?.lowercased()) {
            Link(title, destination: url)
        } else {
            Text(title)
        }
    }
}
