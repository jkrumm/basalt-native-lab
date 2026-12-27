// SH4: the one table of the app's actions. The menu bar and the keymap are both made from it; screen rows add theirs here.
import { effect, type InputRef, keymap, signal } from "nsh";
import { Menu, type MenuItem } from "nsh/desktop";
import { Lab } from "lab-nsh";
import { CARD_ACTIONS, type CardPort, menuOf, type Offer, offers } from "./card-actions";
import { goto, react, screen, SCREENS, toggleScheme } from "./store";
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
  menu: "Edit" | "View" | "Go" | "Photo" | "Card" | "Lab";
  shortcut?: string;
  run: () => void;
}

/** The Board's moves, set while its page is up: the shell, which the hello twin shares, never imports the board. */
export interface BoardPort extends CardPort {
  undo: () => void;
  redo: () => void;
  selected: () => number | undefined;
}
export const boardPort = signal<BoardPort | undefined>(undefined);
export const paletteOpen = signal(false);
/** A text field holds the focus: Undo and the card keys are the field's then. */
export const typing = signal(false);

/** A field holds the focus, the palette's included: the board's keys are the field's then. */
export const inText = () => typing() || paletteOpen();

function onBoard(run: (board: BoardPort) => void): () => void {
  return () => {
    const board = boardPort();
    if (board && screen() === "board" && !inText()) run(board);
  };
}

/** The card actions allowed now: on the card, else the selected one. None off the Board or while a field is open. */
export function offered(card?: number): Offer[] {
  const board = boardPort();
  if (!board || screen() !== "board" || typing()) return [];
  return offers(board, card ?? board.selected());
}

function runCard(id: string): void {
  if (!paletteOpen()) offered().find((offer) => offer.id === id)?.run();
}

function searchCards(): void {
  if (screen() !== "board") goto("board");
  react(() => paletteOpen.set(true));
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
  { id: "board.undo", title: "Undo Card Change", menu: "Edit", shortcut: "mod+z", run: onBoard((board) => board.undo()) },
  { id: "board.redo", title: "Redo Card Change", menu: "Edit", shortcut: "mod+shift+z", run: onBoard((board) => board.redo()) },
  { id: "board.search", title: "Search Cards", menu: "Edit", shortcut: "mod+k", run: searchCards },
  ...CARD_ACTIONS.map(
    ({ id, title, shortcut }): Action => ({ id: `card.${id}`, title, menu: "Card", shortcut, run: () => runCard(id) }),
  ),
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
  { role: "cut" },
  { role: "copy" },
  { role: "paste" },
  { role: "selectAll" },
  { type: "separator" },
];

/** Undo is the field's while one is typed into, the board's otherwise; the two never share the menu. */
function editRoles(): MenuItem[] {
  return inText() ? [{ role: "undo" }, { role: "redo" }, { type: "separator" }, ...EDIT_ROLES] : EDIT_ROLES;
}

/** The Card menu: the allowed card actions, so none is offered where it would do nothing. */
function cardMenu(): MenuItem[] {
  if (paletteOpen()) return [];
  return menuOf(offered());
}

export function applicationMenu(): MenuItem[] {
  return (["Edit", "View", "Go", "Photo", "Card", "Lab"] as const).map((menu) => ({
    label: menu,
    submenu: [
      ...(menu === "Edit" ? editRoles() : []),
      ...(menu === "Card" ? cardMenu() : []),
      ...ACTIONS.filter((action) => action.menu === menu && menu !== "Card" && !(inText() && /^board\.(un|re)do/.test(action.id))).map(
        ({ title, shortcut, run }): MenuItem => ({ label: title, shortcut, onSelect: run }),
      ),
    ],
  }));
}

/** Gives every action its menu item (Mac) and its keys. */
export function installActions(): void {
  effect(() => Menu.setApplicationMenu(applicationMenu()));
  for (const { shortcut, run } of ACTIONS) if (shortcut) keymap.bind(shortcut, run, { scope: "app" });
}
