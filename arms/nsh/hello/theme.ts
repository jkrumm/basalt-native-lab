import type { Theme } from "nsh";
import tokens from "../../../tokens/out/themes.json";

/** nsh takes shadcn's token names; each is one basalt role. */
const ROLES = {
  background: "surface.canvas",
  foreground: "ink.ink",
  card: "surface.card",
  "card-foreground": "ink.ink",
  muted: "surface.inset",
  "muted-foreground": "ink.ink-muted",
  primary: "brand.brand-fill",
  "primary-foreground": "brand.on-brand",
} as const;

function vars(id: string): Record<string, string> {
  const set = tokens.sets.find((candidate) => candidate.id === id);
  if (!set) throw new Error(`no token set ${id}`);
  const roles: Record<string, string> = set.roles;
  return Object.fromEntries(Object.entries(ROLES).map(([name, role]) => [name, roles[role]]));
}

/** nsh switches light and dark by itself; contrast picks which pair it switches between. */
export function theme(contrast: boolean): Theme {
  const suffix = contrast ? "-contrast" : "";
  return { cssVars: { light: vars(`light${suffix}`), dark: vars(`dark${suffix}`) } };
}
