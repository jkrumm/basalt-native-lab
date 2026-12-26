// The P3 fixture in an Image: the screenshot shows whether the two reds stay apart.
import { Image } from "nsh";
import p3 from "./p3.png";

export function WideColour() {
  return <Image src={p3} style={{ width: 256, height: 128 }} />;
}
