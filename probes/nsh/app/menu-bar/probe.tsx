// Tray from nsh/desktop.
import { Tray } from "nsh/desktop";
import { Probe } from "probe-nsh";
import type { Say } from "../App";
import icon from "./tray.svg";

export function run(say: Say) {
  Tray.set({ icon, title: [{ text: "Lab 3" }], menu: [{ label: "Open" }, { role: "quit" }] });
  say('Tray.set with title "Lab 3" and a two-item menu');
  setTimeout(() => Probe.windows().then(say, (error) => say(`windows failed: ${error.message}`)), 2000);
}
