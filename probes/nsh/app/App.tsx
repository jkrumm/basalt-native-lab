// One probe app: a launch argument (macOS) or a press (the simulator's test) picks the item. Each item's view or
// action is in <item>/probe.tsx beside this file. A result is shown and handed to the module, which prints it and, in
// the packaged Mac app, appends it to the proof file.
import { mount, signal, Text, UrlScheme, View } from "nsh";
import { Window } from "nsh/desktop";
import { Probe } from "probe-nsh";
import { run as deepLinks } from "./deep-links/probe";
import { run as keychain } from "./keychain/probe";
import { run as menuBar } from "./menu-bar/probe";
import { PdfQuicklook } from "./pdf-quicklook/probe";
import { Shaders } from "./shaders/probe";
import { run as share } from "./share/probe";
import { TextItem } from "./text/probe";
import { VideoItem } from "./video/probe";
import { WideColour } from "./wide-colour/probe";
import { run as windows } from "./windows/probe";

export type Say = (line: string) => void;

const item = signal("menu");
const lines = signal<string[]>([]);
const say: Say = (line) => {
  lines.set([...lines(), line]);
  Probe.say(line);
};

const actions: Record<string, (say: Say) => void> = {
  "deep-links": deepLinks,
  keychain,
  "menu-bar": menuBar,
  share,
  windows,
};
const views = ["shaders", "video", "wide-colour", "pdf-quicklook", "text"];

function choose(name: string) {
  item.set(name);
  actions[name]?.(say);
}

function App() {
  UrlScheme.on("open", ({ url }) => say(`UrlScheme.on("open") ${url}`));
  const launched = Probe.item();
  if (launched) queueMicrotask(() => choose(launched));
  return (
    <View style={{ flex: 1, paddingTop: 70, paddingLeft: 16, paddingRight: 16, gap: 8, backgroundColor: "#ffffff" }}>
      {item() === "menu" ? (
        [...views, ...Object.keys(actions)].map((name) => (
          <View testID={name} role="button" onPress={() => choose(name)} style={{ padding: 6 }}>
            <Text style={{ color: "#000000" }}>{name}</Text>
          </View>
        ))
      ) : item() === "shaders" ? (
        <Shaders />
      ) : item() === "video" ? (
        <VideoItem say={say} />
      ) : item() === "wide-colour" ? (
        <WideColour say={say} />
      ) : item() === "pdf-quicklook" ? (
        <PdfQuicklook say={say} />
      ) : item() === "text" ? (
        <TextItem say={say} />
      ) : null}
      {lines().map((line) => (
        <Text style={{ color: "#000000" }}>{line}</Text>
      ))}
    </View>
  );
}

mount(() => (
  <Window id="main">
    <App />
  </Window>
));
