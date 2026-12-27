// The corpus as the Reader and its find read it. Pure, so it is tested without the app.
import { fold } from "../fold";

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

/** One character of the search text: a whitespace is a space, the rest folded (the ASCII case needs no normalising). */
function foldChar(char: string): string {
  if (/\s/.test(char)) return " ";
  return char < "\u0080" ? char.toLowerCase() : fold(char);
}

interface FoldSpans {
  folded: string;
  /** For each code unit of `folded`, the span of the source character it came from. */
  from: number[];
  to: number[];
}

function foldSpans(text: string): FoldSpans {
  let folded = "";
  const from: number[] = [];
  const to: number[] = [];
  let at = 0;
  for (const char of text) {
    const start = at;
    at += char.length;
    const part = foldChar(char);
    for (let unit = 0; unit < part.length; unit++) {
      from.push(start);
      to.push(at);
    }
    folded += part;
  }
  return { folded, from, to };
}

/** Each chapter is folded once: a query only searches the folded text it already has. */
const spansOf = new Map<string, FoldSpans>();
function foldedOnce(text: string): FoldSpans {
  let spans = spansOf.get(text);
  if (!spans) {
    spans = foldSpans(text);
    spansOf.set(text, spans);
  }
  return spans;
}

/** R5: every match of `query` over the plain text of the chapters, in reading order, ignoring case and accents. */
export function findMatches(texts: readonly string[], query: string): Match[] {
  const needle = fold(query);
  if (!needle) return [];
  const matches: Match[] = [];
  texts.forEach((text, chapter) => {
    // The offsets point into the unfolded text: a folded character may be shorter or longer than its source.
    const spans = foldedOnce(text);
    for (let at = spans.folded.indexOf(needle); at >= 0; at = spans.folded.indexOf(needle, at + needle.length)) {
      matches.push({ chapter, start: spans.from[at], end: spans.to[at + needle.length - 1] });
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
