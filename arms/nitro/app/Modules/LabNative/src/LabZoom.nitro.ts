import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/LabZoom'

/** P2: one photo that pinches between fit and 1:1; at fit a drag is left to the view above. */
@iOS({ language: 'swift', implementation: { className: 'HybridLabZoom' } })
export declare class LabZoom extends View {
  public constructor()
  /** The image file on show. */
  path: string | undefined
  readonly zoomed: boolean
  /** Fit to 1:1 around the point, or back to fit. */
  toggle(x: number, y: number): void
  /** Back to fit at once. */
  reset(): void
}
