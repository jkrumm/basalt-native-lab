// Blind rating: one pair a time, A, B or tie on the four criteria of PROTOCOL.md. No arm is named anywhere.
globalThis.LabRating = {
  criteria: [
    ["native", "Looks native"],
    ["calm", "Calm"],
    ["density", "Dense enough"],
    ["polish", "Polish"],
  ],
  choices: ["A", "B", "tie"],
  complete(answers) {
    return LabRating.criteria.every(([id]) => LabRating.choices.includes(answers?.[id]));
  },
  missing(set, answers) {
    return set.pairs.filter((p) => !LabRating.complete(answers[p.id])).length;
  },
  saved(set, answers) {
    return {
      campaign: set.campaign,
      pairs: set.pairs.map(({ id, left, right, repeat }) => ({ id, left, right, repeat, answers: { ...answers[id] } })),
    };
  },
};

if (globalThis.document) {
  const { el, withSet, load, store, download } = LabPage;
  const { campaign } = LAB_CAMPAIGN;
  withSet(campaign, (set, base) => {
    const main = document.getElementById("main");
    if (!set) return main.append(el("p", { textContent: "Waiting for the set." }));
    // keyed by the first pair, so a rebuilt set does not take the old answers
    const key = `rating-${campaign}-${set.pairs[0].left}`;
    const answers = load(key, {});
    let at = Math.max(0, set.pairs.findIndex((p) => !LabRating.complete(answers[p.id])));
    const show = () => {
      const pair = set.pairs[at];
      const figure = (name, image) => el("figure", {}, el("img", { src: base + "images/" + image, alt: name }), el("figcaption", { textContent: name }));
      const left = LabRating.missing(set, answers);
      const save = el("button", { textContent: left ? `Save (${left} pairs open)` : "Save", disabled: left > 0 });
      save.onclick = () => download(`ratings-${campaign}.json`, LabRating.saved(set, answers));
      const step = (by, text) => {
        const b = el("button", { textContent: text, disabled: at + by < 0 || at + by >= set.pairs.length });
        b.onclick = () => ((at += by), show());
        return b;
      };
      main.replaceChildren(
        el("p", {}, el("a", { href: "index.html", textContent: "Back" }), ` Pair ${at + 1} of ${set.pairs.length}`),
        el("div", { className: "pair" }, figure("A", pair.left), figure("B", pair.right)),
        ...LabRating.criteria.map(([id, label]) =>
          el("fieldset", {}, el("legend", { textContent: label }),
            ...LabRating.choices.map((choice) => {
              const input = el("input", { type: "radio", name: id, checked: answers[pair.id]?.[id] === choice });
              input.onchange = () => {
                (answers[pair.id] ??= {})[id] = choice;
                store(key, answers);
                if (LabRating.complete(answers[pair.id]) && at + 1 < set.pairs.length) at += 1;
                show();
              };
              return el("label", {}, input, choice);
            }))),
        el("p", {}, step(-1, "Previous"), " ", step(1, "Next"), " ", save),
      );
    };
    show();
  });
}
