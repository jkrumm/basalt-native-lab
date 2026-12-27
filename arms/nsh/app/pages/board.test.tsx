import { expect, open, test } from "nsh/test";
import { search } from "../board/search";

const MAC = { platform: "macos", width: 1280, height: 800 } as const;
const PHONE = { platform: "ios", width: 393, height: 852, safeArea: { top: 59, bottom: 34 } } as const;

/** The app on the Board, over the real core. The tests share one store, so each leaves the seeded order behind. */
async function board(viewport: typeof MAC | typeof PHONE = MAC) {
  const app = await open("../App.tsx", viewport);
  await app.keyboard.press("mod+2");
  await app.waitFor("id:column-1");
  await app.waitUntil(() => app.shows("Polish public sidebar"));
  return app;
}

type App = Awaited<ReturnType<typeof open>>;

/** A card's title and label, as its view reads. */
const face = (app: App, id: number) => app.texts(`id:card-${id}`)[0];
/** The count beside a column's title; on the iPhone the chips name the columns first. */
const count = (app: App, column: string) => app.texts()[app.texts().lastIndexOf(column) + 1];
const inColumn = (column: number, id: number) => `id:column-${column} >> id:card-${id}`;

test("board shows four columns of 200 seeded cards on the Mac", async () => {
  const app = await board();
  for (const title of ["Backlog", "Todo", "Doing", "Done"]) expect(count(app, title)).toBe("200");
});

test("board_move_persists a drag within and between columns, the keyboard move and undo and redo", async () => {
  const app = await board();
  await app.drag("id:card-1", "id:card-201");
  await app.waitFor(inColumn(2, 1));
  await app.press("id:card-1");
  await app.keyboard.press("mod+alt+right");
  await app.waitFor(inColumn(3, 1));
  await app.press("id:nav-reader");
  await app.press("id:nav-board");
  await app.waitFor(inColumn(3, 1));
  await app.keyboard.press("mod+z");
  await app.waitFor(inColumn(2, 1));
  await app.keyboard.press("mod+z");
  await app.waitFor(inColumn(1, 1));
  await app.keyboard.press("mod+shift+z");
  await app.waitFor(inColumn(2, 1));
  const reopened = await board();
  await reopened.waitFor(inColumn(2, 1));
  await reopened.keyboard.press("mod+z");
  await reopened.waitFor(inColumn(1, 1));
});

test("board_edit_persists a title typed in place, through a remount", async () => {
  const app = await board();
  const before = face(app, 1);
  await app.press("id:card-1");
  await app.press("id:card-1");
  await app.waitFor("id:card-title");
  await app.keyboard.press("mod+a");
  await app.type("id:card-title", "Ship the board");
  await app.submit("id:card-title");
  await app.waitFor(`${inColumn(1, 1)} >> text:Ship the board`);
  await app.press("id:nav-reader");
  await app.press("id:nav-board");
  await app.waitFor(`${inColumn(1, 1)} >> text:Ship the board`);
  await app.keyboard.press("mod+z");
  await app.waitUntil(() => face(app, 1) === before);
});

/** The system menu button of this label. It has no test id and no label of its own here, only its view id. */
function nativeMenu(app: App, label: string): string {
  for (let id = 1; id < 100; id++) {
    try {
      const props = app.nativeProps(`view:${id}`)?.props as { accessibilityLabel?: string } | undefined;
      if (props?.accessibilityLabel === label) return `view:${id}`;
    } catch (error) {
      // Any other view of the app throws here: it hosts no native component.
      if (!String(error).includes("not a native component")) throw error;
    }
  }
  throw new Error(`no menu button ${label}`);
}

test("estimate_badge_edit_sort", async () => {
  for (const viewport of [MAC, PHONE]) {
    const app = await board(viewport);
    const badge = (id: number) => app.texts(`id:estimate-${id}`)[0];
    /** Whether the Backlog shows these cards in this order, top to bottom. */
    const inOrder = (...ids: number[]) => {
      const tops = ids.map((id) => app.layout(`id:card-${id}`)?.y ?? NaN);
      return tops.every((top, index) => index === 0 || tops[index - 1] < top);
    };
    const set = async (id: number, text: string) => {
      await app.press(`id:estimate-${id}`);
      await app.waitFor("id:card-estimate");
      await app.clear("id:card-estimate");
      await app.type("id:card-estimate", text);
      await app.submit("id:card-estimate");
      await app.waitFor(`id:estimate-${id}`);
    };
    const before = [badge(1), badge(2)];
    await set(1, "13");
    await app.waitUntil(() => badge(1) === "13");
    await set(2, "1");
    await app.waitUntil(() => badge(2) === "1");
    await set(2, "14");
    expect(badge(2)).toBe("1");

    // The iPhone's menu is the system's, which a headless run does not draw: its button reports the choice.
    const sort = async () => {
      if (viewport === PHONE) return app.nativeEvent(nativeMenu(app, "Backlog column menu"), "select", "sort");
      await app.press("id:column-menu-1");
      await app.chooseMenuItem("Sort by estimate");
    };
    expect(inOrder(1, 2, 3)).toBe(true);
    await sort();
    await app.waitUntil(() => inOrder(2, 1, 3));
    // A step down in a sorted column is none: unsorted, the order is as seeded.
    await app.press("id:card-1");
    await app.keyboard.press("mod+alt+down");
    await sort();
    await app.waitUntil(() => inOrder(1, 2, 3));

    await set(1, "");
    await app.waitUntil(() => badge(1) === "–");
    await set(2, "");
    await app.waitUntil(() => badge(2) === "–");
    for (const _ of [1, 2, 3, 4]) await app.keyboard.press("mod+z");
    await app.waitUntil(() => badge(1) === before[0] && badge(2) === before[1]);
  }
});

test("board context menu moves, duplicates and deletes", async () => {
  const app = await board();
  await app.rightClick("id:card-1");
  await app.chooseMenuItem("Move to > Done");
  await app.waitUntil(() => count(app, "Done") === "201");
  await app.rightClick("id:card-2");
  await app.chooseMenuItem("Duplicate");
  await app.waitUntil(() => count(app, "Backlog") === "200");
  await app.rightClick("id:card-2");
  await app.chooseMenuItem("Delete");
  await app.waitUntil(() => count(app, "Backlog") === "199");
  for (const expected of ["200", "199", "200"]) {
    await app.keyboard.press("mod+z");
    await app.waitUntil(() => count(app, "Backlog") === expected);
  }
  await app.waitFor(inColumn(1, 1));
});

test("board_palette_finds_card and selects it", async () => {
  const app = await board();
  const title = app.texts()[app.texts().lastIndexOf("Doing") + 3];
  await app.keyboard.press("mod+k");
  await app.type("label:Search cards", title);
  await app.submit("label:Search cards");
  await app.waitUntil(() => !app.shows("Cards and commands"));
  await app.keyboard.press("return");
  await app.waitFor("id:card-title");
  expect(app.value("id:card-title")).toBe(title);
});

test("board keys leave the board alone while the palette is open", async () => {
  const app = await board();
  await app.rightClick("id:card-2");
  await app.chooseMenuItem("Delete");
  await app.waitUntil(() => count(app, "Backlog") === "199");
  await app.keyboard.press("mod+k");
  await app.waitFor("label:Search cards");
  await app.keyboard.press("mod+z");
  await app.wait(200);
  await app.keyboard.press("escape");
  await app.waitUntil(() => !app.shows("Cards and commands"));
  expect(count(app, "Backlog")).toBe("199");
  await app.keyboard.press("mod+z");
  await app.waitUntil(() => count(app, "Backlog") === "200");
});

test("board's palette does not outlive the page", async () => {
  const app = await board();
  await app.keyboard.press("mod+k");
  await app.waitFor("label:Search cards");
  await app.keyboard.press("mod+3");
  await app.waitFor("id:page-reader");
  await app.keyboard.press("mod+2");
  await app.waitFor("id:column-1");
  expect(app.shows("label:Search cards")).toBe(false);
});

test("board keeps a title typed but not submitted when the screen is left", async () => {
  const app = await board();
  const before = face(app, 2);
  await app.press("id:card-2");
  await app.press("id:card-2");
  await app.waitFor("id:card-title");
  await app.keyboard.press("mod+a");
  await app.type("id:card-title", "Half typed");
  await app.keyboard.press("mod+3");
  await app.waitFor("id:page-reader");
  await app.keyboard.press("mod+2");
  await app.waitFor("text:Half typed");
  await app.keyboard.press("mod+z");
  await app.waitUntil(() => face(app, 2) === before);
});

test("board on the iPhone closes the search sheet when the tab is left", async () => {
  const app = await board(PHONE);
  await app.press("label:Search Cards");
  await app.waitFor("id:search-input");
  await app.keyboard.press("mod+3");
  await app.waitFor("id:page-reader");
  await app.keyboard.press("mod+2");
  await app.waitFor("id:column-1");
  expect(app.shows("id:search-input")).toBe(false);
});

test("board search folds accents: an unaccented word finds the accented title", async () => {
  const app = await board();
  const before = face(app, 2);
  await app.press("id:card-2");
  await app.press("id:card-2");
  await app.waitFor("id:card-title");
  await app.keyboard.press("mod+a");
  await app.type("id:card-title", "Crème brûlée review");
  await app.submit("id:card-title");
  await app.waitFor(`${inColumn(1, 2)} >> text:Crème brûlée review`);
  await app.type("label:Search", "creme brulee");
  await app.waitUntil(() => count(app, "Backlog") === "1");
  expect(app.shows(inColumn(1, 2))).toBe(true);
  await app.clear("label:Search");
  await app.waitUntil(() => count(app, "Backlog") === "200");
  await app.press("id:card-2");
  await app.keyboard.press("mod+z");
  await app.waitUntil(() => face(app, 2) === before);
});

test("search ranks more matched words first", () => {
  const titles = ["Review the grid", "Native review of the grid", "Unrelated"];
  expect(search("review native grid", titles, (title) => title, 2)).toEqual([titles[1], titles[0]]);
});

test("board on the iPhone pages two columns under a chip row and searches in a sheet", async () => {
  const app = await board(PHONE);
  expect(count(app, "Backlog")).toBe("200");
  await app.press("label:Search Cards");
  await app.waitFor("id:search-input");
});

// The iPhone's context menu is the system's, which a headless run does not open (nsh tests it with `--target ios` only).
