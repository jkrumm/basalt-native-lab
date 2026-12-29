import { iOS, type HybridObject } from 'nitro-core'

export * from '#nitro/LabStore'

export type LabCoreControl = 'ballast' | 'input-delay' | 'stall'

/** The shared core (core/ffi, package LabCore) as far as a screen reads it. The screen rows add their calls here. */
@iOS({ language: 'swift', implementation: { className: 'HybridLabStore' } })
export declare class LabStore extends HybridObject {
  public constructor()
  /** Opens the core and seeds an empty database. */
  open(database: string, dataset: string, thumbs: string): void
  photoCount(): number
  cardCount(): number
  chapterCount(): number
  /** Arms the run's positive control; the stall blocks the UI thread's next frame every 60th frame. */
  setControl(control: LabCoreControl): void
  /** Blocks for the input-delay control, else returns at once. */
  inputDelay(): void
}
