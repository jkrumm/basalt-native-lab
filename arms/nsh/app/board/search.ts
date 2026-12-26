// B4's match: every word of the query is looked for in the title as a subsequence. More words found beat fewer, then the
// closer match; the core has no search.

/** How well `word` sits in `text`: runs and word starts count, gaps cost. 0 when its letters are not all there in order. */
function score(word: string, text: string): number {
  let total = 0;
  let from = 0;
  let last = -2;
  for (const letter of word) {
    const at = text.indexOf(letter, from);
    if (at < 0) return 0;
    total += at === last + 1 ? 8 : at === 0 || text[at - 1] === " " ? 6 : Math.max(1, 4 - (at - from));
    last = at;
    from = at + 1;
  }
  return total;
}

export function search<T>(query: string, items: readonly T[], text: (item: T) => string, limit: number): T[] {
  const words = query.toLocaleLowerCase().split(/\s+/).filter(Boolean);
  if (words.length === 0) return items.slice(0, limit);
  const found: { item: T; words: number; score: number }[] = [];
  for (const item of items) {
    const title = text(item).toLocaleLowerCase();
    let hits = 0;
    let total = 0;
    for (const word of words) {
      // A word that stands whole beats the same letters spread over the title.
      const value = title.includes(word) ? word.length * 10 : score(word, title);
      if (value === 0) continue;
      hits += 1;
      total += value;
    }
    if (hits > 0) found.push({ item, words: hits, score: total });
  }
  return found
    .sort((a, b) => b.words - a.words || b.score - a.score)
    .slice(0, limit)
    .map(({ item }) => item);
}
