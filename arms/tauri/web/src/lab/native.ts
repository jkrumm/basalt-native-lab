/**
 * The one door to the Rust side. Outside a Tauri window (bun test, a browser tab) there is no backend: `invoke`
 * rejects with `unavailable` and `listen` returns a no-op, so a screen renders the same in both.
 */
import { invoke as tauriInvoke } from '@tauri-apps/api/core'
import { listen as tauriListen } from '@tauri-apps/api/event'

export const inTauri = typeof window !== 'undefined' && '__TAURI_INTERNALS__' in window

export async function invoke<T>(command: string, args?: Record<string, unknown>): Promise<T> {
  if (!inTauri) throw new Error('unavailable: not running inside a Tauri window')
  return tauriInvoke<T>(command, args)
}

export async function listen<T>(event: string, handler: (payload: T) => void): Promise<() => void> {
  if (!inTauri) return () => undefined
  return tauriListen<T>(event, (e) => handler(e.payload))
}
