// Writes the inputs every stack's probe reads: a Display P3 red square, a one-page PDF and a 1 s clip.
import AVFoundation
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

// p3.png: the left half is Display P3 red, the right half sRGB red. A wide-gamut path keeps them apart.
let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
let ctx = CGContext(data: nil, width: 64, height: 32, bitsPerComponent: 8, bytesPerRow: 0, space: p3,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.setFillColor(CGColor(colorSpace: p3, components: [1, 0, 0, 1])!)
ctx.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
ctx.setFillColor(CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [1, 0, 0, 1])!)
ctx.fill(CGRect(x: 32, y: 0, width: 32, height: 32))
let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
try png.write(to: out.appendingPathComponent("p3.png"))

// page.pdf
var box = CGRect(x: 0, y: 0, width: 300, height: 200)
let pdf = CGContext(out.appendingPathComponent("page.pdf") as CFURL, mediaBox: &box, nil)!
pdf.beginPDFPage(nil)
NSGraphicsContext.current = NSGraphicsContext(cgContext: pdf, flipped: false)
("Basalt probe PDF" as NSString).draw(at: NSPoint(x: 30, y: 120), withAttributes: [.font: NSFont.systemFont(ofSize: 24)])
NSColor.systemTeal.setFill()
NSRect(x: 30, y: 40, width: 240, height: 50).fill()
pdf.endPDFPage()
pdf.closePDF()

// clip.mp4: 30 frames, a white bar moving over blue.
let url = out.appendingPathComponent("clip.mp4")
try? FileManager.default.removeItem(at: url)
let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 160, AVVideoHeightKey: 96,
])
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    kCVPixelBufferWidthKey as String: 160, kCVPixelBufferHeightKey as String: 96,
])
writer.add(input)
writer.startWriting()
writer.startSession(atSourceTime: .zero)
for frame in 0..<30 {
    var buffer: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
    CVPixelBufferLockBaseAddress(buffer!, [])
    let c = CGContext(data: CVPixelBufferGetBaseAddress(buffer!), width: 160, height: 96, bitsPerComponent: 8,
                      bytesPerRow: CVPixelBufferGetBytesPerRow(buffer!), space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
    c.setFillColor(CGColor(red: 0.1, green: 0.2, blue: 0.8, alpha: 1))
    c.fill(CGRect(x: 0, y: 0, width: 160, height: 96))
    c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    c.fill(CGRect(x: frame * 4, y: 24, width: 24, height: 48))
    CVPixelBufferUnlockBaseAddress(buffer!, [])
    while !input.isReadyForMoreMediaData { usleep(1000) }
    adaptor.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30))
}
input.markAsFinished()
let done = DispatchSemaphore(value: 0)
writer.finishWriting { done.signal() }
done.wait()
print("fixtures written to \(out.path)")
