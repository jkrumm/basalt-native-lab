// PDFKit renders the page; QuickLookThumbnailing renders the clip with the system's own generator.
import AppKit
import PDFKit
import QuickLookThumbnailing

let document = PDFDocument(url: Probe.fixtures.appendingPathComponent("page.pdf"))!
let page = document.page(at: 0)!
let thumb = page.thumbnail(of: NSSize(width: 300, height: 200), for: .mediaBox)
Probe.png(thumb.cgImage(forProposedRect: nil, context: nil, hints: nil)!)
Probe.say("PDFKit: \(document.pageCount) page, text: \(page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")")
let request = QLThumbnailGenerator.Request(fileAt: Probe.fixtures.appendingPathComponent("clip.mp4"),
                                           size: CGSize(width: 160, height: 96), scale: 1, representationTypes: .thumbnail)
QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { result, error in
    if let result {
        Probe.png(result.cgImage, "quicklook.png")
        Probe.say("Quick Look thumbnail of clip.mp4: \(result.cgImage.width)x\(result.cgImage.height)")
        Probe.finish()
    }
    Probe.say("Quick Look failed: \(String(describing: error))")
    Probe.finish(1)
}
RunLoop.main.run(until: Date().addingTimeInterval(20))
Probe.say("Quick Look timed out")
Probe.finish(1)
