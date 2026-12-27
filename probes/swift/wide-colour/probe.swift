// Reads the P3 fixture back in extended sRGB: a P3 red that survives lies outside 0...1.
import AppKit
import Foundation

let image = NSImage(contentsOf: Probe.fixtures.appendingPathComponent("p3.png"))!
let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil)!
var floats = [Float](repeating: 0, count: 64 * 32 * 4)
let space = CGColorSpace(name: CGColorSpace.extendedSRGB)!
floats.withUnsafeMutableBytes { raw in
    let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue
        | CGBitmapInfo.byteOrder32Little.rawValue
    let ctx = CGContext(data: raw.baseAddress, width: 64, height: 32, bitsPerComponent: 32, bytesPerRow: 64 * 16,
                        space: space, bitmapInfo: info)!
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 64, height: 32))
}
func pixel(_ x: Int) -> String {
    let i = (16 * 64 + x) * 4
    return floats[i..<i + 3].map { String(format: "%.3f", $0) }.joined(separator: " ")
}
Probe.say("decoded colour space: \(cg.colorSpace?.name as String? ?? "?")")
Probe.say("P3 red in extended sRGB: \(pixel(16))")
Probe.say("sRGB red in extended sRGB: \(pixel(48))")
Probe.say(floats[(16 * 64 + 16) * 4] > 1.0 ? "wide colour: kept" : "wide colour: clipped")
Probe.finish()
