import { iOS, type HybridObject } from 'nitro-core'

export * from '#nitro/LabStore'

export type LabCoreControl = 'ballast' | 'input-delay' | 'stall'

/** One photo of the catalogue, as far as a screen shows it. */
export interface LabPhoto {
  id: string
  title: string
  author: string
  authorUrl: string
  licence: string
  landingUrl: string
}

/** The shared core (core/ffi, package LabCore) as far as a screen reads it. The screen rows add their calls here. */
@iOS({ language: 'swift', implementation: { className: 'HybridLabStore' } })
export declare class LabStore extends HybridObject {
  public constructor()
  /** Opens the core and seeds an empty database. */
  open(database: string, dataset: string, thumbs: string): void
  photoCount(): number
  /** The whole catalogue in its order, read off the main thread. */
  photos(): Promise<LabPhoto[]>
  /** The JPEG of a photo whose longer edge is at most `pixelSize`, decoded off the main thread; newest first. */
  thumbPath(id: string, pixelSize: number, owner: number): Promise<string>
  /** Drops what `owner` asked for and nobody else waits for, unless its decode has started. */
  cancelThumb(id: string, pixelSize: number, owner: number): void
  cardCount(): number
  chapterCount(): number
  /** Arms the run's positive control; the stall blocks the UI thread's next frame every 60th frame. */
  setControl(control: LabCoreControl): void
  /** Blocks for the input-delay control, else returns at once. */
  inputDelay(): void
}
