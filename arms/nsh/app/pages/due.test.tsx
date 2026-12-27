import { expect, open, test } from "nsh/test";
import { CARD_ACTIONS } from "../card-actions";
import { badge, dayOf, plusDays } from "../due";

const MAC = { platform: "macos", width: 1280, height: 800 } as const;
const PHONE = { platform: "ios", width: 393, height: 852, safeArea: { top: 59, bottom: 34 } } as const;
type App = Awaited<ReturnType<typeof open>>;

/** The app over the real core, with the notification center's part recorded. */
async function lab(viewport: typeof MAC | typeof PHONE = MAC) {
  const synced: { id: number; day: string }[][] = [];
  const app = await open("../App.tsx", {
    ...viewport,
    modules: {
      "lab-nsh": {
        "Reminders.sync": async (wanted: { id: number; day: string }[]) => {
          synced.push(wanted);
          return wanted.length;
        },
      },
    },
  });
  await app.keyboard.press("mod+2");
  await app.waitFor("id:column-1");
  await app.waitFor("id:card-1");
  return { app, synced };
}

/** The palette's rows by name; a recycled list keeps no order in the tree. */
function options(app: App): string[] {
  const names: string[] = [];
  const walk = (node: { role?: string; name?: string; children?: unknown[] }) => {
    if (node.role === "option" && node.name) names.push(node.name);
    for (const child of node.children ?? []) walk(child as typeof node);
  };
  for (const root of [app.accessibility()].flat()) walk(root as Parameters<typeof walk>[0]);
  return names;
}

const today = () => dayOf(new Date());
const dated = (app: App, id: number) => app.count(`id:due-${id}`) > 0;
const due = async (app: App, id: number, day: string) => {
  // A dated card opens the control from its badge; a second press on a selected card would edit its title.
  if (dated(app, id)) await app.press(`id:due-${id}`);
  else {
    await app.press(`id:card-${id}`);
    await app.keyboard.press("mod+shift+e");
  }
  await app.waitFor("id:due-save");
  await app.nativeEvent("id:due-picker", "change", { value: day });
  await app.press("id:due-save");
  await app.waitUntil(() => app.texts(`id:due-${id}`)[0] === badge(day));
};

test("a due date is set, changed, cleared, undone and redone, and the pending notifications follow", async () => {
  for (const viewport of [MAC, PHONE]) {
    const { app, synced } = await lab(viewport);
    const pending = (id: number) => synced.at(-1)?.find((reminder) => reminder.id === id)?.day;
    expect(dated(app, 1)).toBe(false);
    // Near enough to be among the 64 earliest of the seeded dates.
    const later = plusDays(today(), 2);
    await due(app, 1, later);
    await app.waitUntil(() => pending(1) === later);
    await due(app, 1, plusDays(today(), -1));
    await app.waitUntil(() => pending(1) === undefined);
    await app.press("id:due-1");
    await app.waitFor("id:due-clear");
    await app.press("id:due-clear");
    await app.waitUntil(() => !dated(app, 1));
    for (const _ of [1, 2]) await app.keyboard.press("mod+z");
    await app.waitUntil(() => pending(1) === later);
    await app.keyboard.press("mod+shift+z");
    await app.waitUntil(() => pending(1) === undefined);
    await app.keyboard.press("mod+z");
    await app.waitUntil(() => pending(1) === later);
    await app.keyboard.press("mod+z");
    await app.waitUntil(() => !dated(app, 1));
  }
});

test("the Due screen lists the groups and a row opens the Board on its card", async () => {
  const { app } = await lab();
  await app.keyboard.press("mod+5");
  await app.waitFor("id:page-due");
  await app.waitUntil(() => app.shows("Overdue"));
  // The seed dates card 5 seven days back, the earliest there is.
  await app.press("id:due-row-5");
  await app.waitFor("id:column-1");
  await app.waitFor("id:card-5");
});

test("every card action is offered by the context menu, the palette and its shortcut", async () => {
  const { app } = await lab();
  // Card 202 stands second in Todo: every direction is open to it.
  await app.rightClick("id:card-202");
  const labels = (app.menu() ?? []).map(({ label }) => label);
  for (const action of CARD_ACTIONS) {
    if (action.id === "move") expect(labels).toContain("Move to > Done");
    else expect(labels).toContain(action.title);
  }
  await app.closeMenu();
  await app.keyboard.press("mod+k");
  await app.waitFor("label:Search cards");
  for (const action of CARD_ACTIONS) {
    const name = action.id === "move" ? "Move to Done" : action.title;
    await app.clear("label:Search cards");
    await app.type("label:Search cards", name);
    await app.waitUntil(() => options(app).includes(name)).catch(() => expect(options(app)).toContain(name));
  }
  await app.keyboard.press("escape");
  await app.keyboard.press("escape");
  await app.waitUntil(() => !app.shows("Cards and commands"));
  await app.keyboard.press("mod+shift+e");
  await app.waitFor("id:due-save");
});
