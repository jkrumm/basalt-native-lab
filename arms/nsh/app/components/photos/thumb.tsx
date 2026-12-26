import { cleanup, effect, Image, signal, View } from "nsh";
import { thumb } from "../../thumbs";

/** One square thumbnail that fills its parent. A recycled cell gets another `id` and asks again. */
export function Thumb(props: { id: string; px: number; onShown?: (id: string) => void }) {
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
    <View class="size-full overflow-hidden rounded-md bg-muted">
      <If when={loaded()?.id === props.id}>
        <Image src={loaded()?.src ?? ""} class="size-full object-cover" onLoad={() => props.onShown?.(props.id)} />
      </If>
    </View>
  );
}
