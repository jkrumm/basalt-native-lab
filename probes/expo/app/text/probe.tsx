// Large mixed text: emoji sequence and right-to-left runs in one native text view.
import { useEffect } from "react";
import { Text } from "react-native";

import type { Props } from "../App";

const SAMPLE = "Grüße 👩‍👩‍👧 שלום مرحبا 日本語";

export default function TextItem({ say }: Props) {
  useEffect(() => say(`drew: ${SAMPLE}`), [say]);
  return <Text style={{ fontSize: 28, color: "black" }}>{SAMPLE}</Text>;
}
