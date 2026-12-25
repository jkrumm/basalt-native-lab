import { effect, lifecycle, setTheme, signal, Storage } from "nsh";
import { Lab } from "lab-nsh";
import { theme } from "./tokens";

export const contrast = signal(false);

async function readContrast(): Promise<void> {
  // The stored "contrast" overrides the system's answer.
  const stored = await Storage.getItem("contrast");
  const next = stored === null ? await Lab.increasedContrast() : stored === "1";
  if (next === contrast()) return;
  contrast.set(next);
  setTheme(theme(next));
}

/** nsh does not report increased contrast, so the app asks now and whenever it comes back. The start is theme.json's. */
export function followContrast(): void {
  effect(() => {
    if (lifecycle() !== "background") readContrast().catch((error: Error) => console.error("contrast:", error.message));
  });
}
