/**
 * The theme's state and the steps that move it. Each step owns one attribute on `<html>`: `data-theme` (scheme, basalt's
 * `setScheme`), `data-accent` and `data-density` (`setAppearance`), `data-contrast` (this file, from the persisted choice).
 * The readers take the root as a parameter, so the tests stub `document` and nothing else.
 */
import { persisted, setAppearance, setScheme } from 'basalt-ui'
import { inTauri, invoke } from '../../lab/native'

export const SCHEMES = ['light', 'dark', 'auto'] as const
/** The base accent first: picking it clears `data-accent`, the rest ship in `accents.css` (the manifest's tokens flags). */
export const ACCENTS = ['blue', 'violet', 'rose', 'orange', 'green', 'teal'] as const
export const DENSITIES = ['normal', 'dense', 'comfortable'] as const
export const CONTRASTS = ['follow', 'more', 'off'] as const
/** SPEC T4: what navigation and controls are made of (`AppShell material`). */
export const MATERIALS = ['glass', 'solid'] as const

export type Contrast = (typeof CONTRASTS)[number]
export type Material = (typeof MATERIALS)[number]

/** The part of an element the steps write; `<html>` in the app, a fake in the tests. */
export type Root = {
  getAttribute(name: string): string | null
  setAttribute(name: string, value: string): void
  removeAttribute(name: string): void
}

export const contrast = persisted('theme:contrast', { version: 1, initial: 'follow' as Contrast })
export const material = persisted('theme:material', { version: 1, initial: 'glass' as Material })

function root(): Root {
  return document.documentElement
}

/** The value after `current` in the cycle; the first one after the last. */
export function nextOf<T extends string>(order: readonly T[], current: T): T {
  return order[(order.indexOf(current) + 1) % order.length] as T
}

function pick<T extends string>(order: readonly T[], value: string | null, base: T): T {
  return order.find((v) => v === value) ?? base
}

export function schemeOf(r: Root = root()): (typeof SCHEMES)[number] {
  return pick(SCHEMES, r.getAttribute('data-theme'), 'auto')
}

export function cycleScheme(): void {
  setScheme(nextOf(SCHEMES, schemeOf()))
}

/** The header's two-state switch: the scheme it shows flips to the other one. */
export function toggleScheme(): void {
  const dark = schemeOf() === 'dark' || (schemeOf() === 'auto' && window.matchMedia('(prefers-color-scheme: dark)').matches)
  setScheme(dark ? 'light' : 'dark')
}

export function accentOf(r: Root = root()): (typeof ACCENTS)[number] {
  return pick(ACCENTS, r.getAttribute('data-accent'), ACCENTS[0])
}

export function cycleAccent(): void {
  const next = nextOf(ACCENTS, accentOf())
  setAppearance({ accent: next === ACCENTS[0] ? null : next })
}

export function densityOf(r: Root = root()): (typeof DENSITIES)[number] {
  return pick(DENSITIES, r.getAttribute('data-density'), 'normal')
}

export function cycleDensity(): void {
  setAppearance({ density: nextOf(DENSITIES, densityOf()) })
}

export function cycleMaterial(): void {
  material.set(nextOf(MATERIALS, material.get()))
}

export function prefersMoreContrast(): boolean {
  return window.matchMedia('(prefers-contrast: more)').matches
}

/**
 * `more` sets `data-contrast="more"`; `off` sets `data-contrast="off"`, because the sheets' `prefers-contrast` block yields only
 * to a present attribute; `follow` sets `more` while the system asks for it and otherwise clears the attribute.
 */
export function applyContrast(value: Contrast, r: Root = root(), prefersMore: boolean = prefersMoreContrast()): void {
  if (value === 'off') r.setAttribute('data-contrast', 'off')
  else if (value === 'more' || prefersMore) r.setAttribute('data-contrast', 'more')
  else r.removeAttribute('data-contrast')
}

/** Every write of the choice, the control's or the palette's, reaches the root. */
contrast.subscribe(() => applyContrast(contrast.get()))

export function cycleContrast(): void {
  contrast.set(nextOf(CONTRASTS, contrast.get()))
}

/**
 * A harness launch (`--lab-goto`) starts from the default appearance, so what an earlier run or an aborted snap left in the
 * webview's storage never reaches a measurement. The Swift arm stores none.
 */
export function resetAppearance(): void {
  setScheme('auto')
  setAppearance({ accent: null, density: 'normal' })
  contrast.set('follow')
  material.set('glass')
}

/** At start, before the first paint: the stored choice reaches the root, and a system change reaches it while the app runs. */
export function restoreContrast(): void {
  applyContrast(contrast.get())
  window.matchMedia('(prefers-contrast: more)').addEventListener('change', () => applyContrast(contrast.get()))
}

/**
 * The title bar takes the page's scheme. Basalt writes `data-theme` at start and on every change (the menu, the palette,
 * the steps, `--lab-goto`), so one observer covers them all; `auto` leaves the window to the system.
 */
export function followWindowScheme(): void {
  if (!inTauri) return
  const push = () => {
    invoke('lab_window_theme', { scheme: schemeOf() }).catch((e: unknown) => console.error('lab_window_theme', e))
  }
  push()
  new MutationObserver(push).observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] })
}
