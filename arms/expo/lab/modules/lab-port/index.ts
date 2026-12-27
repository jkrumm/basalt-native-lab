// The native half of the port (docs/PROTOCOL.md section 4): what JavaScript cannot reach.
import { requireNativeModule, type NativeModule } from 'expo';

type Events = { onShake: () => void; onSearchKey: () => void };

declare class LabPortModule extends NativeModule<Events> {
  /** The process's launch arguments, the program name left out. */
  arguments(): string[];
  /** Links the dataset and reader corpus into the arm's directory, after a wipe with `reset`, and returns its paths. */
  prepare(reset: boolean): { database: string; dataset: string; thumbs: string };
  /** The core's thumbnail file for a photo, at most `pixelSize` on its longer edge, resolved off the JavaScript thread. */
  thumbPath(id: string, pixelSize: number): Promise<string>;
  /** Stamps the card title's keystrokes as they are drawn; `delayed` is the input-delay control. */
  typing(delayed: boolean): void;
  /** `lab.ready` on the frame that holds the screen's content. */
  ready(screen: string): void;
  /** `lab.presented` on the frame that holds the reaction. */
  presented(): void;
  /** The stall control: every 60th frame blocks the UI thread for 40 ms and posts `lab.stall`. */
  stall(): void;
  /** A line in the system log and on standard error. */
  log(message: string): void;
  /** Adds the Cmd-K key command, once. A shake needs no setup. */
  listenKeys(): void;
}

export default requireNativeModule<LabPortModule>('LabPort');
