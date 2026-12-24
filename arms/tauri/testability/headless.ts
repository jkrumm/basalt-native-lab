// bun arms/tauri/testability/headless.ts tree|a11y|screenshot|input: the built frontend in headless Chromium (Bun.WebView), the
// Rust side replaced by the Tauri IPC shape over a small board. The testability commands of both Tauri arms (spec/arm-toml.md);
// not part of the app and not counted by LOC. Needs arms/tauri/web/dist and a Chrome (BUN_CHROME_PATH overrides).
import { join } from 'node:path'

const dist = join(import.meta.dir, '../web/dist')
const verb = process.argv[2] ?? ''
if (!['tree', 'a11y', 'screenshot', 'input'].includes(verb)) {
  console.error('usage: headless.ts tree|a11y|screenshot|input')
  process.exit(2)
}

// Runs in the page before the app: what @tauri-apps/api calls, answered from memory.
function mockTauri(): void {
  const titles = ['Backlog', 'Todo', 'Doing', 'Done']
  const columns = titles.map((title, c) => ({
    id: c + 1,
    title,
    cards: Array.from({ length: 5 }, (_, i) => ({ id: c * 5 + i + 1, title: `${title} card ${i + 1}`, label: 'lab', estimate: i + 1 })),
  }))
  const answers: Record<string, (args: any) => unknown> = {
    lab_port: () => ({ goto: 'board', control: null, windowGlass: false }),
    lab_board: ({ op }) => {
      if (op?.op === 'rename') for (const card of columns.flatMap((c) => c.cards)) if (card.id === op.id) card.title = op.title
      return structuredClone(columns)
    },
    lab_image_base: () => location.origin,
    photos_index: () => [],
    reader_chapters: () => [],
    reader_series: () => [],
  }
  let callbacks = 0
  Object.assign(window, {
    __TAURI_INTERNALS__: {
      metadata: { currentWindow: { label: 'main' }, currentWebview: { windowLabel: 'main', label: 'main' } },
      transformCallback: () => ++callbacks,
      unregisterCallback: () => undefined,
      convertFileSrc: (path: string) => path,
      invoke: async (command: string, args: unknown) => answers[command]?.(args) ?? null,
    },
    __TAURI_EVENT_PLUGIN_INTERNALS__: { unregisterListener: () => undefined },
  })
}

const index = (await Bun.file(join(dist, 'index.html')).text()).replace('<head>', () => `<head><script>(${mockTauri.toString()})()</script>`)
const server = Bun.serve({
  port: 0,
  async fetch(request) {
    const file = Bun.file(join(dist, new URL(request.url).pathname))
    if ((await file.exists()) && file.size > 0 && !request.url.endsWith('/index.html')) return new Response(file)
    return new Response(index, { headers: { 'content-type': 'text/html' } })
  },
})

const view = new Bun.WebView({ backend: 'chrome', width: 1280, height: 800 })

async function until<T>(what: string, probe: () => Promise<T>): Promise<T> {
  for (const end = Date.now() + 20_000; Date.now() < end; await Bun.sleep(100)) {
    const found = await probe()
    if (found) return found
  }
  throw new Error(`headless: no ${what}`)
}

/** Idle: the document's markup unchanged for half a second. */
async function idle(): Promise<void> {
  let last = ''
  let since = Date.now()
  await until('idle page', async () => {
    const now = (await view.evaluate('document.body.innerHTML')) as string
    if (now !== last) {
      last = now
      since = Date.now()
    }
    return Date.now() - since >= 500
  })
}

try {
  await view.navigate(server.url.href)
  await until('board', async () => view.evaluate('document.body.innerText.includes("Backlog card 1")'))
  await idle()
  if (verb === 'tree') {
    console.log(
      await view.evaluate(`(function walk(el, depth) {
        const own = [...el.childNodes].filter((n) => n.nodeType === 3).map((n) => n.textContent.trim()).join(' ').trim()
        const id = el.getAttribute('data-testid') || el.getAttribute('aria-label')
        const line = '  '.repeat(depth) + el.tagName.toLowerCase() + (id ? ' [' + id + ']' : '') + (own ? ' "' + own + '"' : '')
        return [line, ...[...el.children].filter((c) => !['SCRIPT', 'STYLE'].includes(c.tagName)).map((c) => walk(c, depth + 1))].join('\\n')
      })(document.body, 0)`),
    )
  } else if (verb === 'a11y') {
    await view.cdp('Accessibility.enable')
    console.log(JSON.stringify(await view.cdp('Accessibility.getFullAXTree')))
  } else if (verb === 'screenshot') {
    const shot = process.env.LAB_SHOT
    if (!shot) throw new Error('headless: LAB_SHOT is not set')
    await Bun.write(shot, await view.screenshot({ format: 'png' }))
  } else {
    // Rename the first card as a user does: double click, select all, type, Enter.
    const box = (await view.evaluate(`(() => {
      const el = [...document.querySelectorAll('p')].find((e) => e.textContent.trim() === 'Backlog card 1')
      const r = el.getBoundingClientRect()
      return [r.x + r.width / 2, r.y + r.height / 2]
    })()`)) as [number, number]
    await view.click(box[0], box[1], { clickCount: 2 })
    await until('title field', async () => view.evaluate('document.activeElement?.tagName === "INPUT" || document.activeElement?.tagName === "TEXTAREA"'))
    await view.evaluate('document.activeElement.select()')
    await view.type('Renamed by script')
    await view.press('Enter')
    await until('renamed card', async () => view.evaluate('document.body.innerText.includes("Renamed by script")'))
    await idle()
  }
} finally {
  view.close()
  server.stop(true)
}
