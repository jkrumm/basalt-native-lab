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
    cards: Array.from({ length: 5 }, (_, i) => ({ id: c * 5 + i + 1, title: `${title} card ${i + 1}`, label: 'lab', estimate: i + 1, due: null })),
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

// The arm files place their targets as fractions of the window; the page is what is left under the 32 pt title bar.
const WINDOW = { width: 1280, height: 800, titleBar: 32 }
const view = new Bun.WebView({ backend: 'chrome', width: WINDOW.width, height: WINDOW.height - WINDOW.titleBar })

/**
 * The page point labdrive clicks for a target of an arm file, after checking that it lies in the element it names.
 * A click beside the card selects page text, which labdrive cannot tell from the title field opening.
 */
async function targetPoint(arm: 'wry' | 'cef', name: string, within: string, text: string): Promise<[number, number]> {
  const file = Bun.file(join(import.meta.dir, '..', arm, 'arm.toml'))
  // TOML reads the dotted name `board.card` as a table `board` with a key `card`.
  const { targets } = Bun.TOML.parse(await file.text()) as { targets: Record<string, Record<string, [number, number, number, number]>> }
  const [screen, item] = name.split('.')
  const [x, y, w, h] = targets[screen!]![item!]!
  const point: [number, number] = [(x + w / 2) * WINDOW.width, (y + h / 2) * WINDOW.height - WINDOW.titleBar]
  const found = await view.evaluate(
    `document.elementFromPoint(${point[0]}, ${point[1]})?.closest('${within}')?.innerText.includes('${text}') === true`,
  )
  if (!found) throw new Error(`headless: the centre of ${name} in ${arm}/arm.toml, page point ${point.join(', ')}, is not in "${text}"`)
  return point
}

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
    // Rename the first card as a user and labdrive do: double click the arm files' target, select all, type, Enter.
    let card: [number, number] = [0, 0]
    for (const arm of ['cef', 'wry'] as const) {
      await targetPoint(arm, 'board.column2', '[data-slot="board-column"]', 'Todo')
      card = await targetPoint(arm, 'board.card', '[data-slot="kanban-card"]', 'Backlog card 1')
    }
    await view.click(card[0], card[1], { clickCount: 2 })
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
