// No keychain module at the pin: the app's own Rust binds it.
import { Probe } from "probe-nsh";
import type { Say } from "../App";

export function run(say: Say) {
  Probe.keychain().then(say, (error) => say(`keychain failed: ${error.message}`));
}
