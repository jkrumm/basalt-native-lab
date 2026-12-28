import { expect, open, test } from "nsh/test";

/** The iPhone at content size accessibility-large. */
const PHONE = { platform: "ios", width: 393, height: 852, safeArea: { top: 59, bottom: 34 }, fontScale: 1.94 } as const;

type App = Awaited<ReturnType<typeof open>>;
type Node = ReturnType<App["layoutTree"]>[number];

/** Every text that reaches out of the view around it, where it covers its neighbour or is cut off. */
function spills(node: Node): string[] {
  return node.children.flatMap((child) => {
    const out =
      child.type === "text" &&
      (child.frame.y < node.frame.y - 0.5 || child.frame.y + child.frame.height > node.frame.y + node.frame.height + 0.5);
    return [...(out ? [JSON.stringify({ text: child.frame, in: node.testID ?? node.frame })] : []), ...spills(child)];
  });
}

test("large_text_theme_rows_hold_their_text", async () => {
  const app = await open("../App.tsx", {
    ...PHONE,
    modules: {
      "lab-nsh": {
        "Lab.launch": { screen: "theme", reset: false, photos: 10_000, cards: 800, failure: null },
        "Lab.startStall": null,
        "Lab.ready": () => {},
        "Lab.presented": () => {},
        "Lab.beforeReaction": () => {},
        "Lab.increasedContrast": async () => false,
      },
    },
  });
  await app.waitFor("id:page-theme");
  expect(app.layoutTree().flatMap(spills)).toEqual([]);
  // A segment's label fits beside the others, inside the screen.
  for (const name of ["scheme-system", "contrast-system", "density-regular"]) {
    const box = app.layout(`id:theme-${name}`);
    expect(box && box.x + box.width <= PHONE.width).toBe(true);
  }
});

/** The header's search field at accessibility-extra-extra-extra-large (53 pt, 3.12 times the 17 pt body). */
test("large_text_search_field_holds_its_placeholder", async () => {
  const app = await open("../App.tsx", { ...PHONE, fontScale: 3.12 });
  await app.waitFor("label:Search");
  const field = app.layout("label:Search");
  // text-sm is 14 pt; its line at this size is taller than the field would be at the fixed control height.
  expect(field && field.height >= 14 * 3.12).toBe(true);
});

test("large_text_board_cards_hold_their_title", async () => {
  const app = await open("../App.tsx", PHONE);
  await app.keyboard.press("mod+2");
  await app.waitFor("id:column-1");
  await app.waitFor("id:card-1");
  const card = app.layout("id:card-1");
  const badge = app.layout("id:estimate-1");
  // Too long for one line at this size: the title wraps above the badge instead of ending in an ellipsis.
  expect(card && badge && badge.y - card.y >= 2 * 14 * 1.94 * 1.2).toBe(true);
  for (const label of ["Undo", "Redo", "Search Cards"]) {
    const tool = app.layout(`label:${label}`);
    expect(tool && tool.x + tool.width <= PHONE.width).toBe(true);
  }
  expect(app.layoutTree().flatMap(spills)).toEqual([]);
});
