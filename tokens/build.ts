// Builds tokens/out from tokens/dtcg (basalt-ui's committed export): Swift, Uniwind and Rust outputs.
//   bun tokens/build.ts [--out <dir>]    default dir: tokens/out
import { mkdir, writeFile } from "node:fs/promises";
import { dirname, join, resolve } from "node:path";
import { readExport, resolveSets } from "./src/read";
import { rustOutput } from "./src/rust";
import { swiftOutput } from "./src/swift";
import { uniwindOutput } from "./src/uniwind";

const ROOT = import.meta.dir;

/**
 * Whether light-contrast and dark-contrast come from the export. False while plan row nl-tok-contrast is open: both sets
 * ship now as flagged copies (pending) so every consumer wires four sets at once, and that row flips this.
 */
export const USE_CONTRAST = false;

export const OUTPUTS = ["swift/BasaltTokens.swift", "uniwind/themes.css", "themes.json"] as const;

export async function buildOutputs(opts: { dtcgDir: string; useContrast: boolean }): Promise<Record<string, string>> {
  const exp = await readExport(opts.dtcgDir);
  const sets = resolveSets(exp, { useContrast: opts.useContrast });
  return {
    "swift/BasaltTokens.swift": swiftOutput(sets, exp.provenance),
    "uniwind/themes.css": uniwindOutput(sets, exp.provenance),
    "themes.json": rustOutput(sets),
  };
}

if (import.meta.main) {
  const flag = Bun.argv.indexOf("--out");
  const out = resolve(flag > 0 ? Bun.argv[flag + 1] : join(ROOT, "out"));
  const files = await buildOutputs({ dtcgDir: join(ROOT, "dtcg"), useContrast: USE_CONTRAST });
  for (const [name, text] of Object.entries(files)) {
    const path = join(out, name);
    await mkdir(dirname(path), { recursive: true });
    await writeFile(path, text);
  }
  console.log(`tokens: wrote ${Object.keys(files).length} files to ${out}`);
}
