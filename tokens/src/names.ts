// Naming shared by the builders: dotted token ids to identifiers.

/** `ink.ink-muted` to `inkMuted` style: split on dots and dashes, first part lower, the rest capitalised. */
export function camel(id: string): string {
  const parts = id.split(/[.-]/).filter(Boolean);
  return parts.map((p, i) => (i === 0 ? p : p[0].toUpperCase() + p.slice(1))).join("");
}

export function pascal(id: string): string {
  const c = camel(id);
  return c[0].toUpperCase() + c.slice(1);
}

/** The CSS custom-property form: dots become dashes. */
export function kebab(id: string): string {
  return id.replaceAll(".", "-");
}
