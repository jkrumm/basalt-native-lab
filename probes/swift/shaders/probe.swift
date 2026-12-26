// A fragment shader of our own, compiled at run time and drawn offscreen.
import Metal
import CoreGraphics
import Foundation

let source = """
#include <metal_stdlib>
using namespace metal;
struct V { float4 position [[position]]; float2 uv; };
vertex V vs(uint id [[vertex_id]]) {
    float2 p = float2((id << 1) & 2, id & 2);
    return { float4(p * 2 - 1, 0, 1), p };
}
fragment float4 fs(V in [[stage_in]]) {
    float2 c = (in.uv - 0.5) * 2;
    float ring = 0.5 + 0.5 * sin(length(c) * 24);
    return float4(ring * in.uv.x, ring * in.uv.y, ring, 1);
}
"""
let device = MTLCreateSystemDefaultDevice()!
let library = try device.makeLibrary(source: source, options: nil)
let descriptor = MTLRenderPipelineDescriptor()
descriptor.vertexFunction = library.makeFunction(name: "vs")
descriptor.fragmentFunction = library.makeFunction(name: "fs")
descriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
let pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
let size = 160
let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: size, height: size, mipmapped: false)
t.usage = [.renderTarget, .shaderRead]
t.storageMode = .shared
let texture = device.makeTexture(descriptor: t)!
let pass = MTLRenderPassDescriptor()
pass.colorAttachments[0].texture = texture
pass.colorAttachments[0].storeAction = .store
let commands = device.makeCommandQueue()!.makeCommandBuffer()!
let encoder = commands.makeRenderCommandEncoder(descriptor: pass)!
encoder.setRenderPipelineState(pipeline)
encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
encoder.endEncoding()
commands.commit()
commands.waitUntilCompleted()
var bytes = [UInt8](repeating: 0, count: size * size * 4)
texture.getBytes(&bytes, bytesPerRow: size * 4, from: MTLRegionMake2D(0, 0, size, size), mipmapLevel: 0)
let provider = CGDataProvider(data: Data(bytes) as CFData)!
Probe.png(CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!)
Probe.say("metal fragment shader compiled and drawn on \(device.name)")
Probe.finish()
