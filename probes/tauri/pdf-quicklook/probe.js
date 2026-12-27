// The engine's own PDF viewer is reported; the page is rendered with pdf.js, which works in both engines.
import * as pdfjs from './pdf.min.mjs'

export async function probe() {
  pdfjs.GlobalWorkerOptions.workerSrc = './pdf.worker.min.mjs'
  const document_ = await pdfjs.getDocument({ data: await (await fetch('page.pdf')).arrayBuffer() }).promise
  const page = await document_.getPage(1)
  const viewport = page.getViewport({ scale: 1 })
  const canvas = Object.assign(document.createElement('canvas'), { width: viewport.width, height: viewport.height })
  // intent 'print' draws without requestAnimationFrame, which never fires under a locked console.
  await page.render({ canvas, canvasContext: canvas.getContext('2d'), viewport, intent: 'print' }).promise
  const text = (await page.getTextContent()).items.map((i) => i.str).join('')
  return {
    lines: [`navigator.pdfViewerEnabled: ${navigator.pdfViewerEnabled}`, `pdf.js ${pdfjs.version}: ${document_.numPages} page, text: ${text}`],
    png: canvas.toDataURL(),
  }
}
