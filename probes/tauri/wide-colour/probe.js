// Draws the P3 fixture into a Display P3 canvas: a P3 red that survives reads 255 0 0, a clipped one 234 51 35.
export async function probe() {
  const image = new Image()
  image.src = 'p3.png'
  await image.decode()
  const canvas = Object.assign(document.createElement('canvas'), { width: 64, height: 32 })
  const context = canvas.getContext('2d', { colorSpace: 'display-p3' })
  context.drawImage(image, 0, 0)
  const pixel = (x) => [...context.getImageData(x, 16, 1, 1, { colorSpace: 'display-p3' }).data.slice(0, 3)].join(' ')
  const p3 = pixel(16)
  return {
    lines: [
      `canvas colour space: ${context.getContextAttributes().colorSpace}`,
      `P3 red in display-p3: ${p3}`,
      `sRGB red in display-p3: ${pixel(48)}`,
      `(color-gamut: p3): ${matchMedia('(color-gamut: p3)').matches}; (dynamic-range: high): ${matchMedia('(dynamic-range: high)').matches}`,
      p3.startsWith('255 0') ? 'wide colour: kept' : 'wide colour: clipped',
    ],
  }
}
