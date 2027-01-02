//! Rust and TypeScript highlighting: comments, strings, numbers, keywords, types and called names.

use super::Span;

const RUST: &str = "as async await break const continue crate dyn else enum extern false fn for if impl in let loop \
    match mod move mut pub ref return self Self static struct super trait true type unsafe use where while";
const TYPESCRIPT: &str = "abstract any as async await boolean break case catch class const continue declare default \
    delete do else enum export extends false finally for from function if implements import in instanceof interface \
    let new null number of private protected public readonly return static string super switch this throw true try \
    type typeof undefined var void while yield";

/// The spans of `code` in `language`; none for a language that is not highlighted.
pub fn spans(language: &str, code: &str) -> Vec<Span> {
    let (keywords, rust) = match language {
        "rust" | "rs" => (RUST, true),
        "ts" | "tsx" | "typescript" | "js" | "javascript" => (TYPESCRIPT, false),
        _ => return Vec::new(),
    };
    let chars: Vec<char> = code.chars().collect();
    // The UTF-16 offset of every character, and of the end.
    let mut units = Vec::with_capacity(chars.len() + 1);
    let mut total = 0;
    for c in &chars {
        units.push(total);
        total += c.len_utf16();
    }
    units.push(total);
    let mut spans = Vec::new();
    let mut push = |name, from: usize, to: usize| {
        spans.push(Span {
            name,
            start: units[from],
            end: units[to],
        });
    };
    let word = |c: char| c.is_alphanumeric() || c == '_';
    let mut i = 0;
    while i < chars.len() {
        let c = chars[i];
        let next = chars.get(i + 1).copied();
        let start = i;
        if c == '/' && next == Some('/') {
            while i < chars.len() && chars[i] != '\n' {
                i += 1;
            }
            push("com", start, i);
        } else if c == '/' && next == Some('*') {
            i += 2;
            while i < chars.len() && !(chars[i] == '*' && chars.get(i + 1) == Some(&'/')) {
                i += 1;
            }
            i = (i + 2).min(chars.len());
            push("com", start, i);
        } else if c == '"' || (!rust && (c == '\'' || c == '`')) {
            i += 1;
            while i < chars.len() && chars[i] != c {
                i += if chars[i] == '\\' { 2 } else { 1 };
            }
            i = (i + 1).min(chars.len());
            push("str", start, i);
        } else if c == '\'' {
            // A character literal closes at once; a lifetime does not.
            let end = match next {
                Some('\\') => chars[i + 2..]
                    .iter()
                    .position(|&x| x == '\'')
                    .map(|e| i + 2 + e),
                _ => (chars.get(i + 2) == Some(&'\'')).then_some(i + 2),
            };
            match end {
                Some(end) => {
                    i = end + 1;
                    push("str", start, i);
                }
                None => i += 1,
            }
        } else if c.is_ascii_digit() {
            while i < chars.len() && word(chars[i]) {
                i += 1;
            }
            push("num", start, i);
        } else if word(c) {
            while i < chars.len() && word(chars[i]) {
                i += 1;
            }
            let name: String = chars[start..i].iter().collect();
            if keywords.split_whitespace().any(|k| k == name) {
                push("kw", start, i);
            } else if c.is_uppercase() {
                push("ty", start, i);
            } else if matches!(chars.get(i), Some('(' | '!')) {
                push("fun", start, i);
            }
        } else {
            i += 1;
        }
    }
    spans
}
