// The three steps and the notes box, with the owner's own time: about 20 s a pair and 1 min a VoiceOver item. Step 2 stays closed until the rating set (set.js) has arrived.
globalThis.LabLanding = {
  steps(set, arms) {
    const items = arms.length * 8;
    return [
      { n: 1, title: "Measure run", open: true, state: "runs overnight by itself; VoiceOver and the notes do not wait for it", href: null },
      set?.pairs?.length
        ? { n: 2, title: "Blind rating", open: true, state: `${set.pairs.length} pairs, about ${Math.ceil(set.pairs.length / 3)} min`, href: "rating.html" }
        : { n: 2, title: "Blind rating", open: false, state: "waiting for the set, which is made from the run's screenshots", href: null },
      { n: 3, title: "VoiceOver", open: true, state: `${items} items (8 for each of ${arms.length} arms), about ${items} min`, href: "voiceover.html" },
    ];
  },
  notes(campaign, text) {
    const blocks = text.split(/\n\s*\n/).map((t) => t.trim()).filter(Boolean);
    return { campaign, notes: blocks.map((t, i) => ({ n: i + 1, text: t })) };
  },
};

if (globalThis.document) {
  const { el, withSet, load, store, download } = LabPage;
  const { campaign, voiceover: arms } = LAB_CAMPAIGN;
  withSet(campaign, (set) => {
    const main = document.getElementById("main");
    main.append(el("h1", { textContent: `Basalt Lab: ${campaign}` }));
    for (const step of LabLanding.steps(set, arms)) {
      const title = `${step.n}. ${step.title}`;
      main.append(
        el("section", { className: step.open ? "" : "closed" },
          el("h2", {}, step.href ? el("a", { href: step.href, textContent: title }) : title),
          el("p", { textContent: step.state })),
      );
    }
    const key = `notes-${campaign}`;
    const box = el("textarea", { rows: 12, value: load(key, ""), placeholder: "One note per paragraph, in your words." });
    box.oninput = () => store(key, box.value);
    const save = el("button", { textContent: "Save notes" });
    save.onclick = () => download(`notes-${campaign}.json`, LabLanding.notes(campaign, box.value));
    main.append(el("h2", { textContent: "Notes" }), box, save);
  });
}
