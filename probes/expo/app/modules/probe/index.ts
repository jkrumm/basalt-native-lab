import { requireNativeModule } from "expo";

type ProbeModule = {
  item: string;
  fixtures: string;
  say(line: string): void;
  quickLook(path: string): Promise<string>;
  redPixels(): Promise<string>;
  redPixelsUIKit(path: string): Promise<string>;
};

export const Probe = requireNativeModule<ProbeModule>("Probe");
