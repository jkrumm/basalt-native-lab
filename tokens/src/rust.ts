// themes.json: what core/theme embeds and the Rune arm maps onto Rune's Kit.
import type { ThemeSet } from "./read";

export const THEMES_VERSION = 1;

export function rustOutput(sets: ThemeSet[]): string {
  return JSON.stringify({ version: THEMES_VERSION, sets }, null, 2) + "\n";
}
