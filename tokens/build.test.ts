import { describe, expect, test } from "bun:test";
import { mkdtemp, readFile, writeFile, cp } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { OUTPUTS, USE_CONTRAST, buildOutputs } from "./build";
import { readExport, resolveSets, type ThemeSet } from "./src/read";

const DTCG = join(import.meta.dir, "dtcg");
const OUT = join(import.meta.dir, "out");

const built = await buildOutputs({ dtcgDir: DTCG, useContrast: USE_CONTRAST });
const themes = JSON.parse(built["themes.json"]) as { version: number; sets: ThemeSet[] };
const byId = (id: string) => themes.sets.find((s) => s.id === id) as ThemeSet;

/** The body of one `@variant <id> { ... }` block of themes.css. */
function variantBlock(css: string, id: string): string {
  const start = css.indexOf(`@variant ${id} {`);
  if (start < 0) throw new Error(`no @variant ${id}`);
  return css.slice(start, css.indexOf("\n    }", start));
}

describe("sets", () => {
  test("four sets ship, none flagged pending", () => {
    expect(themes.sets.map((s) => s.id)).toEqual(["light", "dark", "light-contrast", "dark-contrast"]);
    expect(themes.sets.filter((s) => s.pending)).toEqual([]);
  });

  test("the contrast sets keep their scheme and carry the increased flag", () => {
    expect(byId("light-contrast").scheme).toBe("light");
    expect(byId("dark-contrast").scheme).toBe("dark");
    expect(byId("light-contrast").contrast).toBe("increased");
    expect(byId("dark-contrast").contrast).toBe("increased");
  });

  test("the export's own contrast contexts replace the copies when taken", async () => {
    const sets = resolveSets(await readExport(DTCG), { useContrast: true });
    expect(sets.filter((s) => s.pending)).toHaveLength(0);
    const lc = sets.find((s) => s.id === "light-contrast") as ThemeSet;
    expect(lc.roles["ink.ink-muted"]).not.toBe(byId("light").roles["ink.ink-muted"]);
    // Roles the contrast export does not override keep the base value.
    expect(lc.roles["surface.canvas"]).toBe(byId("light").roles["surface.canvas"]);
    // The export's contrast files add accent chart roles the base files lack: a contrast set keeps its base's roles only.
    expect(Object.keys(lc.roles).sort()).toEqual(Object.keys(byId("light").roles).sort());
  });
});

/** WCAG 2.x contrast ratio of two #rrggbb colours. */
function luminance(hex: string): number {
  const [r, g, b] = [1, 3, 5].map((i) => {
    const c = parseInt(hex.slice(i, i + 2), 16) / 255;
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
function ratio(a: string, b: string): number {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
}

describe("contrast", () => {
  for (const id of ["light-contrast", "dark-contrast"]) {
    test(`${id}: ink, ink-muted and ink-faint reach 7:1 on canvas and card`, () => {
      const roles = byId(id).roles;
      const below: Record<string, number> = {};
      for (const ink of ["ink.ink", "ink.ink-muted", "ink.ink-faint"]) {
        for (const bg of ["surface.canvas", "surface.card"]) {
          const r = ratio(roles[ink], roles[bg]);
          if (r < 7) below[`${ink} on ${bg}`] = Number(r.toFixed(2));
        }
      }
      expect(below).toEqual({});
    });
  }
});

describe("outputs", () => {
  test("every light and dark role hex is in the Swift, Uniwind and Rust outputs", () => {
    for (const id of ["light", "dark"]) {
      const set = byId(id);
      const block = variantBlock(built["uniwind/themes.css"], id);
      for (const [role, hex] of Object.entries(set.roles)) {
        expect(built["themes.json"]).toContain(`"${role}": "${hex}"`);
        expect(block).toContain(`--color-${role.replaceAll(".", "-")}: ${hex};`);
        expect(built["swift/BasaltTokens.swift"]).toContain(`0x${hex.slice(1)}`);
      }
    }
  });

  test("Swift reads each role in its slot: light, dark, lightContrast, darkContrast", () => {
    const swift = built["swift/BasaltTokens.swift"];
    const hex = (id: string) => byId(id).roles["brand.brand"].slice(1);
    expect(swift).toContain(`public static let brand = BasaltTokens.dynamic(light: 0x${hex("light")}, dark: 0x${hex("dark")}, lightContrast: 0x${hex("light-contrast")}, darkContrast: 0x${hex("dark-contrast")})`);
  });

  test("scalars convert: rem to points, ms to seconds, unitless stays", () => {
    const swift = built["swift/BasaltTokens.swift"];
    expect(swift).toContain("public static let radiusCard: CGFloat = 14");
    expect(swift).toContain("public static let sizeCtlH: CGFloat = 28");
    expect(swift).toContain("public static let durFast: TimeInterval = 0.15");
    expect(swift).toContain("public static let easeStandard: CubicBezier = CubicBezier(x1: 0.4, y1: 0, x2: 0.2, y2: 1)");
    const css = built["uniwind/themes.css"];
    expect(css).toContain("--text-md--line-height: 1.25rem;");
    expect(css).toContain("--ease-standard: cubic-bezier(0.4, 0, 0.2, 1);");
    expect(themes.sets[0].scalars["text.display.line-height"]).toEqual({ kind: "number", value: 1 });
  });

  test("Uniwind lists the contrast themes for extraThemes and defines every set", () => {
    const css = built["uniwind/themes.css"];
    expect(css).toContain("extraThemes: ['light-contrast', 'dark-contrast']");
    for (const id of ["light", "dark", "light-contrast", "dark-contrast"]) expect(css).toContain(`@variant ${id} {`);
  });
});

describe("export", () => {
  test("an alias value is refused, the export holds resolved values", async () => {
    const dir = await mkdtemp(join(tmpdir(), "tokens-test-"));
    await cp(DTCG, dir, { recursive: true });
    const path = join(dir, "dark.tokens.json");
    const file = JSON.parse(await readFile(path, "utf8"));
    file.surface.canvas.$value = "{surface.card}";
    await writeFile(path, JSON.stringify(file));
    await expect(readExport(dir)).rejects.toThrow("is an alias");
  });
});

describe("drift", () => {
  test("tokens/out is what the committed export builds", async () => {
    for (const name of OUTPUTS) expect(await readFile(join(OUT, name), "utf8")).toBe(built[name]);
  });
});
