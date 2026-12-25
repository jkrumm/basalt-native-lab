// What arms/nsh/testability/headless.sh prints: the arm's tree, its accessibility tree and one scripted input.
import { open, test } from "nsh/test";

const SHELLS = {
  mac: { platform: "macos", width: 1280, height: 800 },
  phone: { platform: "ios", width: 393, height: 852, safeArea: { top: 59, bottom: 34 } },
} as const;

for (const [name, viewport] of Object.entries(SHELLS)) {
  const start = async () => {
    const app = await open("./App.tsx", viewport);
    await app.waitFor("id:page-photos");
    return app;
  };
  test(`headless ${name} tree`, async () => {
    console.log("LAB", JSON.stringify((await start()).layoutTree()));
  });
  test(`headless ${name} a11y`, async () => {
    console.log("LAB", JSON.stringify((await start()).accessibility()));
  });
  test(`headless ${name} input`, async () => {
    const app = await start();
    await app.keyboard.press("mod+2");
    await app.waitFor("id:page-board");
    console.log("LAB", JSON.stringify(app.texts()));
  });
}
