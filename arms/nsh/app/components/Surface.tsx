// T4: what floats over or beside the content, as Liquid Glass or a solid fill.
import { type JSX, View } from "nsh";
import { glass } from "../theme";

export function Surface(props: { class: string; fill: string; testID?: string; children: JSX.Element }) {
  return (
    <View
      testID={props.testID}
      class={props.class}
      classList={{ glass: glass() === "on", "backdrop-blur-xl": glass() === "on", [props.fill]: glass() === "solid" }}
    >
      {props.children}
    </View>
  );
}
