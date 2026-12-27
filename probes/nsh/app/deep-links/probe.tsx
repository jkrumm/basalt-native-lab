// UrlScheme.on("open") is registered in App.tsx; nsh.json claims the scheme.
import type { Say } from "../App";

export function run(say: Say) {
  say("waiting for basaltprobe-nsh://probe/42");
}
