// P3: every photo in a row under the viewer. A drag scrubs through them, and the row follows the current one.
import { effect, List, type ListRef, PanResponder, pixelRatio, platform, View } from "nsh";
import { current, positions, show, visible } from "../../photos-store";
import { Thumb } from "./thumb";

export const STRIP_SIDE = platform.desktop ? 64 : 48;
const GAP = 4;
const PITCH = STRIP_SIDE + GAP;

export function Filmstrip() {
  let list: ListRef | undefined;
  const px = () => Math.ceil(STRIP_SIDE * pixelRatio());
  const at = () => positions().get(current() ?? "") ?? 0;

  effect(() => {
    const index = at();
    list?.scrollToIndex({ index, viewPosition: 0.5 });
  });

  /** The position the drag started at. */
  let from = 0;
  const scrub = PanResponder.create({
    onMoveShouldSetPanResponder: (_, gesture) => Math.abs(gesture.dx) > 4,
    onMoveShouldSetPanResponderCapture: (_, gesture) => Math.abs(gesture.dx) > 4,
    onPanResponderGrant: () => {
      from = at();
    },
    onPanResponderMove: (_, gesture) => {
      // Dragging left pulls later photos in.
      const target = Math.min(Math.max(from - Math.trunc(gesture.dx / PITCH), 0), visible().length - 1);
      const photo = visible()[target];
      if (photo) show(photo.id);
    },
  });

  return (
    <View testID="filmstrip" {...scrub.panHandlers} style={{ height: STRIP_SIDE + GAP * 4 }}>
      <List
        ref={(ref: ListRef) => {
          list = ref;
        }}
        horizontal
        // The drag scrubs, so the row never scrolls on its own: it only follows the current photo.
        scrollable={false}
        each={visible()}
        keyExtractor={(photo) => photo.id}
        estimatedItemSize={PITCH}
        initialScrollIndex={at()}
        scrollbar={false}
        style={{ flex: 1 }}
        contentStyle={{ paddingVertical: GAP * 2, paddingHorizontal: GAP * 2, columnGap: GAP }}
      >
        {(photo) => (
          <View
            testID="filmstrip-cell"
            role="button"
            accessibilityLabel={photo().title}
            accessibilityState={{ selected: photo().id === current() }}
            onPress={() => show(photo().id)}
            class="rounded-md border-2"
            classList={{ "border-primary": photo().id === current(), "border-transparent": photo().id !== current() }}
            style={{ width: STRIP_SIDE, height: STRIP_SIDE }}
          >
            <Thumb id={photo().id} px={px()} />
          </View>
        )}
      </List>
    </View>
  );
}
