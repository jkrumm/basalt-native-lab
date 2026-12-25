// Builds the blind rating set of a campaign from its frames (scripts/rating-set.sh).
//   bun harness/owner/rating-set.ts <results/campaign> <set out dir> <campaign> [seed]
// Reads frames/{mac,phone}/<arm>/<screen>.png, leaves out the hello twins, pairs the arms of one platform and screen, shuffles with a recorded seed,
// repeats 20 % of the pairs with the sides swapped, and renames every image to a random id. The set names no arm;
// rating/rating-key.json (never pushed) holds the mapping.
import { copyFileSync, existsSync, mkdirSync, readdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";

export type Frame = { platform: string; screen: string; arm: string; path: string };
export type Pair = { id: string; platform: string; left: string; right: string; repeat: string | null };

/** mulberry32: the same seed gives the same set. */
export function random(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = Math.imul(a ^ (a >>> 15), a | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function shuffle<T>(items: T[], rand: () => number): T[] {
  const out = [...items];
  for (let i = out.length - 1; i > 0; i--) {
    const j = Math.floor(rand() * (i + 1));
    [out[i], out[j]] = [out[j]!, out[i]!];
  }
  return out;
}

export function makeSet(frames: Frame[], seed: number) {
  const rand = random(seed);
  const sorted = [...frames].sort((a, b) => a.path.localeCompare(b.path));
  // digits only: an id can spell no arm name
  const names = new Map<Frame, string>();
  const used = new Set<string>();
  for (const frame of sorted) {
    let name: string;
    do name = String(Math.floor(rand() * 1e8)).padStart(8, "0") + ".png";
    while (used.has(name));
    used.add(name);
    names.set(frame, name);
  }
  const groups = Map.groupBy(sorted, (f) => `${f.platform}/${f.screen}`);
  const base: [Frame, Frame][] = [];
  for (const group of groups.values()) {
    for (let i = 0; i < group.length; i++) {
      for (let j = i + 1; j < group.length; j++) {
        base.push(rand() < 0.5 ? [group[i]!, group[j]!] : [group[j]!, group[i]!]);
      }
    }
  }
  const drawn = base.map(([a, b], i) => ({ id: `p${i + 1}`, platform: a.platform, left: names.get(a)!, right: names.get(b)!, repeat: null as string | null }));
  const repeats = shuffle(drawn, rand)
    .slice(0, Math.round(base.length * 0.2))
    .map((p, i) => ({ ...p, id: `p${base.length + i + 1}`, left: p.right, right: p.left, repeat: p.id }));
  // ids follow the shown order, so an id does not say which pair is a repeat
  const order = shuffle([...drawn, ...repeats], rand);
  const renamed = new Map(order.map((p, i) => [p.id, `p${i + 1}`]));
  const pairs: Pair[] = order.map((p) => ({ ...p, id: renamed.get(p.id)!, repeat: p.repeat && renamed.get(p.repeat)! }));
  const images = Object.fromEntries(sorted.map((f) => [names.get(f)!, { arm: f.arm, platform: f.platform, screen: f.screen }]));
  return { pairs, images, sources: sorted.map((f) => ({ from: f.path, to: names.get(f)! })) };
}

export function findFrames(dir: string): Frame[] {
  const frames: Frame[] = [];
  for (const platform of ["mac", "phone"]) {
    const at = join(dir, "frames", platform);
    if (!existsSync(at)) continue;
    for (const arm of readdirSync(at, { withFileTypes: true })) {
      // a hello twin is the floor of its stack, not an app to rate
      if (!arm.isDirectory() || arm.name.endsWith("-hello")) continue;
      for (const file of readdirSync(join(at, arm.name))) {
        if (file.endsWith(".png")) frames.push({ platform, arm: arm.name, screen: file.slice(0, -4), path: join(at, arm.name, file) });
      }
    }
  }
  return frames;
}

if (import.meta.main) {
  const [dir, out, campaign, seedText] = process.argv.slice(2);
  if (!dir || !out || !campaign) throw new Error("usage: rating-set.ts <results/campaign> <out> <campaign> [seed]");
  const seed = seedText ? Number(seedText) : crypto.getRandomValues(new Uint32Array(1))[0]!;
  if (!Number.isInteger(seed)) throw new Error(`seed ${seedText} is not a whole number`);
  const set = makeSet(findFrames(dir), seed);
  if (set.pairs.length === 0) throw new Error(`no pair: ${dir}/frames holds no screen that two arms of a platform share`);
  mkdirSync(join(out, "images"), { recursive: true });
  for (const { from, to } of set.sources) copyFileSync(from, join(out, "images", to));
  writeFileSync(join(out, "set.js"), `globalThis.LAB_SET = ${JSON.stringify({ campaign, pairs: set.pairs })};\n`);
  mkdirSync(join(dir, "rating"), { recursive: true });
  writeFileSync(join(dir, "rating", "rating-key.json"), JSON.stringify({ campaign, seed, images: set.images, pairs: set.pairs }, null, 2) + "\n");
  console.log(`rating-set: ${set.pairs.length} pairs, seed ${seed}`);
}
