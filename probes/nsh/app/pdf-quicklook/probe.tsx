// No PDF element: the web view (WKWebView) shows a PDF file. Quick Look is bound in the module.
import { View, WebView } from "nsh";
import { Probe } from "probe-nsh";
import type { Say } from "../App";

export function PdfQuicklook(props: { say: Say }) {
  Probe.pdfPage().then(props.say, (error) => props.say(`PDFKit: ${error.message}`));
  Probe.quickLook().then(props.say, (error) => props.say(`Quick Look failed: ${error.message}`));
  return (
    <View style={{ height: 240 }}>
      <WebView src={`data:application/pdf;base64,${Probe.pdfBase64()}`} style={{ flex: 1 }}
        onLoad={() => props.say("WebView loaded the PDF")}
        onError={() => props.say("WebView could not load the PDF")}
      />
    </View>
  );
}
