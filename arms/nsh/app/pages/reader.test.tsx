import { expect, open, test } from "nsh/test";

const MAC = { platform: "macos", width: 1280, height: 800 } as const;
const PHONE = { platform: "ios", width: 393, height: 852, safeArea: { top: 59, bottom: 34 } } as const;

/** The app on the Reader, with the real core and corpus. */
async function reader(viewport: typeof MAC | typeof PHONE = MAC) {
  const app = await open("../App.tsx", viewport);
  if (viewport.platform === "macos") await app.press("id:nav-reader");
  else await app.press("text:Reader");
  await app.waitFor("id:reader-chapter", { timeout: 20000 });
  return app;
}

test("reader_mounts_few_rows", async () => {
  const app = await reader();
  await app.waitFor("text:Introduction");
  const mounted = app.count("id:reader-chapter");
  expect(mounted).toBeGreaterThan(0);
  expect(mounted).toBeLessThan(10);
});

test("reader_toc_jumps", async () => {
  const app = await reader();
  const target = "id:reader-body >> text:Programming a Guessing Game";
  expect(app.shows(target)).toBe(false);
  await app.press("id:reader-contents >> label:Programming a Guessing Game");
  await app.waitFor(target);
});

test("reader_find_counts", async () => {
  const app = await reader();
  await app.type("label:Search", "ownership");
  const count = () => app.texts("id:reader-find-count")[0];
  await app.waitUntil(() => /^1 of \d+$/.test(count()));
  const total = Number(count().split(" of ")[1]);
  expect(total).toBeGreaterThan(5);
  await app.press("id:reader-find-next");
  expect(count()).toBe(`2 of ${total}`);
  await app.keyboard.press("mod+shift+g");
  expect(count()).toBe(`1 of ${total}`);
  await app.press("id:reader-find-previous");
  expect(count()).toBe(`${total} of ${total}`);
});

test("reader_find_shows_the_match", async () => {
  const app = await reader();
  const shown = () => app.texts("id:reader-body").join(" ");
  expect(shown()).not.toContain("introduce you to the Cargo tool");
  await app.type("label:Search", "introduce you to the Cargo");
  await app.waitUntil(() => shown().includes("introduce you to the Cargo tool"));
});

test("reader_chart_has_365_points", async () => {
  const app = await reader();
  await app.waitFor("label:Line chart of 365 days");
});
