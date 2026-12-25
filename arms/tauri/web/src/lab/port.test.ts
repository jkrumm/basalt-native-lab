import { afterAll, beforeAll, expect, mock, test } from 'bun:test'

const calls: string[] = []
const frames: (() => void)[] = []
const frame = () => frames.splice(0).forEach((run) => run())
const realFrame = globalThis.requestAnimationFrame

beforeAll(() => {
  mock.module('./native', () => ({
    invoke: async (command: string, args?: { name?: string }) => {
      calls.push(args?.name ?? command)
      if (command === 'lab_port') return { goto: null, control: 'input-delay', windowGlass: false }
      return command === 'lab_control_input_delay' ? 50 : undefined
    },
  }))
  globalThis.requestAnimationFrame = (run) => frames.push(() => run(0))
})

afterAll(() => {
  globalThis.requestAnimationFrame = realFrame
  mock.restore()
})

test('lab.ready waits for the frame that holds the content', async () => {
  const { readyAfterPresent } = await import('./port')
  readyAfterPresent()
  expect(calls).not.toContain('ready')
  frame()
  expect(calls).not.toContain('ready')
  frame()
  expect(calls).toContain('ready')
})

test('the input delay holds the thread before the reaction paints, and asks for its length once', async () => {
  const { react, readPort } = await import('./port')
  await readPort()
  for (let input = 0; input < 2; input += 1) {
    const before = performance.now()
    let after = 0
    react(() => {
      after = performance.now()
    })
    expect(after - before).toBeGreaterThanOrEqual(50)
  }
  expect(calls.filter((c) => c === 'lab_control_input_delay')).toHaveLength(1)
})
