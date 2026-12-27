// One string with emoji, right-to-left and CJK at a large size, in the platform's text.
import { Text } from "nsh";
import type { Say } from "../App";

const STRING = "Grüße 👩‍👩‍👧 שלום مرحبا 日本語";

export function TextItem(props: { say: Say }) {
  queueMicrotask(() => props.say(`drew: ${STRING}`));
  return <Text style={{ color: "#000000", fontSize: 28 }}>{STRING}</Text>;
}
