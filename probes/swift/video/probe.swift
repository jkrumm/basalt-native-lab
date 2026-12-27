// Plays the clip with AVPlayer and pulls a decoded frame once playback is under way.
import AVFoundation
import CoreImage
import Foundation

let item = AVPlayerItem(url: Probe.fixtures.appendingPathComponent("clip.mp4"))
let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
])
item.add(output)
let player = AVPlayer(playerItem: item)
player.play()
let deadline = Date().addingTimeInterval(10)
while Date() < deadline {
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    let now = player.currentTime()
    if now.seconds > 0.3, let buffer = output.copyPixelBuffer(forItemTime: now, itemTimeForDisplay: nil) {
        let image = CIImage(cvPixelBuffer: buffer)
        Probe.png(CIContext().createCGImage(image, from: image.extent)!)
        Probe.say("AVPlayer played to \(String(format: "%.2f", now.seconds)) s; frame \(Int(image.extent.width))x\(Int(image.extent.height))")
        Probe.finish()
    }
}
Probe.say("no frame: \(String(describing: item.error))")
Probe.finish(1)
