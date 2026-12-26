// The share sheet is a first-party module, nsh-extra. It refused a file in the temporary folder, so the file is
// written into the app's data folder first.
import { writeFile } from "fs/promises";
import { Share } from "nsh-extra";
import process from "process";
import { Probe } from "probe-nsh";
import type { Say } from "../App";

export function run(say: Say) {
  const path = `${process.dataDir}/page.pdf`;
  Share.available().then((available) => say(`Share.available: ${available}`));
  writeFile(path, Uint8Array.from(atob(Probe.pdfBase64()), (c) => c.charCodeAt(0)))
    .then(() => Share.show({ files: [path] }))
    .then(
      (result) => say(`Share.show answered ${result.action}`),
      (error) => say(`Share.show failed: ${error.message}`),
    );
  setTimeout(() => say("share sheet still open after 3 s"), 3000);
}
