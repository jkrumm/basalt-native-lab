// Keychain: expo-secure-store.
import * as SecureStore from "expo-secure-store";
import { useEffect } from "react";

import type { Props } from "../App";

export default function Keychain({ say }: Props) {
  useEffect(() => {
    (async () => {
      await SecureStore.setItemAsync("basalt-probe", "round-trip");
      const got = await SecureStore.getItemAsync("basalt-probe");
      await SecureStore.deleteItemAsync("basalt-probe");
      say(`set, get "${got}", delete`);
    })().catch((error: Error) => say(`secure store failed: ${error.message}`));
  }, [say]);
  return null;
}
