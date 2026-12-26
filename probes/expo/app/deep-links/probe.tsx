// Deep links: the scheme is in app.json; expo-linking delivers the URL.
import * as Linking from "expo-linking";
import { useEffect } from "react";

import type { Props } from "../App";

export default function DeepLinks({ say }: Props) {
  useEffect(() => {
    say("waiting for basaltprobe-expo://probe/42");
    const subscription = Linking.addEventListener("url", ({ url }) => say(`received ${url}`));
    // The app opens its own URL: `simctl openurl` stops at a system prompt that nothing here can answer.
    const timer = setTimeout(() => {
      Linking.openURL("basaltprobe-expo://probe/42").catch((error: Error) => say(`openURL failed: ${error.message}`));
    }, 500);
    return () => {
      clearTimeout(timer);
      subscription.remove();
    };
  }, [say]);
  return null;
}
