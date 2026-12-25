/**
 * Thumbnails. `thumbSrc(id, px)` is the one transport of the arm (docs/spikes/tauri.md): a URL on the `lab` scheme
 * that Rust serves from the core's thumbnail cache. The origin comes from Rust once at start (the scheme's form
 * differs by runtime), so no web code names it.
 */
import { invoke } from './native'

let base: string | undefined

/** Asks Rust for the scheme's origin. `override` serves tests. */
export async function initImages(override?: string): Promise<void> {
  base = override ?? (await invoke<string>('lab_image_base'))
}

/** The thumbnail edge of a cell `css` px wide: its device pixels, rounded up. */
export function thumbEdge(css: number): number {
  return Math.ceil(css * window.devicePixelRatio)
}

/** The URL of photo `id` as a thumbnail whose longer edge is `px` device pixels. */
export function thumbSrc(id: string, px: number): string {
  if (base === undefined) throw new Error('thumbSrc before initImages')
  return `${base}/thumb/${encodeURIComponent(id)}/${Math.round(px)}`
}
