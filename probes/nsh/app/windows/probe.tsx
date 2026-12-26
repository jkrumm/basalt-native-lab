// Window.open from nsh/desktop.
import { Text } from "nsh";
import { Window } from "nsh/desktop";
import { Probe } from "probe-nsh";
import type { Say } from "../App";

export function run(say: Say) {
  for (const i of [2, 3]) {
    Window.open(() => <Text>window {i}</Text>, { id: `w${i}`, title: `Probe ${i}`, defaultSize: { width: 300 + 20 * i, height: 200 } });
  }
  setTimeout(() => Probe.windows().then(say, (error) => say(`windows failed: ${error.message}`)), 2000);
}
