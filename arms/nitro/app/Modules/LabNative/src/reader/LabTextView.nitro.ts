import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/LabTextView'

export type LabFont = 'body' | 'strong' | 'emphasis' | 'code' | 'codeblock' | 'h1' | 'h2' | 'h3' | 'gap'

/** A stretch of one style. Colours are `0xRRGGBBAA`; `indent` is where the paragraph's wrapped lines start, `hang` how far left of that its first line does. */
export interface LabRun {
  text: string
  font: LabFont
  color: number
  fill?: number
  indent: number
  hang: number
  /** Part of a code block, which gets `blockColor` behind its full width. */
  block: boolean
  link?: string
}

/**
 * Selectable rich text, own-drawn (R1, R2, R4, R5): `Text` takes one string with no styled spans and is not selectable at
 * NitroUI 0.8.0.
 */
@iOS({ language: 'swift', implementation: { className: 'HybridLabTextView' } })
export declare class LabTextView extends View {
  public constructor()
  runs: LabRun[]
  /** Find hits as start and length pairs in UTF-16 units. */
  marks: number[]
  /** The pair the find bar is on, -1 for none. */
  current: number
  /** A new value reports the current hit again. */
  jump: number
  markColor: number
  currentColor: number
  blockColor: number
  /** Where a list has to align this text's row to show the current hit, as `anchorItem.alignment`. */
  onReveal: ((alignment: number) => void) | undefined
}
