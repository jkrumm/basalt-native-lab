import { cleanup, effect, Image, signal, View } from "nsh";
import { FLIGHT } from "../../motion";
import { thumb } from "../../thumbs";

/**
 * One thumbnail that fills its parent, cropped to it or, with `contain`, whole. A recycled cell gets another `id` and
 * asks again. With a `shared` key it is one end of the SH7 flight.
 */
export function Thumb(props: {
  id: string;
  px: number;
  contain?: boolean;
  shared?: string;
  testID?: string;
  onShown?: (id: string) => void;
}) {
  const loaded = signal<{ id: string; src: string } | null>(null);
  effect(() => {
    const id = props.id;
    const px = props.px;
    if (px <= 0) return;
    // A call already in the core cannot be cancelled: its late answer is not for the cell this one became.
    let left = false;
    const cancel = thumb(id, px, (src) => {
      if (!left) loaded.set(src === null ? null : { id, src });
    });
    cleanup(() => {
      left = true;
      cancel();
    });
  });
  return (
    <View
      testID={props.testID}
      sharedElement={props.shared}
      sharedTransition={FLIGHT}
      class="size-full overflow-hidden rounded-md"
      classList={{ "bg-muted": !props.contain }}
    >
      <If when={loaded()?.id === props.id}>
        <Image
          src={loaded()?.src ?? ""}
          class="size-full"
          classList={{ "object-cover": !props.contain, "object-contain": props.contain }}
          onLoad={() => props.onShown?.(props.id)}
        />
      </If>
    </View>
  );
}
