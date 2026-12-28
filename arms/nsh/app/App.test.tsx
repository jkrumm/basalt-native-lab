import { expect, open, test } from "nsh/test";
import tokens from "../../../tokens/out/themes.json";
import themeFile from "./theme.json";
import { theme } from "./tokens";

const MAC = { platform: "macos", width: 1280, height: 800 } as const;
const PHONE = { platform: "ios", width: 393, height: 852, safeArea: { top: 59, bottom: 34 } } as const;
const TITLES = ["Photos", "Board", "Reader", "Theme"];

/** The lab as the app calls it, recording the port's signals. */
function port(launch: object = {}) {
  const posted: string[] = [];
  const lab = {
    "Lab.launch": { screen: "photos", reset: false, photos: 10_000, cards: 800, failure: null, ...launch },
    "Lab.startStall": null,
    "Lab.ready": (screen: string) => void posted.push(`ready ${screen}`),
    "Lab.presented": () => void posted.push("presented"),
    "Lab.beforeReaction": () => void posted.push("before"),
    "Lab.increasedContrast": async () => false,
    "Reader.readerChapters": async () => [{ file: "a.md", title: "One", words: 2 }],
    "Reader.readerChapter": async () => ({ title: "One", text: "# One\n\ntext" }),
    "Reader.readerSeries": async () => [{ date: "2026-01-01", value: 1 }],
    "Photos.catalogueCount": async () => 0,
    "Photos.cataloguePage": async () => [],
  };
  return { posted, modules: { "lab-nsh": lab } };
}

test("shell_mac finds the four screens at 1280x800, through the real core", async () => {
  const app = await open("./App.tsx", MAC);
  for (const title of TITLES) {
    await app.press(`id:nav-${title.toLowerCase()}`);
    await app.waitFor(`id:page-${title.toLowerCase()}`);
  }
  for (const title of TITLES) expect(app.texts()).toContain(title);
});

test("shell_phone finds the four screens at 393x852", async () => {
  for (const title of TITLES) {
    const id = title.toLowerCase();
    const app = await open("./App.tsx", { ...PHONE, modules: port({ screen: id }).modules });
    await app.waitFor(`id:page-${id}`);
    // The navigation bar names the screen and headless does not show it: Board is told by its first column, Reader by its id.
    if (id !== "reader") expect(app.texts()).toContain(id === "board" ? "Backlog" : title);
  }
});

test("shell_phone opens the detail sheet and closes it", async () => {
  const app = await open("./App.tsx", { ...PHONE, modules: port({ screen: "reader" }).modules });
  await app.press("id:reader-open-contents");
  await app.waitFor("id:reader-contents");
  await app.back();
  await app.waitUntil(() => !app.shows("id:reader-contents"));
});

test("shell_keys go to each screen from the one action table", async () => {
  const app = await open("./App.tsx", { ...MAC, modules: port().modules });
  await app.keyboard.press("mod+2");
  await app.waitFor("id:page-board");
  await app.keyboard.press("mod+4");
  await app.waitFor("id:page-theme");
});

test("shell_port posts ready per screen and presented after each reaction", async () => {
  const { posted, modules } = port({ screen: "board" });
  const app = await open("./App.tsx", { ...MAC, modules });
  await app.waitFor("id:page-board");
  expect(posted).toEqual(["ready board"]);
  await app.press("id:nav-reader");
  await app.waitFor("id:page-reader");
  expect(posted.slice(1).sort()).toEqual(["before", "presented", "ready reader"]);
  expect(posted.indexOf("before")).toBeLessThan(posted.indexOf("presented"));
});

test("shell_port posts no ready when the lab did not open", async () => {
  const { posted, modules } = port({ failure: "no manifest" });
  const app = await open("./App.tsx", { ...MAC, modules });
  await app.waitFor("text:no manifest");
  expect(posted).toEqual([]);
});

test("shell_scheme toggles light and dark", async () => {
  const app = await open("./App.tsx", { ...MAC, modules: port({ screen: "board" }).modules, colorScheme: "light" });
  await app.waitFor("id:page-board");
  const canvas = () => app.spanStyle("id:page-board >> text:Backlog")?.color;
  const light = canvas();
  await app.press("id:scheme");
  await app.waitUntil(() => canvas() !== light);
});

test("shell_search takes text and posts presented for a keystroke", async () => {
  const { posted, modules } = port();
  const app = await open("./App.tsx", { ...MAC, modules });
  await app.waitUntil(() => posted.includes("ready photos"));
  posted.length = 0;
  await app.type("label:Search", "l");
  expect(app.value("label:Search")).toBe("l");
  // A typed key is held by lab-nsh before the field draws it, so the JS side holds it no second time: no `before`.
  expect(posted).toEqual(["presented"]);
});

test("theme.json is what tokens.ts makes of the tokens (else: make nsh-theme)", () => {
  expect(themeFile).toEqual(theme(false));
});

test("theme maps every colour role of the four sets", () => {
  for (const contrast of [false, true]) {
    const { light = {}, dark = {} } = theme(contrast).cssVars;
    for (const [scheme, vars] of [["light", light], ["dark", dark]] as const) {
      const set = tokens.sets.find(({ id }) => id === `${scheme}${contrast ? "-contrast" : ""}`);
      expect(set).toBeDefined();
      for (const [role, color] of Object.entries(set?.roles ?? {})) expect(vars[role.replaceAll(".", "-")]).toBe(color);
      for (const color of Object.values(vars)) expect(color).toMatch(/^#[0-9a-f]{6,8}$/i);
    }
  }
});
