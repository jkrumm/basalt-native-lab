import { useEffect, useState } from "react";
import { ScrollView, Text, View } from "react-native";

import { Probe } from "./modules/probe";
import DeepLinks from "./deep-links/probe";
import Keychain from "./keychain/probe";
import PdfQuickLook from "./pdf-quicklook/probe";
import Shaders from "./shaders/probe";
import Share from "./share/probe";
import TextItem from "./text/probe";
import Video from "./video/probe";
import WideColour from "./wide-colour/probe";

export type Props = { say: (line: string) => void };

const items = {
  shaders: Shaders,
  video: Video,
  "wide-colour": WideColour,
  "pdf-quicklook": PdfQuickLook,
  text: TextItem,
  share: Share,
  keychain: Keychain,
  "deep-links": DeepLinks,
};

export default function App() {
  const [lines, setLines] = useState<string[]>([]);
  const [say] = useState(() => (line: string) => {
    Probe.say(line);
    setLines((before) => [...before, line]);
  });
  useEffect(() => {
    if (!(Probe.item in items)) say(`unknown item "${Probe.item}"`);
  }, [say]);
  const Item = Probe.item in items ? items[Probe.item as keyof typeof items] : null;
  return (
    <ScrollView style={{ flex: 1, backgroundColor: "white" }} contentContainerStyle={{ padding: 16, paddingTop: 70 }}>
      {Item ? <Item say={say} /> : null}
      <View>
        {lines.map((line, index) => (
          <Text key={index} style={{ color: "black", paddingTop: 8 }}>
            {line}
          </Text>
        ))}
      </View>
    </ScrollView>
  );
}
