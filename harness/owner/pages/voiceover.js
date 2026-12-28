// The 8 manual items of spec/a11y.md per arm: pass, fail or n/a, and a note.
globalThis.LabVoiceOver = {
  items: [
    ["M1", "The grid read by VoiceOver makes sense"],
    ["M2", "The rotor jumps between Reader headings"],
    ["M3", "A card moves by VoiceOver actions"],
    ["M4", "A sheet closes by gesture"],
    ["M5", "Text size scales"],
    ["M6", "Reduce Motion is honoured"],
    ["M7", "Increased Contrast follows the Theme setting (T2)"],
    ["M8", "Keyboard-only use of the sidebar, the palette and the Board"],
  ],
  verdicts: ["pass", "fail", "n/a"],
  saved(campaign, arms, answers) {
    return {
      campaign,
      arms: arms.map((arm) => ({
        arm,
        items: LabVoiceOver.items.map(([id]) => ({
          id,
          verdict: answers[`${arm}/${id}`]?.verdict ?? null,
          note: answers[`${arm}/${id}`]?.note ?? "",
        })),
      })),
    };
  },
};

if (globalThis.document) {
  const { el, load, store, download } = LabPage;
  const { campaign, voiceover: arms } = LAB_CAMPAIGN;
  const key = `voiceover-${campaign}`;
  const answers = load(key, {});
  const main = document.getElementById("main");
  main.append(el("p", {}, el("a", { href: "index.html", textContent: "Back" })), el("h1", { textContent: "VoiceOver" }));
  for (const arm of arms) {
    const rows = LabVoiceOver.items.map(([id, label]) => {
      const answer = (answers[`${arm}/${id}`] ??= { verdict: null, note: "" });
      const radios = LabVoiceOver.verdicts.map((verdict) => {
        const input = el("input", { type: "radio", name: `${arm}-${id}`, checked: answer.verdict === verdict });
        input.onchange = () => ((answer.verdict = verdict), store(key, answers));
        return el("label", {}, input, verdict);
      });
      const note = el("textarea", { rows: 1, value: answer.note, ariaLabel: `${id} note` });
      note.oninput = () => ((answer.note = note.value), store(key, answers));
      return el("tr", {}, el("td", { textContent: `${id} ${label}` }), el("td", {}, ...radios), el("td", {}, note));
    });
    main.append(el("h2", { textContent: arm }), el("table", {}, ...rows));
  }
  const save = el("button", { textContent: "Save" });
  save.onclick = () => download(`voiceover-${campaign}.json`, LabVoiceOver.saved(campaign, arms, answers));
  main.append(el("p", {}, save));
}
