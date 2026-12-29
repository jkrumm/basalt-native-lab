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
  /** `lab.presented` on the frame that holds the reaction. */
  presented(): void
  /** The hello twin's ballast: it opens no core, so it holds 200 MiB itself. */
  twinBallast(): void
  /** SH2: the search field and the scheme toggle of the navigation bar on show, which no navigation option offers. */
  header(onSearch: (text: string) => void, onScheme: () => void): void
}
