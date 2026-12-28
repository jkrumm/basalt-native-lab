import { afterAll, expect, test } from "bun:test";
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { $ } from "bun";
import { type Frame, makeSet } from "../rating-set.ts";
import "../pages/common.js";
import "../pages/landing.js";
import "../pages/rating.js";
import "../pages/voiceover.js";
import "./fixtures/set.js";

const g = globalThis as any;
const root = resolve(import.meta.dir, "../../..");
const temps: string[] = [];
const temp = () => temps[temps.push(mkdtempSync(join(tmpdir(), "lab-owner-test-"))) - 1]!;
afterAll(() => temps.forEach((d) => rmSync(d, { recursive: true, force: true })));

// five screens of two platforms' worth of arms: 5 x 1 + 5 x 1 = 10 base pairs
const frames: Frame[] = ["mac", "phone"].flatMap((platform) =>
  ["a", "b"].flatMap((arm) => [1, 2, 3, 4, 5].map((n) => ({ platform, arm, screen: `s${n}`, path: `/${platform}/${arm}/s${n}.png` }))),
);

test("10 base pairs give exactly 2 repeats, the sides swapped", () => {
  const { pairs, images } = makeSet(frames, 7);
  const repeats = pairs.filter((p) => p.repeat);
  expect(pairs.length).toBe(12);
  expect(repeats.length).toBe(2);
  for (const again of repeats) {
    const first = pairs.find((p) => p.id === again.repeat)!;
    expect([again.left, again.right]).toEqual([first.right, first.left]);
  }
  for (const p of pairs) {
    const [a, b] = [images[p.left]!, images[p.right]!];
    expect([a.platform, a.screen]).toEqual([b.platform, b.screen]);
    expect(a.arm).not.toBe(b.arm);
  }
});

test("a seed repeats its set and another seed orders it differently", () => {
  const shown = (seed: number) => {
    const { pairs, images } = makeSet(frames, seed);
    return pairs.map((p) => `${images[p.left]!.platform}/${images[p.left]!.screen}/${images[p.left]!.arm}`);
  };
  expect(shown(1)).toEqual(shown(1));
  expect(shown(1)).not.toEqual(shown(2));
});

test("the script writes a set without arm names and keeps the key beside the frames", async () => {
  const dir = temp(), out = temp();
  for (const arm of ["swift-mac", "tauri-cef", "swift-mac-hello"]) {
    mkdirSync(join(dir, "frames/mac", arm), { recursive: true });
    writeFileSync(join(dir, "frames/mac", arm, "photos-light.png"), arm);
  }
  await $`bun ${join(root, "harness/owner/rating-set.ts")} ${dir} ${out} campaign-0 5`.quiet();
  const set = readFileSync(join(out, "set.js"), "utf8");
  expect(set).not.toMatch(/rune|swift|tauri|expo|cef|wry/);
  const key = JSON.parse(readFileSync(join(dir, "rating/rating-key.json"), "utf8"));
  expect(key.seed).toBe(5);
  expect(key.pairs.length).toBe(1);
  expect(Object.values<any>(key.images).map((i) => i.arm).sort()).toEqual(["swift-mac", "tauri-cef"]);
  const [image, { arm }] = Object.entries<any>(key.images)[0]!;
  expect(readFileSync(join(out, "images", image), "utf8")).toBe(arm);
});

test("saved ratings hold 4 answers a pair, and Save waits for all of them", () => {
  const set = g.LAB_SET;
  const answers = Object.fromEntries(set.pairs.map((p: any) => [p.id, { native: "A", calm: "B", density: "tie", polish: "A" }]));
  expect(g.LabRating.missing(set, {})).toBe(set.pairs.length);
  expect(g.LabRating.missing(set, answers)).toBe(0);
  for (const pair of g.LabRating.saved(set, answers).pairs) expect(Object.keys(pair.answers).length).toBe(4);
});

test("step 2 is closed without set.js and open with it", () => {
  const closed = g.LabLanding.steps(null, ["x"])[1];
  expect([closed.open, closed.state, closed.href]).toEqual([false, "waiting for the set, which is made from the run's screenshots", null]);
  const [, open, voiceover] = g.LabLanding.steps(g.LAB_SET, ["x", "y", "z", "w"]);
  expect([open.open, open.href, open.state]).toEqual([true, "rating.html", "2 pairs, about 1 min"]);
  expect(voiceover.state).toBe("32 items (8 for each of 4 arms), about 32 min");
});

test("notes are numbered by paragraph and VoiceOver holds 8 items an arm", () => {
  expect(g.LabLanding.notes("c", "one\n\n two \n").notes).toEqual([{ n: 1, text: "one" }, { n: 2, text: "two" }]);
  const saved = g.LabVoiceOver.saved("c", ["x", "y"], { "x/M1": { verdict: "pass", note: "ok" } });
  expect(saved.arms.map((a: any) => a.items.length)).toEqual([8, 8]);
  expect(saved.arms[0].items[0]).toEqual({ id: "M1", verdict: "pass", note: "ok" });
});

/** A kit and a MacBook home with a stub driver and sampler; the stub logs what it was asked. */
function kit() {
  const at = temp(), kit = join(at, "kit"), lab = join(at, "lab"), apps = join(at, "apps"), calls = join(at, "calls");
  const put = (path: string, text: string) => {
    mkdirSync(join(path, ".."), { recursive: true });
    writeFileSync(path, text);
    chmodSync(path, 0o755);
  };
  put(join(kit, "lab-owner-run"), readFileSync(join(root, "harness/owner/lab-owner-run"), "utf8"));
  put(join(kit, "pages/index.html"), "");
  put(join(kit, "root/arms/x/arm-hello.toml"), 'id = "x-mac-hello"\nhello_of = "x-mac"\nplatform = "macos"\n[targets]\n');
  mkdirSync(join(apps, "H.app"), { recursive: true });
  put(join(kit, "root/arms/y/arm-ios.toml"), 'id = "y-ios"\nplatform = "ios"\n');
  put(join(kit, "root/arms/y/arm-ios-hello.toml"), 'id = "y-ios-hello"\nhello_of = "y-ios"\nplatform = "ios"\n');
  put(join(kit, "core-shas"), "abc1234ffff\n");
  put(join(kit, "sampler"), `#!/bin/sh\necho "sampler $*" >>"${calls}"\n`);
  put(join(kit, "labdrive.app/Contents/MacOS/labdrive"), `#!/bin/sh
echo "labdrive $*" >>"${calls}"
[ -f "${lab}/run.lock" ] || [ "$1" = grants ] || echo unlocked >>"${calls}"
prev=; out=
for w in "$@"; do [ "$prev" = --out ] && out="$w"; prev="$w"; done
case "$1" in
  a11y) mkdir -p "$out"; echo "[]" >"$out/a11y.json" ;;
  snap) case "$*" in *"--screen theme"*) exit 1 ;; esac; mkdir -p "$(dirname "$out")"; : >"$out" ;;
  campaign) [ ! -f "${at}/broken" ] || exit 2; exit "\${STUB_CAMPAIGN:-0}" ;;
esac
`);
  put(join(kit, "root/arms/x/arm.toml"), 'id = "x-mac"\nplatform = "macos"\napp_path = "build/X.app"\n[targets]\n');
  mkdirSync(join(apps, "X.app"), { recursive: true });
  put(join(apps, "installed.json"), JSON.stringify({ apps: [{ arm: "x_mac", name: "X.app", labsha: "abc1234" }, { arm: "x_mac_hello", name: "H.app", labsha: "abc1234" }] }));
  const run = (env: Record<string, string> = {}) => $`/bin/bash ${join(kit, "lab-owner-run")} c1`.env({ ...process.env, BASALT_LAB_HOME: lab, LAB_APPS: apps, ...env }).nothrow().quiet();
  return { at, kit, lab, apps, calls, run };
}

test("lab-owner-run measures, walks and snaps the installed arms, then writes done.json and drops the lock", async () => {
  const { lab, apps, calls, run } = kit();
  const result = await run();
  expect(result.stderr.toString()).toBe("");
  expect(result.exitCode).toBe(0);
  const log = readFileSync(calls, "utf8");
  expect(log).not.toContain("unlocked");
  expect([...log.matchAll(/^(sampler gates|labdrive \w+)/gm)].map((m) => m[1]).filter((v, i, all) => v !== all[i - 1])).toEqual(
    ["labdrive grants", "sampler gates", "labdrive campaign", "labdrive a11y", "labdrive snap"],
  );
  expect(readFileSync(join(lab, "runs/c1/arms/x/arm.toml"), "utf8")).toStartWith(`app = "${join(apps, "X.app")}"\n`);
  const done = JSON.parse(readFileSync(join(lab, "results/c1/owner/done.json"), "utf8"));
  expect([done.arms, done.failures]).toEqual([["x-mac", "x-mac-hello"], ["snap x-mac theme light", "snap x-mac theme dark"]]);
  // the twin is measured, not walked, snapped or listed on the pages
  expect(log).toContain("--arms x-mac,x-mac-hello");
  expect(log).toContain(`--frames ${join(lab, "results/c1/owner/frames")}`); // over the campaign's own signpost stream
  expect(log).not.toMatch(/(a11y|snap) .*x-mac-hello/);
  expect(readFileSync(join(lab, "owner/c1/campaign.js"), "utf8")).not.toContain("hello");
  // one VoiceOver list for both platforms: the iPhone arm is on it, and only there
  const pages = JSON.parse(readFileSync(join(lab, "owner/c1/campaign.js"), "utf8").replace(/^globalThis\.LAB_CAMPAIGN = /, ""));
  expect([pages.arms, pages.voiceover]).toEqual([["x-mac"], ["x-mac", "y-ios"]]);
  expect(existsSync(join(lab, "results/c1/owner/frames/x-mac/photos-dark.png"))).toBe(true);
  expect(readFileSync(join(lab, "owner/c1/campaign.js"), "utf8")).toStartWith("globalThis.LAB_CAMPAIGN = {");
  expect(existsSync(join(lab, "run.lock"))).toBe(false);
});

test("a second start keeps finished arms and repeats only what is missing", async () => {
  const { at, lab, calls, run } = kit();
  writeFileSync(join(at, "broken"), "");
  const first = await run();
  expect(first.exitCode).toBe(1);
  expect(first.stderr.toString()).toContain("broke off 3 times");
  expect(readFileSync(calls, "utf8").match(/^labdrive campaign .*--resume/gm)?.length).toBe(3);
  expect(existsSync(join(lab, "owner/c1/index.html"))).toBe(true); // the pages do not wait for the end
  expect(existsSync(join(lab, "results/c1/owner/done.json"))).toBe(false);

  rmSync(join(at, "broken"));
  writeFileSync(calls, "");
  expect((await run()).exitCode).toBe(0);
  expect(readFileSync(calls, "utf8")).toContain("labdrive campaign");

  writeFileSync(calls, "");
  expect((await run()).exitCode).toBe(0);
  const log = readFileSync(calls, "utf8");
  expect(log).not.toMatch(/labdrive (campaign|a11y)/);
  expect([...log.matchAll(/^labdrive snap .*--screen (\w+)/gm)].map((m) => m[1])).toEqual(["theme", "theme"]); // the two that failed
});

test("an arm that was not in the first start stays out of the campaign", async () => {
  const { apps, lab, calls, run } = kit();
  const hello = { arm: "x_mac_hello", name: "H.app", labsha: "abc1234" };
  const x = { arm: "x_mac", name: "X.app", labsha: "abc1234" };
  writeFileSync(join(apps, "installed.json"), JSON.stringify({ apps: [x] }));
  expect((await run()).exitCode).toBe(0);
  writeFileSync(join(apps, "installed.json"), JSON.stringify({ apps: [x, hello] }));
  writeFileSync(calls, "");
  expect((await run()).exitCode).toBe(0);
  expect(readFileSync(calls, "utf8")).not.toContain("labdrive campaign");
  const done = JSON.parse(readFileSync(join(lab, "results/c1/owner/done.json"), "utf8"));
  expect(done.failures[0]).toContain("arm x-mac-hello: campaign c1 was started without it");
});

test("an arm that cannot be measured is left out and the others run", async () => {
  const { apps, lab, run } = kit();
  writeFileSync(join(apps, "installed.json"), JSON.stringify({ apps: [{ arm: "x_mac", name: "X.app", labsha: "abc1234" }, { arm: "x_mac_hello", name: "H.app", labsha: "0000000" }] }));
  expect((await run()).exitCode).toBe(0);
  const done = JSON.parse(readFileSync(join(lab, "results/c1/owner/done.json"), "utf8"));
  expect(done.arms).toEqual(["x-mac"]);
  expect(done.failures[0]).toContain("arm x-mac-hello: built from 0000000");
});

test("--check prints one line per check, names the failing one and changes nothing", async () => {
  const { at, kit: dir, lab, apps } = kit();
  const bin = join(at, "bin");
  mkdirSync(bin);
  writeFileSync(join(bin, "pmset"), '#!/bin/sh\necho "Now drawing from \'AC Power\'"\n');
  chmodSync(join(bin, "pmset"), 0o755);
  const check = () => $`/bin/bash ${join(dir, "lab-owner-run")} --check`.env({ ...process.env, PATH: `${bin}:${process.env.PATH}`, BASALT_LAB_HOME: lab, LAB_APPS: apps }).nothrow().quiet();
  writeFileSync(join(dir, "sampler"), '#!/bin/sh\necho "sampler: gate load failed: busy (pid 1) 9.0 %" >&2\nexit 3\n');
  const result = await check();
  const lines = result.stdout.toString().trim().split("\n");
  expect(lines.map((l) => l.split(":")[0])).toEqual(["power", "grants", "signposts", "gates", "core", "disk"]);
  expect(lines[3]).toContain("busy (pid 1)");
  expect(result.exitCode).toBe(1);
  expect(result.stderr.toString()).toContain("not ready: gates");
  expect(existsSync(lab)).toBe(false);
});

test("--check says whether the signpost stream delivers now", async () => {
  const { kit: dir, lab, apps } = kit();
  const line = async () => {
    const result = await $`/bin/bash ${join(dir, "lab-owner-run")} --check`.env({ ...process.env, BASALT_LAB_HOME: lab, LAB_APPS: apps }).nothrow().quiet();
    return [result.stdout.toString().split("\n").find((l) => l.startsWith("signposts:")), result.stderr.toString()] as const;
  };
  expect((await line())[0]).toStartWith("signposts: ok");
  writeFileSync(join(dir, "labdrive.app/Contents/MacOS/labdrive"), '#!/bin/sh\n[ "$1" != signposts ] || { echo "not run (signposts: none arrives)"; exit 3; }\n');
  const [text, error] = await line();
  expect(text).toStartWith("signposts: fail, not run (signposts: none arrives)");
  expect(error).toContain("signposts");
});

test("lab-owner-run keeps a lane that is short of cells and stops on a failed one", async () => {
  const short = kit();
  expect((await short.run({ STUB_CAMPAIGN: "4" })).exitCode).toBe(0);
  const done = JSON.parse(readFileSync(join(short.lab, "results/c1/owner/done.json"), "utf8"));
  expect(done.failures[0]).toStartWith("cells short");
  expect(readFileSync(short.calls, "utf8").match(/^labdrive campaign/gm)?.length).toBe(1); // finished, not retried
  writeFileSync(short.calls, "");
  expect((await short.run()).exitCode).toBe(0); // a later start keeps what the lane recorded and says so again
  expect(readFileSync(short.calls, "utf8")).not.toContain("labdrive campaign");
  expect(JSON.parse(readFileSync(join(short.lab, "results/c1/owner/done.json"), "utf8")).failures[0]).toStartWith("cells short");
  const failed = kit();
  expect((await failed.run({ STUB_CAMPAIGN: "1" })).exitCode).toBe(1);
  expect(existsSync(join(failed.lab, "results/c1/owner/done.json"))).toBe(false);
});

test("lab-owner-run refuses an arm without a LabSha", async () => {
  const { apps, run } = kit();
  writeFileSync(join(apps, "installed.json"), JSON.stringify({ apps: [{ arm: "x_mac", name: "X.app", labsha: "" }] }));
  const result = await run();
  expect(result.exitCode).toBe(1);
  expect(result.stderr.toString()).toContain("names no LabSha");
});

test("lab-owner-run refuses an arm built from another core", async () => {
  const { kit: dir, lab, run } = kit();
  writeFileSync(join(dir, "core-shas"), "fff0000\n");
  const result = await run();
  expect(result.exitCode).toBe(1);
  expect(result.stderr.toString()).toContain("another core");
  expect(existsSync(join(lab, "run.lock"))).toBe(false);
});

test("tool-lab names the manifest shipped beside it, through the installer's current symlink", async () => {
  const at = temp(), dir = join(at, "0.1.1");
  mkdirSync(dir);
  writeFileSync(join(dir, "lab"), readFileSync(join(root, "harness/owner/tool-lab")));
  writeFileSync(join(dir, "lab-bin"), '#!/bin/sh\necho "$LAB_MANIFEST $*"\n');
  for (const f of ["lab", "lab-bin"]) chmodSync(join(dir, f), 0o755);
  await $`ln -s 0.1.1 ${join(at, "current")}`;
  const out = await $`env -u LAB_MANIFEST ${join(at, "current/lab")} dataset fetch`.text();
  expect(out.trim()).toEndWith("/0.1.1/dataset/manifest.json dataset fetch");
});
