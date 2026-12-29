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

export interface LabColumn {
  id: number
  title: string
}

export interface LabCard {
  id: number
  columnId: number
  /** Top to bottom within the column, from 0. */
  position: number
  title: string
  body: string
  label: string
}

/** One day of the reader's series. */
export interface LabDay {
  date: string
  value: number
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
  columns(): LabColumn[]
  cards(columnId: number): LabCard[]
  /** `position` counts the target column without the moved card. */
  moveCard(id: number, toColumn: number, position: number): void
  renameCard(id: number, title: string): void
  duplicateCard(id: number): void
  deleteCard(id: number): void
  /** Steps through the core's history; false when there is no step. */
  undo(): boolean
  redo(): boolean
  /** The Markdown of the chapter at `index`. */
  chapterText(index: number): string
  /** The chart's 365 days. */
  series(): LabDay[]
  /** Arms the run's positive control; the stall blocks the UI thread's next frame every 60th frame. */
  setControl(control: LabCoreControl): void
  /** Blocks for the input-delay control, else returns at once. */
  inputDelay(): void
}
