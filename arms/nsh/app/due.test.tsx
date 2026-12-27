import { expect, test } from "nsh/test";
import { CARD_ACTIONS, type CardContext, type CardPort, menuOf, offers } from "./card-actions";
import { badge, groupOf, groups, PENDING_LIMIT, plusDays, reminders } from "./due";

const TODAY = "2026-12-28";
const card = (id: number, due: string | null, title = `Card ${id}`) => ({ id, title, due });

test("due groups hold their boundaries", () => {
  expect([-1, 0, 1, 7, 8].map((days) => groupOf(plusDays(TODAY, days), TODAY))).toEqual([
    "Overdue",
    "Today",
    "Next 7 days",
    "Next 7 days",
    "Later",
  ]);
  expect(plusDays(TODAY, 7)).toBe("2027-01-04");
  expect(badge("2027-01-04")).toBe("4 Jan");
});

test("due groups order by date then title, and leave out an empty group and undated cards", () => {
  const cards = [card(1, plusDays(TODAY, 9)), card(2, TODAY, "B"), card(3, TODAY, "A"), card(4, null), card(5, plusDays(TODAY, -2))];
  expect(groups(cards, TODAY).map(({ title, cards }) => [title, cards.map(({ id }) => id)])).toEqual([
    ["Overdue", [5]],
    ["Today", [3, 2]],
    ["Later", [1]],
  ]);
  expect(groups([card(4, null)], TODAY)).toEqual([]);
});

test("due notifications are pending while 09:00 of the day is ahead", () => {
  const cards = [card(1, "2026-12-27"), card(2, TODAY), card(3, "2026-12-29"), card(4, null)];
  const at = (hour: number, minute: number) => reminders(cards, new Date(2026, 11, 28, hour, minute)).map(({ id }) => id);
  expect(at(8, 59)).toEqual([2, 3]);
  expect(at(9, 0)).toEqual([3]);
});

test("due notifications keep the earliest days at the system's limit", () => {
  const cards = Array.from({ length: PENDING_LIMIT + 5 }, (_, index) => card(index + 1, plusDays(TODAY, PENDING_LIMIT + 10 - index)));
  const pending = reminders(cards, new Date(2026, 11, 28, 12));
  expect(pending.length).toBe(PENDING_LIMIT);
  expect(pending[0].id).toBe(PENDING_LIMIT + 5);
});

/** A board of three columns that records what an action did. */
function port(sorted = false) {
  const done: string[] = [];
  const record =
    (name: string) =>
    (...of: unknown[]) =>
      void done.push([name, ...of].join(" "));
  const columns = [
    { id: 1, title: "Backlog" },
    { id: 2, title: "Todo" },
    { id: 3, title: "Done" },
  ];
  const board: CardPort = {
    context: (id, column): CardContext => ({
      card: id === undefined ? undefined : { id, columnId: 2 },
      column: column ?? (id === undefined ? undefined : 2),
      columns,
      sorted,
    }),
    rename: record("rename"),
    estimate: record("estimate"),
    due: record("due"),
    duplicate: record("duplicate"),
    remove: record("remove"),
    moveTo: record("moveTo"),
    nudge: record("nudge"),
    sort: record("sort"),
  };
  return { board, done };
}

test("every card action is offered on a card, with its menu item, and runs", () => {
  const { board, done } = port();
  const all = offers(board, 7);
  expect(all.map(({ id }) => id)).toEqual(CARD_ACTIONS.map(({ id }) => id));
  expect(menuOf(all).map(({ label }) => label)).toEqual(CARD_ACTIONS.map(({ title }) => title));
  for (const offer of all) offer.choices ? offer.choices.forEach((choice) => choice.run()) : offer.run();
  expect(done).toEqual([
    "moveTo 7 1",
    "moveTo 7 3",
    "nudge 7 up",
    "nudge 7 down",
    "nudge 7 left",
    "nudge 7 right",
    "rename 7",
    "duplicate 7",
    "estimate 7",
    "due 7",
    "sort 2",
    "remove 7",
  ]);
});

test("without a card only a column's sort is offered, and a sorted column offers no step up or down", () => {
  expect(offers(port().board)).toEqual([]);
  expect(offers(port().board, undefined, 1).map(({ id }) => id)).toEqual(["sort"]);
  const ids = offers(port(true).board, 7).map(({ id }) => id);
  expect(ids).not.toContain("move.up");
  expect(ids).not.toContain("move.down");
});
