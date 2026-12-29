import { iOS, type HybridObject } from 'nitro-core'

export * from '#nitro/LabPort'

/** The files `Core.open` takes, under the arm's own directory. */
export interface LabPaths {
  database: string
  dataset: string
  thumbs: string
}

/** The native half of the port (docs/PROTOCOL.md section 4): what JavaScript cannot reach. */
@iOS({ language: 'swift', implementation: { className: 'HybridLabPort' } })
export declare class LabPort extends HybridObject {
  public constructor()
  /** The process's launch arguments, the program name left out. */
  launchArguments(): string[]
  /** Links the dataset and reader corpus into the arm's directory, after a wipe with `reset`. */
  prepare(reset: boolean): LabPaths
  /** `lab.ready` on the frame that holds the screen's content. */
  ready(screen: string): void
  /** `lab.ready` once `count` thumbnails on screen hold their decoded image. */
  readyWithImages(screen: string, count: number): void
  /** The window's scale: device pixels per point. */
  displayScale(): number
  /** A bar button on the screen on show, which no navigation option offers. An empty title shows the SF Symbol. */
  button(leading: boolean, title: string, symbol: string, label: string, onPress: () => void): void
  /** `lab.presented` on the frame that holds the reaction. */
  presented(): void
  /** The hello twin's ballast: it opens no core, so it holds 200 MiB itself. */
  twinBallast(): void
  /**
   * SH2: the search field and the scheme toggle of the navigation bar on show, which no navigation option offers. With
   * `onContents`, a table of contents button on its left.
   */
  header(onSearch: (text: string) => void, onScheme: () => void, onContents?: () => void): void
  /** The Board's bar buttons on the same navigation bar: Undo, Redo and Search Cards (also Cmd-K). */
  boardBar(onUndo: () => void, onRedo: () => void, onSearch: () => void): void
  /** T4 on the navigation bars, their buttons and search field: `color` (`0xRRGGBBAA`) fills them, none restores glass. */
  solidBars(color?: number): void
  /** T2: the system's Increase Contrast, which `Appearance` does not report. */
  increasedContrast(): boolean
  /** Calls `onChange` when it changes, for the life of the process. */
  watchContrast(onChange: (increased: boolean) => void): void
}
