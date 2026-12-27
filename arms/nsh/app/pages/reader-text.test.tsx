import { expect, test } from "nsh/test";
import { findMatches } from "./reader-text";

test("reader find folds accents both ways and keeps the offsets of the unfolded text", () => {
  const texts = ["Crème brûlée, café au lait", "no match here"];
  expect(findMatches(texts, "creme brulee")).toEqual([{ chapter: 0, start: 0, end: 12 }]);
  expect(findMatches(texts, "café")).toEqual([{ chapter: 0, start: 14, end: 18 }]);
  expect(findMatches(["cafe au lait"], "CAFÉ")).toEqual([{ chapter: 0, start: 0, end: 4 }]);
});

test("reader find keeps offsets when a source character folds to a different length", () => {
  expect(findMatches(["İstanbul and istanbul"], "istanbul")).toEqual([
    { chapter: 0, start: 0, end: 8 },
    { chapter: 0, start: 13, end: 21 },
  ]);
});
