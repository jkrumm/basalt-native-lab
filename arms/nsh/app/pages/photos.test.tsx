import { expect, open, test } from "nsh/test";

const MAC = { platform: "macos", width: 1280, height: 800 } as const;

/** 10,000 photos behind the port; headless decodes no image, so the files need not exist. */
function port(titles: Record<number, string> = {}) {
  const photos = Array.from({ length: 10_000 }, (_, i) => ({
    id: `p${i}`,
    url: "",
    sha256: "",
    bytes: 1,
    author: `Author ${i}`,
    authorUrl: "https://example.com/author",
    landingUrl: "https://example.com/photo",
    licence: "https://example.com/licence",
    title: titles[i] ?? `Photo ${i}`,
  }));
  return {
    "lab-nsh": {
      "Lab.launch": { screen: "photos", reset: false, photos: photos.length, cards: 0, failure: null },
      "Lab.startStall": null,
      "Lab.ready": () => {},
      "Lab.presented": () => {},
      "Lab.beforeReaction": () => {},
      "Lab.increasedContrast": async () => false,
      "Photos.catalogueCount": async () => photos.length,
      "Photos.cataloguePage": async () => photos,
      "Photos.thumbPath": async (id: string) => `/tmp/${id}.jpg`,
    },
  };
}

const grid = async (size: { platform?: "macos" | "ios"; width: number; height: number }) => {
  const app = await open("../App.tsx", { ...MAC, ...size, modules: port() });
  await app.waitFor("label:Photo 0, by Author 0");
  return app;
};

interface Node {
  testID?: string | null;
  frame: { x: number; y: number; width: number; height: number };
  children: Node[];
}

const cells = (nodes: Node[]): Node["frame"][] =>
  nodes.flatMap((node) => [...(node.testID === "photo-cell" ? [node.frame] : []), ...cells(node.children)]);

/** How many cells share the top row, and their width. */
function firstRow(tree: Node[]) {
  // Below the toolbar: a recycled cell the list holds off screen is not on show.
  const all = cells(tree).filter(({ y }) => y >= 52);
  const top = Math.min(...all.map(({ y }) => y));
  const row = all.filter(({ y }) => y === top);
  return { columns: row.length, width: row[0].width };
}

test("photos_grid_virtualized mounts under 400 of 10,000 cells", async () => {
  const app = await grid(MAC);
  expect(app.count("id:photo-cell")).toBeLessThan(400);
  await app.scroll("id:photo-grid", 4000);
  expect(app.count("id:photo-cell")).toBeLessThan(400);
  expect(app.count("label:Photo 0, by Author 0")).toBe(0);
});

test("photos_columns_follow_width", async () => {
  const app = await grid({ width: 1280, height: 800 });
  // 1280 less the 200 sidebar leaves 1080: seven cells of at least 140 with 4 between them.
  expect(firstRow(app.layoutTree()).columns).toBe(7);
  await app.setViewport(900, 800);
  await app.waitUntil(() => firstRow(app.layoutTree()).columns === 4);
  expect(firstRow(app.layoutTree()).width).toBeGreaterThan(139);
});

test("photos_select_range selects with shift and toggles with command", async () => {
  const app = await grid(MAC);
  const cell = (i: number) => `label:Photo ${i}, by Author ${i}`;
  const selected = () => [0, 1, 2, 3, 4].filter((i) => app.count(`${cell(i)} >> id:photo-selected`) === 1);
  await app.press(cell(1));
  await app.keyboard.down("shift");
  await app.press(cell(3));
  await app.keyboard.up("shift");
  expect(selected()).toEqual([1, 2, 3]);
  await app.keyboard.down("mod");
  await app.press(cell(2));
  await app.press(cell(4));
  await app.keyboard.up("mod");
  expect(selected()).toEqual([1, 3, 4]);
});

test("opening a photo on the iPhone does not select it", async () => {
  const app = await grid({ platform: "ios", width: 390, height: 844 });
  await app.press("label:Photo 1, by Author 1");
  await app.press("id:viewer-close");
  expect(app.count("id:photo-selected")).toBe(0);
});

test("a search drops what it hides from the selection", async () => {
  const app = await grid(MAC);
  await app.press("label:Photo 1, by Author 1");
  expect(app.count("id:photo-selected")).toBe(1);
  await app.type("label:Search", "Photo 2");
  await app.clear("label:Search");
  await app.waitFor("label:Photo 1, by Author 1");
  expect(app.count("id:photo-selected")).toBe(0);
});

test("a search finds an accented title by its unaccented spelling, and the reverse", async () => {
  const app = await open("../App.tsx", { ...MAC, modules: port({ 1: "Zürich", 2: "Zurich" }) });
  await app.waitFor("label:Zürich, by Author 1");
  for (const text of ["zurich", "ZÜRICH"]) {
    await app.type("label:Search", text);
    await app.waitUntil(() => app.count("label:Photo 0, by Author 0") === 0);
    expect(app.count("label:Zürich, by Author 1")).toBe(1);
    expect(app.count("label:Zurich, by Author 2")).toBe(1);
    await app.clear("label:Search");
    await app.waitFor("label:Photo 0, by Author 0");
  }
});
