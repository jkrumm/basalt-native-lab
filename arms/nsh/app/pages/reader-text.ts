// The corpus as the Reader and its find read it. Pure, so it is tested without the app.

/** A fence may sit in a list or a block quote. */
const FENCE = /^([ >]*```)([^,\n]*),.*$/gm;

/** mdBook writes `rust,ignore`; the highlighter knows `rust`. */
export function cutFences(markdown: string): string {
  return markdown.replace(FENCE, "$1$2");
}

export interface Heading {
  level: 1 | 2;
  /** As it is rendered, without the Markdown marks. */
  title: string;
  chapter: number;
}

/** R6: the level 1 and 2 headings of every chapter in reading order. A `#` inside a fence is code. */
export function headings(chapters: readonly string[]): Heading[] {
  return chapters.flatMap((markdown, chapter) => {
    const found: Heading[] = [];
    let fenced = false;
    for (const line of markdown.split("\n")) {
      if (/^[ >]*```/.test(line)) fenced = !fenced;
      const heading = fenced ? null : /^(#{1,2}) +(.+)$/.exec(line);
      if (!heading) continue;
      const title = heading[2]
        .replace(/\[([^\]]*)\](\([^)]*\)|\[[^\]]*\])?/g, "$1")
        .replace(/[`*]/g, "")
        .trim();
      found.push({ level: heading[1] === "#" ? 1 : 2, title, chapter });
    }
    return found;
  });
}

export interface Match {
  chapter: number;
  /** In the chapter's plain text, in UTF-16 code units. */
  start: number;
  end: number;
}

/** R5: every match of `query` over the plain text of the chapters, in reading order, ignoring case. */
export function findMatches(texts: readonly string[], query: string): Match[] {
  const needle = query.toLowerCase();
  if (!needle) return [];
  const matches: Match[] = [];
  texts.forEach((text, chapter) => {
    // A soft break of the source is a space on screen, and the offsets stay.
    const hay = text.toLowerCase().replace(/\s/g, " ");
    for (let at = hay.indexOf(needle); at >= 0; at = hay.indexOf(needle, at + needle.length)) {
      matches.push({ chapter, start: at, end: at + needle.length });
    }
  });
  return matches;
}

/** The share of a chapter's height above `offset` of its plain text, at `width` points: each line wrapped, plus its gap. */
export function shareAbove(text: string, offset: number, width: number): number {
  const perLine = Math.max(20, Math.floor(width / 7));
  let at = 0;
  let above = 0;
  let total = 0;
  for (const line of text.split("\n")) {
    const rows = Math.ceil(line.length / perLine);
    const height = rows * 26 + 8;
    if (at + line.length < offset) above += height;
    else if (at <= offset) above += Math.floor((offset - at) / perLine) * 26;
    total += height;
    at += line.length + 1;
  }
  return total ? above / total : 0;
}
