// PDF: react-native-webview (WKWebView). Quick Look: bound in the local module.
import { useEffect } from "react";
import { View } from "react-native";
import { WebView } from "react-native-webview";

import { Probe } from "../modules/probe";
import type { Props } from "../App";

export default function PdfQuickLook({ say }: Props) {
  useEffect(() => {
    Probe.quickLook(`${Probe.fixtures}/clip.mp4`).then(
      (size) => say(`Quick Look thumbnail of clip.mp4: ${size}`),
      (error: Error) => say(`Quick Look failed: ${error.message}`),
    );
  }, [say]);
  return (
    <View style={{ height: 320 }}>
      <WebView
        source={{ uri: `file://${Probe.fixtures}/page.pdf` }}
        originWhitelist={["*"]}
        allowingReadAccessToURL={`file://${Probe.fixtures}`}
        onLoad={() => say("WebView loaded the PDF")}
        onError={({ nativeEvent }) => say(`WebView failed: ${nativeEvent.description}`)}
      />
    </View>
  );
}
