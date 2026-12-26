import { expect, open, test } from "nsh/test";
import { cellKey, SPRING, stageKey } from "./motion";

const MAC = { platform: "macos", width: 1280, height: 800 } as const;
const PHONE = { platform: "ios", width: 393, height: 852, safeArea: { top: 59, bottom: 34 } } as const;

/** A few photos behind the port; headless decodes no image, so the files need not exist. */
function port() {
  const photos = Array.from({ length: 40 }, (_, i) => ({ id: `p${i}`, title: `Photo ${i}`, author: `Author ${i}` }));
  return {
    "lab-nsh": {
      "Lab.launch": { screen: "photos", reset: false, photos: photos.length, cards: 0, failure: null },
      "Lab.startStall": null,
      "Lab.ready": () => {},
      "Lab.presented": () => {},
      "Lab.beforeReaction": () => {},
      "Lab.increasedContrast": async () => false,
      "Photos.catalogueCount": async () => photos.length,
      "Photos.cataloguePage": async () => photos,
      "Photos.thumbPath": async (id: string) => `/tmp/${id}.jpg`,
    },
  };
}

test("motion_spring_params are response 0.35 s and damping fraction 0.85", () => {
  expect(Math.abs(SPRING.stiffness - 322.3)).toBeLessThan(0.1);
  expect(Math.abs(SPRING.damping - 30.5)).toBeLessThan(0.1);
  expect(SPRING.mass).toBe(1);
});

// A headless query reports where a view ends, not where it flies from, so the keys and who holds them are what is told.
test("motion_shared_ids_match between the cell and the viewer's stage, both ways", async () => {
  const grid = { viewing: false, opened: null };
  const up = { viewing: true, opened: "p3" };
  expect(cellKey("p3", grid)).toBe(stageKey("p3"));
  // Up: the opened cell has handed its thumbnail over, and no other has a key a step could take off it.
  expect(cellKey("p3", up)).toBe(null);
  expect(cellKey("p4", up)).toBeUndefined();
  // Closed on the next photo: that cell takes the key the stage leaves with.
  expect(cellKey("p4", { viewing: false, opened: "p3" })).toBe(stageKey("p4"));

  for (const viewport of [MAC, PHONE]) {
    const app = await open("./App.tsx", { ...viewport, modules: port() });
    await app.waitFor("id:thumb-p3");
    await app.press("label:Photo 3, by Author 3");
    if (viewport === MAC) await app.keyboard.press("enter");
    await app.waitFor("id:viewer-stage");
    expect(app.shows("id:thumb-p3")).toBe(false);
    await app.press("id:viewer-close");
    await app.waitFor("id:thumb-p3");
    expect(app.shows("id:viewer-stage")).toBe(false);
  }
});
