// SH6: a screen arrives on the spring, rising into place as in arms/tauri. The launch screen is drawn in place, so a
// cold start waits on nothing.
import { createMotion, effect, type JSX, View } from "nsh";
import { SPRING } from "../motion";
import { screen, type ScreenId } from "../store";

const RISE = 12;
const ARRIVE = { keyframes: { opacity: [0, 1], translateY: [RISE, 0] }, spring: SPRING };

const first = screen();
let moved = false;

export function Arrival(props: { id: ScreenId; children: JSX.Element }) {
  const motion = createMotion();
  let shown = false;
  effect(() => {
    const on = screen() === props.id;
    moved ||= screen() !== first;
    if (on && !shown && moved) {
      // A spring starts from where the channel is, so the channels are put at the start by hand.
      motion.opacity.set(0);
      motion.translateY.set(RISE);
      motion.play(ARRIVE);
    }
    shown = on;
  });
  return (
    <View class="flex-1" style={motion.style}>
      {props.children}
    </View>
  );
}
