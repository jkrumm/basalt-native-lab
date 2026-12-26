// P1 to P6: the grid of the whole catalogue, the viewer over it and, on the Mac, the info panel beside them.
import { cleanup, computed, createMotion, effect, keymap, List, type ListRef, pixelRatio, platform, Scroll, signal, Text, View } from "nsh";
import { Button } from "nsh/base";
import { type PhotoCommands, photoCommands } from "../actions";
import { PhotoInfo } from "../components/photos/photo-info";
import { PhotoViewer } from "../components/photos/photo-viewer";
import { Thumb } from "../components/photos/thumb";
import {
  catalogue,
  cellPx,
  click,
  close,
  current,
  currentPhoto,
  failure,
  loadCatalogue,
  open,
  opened,
  positions,
  selecting,
  selection,
  showsInfo,
  step,
  takeFresh,
  toggleActualSize,
  toggleSelected,
  toggleSelecting,
  viewing,
  visible,
} from "../photos-store";
import { cellKey, SPRING } from "../motion";
import { announceReady, react, screen } from "../store";
import { onScreen } from "../thumbs";

/** spec/comparability.md: the smallest cell and the gap. */
const CELL = platform.desktop ? 140 : 96;
const GAP = platform.desktop ? 4 : 2;
const INSET = platform.desktop ? 8 : 0;
/** `lab.ready` waits for this many thumbnails on screen. */
const READY = 20;

const POP = { keyframes: { opacity: [0, 1], scale: [1.12, 1] } };

/** SH6: the mark of a selected cell, which springs in when the photo becomes selected. */
function Ring(props: { id: string }) {
  const motion = createMotion(takeFresh(props.id) ? { enter: POP, spring: SPRING } : {});
  return (
    <View testID="photo-selected" class="pointer-events-none absolute inset-0 rounded-md border-4 border-primary" style={motion.style} />
  );
}

export function Photos() {
  let list: ListRef | undefined;
  const width = signal(0);
  const columns = computed(() => Math.max(1, Math.floor((width() - 2 * INSET + GAP) / (CELL + GAP))));
  const side = computed(() => (width() - 2 * INSET - (columns() - 1) * GAP) / columns());
  const px = () => Math.ceil(side() * pixelRatio());

  const drawn = new Set<string>();
  const drawnCount = signal(0);
  const thumbDrawn = (id: string) => {
    if (onScreen.size && !onScreen.has(id)) return;
    drawn.add(id);
    drawnCount.set(drawn.size);
  };

  loadCatalogue();
  // Latched: scrolling and searching must not post `lab.ready` again. An empty grid is its content.
  let latched = false;
  const laidOut = computed(() => (latched ||= catalogue() !== null && drawnCount() >= Math.min(READY, visible().length)));
  announceReady("photos", laidOut);

  // A step by key keeps the current photo on screen, under the viewer too.
  effect(() => {
    const id = current();
    const index = id === null ? undefined : positions().get(id);
    if (id !== null && index !== undefined && !onScreen.has(id)) {
      list?.scrollToIndex({ index, viewPosition: 0.5, animated: false });
    }
  });

  const commands: PhotoCommands = {
    open: () => react(() => open()),
    close: () => react(close),
    step,
    actualSize: toggleActualSize,
    info: () => react(() => showsInfo.set(!showsInfo())),
  };
  photoCommands.current = commands;
  cleanup(() => {
    if (photoCommands.current === commands) photoCommands.current = undefined;
  });

  /** The bare keys; the menu has the same actions with Command. */
  const key = (stroke: string, run: () => void) =>
    cleanup(
      keymap.bind(
        stroke,
        () => {
          if (screen() === "photos") run();
        },
        { when: "notEditing", repeat: true },
      ),
    );
  key("left", () => step(-1));
  key("right", () => step(1));
  key("up", () => {
    if (!viewing()) step(-columns());
  });
  key("down", () => {
    if (!viewing()) step(columns());
  });
  key("enter", () => {
    if (!viewing()) react(() => open());
  });
  key("escape", () => {
    if (viewing()) react(close);
  });

  /** One handler for one and two clicks, so a single click does not wait out the double-click interval. */
  const press = (id: string, event: { clickCount: number; modifiers: { shift: boolean; platform: boolean } }) =>
    react(() => {
      if (!platform.desktop) return selecting() ? toggleSelected(id) : open(id);
      if (event.clickCount === 2) return open(id);
      click(id, event.modifiers);
    });

  return (
    <View testID="page-photos" class="flex-1 flex-row bg-background">
      <View class="flex-1">
        <If when={!platform.desktop}>
          <View class="h-11 flex-row items-center justify-between px-4">
            <Text role="header" class="text-lg font-semibold text-foreground">
              Photos
            </Text>
            <Button onPress={() => react(toggleSelecting)} class="h-8 items-center justify-center px-2 active:opacity-70">
              <Text class="text-primary">{selecting() ? "Done" : "Select"}</Text>
            </Button>
          </View>
        </If>
        <If when={failure() !== null}>
          <Text class="p-6 text-center text-muted-foreground">Can’t read the photos: {failure()}</Text>
        </If>
        <View
          class="flex-1"
          onLayout={({ bounds }) => {
            width.set(bounds.size.width);
            cellPx.set(px());
          }}
        >
          <If when={width() > 0 && catalogue() !== null}>
            <List
              ref={(ref: ListRef) => {
                list = ref;
              }}
              testID="photo-grid"
              each={visible()}
              keyExtractor={(photo) => photo.id}
              numColumns={columns()}
              estimatedItemSize={side()}
              style={{ flex: 1 }}
              // The iPhone's tab bar lies over the page's end.
              contentStyle={{ padding: INSET, rowGap: GAP, columnGap: GAP, paddingBottom: platform.desktop ? INSET : 83 }}
              onViewableItemsChange={({ viewableItems }) => {
                onScreen.clear();
                for (const { item } of viewableItems) onScreen.add(item.id);
              }}
            >
              {(photo) => {
                const key = () => cellKey(photo().id, { viewing: viewing(), opened: opened() });
                return (
                  <View
                    testID="photo-cell"
                    role="button"
                    accessibilityLabel={`${photo().title}, by ${photo().author}`}
                    accessibilityState={{ selected: selection().has(photo().id) }}
                    onPress={(event) => press(photo().id, event)}
                    class="active:opacity-80"
                    style={{ width: side(), height: side() }}
                  >
                    {/* SH7: the thumbnail is one end of the flight (`cellKey`). */}
                    <If when={key() !== null}>
                      <Thumb
                        testID={`thumb-${photo().id}`}
                        id={photo().id}
                        px={px()}
                        shared={key() ?? undefined}
                        onShown={thumbDrawn}
                      />
                    </If>
                    <If when={selection().has(photo().id)}>
                      <Ring id={photo().id} />
                    </If>
                  </View>
                );
              }}
            </List>
          </If>
        </View>
        <If when={viewing()}>
          <PhotoViewer />
        </If>
      </View>
      <If when={platform.desktop && showsInfo()}>
        <Scroll style={{ width: 260 }} contentClass="p-4">
          <PhotoInfo photo={currentPhoto()} />
        </Scroll>
      </If>
    </View>
  );
}
