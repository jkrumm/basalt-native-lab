// The share sheet: expo-sharing.
import * as Sharing from "expo-sharing";
import { useEffect } from "react";

import { Probe } from "../modules/probe";
import type { Props } from "../App";

export default function Share({ say }: Props) {
  useEffect(() => {
    Sharing.isAvailableAsync().then((available) => say(`Sharing.isAvailableAsync: ${available}`));
    Sharing.shareAsync(`file://${Probe.fixtures}/page.pdf`).then(
      () => say("shareAsync resolved"),
      (error: Error) => say(`shareAsync failed: ${error.message}`),
    );
    const timer = setTimeout(() => say("share sheet still open after 3 s"), 3000);
    return () => clearTimeout(timer);
  }, [say]);
  return null;
}
