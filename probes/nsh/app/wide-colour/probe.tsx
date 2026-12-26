// The P3 fixture in an Image. A simulator screenshot is sRGB and cannot tell the two reds apart, so on macOS the
// module reads the app's layers in extended range.
import { Image } from "nsh";
import { Probe } from "probe-nsh";
import p3 from "./p3.png";
import type { Say } from "../App";

export function WideColour(props: { say: Say }) {
  setTimeout(() => Probe.redPixels().then(props.say, (error) => props.say(`layer read: ${error.message}`)), 1500);
  return <Image src={p3} style={{ width: 256, height: 128 }} />;
}
