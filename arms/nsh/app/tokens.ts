// basalt's token sets as an nsh theme. Pure, so `make nsh-theme` (Bun) can write theme.json with it.
import tokens from "../../../tokens/out/themes.json";

/** The shadcn names that nsh's own components read; each is one basalt role. */
const SHADCN = {
  background: "surface.canvas",
  foreground: "ink.ink",
  card: "surface.card",
  "card-foreground": "ink.ink",
  popover: "surface.raised",
  "popover-foreground": "ink.ink",
  muted: "surface.inset",
  "muted-foreground": "ink.ink-muted",
  accent: "surface.segment",
  "accent-foreground": "ink.ink",
  primary: "brand.brand-fill",
  "primary-foreground": "brand.on-brand",
  destructive: "status.bad",
  border: "viz.dim-bar",
  input: "surface.field",
  ring: "brand.brand",
  sidebar: "surface.inset",
  "sidebar-foreground": "ink.ink",
} as const;

function find(id: string) {
  const set = tokens.sets.find((candidate) => candidate.id === id);
  if (!set) throw new Error(`no token set ${id}`);
  return set;
}

/** The token set's own brand is the default accent; the others are the shipped presets. */
export const DEFAULT_ACCENT = "blue";

const ALL: Record<string, string> = find("light").roles;
const SCALARS: Record<string, { value: unknown; unit?: string }> = find("light").scalars;

export const ACCENTS = [
  DEFAULT_ACCENT,
  ...new Set(Object.keys(ALL).flatMap((role) => (role.startsWith("accent.") ? [role.split(".")[1]] : []))),
];

/** Every colour role, in the token file's order. A preset's keys override some of them and are no roles of their own. */
export const ROLES = Object.keys(ALL).filter((role) => !role.startsWith("accent."));

/** The role a preset's key replaces: `brand-fill` is `brand.brand-fill`, `chart-1` is `viz.chart-1`. */
function roleOf(key: string): string {
  if (key === "info") return "status.info";
  return key.startsWith("brand") ? `brand.${key}` : `viz.${key}`;
}

/** A set's colours under an accent. */
export function colors(id: string, accent = DEFAULT_ACCENT): Record<string, string> {
  const roles: Record<string, string> = { ...find(id).roles };
  const prefix = `accent.${accent}.`;
  for (const [name, color] of Object.entries(roles)) {
    if (name.startsWith(prefix)) roles[roleOf(name.slice(prefix.length))] = color;
  }
  return roles;
}

export const setId = (dark: boolean, contrast: boolean) => `${dark ? "dark" : "light"}${contrast ? "-contrast" : ""}`;

/** A scalar in points; a unitless one as it is. */
function points(name: string): number {
  const { value, unit } = SCALARS[name];
  return Number(value) * (unit === "rem" ? 16 : 1);
}

export const TYPE_SCALE = ["micro", "xs", "sm", "md", "base", "lg", "display"].map((id) => {
  const size = points(`text.${id}.size`);
  const line = SCALARS[`text.${id}.line-height`];
  return { id, size, lineHeight: line.unit ? points(`text.${id}.line-height`) : size * Number(line.value) };
});

/** T5: the height of controls and rows, the token set's control height when compact and its row height when regular. */
export const HEIGHT = { compact: points("size.ctl-h"), regular: points("size.row-h") } as const;
export type Density = keyof typeof HEIGHT;

/** Every colour role of a set under its own name, "surface.card" as `surface-card`, and the shadcn names. */
function vars(id: string, accent: string): Record<string, string> {
  const roles = colors(id, accent);
  const own = Object.entries(roles).map(([role, color]) => [role.replaceAll(".", "-"), color]);
  const shadcn = Object.entries(SHADCN).map(([name, role]) => [name, roles[role]]);
  return Object.fromEntries([...own, ...shadcn]);
}

/** nsh switches light and dark by itself; contrast picks which pair it switches between. */
export function theme(contrast: boolean, accent = DEFAULT_ACCENT, density: Density = "regular") {
  return {
    cssVars: {
      theme: { "control-h": `${HEIGHT[density]}px` },
      light: vars(setId(false, contrast), accent),
      dark: vars(setId(true, contrast), accent),
    },
  };
}
