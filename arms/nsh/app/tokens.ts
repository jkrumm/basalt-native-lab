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

/** Every colour role of a set under its own name, "surface.card" as `surface-card`, and the shadcn names. */
function vars(id: string): Record<string, string> {
  const set = tokens.sets.find((candidate) => candidate.id === id);
  if (!set) throw new Error(`no token set ${id}`);
  const roles: Record<string, string> = set.roles;
  const own = Object.entries(roles).map(([role, color]) => [role.replaceAll(".", "-"), color]);
  const shadcn = Object.entries(SHADCN).map(([name, role]) => [name, roles[role]]);
  return Object.fromEntries([...own, ...shadcn]);
}

/** nsh switches light and dark by itself; contrast picks which pair it switches between. */
export function theme(contrast: boolean) {
  const suffix = contrast ? "-contrast" : "";
  return { cssVars: { light: vars(`light${suffix}`), dark: vars(`dark${suffix}`) } };
}
