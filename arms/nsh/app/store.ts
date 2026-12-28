// What every screen shares: the launch, the screen on show, the search text, and the port's two signals.
import { colorScheme, effect, type JSX, signal, Storage } from "nsh";
import { Lab } from "lab-nsh";
import { setScheme } from "./theme";

export const SCREENS = [
  { id: "photos", title: "Photos", symbol: "photo.on.rectangle" },
  { id: "board", title: "Board", symbol: "rectangle.split.3x1" },
  { id: "reader", title: "Reader", symbol: "book" },
  { id: "theme", title: "Theme", symbol: "paintpalette" },
] as const;

export type ScreenId = (typeof SCREENS)[number]["id"];

/** What the lab opened with. Runs before the first render. */
export const launch = Lab.launch();
Lab.startStall();
Lab.holdTypedKeys();
if (launch.reset) Storage.clear().catch((error: Error) => console.error("--lab-reset:", error.message));

export const screen = signal<ScreenId>(SCREENS.find(({ id }) => id === launch.screen)?.id ?? "photos");
export const query = signal("");

const searched: (() => void)[] = [];
/** Calls `listener` after every change of the search text, in the same reaction. */
export function onSearch(listener: () => void): void {
  searched.push(listener);
}

/** Runs the reaction to a typed key. Under `--lab-control input-delay` the key is held before the field draws it (`Lab.holdTypedKeys`), so it is not held again here. */
export function reactTyped(reaction: () => void): void {
  reaction();
  Lab.presented();
}

export function search(text: string): void {
  reactTyped(() => {
    query.set(text);
    for (const listener of searched) listener();
  });
}

/** A screen's detail on the iPhone, shown in the one sheet of the shell. */
export interface Detail {
  title: string;
  body: () => JSX.Element;
}
export const detail = signal<Detail | null>(null);

/** Runs the reaction to an input: every visible one goes through here, so `lab.presented` marks the frame that shows it. */
export function react(reaction: () => void): void {
  Lab.beforeReaction();
  reaction();
  Lab.presented();
}

/**
 * Posts `lab.ready` for a screen each time it is on show with its content laid out. A screen calls it once while it
 * renders and says in `laidOut` when its data is there.
 */
export function announceReady(id: ScreenId, laidOut: () => boolean = () => true): void {
  effect(() => {
    if (screen() === id && laidOut() && !launch.failure) Lab.ready(id);
  });
}

export function goto(id: ScreenId): void {
  react(() => screen.set(id));
}

export function toggleScheme(): void {
  react(() => setScheme(colorScheme() === "dark" ? "light" : "dark"));
}
