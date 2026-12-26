import { expect, open, test } from "nsh/test";
import tokens from "../../../../tokens/out/themes.json";

const MAC = { platform: "macos", width: 1280, height: 800 } as const;
const PHONE = { platform: "ios", width: 393, height: 852, safeArea: { top: 59, bottom: 34 } } as const;

/** The lab as the app calls it, open on the Theme screen. */
function lab(increasedContrast = false) {
  return {
    "lab-nsh": {
      "Lab.launch": { screen: "theme", reset: false, photos: 10_000, cards: 800, failure: null },
      "Lab.startStall": null,
      "Lab.ready": () => {},
      "Lab.presented": () => {},
      "Lab.beforeReaction": () => {},
      "Lab.increasedContrast": async () => increasedContrast,
    },
  };
}

/** A role of a token set, as a style reads it back. */
function role(set: string, name: string): string {
  const roles: Record<string, string> = tokens.sets.find(({ id }) => id === set)?.roles ?? {};
  return `${roles[name]}ff`;
}

async function screen(options: Partial<typeof MAC | typeof PHONE> & { contrast?: boolean } = {}) {
  const { contrast, ...viewport } = options;
  const app = await open("../App.tsx", { ...MAC, ...viewport, modules: lab(contrast), colorScheme: "light" });
  await app.waitFor("id:page-theme");
  const fill = (selector: string) => app.viewStyle(selector)?.backgroundColor;
  const swatch = (name: string) => fill(`id:theme-role-${name}`);
  const shows = (expected: () => boolean) => app.waitUntil(expected);
  return { app, fill, swatch, shows };
}

test("theme_scheme_switch", async () => {
  const { app, swatch, shows } = await screen();
  expect(swatch("surface.canvas")).toBe(role("light", "surface.canvas"));
  await app.press("id:theme-scheme-dark");
  await shows(() => swatch("surface.canvas") === role("dark", "surface.canvas"));
  await app.press("id:theme-scheme-light");
  await shows(() => swatch("surface.canvas") === role("light", "surface.canvas"));
  await app.press("id:theme-scheme-dark");
  await app.press("id:theme-scheme-system");
  await shows(() => swatch("surface.canvas") === role("light", "surface.canvas"));
});

test("theme_accent_follows", async () => {
  const { app, fill, swatch, shows } = await screen();
  await app.press("id:theme-accent-violet");
  await shows(() => swatch("brand.brand-fill") === role("light", "accent.violet.brand-fill"));
  // Outside the page too: the selected item of the sidebar.
  expect(fill("id:nav-theme")).toBe(role("light", "accent.violet.brand-fill"));
  expect(swatch("status.info")).toBe(role("light", "accent.violet.info"));
  await app.press("id:theme-accent-blue");
  await shows(() => fill("id:nav-theme") === role("light", "brand.brand-fill"));
  expect(swatch("status.info")).toBe(role("light", "status.info"));
});

test("theme_contrast_picks_set", async () => {
  const { app, swatch, shows } = await screen({ contrast: true });
  const muted = "ink.ink-muted";
  // Following the system, which asks for more contrast.
  await shows(() => swatch(muted) === role("light-contrast", muted));
  await app.press("id:theme-contrast-off");
  await shows(() => swatch(muted) === role("light", muted));
  await app.press("id:theme-contrast-on");
  await shows(() => swatch(muted) === role("light-contrast", muted));
  await app.press("id:theme-scheme-dark");
  await shows(() => swatch(muted) === role("dark-contrast", muted));
  await app.press("id:theme-contrast-system");
  await shows(() => swatch(muted) === role("dark-contrast", muted));
});

test("theme_density_scales", async () => {
  const { app, shows } = await screen();
  const height = (selector: string) => app.layout(selector)?.height;
  const scaled = ["id:theme-scheme-light", "id:nav-theme", "id:scheme", "label:Search"];
  for (const selector of scaled) expect(height(selector)).toBe(32);
  await app.press("id:theme-density-compact");
  await shows(() => height("id:theme-scheme-light") === 28);
  for (const selector of scaled) expect(height(selector)).toBe(28);
  await app.press("id:theme-density-regular");
  await shows(() => height("id:theme-scheme-light") === 32);
});

test("theme_glass_fills", async () => {
  const { app, fill, shows } = await screen();
  const surfaces = ["id:theme-controls", "id:sidebar", "id:toolbar"];
  for (const selector of surfaces) expect(fill(selector)).toBe(undefined);
  await app.press("id:theme-glass-solid");
  await shows(() => fill("id:theme-controls") === role("light", "surface.raised"));
  expect(fill("id:sidebar")).toBe(role("light", "surface.inset"));
  expect(fill("id:toolbar")).toBe(role("light", "surface.canvas"));
});

test("theme_keys run every choice from the action table", async () => {
  const { app, fill, swatch, shows } = await screen();
  await app.keyboard.press("mod+shift+a");
  await shows(() => swatch("brand.brand-fill") === role("light", "accent.violet.brand-fill"));
  await app.keyboard.press("mod+shift+c");
  await shows(() => swatch("ink.ink-muted") === role("light-contrast", "ink.ink-muted"));
  await app.keyboard.press("mod+shift+m");
  await shows(() => fill("id:theme-controls") === role("light-contrast", "surface.raised"));
  await app.keyboard.press("mod+shift+d");
  await shows(() => app.layout("id:theme-scheme-light")?.height === 28);
});

test("theme_phone shows the preview and every control", async () => {
  const { app } = await screen(PHONE);
  for (const name of ["scheme-system", "contrast-system", "accent-teal", "glass-solid", "density-regular"]) {
    expect(app.layout(`id:theme-${name}`)?.clipped).toBe(false);
  }
  expect(app.count("id:theme-role-surface.canvas")).toBe(1);
  expect(app.count("id:theme-type-display")).toBe(1);
});
