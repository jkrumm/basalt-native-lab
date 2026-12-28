// P2 to P4: the photo, zoomed by pinch, scroll and double press between fit and 1:1, over its filmstrip. The Mac steps
// with the arrow keys, the iPhone pages by swipe.
import {
  cleanup,
  effect,
  Image,
  List,
  type ListRef,
  PanResponder,
  pixelRatio,
  platform,
  Scroll,
  type ScrollRef,
  signal,
  Text,
  View,
} from "nsh";
import { Button } from "nsh/base";
import {
  actualSize,
  cellPx,
  close,
  current,
  currentPhoto,
  photoDrawn,
  photoDropped,
  positions,
  show,
  showsInfo,
  toggleActualSize,
  visible,
} from "../../photos-store";
import { FLIGHT, stageKey } from "../../motion";
import { detail, react } from "../../store";
import { ORIGINAL, thumb } from "../../thumbs";
import { Surface } from "../Surface";
import { Filmstrip } from "./filmstrip";
import { PhotoInfo } from "./photo-info";
import { Thumb } from "./thumb";

/** The photo's file and its size in pixels; a size of 0 is one that could not be read. */
interface Original {
  id: string;
  src: string;
  width: number;
  height: number;
}

/** One photo on its stage. A recycled page gets another `id` and starts at fit again. */
function Stage(props: { id: string; onShown: (id: string) => void }) {
  let scroll: ScrollRef | undefined;
  const original = signal<Original | null>(null);
  const area = signal({ width: 0, height: 0 });
  const shown = () => {
    photoDrawn(props.id);
    props.onShown(props.id);
  };
  /** What the scroll view reports, for the double press, the wheel and the drag. */
  let zoom = 1;
  let offset = { x: 0, y: 0 };

  effect(() => {
    const id = props.id;
    let left = false;
    const cancel = thumb(id, ORIGINAL, (src) => {
      if (src === null) return;
      Image.getSize(src).then(
        ({ width, height }) => {
          if (!left) original.set({ id, src, width, height });
        },
        (error: Error) => {
          console.warn("lab: photo size:", error.message);
          if (!left) original.set({ id, src, width: 0, height: 0 });
        },
      );
    });
    cleanup(() => {
      left = true;
      cancel();
      photoDropped(id);
    });
  });

  const photo = () => (original()?.id === props.id ? original() : null);
  /** One image pixel on one device pixel is zoom scale 1: the image is laid out at its pixels, so it decodes at them. */
  const points = () => ({ width: (photo()?.width ?? 0) / pixelRatio(), height: (photo()?.height ?? 0) / pixelRatio() });
  const fit = () => {
    const { width, height } = points();
    if (!width || !area().width) return 1;
    return Math.min(area().width / width, area().height / height);
  };
  /** Between fit and 1:1, whichever is larger: a small photo's 1:1 is below its fit. */
  const clamp = (scale: number) => Math.min(Math.max(scale, Math.min(fit(), 1)), Math.max(fit(), 1));
  const toggle = () => scroll?.zoomTo({ scale: Math.abs(zoom - 1) < 0.01 ? fit() : 1, animated: true });

  let requested = actualSize();
  effect(() => {
    const request = actualSize();
    if (request === requested) return;
    requested = request;
    if (props.id === current()) react(toggle);
  });
  effect(() => {
    zoom = fit();
    offset = { x: 0, y: 0 };
  });

  // The Mac's scroll view pans by scrolling alone, and there the wheel zooms: a drag pans.
  let from = { x: 0, y: 0 };
  const zoomed = () => platform.desktop && zoom > fit() + 0.001;
  const drag = PanResponder.create({
    onMoveShouldSetPanResponder: (_, g) => zoomed() && Math.abs(g.dx) + Math.abs(g.dy) > 4,
    onPanResponderGrant: () => {
      from = offset;
    },
    onPanResponderMove: (_, g) => react(() => scroll?.scrollTo({ x: from.x - g.dx, y: from.y - g.dy, animated: false })),
  });

  return (
    <View
      testID="viewer-image"
      role="image"
      accessibilityLabel={currentPhoto()?.title ?? "Photo"}
      class="flex-1"
      onLayout={({ bounds }) => area.set(bounds.size)}
    >
      <If when={(photo()?.width ?? 0) > 0}>
        <Scroll
          ref={(ref: ScrollRef) => {
            scroll = ref;
          }}
          style={{ flex: 1 }}
          centerContent
          scrollbar={false}
          minimumZoomScale={Math.min(fit(), 1)}
          maximumZoomScale={Math.max(fit(), 1)}
          zoomScale={fit()}
          onScroll={(event) => {
            zoom = event.zoomScale;
            offset = event.offset;
          }}
        >
          <View
            style={{ width: points().width, height: points().height }}
            {...drag.panHandlers}
            // Its double press is the bar's 1:1 button: the stage around it is the image a screen reader finds.
            accessible={false}
            onPress={(event) => {
              if (event.clickCount === 2) react(toggle);
            }}
            onWheel={(event) => {
              if (!platform.desktop) return;
              const delta = event.delta.y * (event.deltaMode === "lines" ? 16 : 1);
              react(() => scroll?.zoomTo({ scale: clamp(zoom * Math.exp(-delta * 0.005)), animated: false }));
            }}
          >
            <Image
              src={photo()?.src ?? ""}
              style={{ width: points().width, height: points().height }}
              onLoad={shown}
            />
          </View>
        </Scroll>
      </If>
      <If when={photo()?.width === 0}>
        <Image src={photo()?.src ?? ""} class="size-full object-contain" onLoad={shown} />
      </If>
    </View>
  );
}

/** P4 on the iPhone: the photos side by side, one to a page. */
function Pager(props: { onShown: (id: string) => void }) {
  let list: ListRef | undefined;
  const area = signal({ width: 0, height: 0 });
  const at = () => positions().get(current() ?? "") ?? 0;
  /** The page on show, so a swipe does not scroll the list to where it already is. */
  let page = at();

  effect(() => {
    const index = at();
    if (index === page) return;
    page = index;
    list?.scrollToIndex({ index, animated: false });
  });

  return (
    <View class="flex-1" onLayout={({ bounds }) => area.set(bounds.size)}>
      <If when={area().width > 0}>
        <List
          ref={(ref: ListRef) => {
            list = ref;
          }}
          testID="pager"
          horizontal
          pagingEnabled
          each={visible()}
          keyExtractor={(photo) => photo.id}
          estimatedItemSize={area().width}
          initialScrollIndex={at()}
          scrollbar={false}
          style={{ flex: 1 }}
          onScrollEnd={({ offset }) => {
            const index = Math.round(offset.x / area().width);
            const photo = visible()[index];
            if (!photo) return;
            page = index;
            show(photo.id);
          }}
        >
          {(photo) => (
            <View style={{ width: area().width, height: area().height }}>
              <Stage id={photo().id} onShown={props.onShown} />
            </View>
          )}
        </List>
      </If>
    </View>
  );
}

const BAR_BUTTON = "h-8 items-center justify-center rounded-lg px-3 hover:bg-muted active:opacity-70";

function info(): void {
  react(() => {
    if (platform.desktop) return showsInfo.set(!showsInfo());
    const photo = currentPhoto();
    if (photo) detail.set({ title: photo.title, body: () => <PhotoInfo photo={photo} /> });
  });
}

export function PhotoViewer() {
  /** SH7: until the opened photo's original is drawn, its thumbnail flies in and stands in for it. */
  const arriving = signal(true);
  const arrived = (id: string) => {
    if (id === current()) arriving.set(false);
  };

  return (
    <View
      testID="viewer"
      class="absolute inset-0 bg-background"
      classList={{ "pb-[calc(env(safe-area-inset-bottom)+49px)]": !platform.desktop }}
    >
      {/* SH8: the viewer's controls and its filmstrip float as glass; the photo is never under it. */}
      <Surface testID="viewer-bar" class="border-b border-border" fill="bg-background">
        <View class="h-11 flex-row items-center gap-2 px-2">
          <Button testID="viewer-close" accessibilityLabel="Close Photo" onPress={() => react(close)} class={BAR_BUTTON}>
            <Text class="text-sm text-foreground">‹ Back</Text>
          </Button>
          <Text class="flex-1 truncate text-sm font-semibold text-foreground">
            {currentPhoto()?.title ?? ""}
          </Text>
          <Button accessibilityLabel="Toggle Actual Size" onPress={toggleActualSize} class={BAR_BUTTON}>
            <Text class="text-sm text-foreground">1:1</Text>
          </Button>
          <Button testID="viewer-info" accessibilityLabel="Photo Info" onPress={info} class={BAR_BUTTON}>
            <Text class="text-sm text-foreground">ⓘ</Text>
          </Button>
        </View>
      </Surface>
      {/* SH7: the other end of the cell's thumbnail. It is made with the viewer: a list's rows are not, so a page of the
          pager would come a commit after the thumbnail has left. */}
      <View testID="viewer-stage" class="flex-1" sharedElement={stageKey(current())} sharedTransition={FLIGHT}>
        <If when={arriving()}>
          <View class="pointer-events-none absolute inset-0">
            <Thumb id={current() ?? ""} px={cellPx()} contain />
          </View>
        </If>
        <If when={platform.desktop}>
          <Stage id={current() ?? ""} onShown={arrived} />
        </If>
        <If when={!platform.desktop}>
          <Pager onShown={arrived} />
        </If>
      </View>
      <Surface class="mx-2 mb-2 overflow-hidden rounded-2xl border border-border" fill="bg-surface-raised">
        <Filmstrip />
      </Surface>
    </View>
  );
}
