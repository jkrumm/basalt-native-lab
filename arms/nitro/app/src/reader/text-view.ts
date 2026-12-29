// The module's own text view as a NitroUI element.
import { LabTextView, type LabRun } from 'app-labnative'
import { processColor, registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import type { Theme } from '../theme/use'
import type { Segment, Tint } from './document'

export interface LabTextProps extends Omit<SharedViewProps, 'children'> {
  runs: LabRun[]
  marks: number[]
  current: number
  jump: number
  markColor: number
  currentColor: number
  blockColor: number
  onReveal?: (alignment: number) => void
}

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    LabText: { view: LabTextView; props: LabTextProps }
  }
}

export const LabText = registerView('LabText', () => new LabTextView(), {
  ...viewPropsSetters,
  runs: (view, runs) => { view.runs = runs ?? [] },
  marks: (view, marks) => { view.marks = marks ?? [] },
  current: (view, current) => { view.current = current ?? -1 },
  jump: (view, jump) => { view.jump = jump ?? 0 },
  markColor: (view, color) => { view.markColor = color ?? 0 },
  currentColor: (view, color) => { view.currentColor = color ?? 0 },
  blockColor: (view, color) => { view.blockColor = color ?? 0 },
  onReveal: (view, onReveal) => { view.onReveal = onReveal },
})

const ROLE: Record<Tint, string> = {
  ink: 'ink.ink',
  muted: 'ink.ink-muted',
  link: 'brand.brand',
  keyword: 'viz.chart-1',
  string: 'viz.chart-2',
  number: 'viz.chart-3',
  function: 'viz.chart-4',
}

/** A section's segments in the theme's colours. */
export function runsOf(segments: readonly Segment[], theme: Theme): LabRun[] {
  return segments.map(({ text, font, tint, indent, hang, block, inline, link }) => ({
    text,
    font,
    color: processColor(theme.role(ROLE[tint])),
    fill: inline ? processColor(theme.inset) : undefined,
    indent,
    hang,
    block: block ?? false,
    link,
  }))
}
