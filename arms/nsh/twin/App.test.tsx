import { expect, open, test } from "nsh/test";

test("shell_twin starts the arm's shell with empty pages and no core", async () => {
  const app = await open("./App.tsx", { platform: "macos", width: 1280, height: 800 });
  await app.waitFor("id:page-photos");
  await app.press("id:nav-board");
  await app.waitFor("id:page-board");
  expect(app.count("id:page-photos")).toBe(0);
});
