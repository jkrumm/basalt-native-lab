// The local module of this probe: which item to show (launch environment), the proof file on the host (a simulator app
// may write there) and Quick Look, for which no Expo package exists in this probe.
import ExpoModulesCore
import QuickLookThumbnailing

struct ProbeError: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}

@MainActor
private func countReds(_ layer: CALayer, size: CGSize) throws -> String {
  let width = Int(size.width)
  let height = Int(size.height)
  var floats = [Float](repeating: 0, count: width * height * 4)
  try floats.withUnsafeMutableBytes { raw in
    let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue
      | CGBitmapInfo.byteOrder32Little.rawValue
    guard let space = CGColorSpace(name: CGColorSpace.extendedSRGB),
      let context = CGContext(
        data: raw.baseAddress, width: width, height: height, bitsPerComponent: 32, bytesPerRow: width * 16,
        space: space, bitmapInfo: info)
    else { throw ProbeError("no extended range context") }
    layer.render(in: context)
  }
  var wide = 0
  var plain = 0
  for i in stride(from: 0, to: floats.count, by: 4) {
    if floats[i] > 1.05 && floats[i + 1] < 0 { wide += 1 }
    if abs(floats[i] - 1) < 0.02 && abs(floats[i + 1]) < 0.02 && abs(floats[i + 2]) < 0.02 { plain += 1 }
  }
  return "P3 red pixels outside sRGB: \(wide), sRGB red pixels: \(plain)"
}

public final class ProbeModule: Module {
  public func definition() -> ModuleDefinition {
    Name("Probe")
    Constant("item") { ProcessInfo.processInfo.environment["PROBE_ITEM"] ?? "" }
    Constant("fixtures") { ProcessInfo.processInfo.environment["PROBE_FIXTURES"] ?? "" }
    Function("say") { (line: String) throws in
      guard let out = ProcessInfo.processInfo.environment["PROBE_OUT"] else { return }
      let url = URL(fileURLWithPath: out)
      let before = FileManager.default.fileExists(atPath: out) ? try String(contentsOf: url, encoding: .utf8) : ""
      try (before + line + "\n").write(to: url, atomically: true, encoding: .utf8)
    }
    // Renders the app's layer tree into extended sRGB, where a Display P3 red lies above 1.0. It reads what the app
    // hands to Core Animation, not the panel; a simulator screenshot is sRGB and cannot show it.
    AsyncFunction("redPixels") { () throws -> String in
      try MainActor.assumeIsolated {
      let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
      guard let window = scene?.keyWindow else { throw ProbeError("no key window") }
      return try countReds(window.layer, size: window.bounds.size)
      }
    }.runOnQueue(.main)
    // The control for the reading above: the same file in a plain UIImageView.
    AsyncFunction("redPixelsUIKit") { (path: String) throws -> String in
      try MainActor.assumeIsolated {
      guard let image = UIImage(contentsOfFile: path) else { throw ProbeError("UIImage cannot read \(path)") }
      let view = UIImageView(image: image)
      return try countReds(view.layer, size: view.bounds.size)
      }
    }.runOnQueue(.main)
    AsyncFunction("quickLook") { (path: String) async throws -> String in
      let request = QLThumbnailGenerator.Request(
        fileAt: URL(fileURLWithPath: path), size: CGSize(width: 160, height: 100), scale: 1,
        representationTypes: .thumbnail)
      let thumbnail = try await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
      return "\(thumbnail.cgImage.width)x\(thumbnail.cgImage.height)"
    }
  }
}
