// One string with emoji, right-to-left and CJK at a large size, drawn by the engine's text stack.
export async function probe() {
  const string = 'Grüße 👩‍👩‍👧 שלום مرحبا 日本語'
  const canvas = Object.assign(document.createElement('canvas'), { width: 620, height: 64 })
  const context = canvas.getContext('2d')
  context.fillStyle = '#fff'
  context.fillRect(0, 0, 620, 64)
  context.fillStyle = '#000'
  context.font = '40px system-ui'
  context.fillText(string, 8, 46)
  return { lines: [`drew: ${string}`, `measured width ${Math.round(context.measureText(string).width)} px`], png: canvas.toDataURL() }
}
