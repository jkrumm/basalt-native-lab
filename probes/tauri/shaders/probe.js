// A fragment shader of our own in WebGL2; WebGPU presence is reported beside it.
export async function probe() {
  const canvas = Object.assign(document.createElement('canvas'), { width: 160, height: 160 })
  const gl = canvas.getContext('webgl2', { preserveDrawingBuffer: true })
  const program = gl.createProgram()
  for (const [type, source] of [
    [gl.VERTEX_SHADER, `#version 300 es
      out vec2 uv;
      void main() { uv = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2); gl_Position = vec4(uv * 2.0 - 1.0, 0, 1); }`],
    [gl.FRAGMENT_SHADER, `#version 300 es
      precision highp float; in vec2 uv; out vec4 color;
      void main() { float ring = 0.5 + 0.5 * sin(length((uv - 0.5) * 2.0) * 24.0); color = vec4(ring * uv.x, ring * uv.y, ring, 1); }`],
  ]) {
    const shader = gl.createShader(type)
    gl.shaderSource(shader, source)
    gl.compileShader(shader)
    if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader))
    gl.attachShader(program, shader)
  }
  gl.linkProgram(program)
  gl.useProgram(program)
  gl.drawArrays(gl.TRIANGLES, 0, 3)
  const adapter = navigator.gpu ? await navigator.gpu.requestAdapter() : null
  return {
    lines: ['WebGL2 fragment shader compiled and drawn', `WebGPU: ${adapter ? 'adapter present' : navigator.gpu ? 'API present, no adapter' : 'absent'}`],
    png: canvas.toDataURL(),
  }
}
