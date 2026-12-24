import { expect, open, test } from "nsh/test";

test("shows the core's photo count, a button and only the near rows of 10 000", async () => {
  const app = await open("./App.tsx");
  await app.waitFor("text:Hello from nsh: 10000 photos");
  await app.press("text:Pressed 0 times");
  await app.waitFor("text:Pressed 1 times");
  expect(app.texts().filter((text) => text.startsWith("Row ")).length).toBeLessThan(100);
});

test("follows a dark appearance", async () => {
  const app = await open("./App.tsx", { colorScheme: "dark" });
  await app.waitFor("text:Theme dark");
});

for (const [scheme, forced, id] of [
  ["light", "0", "light"],
  ["dark", "0", "dark"],
  ["light", "1", "light-contrast"],
  ["dark", "1", "dark-contrast"],
] as const) {
  test(`picks the ${id} token set`, async () => {
    const app = await open("./App.tsx", { colorScheme: scheme, storage: { contrast: forced } });
    await app.waitFor(`text:Theme ${id}`);
  });
}
