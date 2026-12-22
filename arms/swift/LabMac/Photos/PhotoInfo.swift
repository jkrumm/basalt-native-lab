import LabCore
import SwiftUI

/// P6: who took the photo, under which licence, and where it came from.
struct PhotoInfo: View {
    let photo: Photo?

    var body: some View {
        if let photo {
            Form {
                LabeledContent("Title", value: photo.title)
                LabeledContent("Author") { link(photo.author, photo.authorUrl) }
                LabeledContent("Licence") { link(photo.licence, photo.licence) }
                LabeledContent("Source") { link(photo.landingUrl, photo.landingUrl) }
            }
            .formStyle(.grouped)
            .textSelection(.enabled)
        } else {
            ContentUnavailableView("No Photo Selected", systemImage: "info.circle")
        }
    }

    @ViewBuilder private func link(_ title: String, _ address: String) -> some View {
        // Web links only: the manifest is data, and a click must not open a file or another app.
        if let url = URL(string: address), ["http", "https"].contains(url.scheme?.lowercased()) {
            Link(title, destination: url)
        } else {
            Text(title)
        }
    }
}
