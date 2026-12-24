// The corpus as the renderer and the find read it. Pure, so it is tested without the app.

/** A fence may sit in a list or a block quote. */
const FENCE = /^([ >]*```)([^,\n]*),.*$/gm;

/** mdBook writes `rust,ignore`; the highlighter knows `rust`. */
export function cutFences(markdown: string): string {
  return markdown.replace(FENCE, '$1$2');
}

/** The text as it is rendered, a line per block, so no match spans two blocks. */
export function plainText(markdown: string): string {
  let fenced = false;
  const blocks: string[] = [];
  let block = '';
  const end = () => {
    if (block) blocks.push(block);
    block = '';
  };
  for (const raw of markdown.split('\n')) {
    const line = raw.replace(/^ *(> ?)*/, '');
    if (line.startsWith('```')) {
      fenced = !fenced;
      end();
    } else if (fenced) {
      blocks.push(line);
    } else if (/^\[[^\]]+\]: /.test(line)) {
      end();
    } else {
      const heading = /^#{1,6} /.test(line);
      const item = /^([-*+]|\d+\.) /.test(line);
      if (!line.trim() || heading || item || line.startsWith('|')) end();
      const text = line.replace(/^(#{1,6}|[-*+]|\d+\.) /, '').trim();
      if (text) block = block ? `${block} ${text}` : text;
      if (heading) end();
    }
  }
  end();
  return blocks
    .join('\n')
    .replace(/\[([^\]]*)\](\([^)]*\)|\[[^\]]*\])?/g, '$1')
    .replace(/(`|\*\*|<!--.*?-->)/g, '')
    .replace(/(^|\W)[_*](\S(?:.*?\S)?)[_*](?=\W|$)/gm, '$1$2');
}

export type Match = {
  chapter: number;
  /** Where in the chapter the match sits, 0 to 1 of its text. */
  at: number;
};

/** R5: every match of `query` over the plain text of the chapters, in reading order, ignoring case. */
export function findMatches(texts: readonly string[], query: string): Match[] {
  const needle = query.toLowerCase();
  if (!needle) return [];
  const matches: Match[] = [];
  texts.forEach((text, chapter) => {
    const hay = text.toLowerCase();
    for (let i = hay.indexOf(needle); i >= 0; i = hay.indexOf(needle, i + needle.length)) {
      matches.push({ chapter, at: i / hay.length });
    }
  });
  return matches;
}
