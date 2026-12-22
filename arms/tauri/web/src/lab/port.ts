/**
 * The port (PROTOCOL.md section 4): what the arm adds for the harness. Launch arguments are read by Rust and handed to
 * `readPort`; the signposts `lab.ready` and `lab.presented` are emitted by a Rust command; the positive controls
 * reach the page as a stall (the page holds its own thread) and an input delay.
 */
import { useEffect } from 'react'
import { invoke } from './native'

export type Screen = 'photos' | 'board' | 'reader' | 'theme'
export type Control = 'stall' | 'ballast' | 'input-delay'
/** `windowGlass`: the window lays the system's Liquid Glass under a transparent page (wry only). */
export type PortState = { goto: Screen | null; control: Control | null; windowGlass: boolean }

const NONE: PortState = { goto: null, control: null, windowGlass: false }
let control: Control | null = null

/** The launch arguments Rust parsed; the empty port outside a Tauri window. */
export async function readPort(): Promise<PortState> {
  const port = await invoke<PortState>('lab_port').catch(() => NONE)
  control = port.control
  if (port.windowGlass) document.documentElement.setAttribute('data-window-glass', '')
  if (control === 'stall') startStall()
  return port
}

export function signpost(name: 'ready' | 'presented'): void {
  void invoke('lab_signpost', { name }).catch(() => undefined)
}

/** Runs `fn` after the frame that follows the next one: the frame that holds what the caller just changed. */
export function afterPresent(fn: () => void): void {
  requestAnimationFrame(() => requestAnimationFrame(fn))
}

/** `lab.ready`: call it from a screen once its content is in the tree. */
export function useLabReady(screen: Screen): void {
  useEffect(() => {
    afterPresent(() => signpost('ready'))
  }, [screen])
}

/**
 * Wraps the reaction to an input (a key, a click, a command). With `--lab-control input-delay` it is held back by the
 * core's delay; either way `lab.presented` follows the frame that shows it.
 */
export function react(reaction: () => void | Promise<unknown>): void {
  const run = () => {
    // A reaction that goes through the core is shown once its result is in: the signpost waits for it.
    const done = reaction()
    if (done instanceof Promise) void done.finally(() => afterPresent(() => signpost('presented')))
    else afterPresent(() => signpost('presented'))
  }
  if (control !== 'input-delay') return run()
  void invoke<number>('lab_control_input_delay').then((ms) => setTimeout(run, ms))
}

/** `--lab-control stall`: every frame asks the core whether this is the stalling one, and holds the thread if so. */
function startStall(): void {
  const frame = () => {
    void invoke<number>('lab_control_stall').then(hold)
    requestAnimationFrame(frame)
  }
  requestAnimationFrame(frame)
}

function hold(ms: number): void {
  if (ms <= 0) return
  const end = performance.now() + ms
  while (performance.now() < end) {
    // the core decided the thread blocks: this is the block
  }
}
