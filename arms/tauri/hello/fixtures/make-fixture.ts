// Generates fixture.jpg: a deterministic 2048x1536 synthetic photo-like image (smooth gradients plus seeded grain), so the
// public repo carries no third-party image. Run: bun arms/tauri/hello/fixtures/make-fixture.ts
import { writeFileSync } from "node:fs";
import { dirname, join } from "node:path";

const W = 2048;
const H = 1536;
const here = dirname(new URL(import.meta.url).pathname);

let seed = 0x1ab5a17;
const rand = () => {
  seed = (seed + 0x6d2b79f5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};

const px = Buffer.alloc(W * H * 3);
for (let y = 0; y < H; y++) {
  for (let x = 0; x < W; x++) {
    const u = x / W;
    const v = y / H;
    const wave = Math.sin(u * 9 + Math.sin(v * 7)) + Math.sin(v * 11 + u * 5) + Math.sin((u + v) * 17);
    const grain = (rand() - 0.5) * 38;
    const i = (y * W + x) * 3;
    px[i] = clamp(128 + 70 * Math.sin(wave + u * 3) + grain);
    px[i + 1] = clamp(128 + 70 * Math.sin(wave * 1.3 + v * 4) + grain);
    px[i + 2] = clamp(128 + 70 * Math.sin(wave * 0.7 + (u - v) * 5) + grain);
  }
}
function clamp(n: number) {
  return Math.max(0, Math.min(255, Math.round(n)));
}

const ppm = join(here, "fixture.ppm");
writeFileSync(ppm, Buffer.concat([Buffer.from("P6\n" + W + " " + H + "\n255\n"), px]));
console.log("wrote " + ppm + "; convert: sips -s format jpeg -s formatOptions 82 fixture.ppm --out fixture.jpg; rm fixture.ppm");
