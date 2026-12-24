// B4's match, ranked as the Swift arm ranks: more matched words of the query beat fewer, then the better fuzzy score.
import fuzzysort from 'fuzzysort';

export function searchCards<T extends { title: string }>(query: string, cards: readonly T[], limit: number): T[] {
  const words = query.split(/\s+/).filter(Boolean);
  if (words.length === 0) return cards.slice(0, limit);
  const found = new Map<T, { words: number; score: number }>();
  for (const word of words) {
    for (const { obj, score } of fuzzysort.go(word, cards, { key: 'title', limit: 0 })) {
      const sum = found.get(obj) ?? { words: 0, score: 0 };
      found.set(obj, { words: sum.words + 1, score: sum.score + score });
    }
  }
  return [...found]
    .sort(([, a], [, b]) => b.words - a.words || b.score - a.score)
    .slice(0, limit)
    .map(([card]) => card);
}
