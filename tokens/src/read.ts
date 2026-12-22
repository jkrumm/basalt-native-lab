// Reads basalt-ui's DTCG export (tokens/dtcg) and resolves each context of the resolver's modifier `theme`.
// No Style Dictionary, no Terrazzo: the export is plain JSON and the resolver is a list of file refs.
import { readFile } from "node:fs/promises";
import { join } from "node:path";

export type Scalar =
  | { kind: "dimension"; value: number; unit: "px" | "rem" }
  | { kind: "duration"; value: number; unit: "ms" | "s" }
  | { kind: "number"; value: number }
  | { kind: "cubicBezier"; value: [number, number, number, number] };

export interface ThemeSet {
  id: string;
  scheme: "light" | "dark";
  contrast: "standard" | "increased";
  /** True while the set's colours are a copy of its base set (light or dark), not the export's own. */
  pending: boolean;
  /** Colour roles, dotted id to lowercase `#rrggbb`: `surface.canvas`, `accent.violet.brand`. */
  roles: Record<string, string>;
  scalars: Record<string, Scalar>;
}

export interface Export {
  /** The export's own provenance line, e.g. `basalt-ui 3.41.0 — \`basalt-ui tokens:css --format dtcg\``. */
  provenance: string;
  /** Context ids of the resolver's `theme` modifier, in its order. */
  contexts: string[];
  /** Per context: every token resolved, dotted id to type and value. */
  resolved: Map<string, Map<string, Token>>;
}

interface Token {
  type: string;
  value: unknown;
}

type Json = Record<string, unknown>;

const HEX = /^#[0-9a-f]{6}$/;

async function readJson(path: string): Promise<Json> {
  return JSON.parse(await readFile(path, "utf8")) as Json;
}

/** Every leaf of a DTCG file (an object with `$value`), keyed by its dotted path. */
function flatten(node: Json, path: string[], out: Map<string, Token>): void {
  for (const [key, child] of Object.entries(node)) {
    if (key.startsWith("$") || typeof child !== "object" || child === null) continue;
    const obj = child as Json;
    if ("$value" in obj) {
      const id = [...path, key].join(".");
      if (typeof obj.$value === "string" && obj.$value.startsWith("{")) {
        throw new Error(`read: token ${id} is an alias (${obj.$value}); the export is expected to hold resolved values`);
      }
      out.set(id, { type: String(obj.$type), value: obj.$value });
    } else {
      flatten(obj, [...path, key], out);
    }
  }
}

async function readTokens(dir: string, ref: string): Promise<Map<string, Token>> {
  const out = new Map<string, Token>();
  flatten(await readJson(join(dir, ref)), [], out);
  return out;
}

function refName(ref: string, kind: "sets" | "modifiers"): string {
  const prefix = `#/${kind}/`;
  if (!ref.startsWith(prefix)) throw new Error(`read: unsupported resolution ref ${ref}`);
  return ref.slice(prefix.length);
}

/** Reads the resolver in `dir` and resolves every context of its modifier `theme`; later sources override earlier ones. */
export async function readExport(dir: string): Promise<Export> {
  const resolver = await readJson(join(dir, "basalt.resolver.json"));
  const sets = (resolver.sets ?? {}) as Record<string, { sources: { $ref: string }[] }>;
  const modifiers = (resolver.modifiers ?? {}) as Record<string, { contexts: Record<string, { $ref: string }[]> }>;
  const order = (resolver.resolutionOrder ?? []) as { $ref: string }[];
  const theme = modifiers.theme;
  if (!theme) throw new Error("read: the resolver has no modifier `theme`");

  const contexts = Object.keys(theme.contexts);
  const resolved = new Map<string, Map<string, Token>>();
  for (const context of contexts) {
    const tokens = new Map<string, Token>();
    for (const entry of order) {
      const ref = entry.$ref;
      const sources = ref.startsWith("#/sets/")
        ? sets[refName(ref, "sets")]?.sources
        : modifiers[refName(ref, "modifiers")]?.contexts[refName(ref, "modifiers") === "theme" ? context : ""];
      if (!sources) throw new Error(`read: the resolver names ${ref}, which it does not define`);
      for (const source of sources) {
        for (const [id, token] of await readTokens(dir, source.$ref)) tokens.set(id, token);
      }
    }
    resolved.set(context, tokens);
  }

  const light = await readJson(join(dir, "light.tokens.json"));
  const ext = (light.$extensions as Json | undefined)?.["com.basalt-ui"] as Json | undefined;
  return { provenance: String(ext?.provenance ?? "basalt-ui"), contexts, resolved };
}

function scalarOf(id: string, token: Token): Scalar {
  const v = token.value as Record<string, unknown>;
  switch (token.type) {
    case "dimension":
      if (v.unit !== "px" && v.unit !== "rem") throw new Error(`read: ${id} has the unit ${String(v.unit)}`);
      return { kind: "dimension", value: Number(v.value), unit: v.unit };
    case "duration":
      if (v.unit !== "ms" && v.unit !== "s") throw new Error(`read: ${id} has the unit ${String(v.unit)}`);
      return { kind: "duration", value: Number(v.value), unit: v.unit };
    case "number":
      return { kind: "number", value: Number(token.value) };
    case "cubicBezier": {
      const p = token.value as number[];
      if (p.length !== 4) throw new Error(`read: ${id} is not four numbers`);
      return { kind: "cubicBezier", value: [p[0], p[1], p[2], p[3]] as [number, number, number, number] };
    }
    default:
      throw new Error(`read: ${id} has the unsupported type ${token.type}`);
  }
}

function setOf(id: string, tokens: Map<string, Token>, pending: boolean): ThemeSet {
  const roles: Record<string, string> = {};
  const scalars: Record<string, Scalar> = {};
  for (const [tid, token] of tokens) {
    if (token.type === "color") {
      const hex = String((token.value as { hex?: string }).hex ?? "").toLowerCase();
      if (!HEX.test(hex)) throw new Error(`read: ${tid} has no #rrggbb hex`);
      roles[tid] = hex;
    } else {
      scalars[tid] = scalarOf(tid, token);
    }
  }
  return {
    id,
    scheme: id.startsWith("dark") ? "dark" : "light",
    contrast: id.endsWith("-contrast") ? "increased" : "standard",
    pending,
    roles,
    scalars,
  };
}

export interface ResolveOptions {
  /**
   * Take the increased-contrast sets from the export. False keeps `light-contrast` and `dark-contrast` as flagged copies of
   * `light` and `dark` (plan row nl-tok-contrast flips this); a context the export does not list is a copy either way.
   */
  useContrast: boolean;
}

/** The four sets every consumer wires: light, dark, light-contrast, dark-contrast. */
export const SET_IDS = ["light", "dark", "light-contrast", "dark-contrast"] as const;

export function resolveSets(exp: Export, opts: ResolveOptions): ThemeSet[] {
  const base = (id: string) => {
    const tokens = exp.resolved.get(id);
    if (!tokens) throw new Error(`read: the resolver lists no context ${id}`);
    return tokens;
  };
  return SET_IDS.map((id) => {
    const isContrast = id.endsWith("-contrast");
    const own = exp.resolved.get(id);
    const useOwn = own !== undefined && (!isContrast || opts.useContrast);
    const baseTokens = base(isContrast ? id.slice(0, -"-contrast".length) : id);
    if (!useOwn) return setOf(id, baseTokens, true);
    return setOf(id, isContrast ? sharedWith(own, baseTokens) : own, false);
  });
}

/**
 * A contrast context also adds accent chart roles its base files lack. No output wires them and a dynamic colour needs
 * the same roles in every set, so a contrast set keeps the tokens its base set has.
 */
function sharedWith(own: Map<string, Token>, baseTokens: Map<string, Token>): Map<string, Token> {
  return new Map([...own].filter(([id]) => baseTokens.has(id)));
}
