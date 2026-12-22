// Shared by the three pages: classic scripts, so that they work from file:// and load in bun test.
globalThis.LabPage = {
  el(tag, props = {}, ...children) {
    const node = Object.assign(document.createElement(tag), props);
    node.append(...children);
    return node;
  },
  download(name, data) {
    const url = URL.createObjectURL(new Blob([JSON.stringify(data, null, 2) + "\n"], { type: "application/json" }));
    const a = Object.assign(document.createElement("a"), { href: url, download: name });
    document.body.append(a);
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
  },
  // What was typed survives a reload; a browser that refuses storage for file:// only loses that.
  load(key, fallback) {
    try {
      return JSON.parse(localStorage.getItem(key)) ?? fallback;
    } catch {
      return fallback;
    }
  },
  store(key, value) {
    try {
      localStorage.setItem(key, JSON.stringify(value));
    } catch {}
  },
  // The rating set of a campaign arrives later, beside the pages: ~/BasaltLab/rating/<campaign>/.
  withSet(campaign, then) {
    const base = `../../rating/${campaign}/`;
    const script = document.createElement("script");
    script.src = base + "set.js";
    script.onload = () => then(globalThis.LAB_SET, base);
    script.onerror = () => then(null, base);
    document.body.append(script);
  },
};
