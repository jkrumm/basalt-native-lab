// Wide colour: a Display P3 PNG, left half P3 red, right half sRGB red, in expo-image with downscaling on (the
// default) and off, then in React Native's own Image, with a plain UIImageView as the control.
import { Image } from "expo-image";
import { useEffect, useState } from "react";
import { Image as CoreImage } from "react-native";

import { Probe } from "../modules/probe";
import type { Props } from "../App";

const uri = `file://${Probe.fixtures}/p3.png`;
const STEPS = ["expo-image, downscaling on", "expo-image, downscaling off", "React Native Image"];

export default function WideColour({ say }: Props) {
  const [step, setStep] = useState(0);
  useEffect(() => {
    const read = () => Probe.redPixels().then((counts) => say(`${STEPS[step]}: ${counts}`));
    const failed = (error: Error) => say(`layer read failed: ${error.message}`);
    const timer = setTimeout(() => {
      read().then(() => (step + 1 < STEPS.length ? setStep(step + 1) : undefined), failed);
    }, 1500);
    if (step === 0) {
      Probe.redPixelsUIKit(`${Probe.fixtures}/p3.png`).then((counts) => say(`UIImageView: ${counts}`), failed);
    }
    return () => clearTimeout(timer);
  }, [step, say]);
  if (step === 2) return <CoreImage source={{ uri }} style={{ width: 320, height: 160 }} />;
  return (
    <Image
      key={step}
      source={uri}
      allowDownscaling={step === 0}
      style={{ width: 320, height: 160 }}
      onError={({ error }) => say(`expo-image failed: ${error}`)}
    />
  );
}
