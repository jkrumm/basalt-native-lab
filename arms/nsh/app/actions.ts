// SH4: the one table of the app's actions. The menu bar and the keymap are both made from it; screen rows add theirs here.
import { type InputRef, keymap, signal } from "nsh";
import { Menu, type MenuItem } from "nsh/desktop";
import { Lab } from "lab-nsh";
import { goto, react, SCREENS, toggleScheme } from "./store";
import { cycleContrast, nextAccent, toggleDensity, toggleGlass } from "./theme";

/** What the Photos screen on show does for the Photo menu. Kept as a handle, so this table links no core. */
export interface PhotoCommands {
  open: () => void;
  close: () => void;
  step: (delta: number) => void;
  actualSize: () => void;
  info: () => void;
}
export const photoCommands: { current?: PhotoCommands } = {};

export interface Action {
  id: string;
  title: string;
  menu: "Edit" | "View" | "Go" | "Photo" | "Lab";
  shortcut: string;
  run: () => void;
}

/** The search field on show; Find puts the caret there. */
export const searchField = signal<InputRef | undefined>(undefined);

/** The Reader's find, while it is on show: Find Next and Find Previous step through it. */
export const findStep = signal<((by: 1 | -1) => void) | undefined>(undefined);

function runMeasurement(): void {
  try {
    Lab.runMeasurement();
  } catch (error) {
    console.error("lab: runner:", error);
  }
}

export const ACTIONS: readonly Action[] = [
  { id: "find", title: "Find", menu: "Edit", shortcut: "mod+f", run: () => react(() => searchField()?.focus()) },
  { id: "find.next", title: "Find Next", menu: "Edit", shortcut: "mod+g", run: () => findStep()?.(1) },
  { id: "find.previous", title: "Find Previous", menu: "Edit", shortcut: "mod+shift+g", run: () => findStep()?.(-1) },
  { id: "theme.scheme", title: "Toggle Color Scheme", menu: "View", shortcut: "mod+shift+l", run: toggleScheme },
  { id: "theme.contrast", title: "Cycle Contrast", menu: "View", shortcut: "mod+shift+c", run: () => react(cycleContrast) },
  { id: "theme.accent", title: "Next Accent", menu: "View", shortcut: "mod+shift+a", run: () => react(nextAccent) },
  { id: "theme.glass", title: "Toggle Glass", menu: "View", shortcut: "mod+shift+m", run: () => react(toggleGlass) },
  { id: "theme.density", title: "Toggle Density", menu: "View", shortcut: "mod+shift+d", run: () => react(toggleDensity) },
  ...SCREENS.map(
    ({ id, title }, index): Action => ({
      id: `screen.${id}`,
      title,
      menu: "Go",
      shortcut: `mod+${index + 1}`,
      run: () => goto(id),
    }),
  ),
  { id: "photo.open", title: "Open Photo", menu: "Photo", shortcut: "mod+down", run: () => photoCommands.current?.open() },
  { id: "photo.close", title: "Close Photo", menu: "Photo", shortcut: "mod+up", run: () => photoCommands.current?.close() },
  { id: "photo.previous", title: "Previous Photo", menu: "Photo", shortcut: "mod+left", run: () => photoCommands.current?.step(-1) },
  { id: "photo.next", title: "Next Photo", menu: "Photo", shortcut: "mod+right", run: () => photoCommands.current?.step(1) },
  { id: "photo.size", title: "Toggle Actual Size", menu: "Photo", shortcut: "mod+9", run: () => photoCommands.current?.actualSize() },
  { id: "photo.info", title: "Photo Info", menu: "Photo", shortcut: "mod+i", run: () => photoCommands.current?.info() },
  { id: "lab.run", title: "Run Measurement", menu: "Lab", shortcut: "mod+shift+r", run: runMeasurement },
];

/** nsh adds its own Edit menu only when no menu holds these roles, so ours does. */
const EDIT_ROLES: MenuItem[] = [
  { role: "undo" },
  { role: "redo" },
  { type: "separator" },
  { role: "cut" },
  { role: "copy" },
  { role: "paste" },
  { role: "selectAll" },
  { type: "separator" },
];

export function applicationMenu(): MenuItem[] {
  return (["Edit", "View", "Go", "Photo", "Lab"] as const).map((menu) => ({
    label: menu,
    submenu: [
      ...(menu === "Edit" ? EDIT_ROLES : []),
      ...ACTIONS.filter((action) => action.menu === menu).map(
        ({ title, shortcut, run }): MenuItem => ({ label: title, shortcut, onSelect: run }),
      ),
    ],
  }));
}

/** Gives every action its menu item (Mac) and its keys. */
export function installActions(): void {
  Menu.setApplicationMenu(applicationMenu());
  for (const { shortcut, run } of ACTIONS) keymap.bind(shortcut, run, { scope: "app" });
}
