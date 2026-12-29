// R2: Prism's tokens as tinted stretches. Pure, so it is tested without the app.
import Prism from './prism'
import 'prismjs/components/prism-rust'
import 'prismjs/components/prism-typescript'

export type CodeTint = 'ink' | 'muted' | 'keyword' | 'string' | 'number' | 'function'

const TINTS: Record<string, CodeTint> = {
  comment: 'muted',
  punctuation: 'muted',
  operator: 'muted',
  keyword: 'keyword',
  boolean: 'number',
  number: 'number',
  constant: 'number',
  string: 'string',
  char: 'string',
  'template-string': 'string',
  function: 'function',
  'function-definition': 'function',
  macro: 'function',
  'class-name': 'function',
  'type-definition': 'function',
}

export interface Stretch {
  text: string
  tint: CodeTint
}

/** `language` is the fence's word; mdBook's attributes after a comma are cut. A language without a grammar stays ink. */
export function highlight(code: string, language: string): Stretch[] {
  const grammar = Prism.languages[language.split(',')[0]!.trim()]
  if (!grammar) return [{ text: code, tint: 'ink' }]
  const out: Stretch[] = []
  const walk = (tokens: (string | Prism.Token)[], tint: CodeTint) => {
    for (const token of tokens) {
      if (typeof token === 'string') {
        const last = out.at(-1)
        if (last?.tint === tint) last.text += token
        else out.push({ text: token, tint })
      } else {
        const own = TINTS[token.type] ?? tint
        walk(Array.isArray(token.content) ? token.content : [token.content as string | Prism.Token], own)
      }
    }
  }
  walk(Prism.tokenize(code, grammar), 'ink')
  return out
}
