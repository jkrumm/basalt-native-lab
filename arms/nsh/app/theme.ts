// T1 to T5: the choices of this launch, and every theme call they make. Surface reads glass, the Theme page the rest.
import { effect, lifecycle, setColorScheme, setTheme, signal } from "nsh";
import { Lab } from "lab-nsh";
import { ACCENTS, DEFAULT_ACCENT, type Density, theme } from "./tokens";

export type Scheme = "light" | "dark" | "system";
export type Contrast = "on" | "off" | "system";
export type Glass = "on" | "solid";

export const scheme = signal<Scheme>("system");
export const contrast = signal<Contrast>("system");
export const accent = signal(DEFAULT_ACCENT);
export const glass = signal<Glass>("on");
export const density = signal<Density>("regular");
const systemContrast = signal(false);

/** Whether the contrast sets are on show. */
export const increased = () => (contrast() === "system" ? systemContrast() : contrast() === "on");

/** What theme.json, the theme the app starts with, was made of. */
let shown = [false, DEFAULT_ACCENT, "regular"].join();

/** nsh switches light and dark by itself; the other three choices make the theme it switches between. */
function apply(): void {
  const choice = [increased(), accent(), density()] as const;
  if (choice.join() === shown) return;
  shown = choice.join();
  setTheme(theme(...choice));
}

export function setScheme(next: Scheme): void {
  scheme.set(next);
  setColorScheme(next);
}

export function setContrast(next: Contrast): void {
  contrast.set(next);
  apply();
}

export function setAccent(next: string): void {
  accent.set(next);
  apply();
}

export function setGlass(next: Glass): void {
  glass.set(next);
}

export function setDensity(next: Density): void {
  density.set(next);
  apply();
}

/** The next value of a list, round. */
const after = <T>(values: readonly T[], value: T): T => values[(values.indexOf(value) + 1) % values.length];

export const cycleContrast = () => setContrast(after(["on", "off", "system"], contrast()));
export const nextAccent = () => setAccent(after(ACCENTS, accent()));
export const toggleGlass = () => setGlass(after(["on", "solid"], glass()));
export const toggleDensity = () => setDensity(after(["compact", "regular"], density()));

async function readContrast(): Promise<void> {
  systemContrast.set(await Lab.increasedContrast());
  apply();
}

/** nsh does not report increased contrast, so the app asks now and whenever it comes back. */
export function followContrast(): void {
  effect(() => {
    if (lifecycle() !== "background") readContrast().catch((error: Error) => console.error("contrast:", error.message));
  });
}
