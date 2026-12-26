// The Shader element runs WGSL natively.
import { Shader } from "nsh";

const RINGS = /* wgsl */ `
fn shade(uv: vec2f) -> vec4f {
  let ring = 0.5 + 0.5 * sin(length((uv - 0.5) * 2.0) * 24.0);
  return vec4f(ring * uv.x, ring * uv.y, ring, 1.0);
}`;

export function Shaders() {
  return <Shader source={RINGS} style={{ width: 200, height: 200 }} />;
}
